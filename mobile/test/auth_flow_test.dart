import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthApi api;
  late MemoryTokenStore store;

  setUp(() {
    api = FakeAuthApi();
    store = MemoryTokenStore();
  });

  /// The code screen runs a resend countdown; let it finish so no timer outlives the test.
  Future<void> drainTimers(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(find.widgetWithText(TextField, '6-digit code'), code);
    await tester.tap(find.text('Verify and sign in'));
    await tester.pumpAndSettle();
  }

  group('seeker sign-in', () {
    testWidgets('signed-out user lands on sign-in', (tester) async {
      await pumpApp(tester, api: api, store: store);
      expect(find.text('Find and join job drives'), findsOneWidget);
    });

    testWidgets('invalid number is caught before calling the server', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await tester.enterText(find.byType(TextFormField), '12345');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid 10-digit mobile number'), findsOneWidget);
      expect(api.otpRequests, isEmpty);
    });

    testWidgets('phone, code, then seeker home; refresh token saved', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await tester.enterText(find.byType(TextFormField), '98765 43210');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();

      expect(find.text('Check your mobile number'), findsOneWidget);
      expect(find.textContaining('98765 43210'), findsOneWidget);

      await enterCode(tester, FakeAuthApi.validCode);

      expect(find.text('Job drives'), findsOneWidget);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Signed in as +919876543210'), findsOneWidget);
      expect(store.token, 'seeker-refresh');
    });

    testWidgets('wrong code shows the server message and stays on the code screen', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await tester.enterText(find.byType(TextFormField), 'ravi@college.edu');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);

      await enterCode(tester, '000000');

      expect(find.textContaining('That code is wrong'), findsOneWidget);
      expect(find.text('Check your email'), findsOneWidget);
      expect(store.token, isNull);
      await drainTimers(tester);
    });

    testWidgets('resend is disabled for 30 seconds, then sends a new code', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await tester.enterText(find.byType(TextFormField), '9876543210');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();

      final resend = find.widgetWithText(OutlinedButton, 'Resend code in 30s');
      expect(tester.widget<OutlinedButton>(resend).onPressed, isNull);

      await tester.pump(const Duration(seconds: 30));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Resend code'));
      await tester.pumpAndSettle();

      expect(api.otpRequests, hasLength(2));
      expect(find.text('We sent a new code.'), findsOneWidget);
      await drainTimers(tester);
    });
  });

  group('staff sign-in', () {
    Future<void> openStaffSignIn(WidgetTester tester) async {
      await tester.tap(find.text('Recruiter or admin? Sign in with password'));
      await tester.pumpAndSettle();
    }

    testWidgets('recruiter lands on recruiter home', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await openStaffSignIn(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Work email'), FakeAuthApi.staffEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), FakeAuthApi.staffPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('My drives'), findsOneWidget);
      expect(store.token, 'staff-refresh');
    });

    testWidgets('admin lands on admin home', (tester) async {
      api.staffRole = Role.admin;
      await pumpApp(tester, api: api, store: store);
      await openStaffSignIn(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Work email'), FakeAuthApi.staffEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), FakeAuthApi.staffPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Companies'), findsWidgets);
    });

    testWidgets('wrong password shows an error', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await openStaffSignIn(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Work email'), FakeAuthApi.staffEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'wrong');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Wrong email or password.'), findsOneWidget);
    });
  });

  group('sessions', () {
    testWidgets('a saved session is restored at launch', (tester) async {
      store.token = 'saved';
      api.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919000000000', refresh: 'rotated');
      await pumpApp(tester, api: api, store: store);

      expect(find.text('Job drives'), findsOneWidget);
      expect(store.token, 'rotated');
    });

    testWidgets('an expired saved session is cleared and shows sign-in', (tester) async {
      store.token = 'dead';
      await pumpApp(tester, api: api, store: store);

      expect(find.text('Find and join job drives'), findsOneWidget);
      expect(store.token, isNull);
    });

    testWidgets('sign out clears the token and tells the server', (tester) async {
      store.token = 'saved';
      api.refreshable['saved'] = sessionFor(Role.recruiter, email: 'r@x.test', refresh: 'rotated');
      await pumpApp(tester, api: api, store: store);

      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();

      expect(find.text('Find and join job drives'), findsOneWidget);
      expect(store.token, isNull);
      expect(api.loggedOut, ['rotated']);
    });
  });

  group('accessibility at 360dp and 200% text', () {
    testWidgets('sign-in and code screens fit without overflow', (tester) async {
      await pumpApp(tester, api: api, store: store, textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.widgetWithText(FilledButton, 'Send code')).height, greaterThanOrEqualTo(48));

      await tester.enterText(find.byType(TextFormField), '9876543210');
      await tester.ensureVisible(find.text('Send code'));
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Check your mobile number'), findsOneWidget);
      await drainTimers(tester);
    });

    testWidgets('staff sign-in fits without overflow', (tester) async {
      await pumpApp(tester, api: api, store: store, textScale: 2.0);
      await tester.ensureVisible(find.text('Recruiter or admin? Sign in with password'));
      await tester.tap(find.text('Recruiter or admin? Sign in with password'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Show password'), findsOneWidget);
    });
  });
}

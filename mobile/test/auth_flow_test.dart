import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/features/seeker/explore_screen.dart';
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

  const headline = 'Jobs and walk-in drives, one place';

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> signIn(WidgetTester tester, String email, String password) async {
    await tester.enterText(field('Email'), email);
    await tester.enterText(field('Password'), password);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
  }

  Future<void> openSignUp(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Create account').first);
    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
  }

  group('sign-in', () {
    testWidgets('signed-out user lands on sign-in, with no demo accounts or codes', (tester) async {
      await pumpApp(tester, api: api, store: store);
      expect(find.text(headline), findsOneWidget);
      expect(find.textContaining('demo', findRichText: true), findsNothing);
      expect(find.textContaining('Built by', findRichText: true), findsWidgets);
    });

    testWidgets('a bad email is caught before calling the server', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await signIn(tester, 'not-an-email', 'whatever');
      expect(find.text('Enter a valid email address'), findsOneWidget);
    });

    testWidgets('seeker lands on drives; refresh token saved', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await signIn(tester, FakeAuthApi.seekerEmail, FakeAuthApi.password);

      expect(find.text('Jobs and drives'), findsOneWidget);
      expect(store.token, 'seeker-refresh');
    });

    testWidgets('recruiter lands on recruiter home', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await signIn(tester, FakeAuthApi.staffEmail, FakeAuthApi.password);

      expect(find.text('Jobs and drives'), findsOneWidget);
      expect(store.token, 'staff-refresh');
    });

    testWidgets('admin lands on admin home', (tester) async {
      api.staffRole = Role.admin;
      await pumpApp(tester, api: api, store: store);
      await signIn(tester, FakeAuthApi.staffEmail, FakeAuthApi.password);

      expect(find.text('Companies'), findsWidgets);
    });

    testWidgets('wrong password shows an error', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await signIn(tester, FakeAuthApi.staffEmail, 'wrong-password');

      expect(find.text('Wrong email or password.'), findsOneWidget);
      expect(store.token, isNull);
    });

    testWidgets('forgot password: code, new password, signed in', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await tester.enterText(field('Email'), FakeAuthApi.seekerEmail);
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(api.resetRequests, [FakeAuthApi.seekerEmail]);

      await tester.enterText(field('6-digit code'), FakeAuthApi.validCode);
      await tester.enterText(field('New password'), 'a-brand-new-pass');
      await tester.tap(find.text('Set password and sign in'));
      await tester.pumpAndSettle();

      expect(api.passwordChanges, ['a-brand-new-pass']);
      expect(find.text('Jobs and drives'), findsOneWidget);
    });
  });

  group('create account', () {
    testWidgets('a job seeker signs up and goes to profile set-up', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await openSignUp(tester);
      await tester.enterText(field('Your name'), 'Ravi Kumar');
      await tester.enterText(field('Email'), 'new@college.test');
      await tester.enterText(field('Password'), 'long-enough-pass');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(api.signUps, ['SEEKER:new@college.test']);
      expect(find.textContaining('profile', findRichText: true), findsWidgets);
    });

    testWidgets('a short password is refused on the spot', (tester) async {
      await pumpApp(tester, api: api, store: store);
      await openSignUp(tester);
      await tester.enterText(field('Your name'), 'Ravi Kumar');
      await tester.enterText(field('Email'), 'new@college.test');
      await tester.enterText(field('Password'), 'short');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Use at least 10 characters'), findsOneWidget);
      expect(api.signUps, isEmpty);
    });

    testWidgets('with email codes on, the address is confirmed first', (tester) async {
      api.emailCodes = true;
      await pumpApp(tester, api: api, store: store);
      await openSignUp(tester);
      await tester.enterText(field('Your name'), 'Ravi Kumar');
      await tester.enterText(field('Email'), 'new@college.test');
      await tester.enterText(field('Password'), 'long-enough-pass');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Check your inbox'), findsOneWidget);
      await tester.enterText(field('6-digit code'), '000000');
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('That code is wrong'), findsOneWidget);

      await tester.enterText(field('6-digit code'), FakeAuthApi.validCode);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(store.token, 'seeker-refresh');
    });

    testWidgets('a recruiter signs up and is asked for their company', (tester) async {
      await pumpApp(tester, api: api, store: store, overrides: [companyApiOverride()]);
      await openSignUp(tester);
      await tester.tap(find.text('Hire for my company'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Your name'), 'Tanuja');
      await tester.enterText(field('Email'), 'tanuja@company.test');
      await tester.enterText(field('Password'), 'long-enough-pass');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(api.signUps, ['RECRUITER:tanuja@company.test']);
      expect(find.text('Which company do you recruit for?'), findsOneWidget);
    });
  });

  group('sessions', () {
    testWidgets('a saved session is restored at launch', (tester) async {
      store.token = 'saved';
      api.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919000000000', refresh: 'rotated');
      await pumpApp(tester, api: api, store: store);

      expect(find.text('Jobs and drives'), findsOneWidget);
      expect(store.token, 'rotated');
    });

    testWidgets('an expired saved session is cleared and shows the open drives', (tester) async {
      store.token = 'dead';
      await pumpApp(tester, api: api, store: store, startAtSignIn: false);

      expect(find.byType(ExploreScreen), findsOneWidget);
      expect(store.token, isNull);
    });

    testWidgets('sign out clears the token and tells the server', (tester) async {
      store.token = 'saved';
      api.refreshable['saved'] = sessionFor(Role.recruiter, email: 'r@x.test', refresh: 'rotated');
      await pumpApp(tester, api: api, store: store, size: const Size(1024, 800));

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();

      expect(find.byType(ExploreScreen), findsOneWidget);
      expect(store.token, isNull);
      expect(api.loggedOut, ['rotated']);
    });
  });

  group('accessibility at 360dp and 200% text', () {
    testWidgets('sign-in and create-account fit without overflow', (tester) async {
      await pumpApp(tester, api: api, store: store, textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.widgetWithText(FilledButton, 'Sign in')).height, greaterThanOrEqualTo(48));

      await tester.ensureVisible(find.text('Create account').first);
      await openSignUp(tester);
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Show password'), findsOneWidget);
    });
  });
}

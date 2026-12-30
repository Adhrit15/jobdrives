import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/features/seeker/explore_screen.dart';
import 'package:jobdrive/core/auth/auth_controller.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/core/router/app_router.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthApi auth;
  late FakeProfileApi profiles;
  late MemoryTokenStore store;

  setUp(() {
    auth = FakeAuthApi();
    profiles = FakeProfileApi();
    store = MemoryTokenStore();
  });

  /// Settles first: a focused text field scrolls itself back into view after typing,
  /// which would otherwise undo the scroll to [f].
  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// A first-time seeker: signs in by OTP and has no profile yet.
  Future<void> signInNewSeeker(WidgetTester tester, {double textScale = 1.0}) async {
    auth.seekerProfileComplete = false;
    await pumpApp(tester, api: auth, store: store, profileApi: profiles, textScale: textScale);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), FakeAuthApi.seekerEmail);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), FakeAuthApi.password);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Sign in'));
  }

  /// A returning seeker whose profile is already saved.
  Future<void> openAsReturningSeeker(WidgetTester tester) async {
    profiles.stored = FakeProfileApi.ravi;
    store = MemoryTokenStore('saved');
    auth.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919876543210');
    await pumpApp(tester, api: auth, store: store, profileApi: profiles);
  }

  Future<void> pick(WidgetTester tester, String field, String option) async {
    await tapVisible(tester, find.text(field));
    // Long lists (or large text) build only what is on screen.
    await tester.scrollUntilVisible(find.text(option), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final f = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(f);
    await tester.enterText(f, text);
  }

  Future<void> fillValidProfile(WidgetTester tester) async {
    await type(tester, 'Full name', '  Ravi   Kumar ');
    await pick(tester, 'Degree', 'B.Tech');
    await pick(tester, 'Branch or specialisation', 'Computer Science and Engineering');
    await type(tester, 'Year of passing', '2025');
    await type(tester, 'Aggregate percentage', '72.5');
    await pick(tester, 'City', 'Pune');
  }

  group('routing', () {
    test('a seeker without a profile can only reach onboarding', () {
      final s = SignedIn(sessionFor(Role.seeker, phone: '+919876543210', profileComplete: false));
      expect(authRedirect(s, '/seeker'), '/onboarding');
      expect(authRedirect(s, '/seeker/profile'), '/onboarding');
      expect(authRedirect(s, '/onboarding'), isNull);
    });

    test('a complete profile skips onboarding; staff never see it', () {
      final seeker = SignedIn(sessionFor(Role.seeker, phone: '+919876543210'));
      expect(authRedirect(seeker, '/onboarding'), '/seeker');
      expect(authRedirect(seeker, '/seeker/profile'), isNull);
      final recruiter = SignedIn(sessionFor(Role.recruiter, email: 'r@x.test'));
      expect(authRedirect(recruiter, '/onboarding'), '/recruiter');
    });
  });

  group('onboarding', () {
    testWidgets('first sign-in leads to the profile form, and saving opens the home', (tester) async {
      await signInNewSeeker(tester);
      expect(find.text('Set up your profile'), findsOneWidget);

      await fillValidProfile(tester);
      await type(tester, 'Years', '1');
      await type(tester, 'Months', '6');
      await type(tester, 'What did you work on? (optional)', 'Voice support at a BPO');
      await tapVisible(tester, find.text('Save and continue'));

      final p = profiles.saved.single;
      expect(p.fullName, 'Ravi Kumar');
      expect(p.degreeCode, 'BTECH');
      expect(p.branchCode, 'CSE');
      expect(p.batchYear, 2025);
      expect(p.aggregatePct, 72.5);
      expect(p.cityCode, 'PUNE');
      expect(p.experienceMonths, 18);
      expect(p.degreeOther, isNull);

      expect(find.text('Jobs and drives'), findsOneWidget);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Hello, Ravi'), findsOneWidget);
      expect(find.text('Pune'), findsOneWidget);
      expect(find.text('1 year 6 months experience'), findsOneWidget);
    });

    testWidgets('missing and invalid answers are caught on the device', (tester) async {
      await signInNewSeeker(tester);
      await type(tester, 'Aggregate percentage', '100.5');
      await tapVisible(tester, find.text('Save and continue'));

      expect(find.text('Enter your full name'), findsOneWidget);
      expect(find.text('Choose your degree'), findsOneWidget);
      expect(find.text('Choose your branch'), findsOneWidget);
      expect(find.text('Choose your city'), findsOneWidget);
      expect(find.text('Enter your year of passing'), findsOneWidget);
      expect(find.text('Enter a percentage from 0 to 100'), findsOneWidget);
      expect(find.text('Please check the highlighted fields.'), findsOneWidget);
      expect(profiles.saved, isEmpty);

      await type(tester, 'Year of passing', '2031');
      await type(tester, 'Aggregate percentage', '72.555');
      await tapVisible(tester, find.text('Save and continue'));
      expect(find.text('Enter a year from 1996 to 2030'), findsOneWidget);
      expect(find.text('Enter a number like 72 or 72.5'), findsOneWidget);
    });

    testWidgets('choosing "Other" asks for a description', (tester) async {
      await signInNewSeeker(tester);
      await fillValidProfile(tester);
      await pick(tester, 'Degree', 'Other');
      expect(find.widgetWithText(TextFormField, 'Your degree'), findsOneWidget);

      await tapVisible(tester, find.text('Save and continue'));
      expect(find.text('Fill this in, or choose from the list'), findsOneWidget);
      expect(profiles.saved, isEmpty);

      await type(tester, 'Your degree', 'B.Voc Software');
      await tapVisible(tester, find.text('Save and continue'));
      expect(profiles.saved.single.degreeOther, 'B.Voc Software');
    });

    testWidgets("the server's field messages appear under the field and clear on edit", (tester) async {
      await signInNewSeeker(tester);
      await fillValidProfile(tester);
      profiles.nextError = apiFieldError({'batchYear': 'Enter a year from 1996 to 2030'});
      await tapVisible(tester, find.text('Save and continue'));

      expect(find.text('Enter a year from 1996 to 2030'), findsOneWidget);
      expect(find.text('Set up your profile'), findsOneWidget);

      await type(tester, 'Year of passing', '2024');
      await tester.pumpAndSettle(); // the message fades out
      expect(find.text('Enter a year from 1996 to 2030'), findsNothing);
    });

    testWidgets('the city list can be searched, and "Other" always stays', (tester) async {
      await signInNewSeeker(tester);
      await tapVisible(tester, find.text('City'));
      await tester.enterText(find.widgetWithText(TextField, 'Search city or state'), 'maha');
      await tester.pumpAndSettle();

      expect(find.text('Mumbai'), findsOneWidget);
      expect(find.text('Pune'), findsOneWidget);
      expect(find.text('Bengaluru'), findsNothing);
      expect(find.text('Other'), findsOneWidget);
    });

    testWidgets('fits a 360dp phone at 200% text', (tester) async {
      await signInNewSeeker(tester, textScale: 2.0);
      expect(tester.takeException(), isNull);
      await fillValidProfile(tester);
      await tapVisible(tester, find.text('Save and continue'));
      expect(tester.takeException(), isNull);
      expect(profiles.saved, hasLength(1));
    });
  });

  group('your profile', () {
    testWidgets('home shows the profile, and edits are saved', (tester) async {
      await openAsReturningSeeker(tester);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Hello, Ravi'), findsOneWidget);
      expect(find.text('B.Tech, Computer Science and Engineering'), findsOneWidget);
      expect(find.text('Passing year 2025 · 72.5%'), findsOneWidget);
      expect(find.text('Fresher'), findsOneWidget);

      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'Ravi Kumar'), findsOneWidget);
      expect(find.text('72.5'), findsOneWidget);

      await pick(tester, 'City', 'Chennai');
      await tapVisible(tester, find.text('Save changes'));

      expect(profiles.saved.single.cityCode, 'CHENNAI');
      expect(find.text('Profile saved'), findsOneWidget);
      expect(find.text('Chennai'), findsOneWidget, reason: 'back on the home card');
    });
  });

  group('delete my account', () {
    Future<void> openDeleteDialog(WidgetTester tester) async {
      await openAsReturningSeeker(tester);
      await tester.tap(find.byTooltip('Your profile'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Delete my account'));
    }

    FilledButton deleteButton(WidgetTester tester) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Delete'));

    testWidgets('needs DELETE typed, then signs out with a message', (tester) async {
      await openDeleteDialog(tester);
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(deleteButton(tester).onPressed, isNull);

      await tester.enterText(find.widgetWithText(TextField, 'Type DELETE to confirm'), 'delete');
      await tester.pump();
      expect(deleteButton(tester).onPressed, isNotNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(profiles.deleted, isTrue);
      expect(store.token, isNull);
      expect(find.byType(ExploreScreen), findsOneWidget);
      expect(find.text('Your account has been deleted'), findsOneWidget);
    });

    testWidgets('cancel keeps everything', (tester) async {
      await openDeleteDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(profiles.deleted, isFalse);
      expect(find.text('Your profile'), findsWidgets);
    });

    testWidgets('a failure keeps the seeker signed in and says why', (tester) async {
      await openDeleteDialog(tester);
      profiles.nextError = apiError(503, 'UNAVAILABLE', 'x');
      await tester.enterText(find.widgetWithText(TextField, 'Type DELETE to confirm'), 'DELETE');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(profiles.deleted, isFalse);
      expect(store.token, isNotNull);
      expect(find.text('Something went wrong on our side. Please try again.'), findsOneWidget);
    });
  });
}

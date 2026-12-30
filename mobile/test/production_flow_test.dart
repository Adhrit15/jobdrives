import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/auth_controller.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/core/router/app_router.dart';
import 'package:jobdrive/features/drives/drive_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/fakes.dart';

/// Company membership (D-72), drive day and results (D-73), sharing (D-78).
void main() {
  late FakeAuthApi api;
  late MemoryTokenStore store;

  setUp(() {
    api = FakeAuthApi();
    store = MemoryTokenStore();
  });

  Future<void> signedInAs(
    WidgetTester tester,
    Session s, {
    List<dynamic> overrides = const [],
    FakeRecruiterApi? recruiter,
  }) async {
    store.token = 'saved';
    api.refreshable['saved'] = s;
    await pumpApp(
      tester,
      api: api,
      store: store,
      recruiterApi: recruiter,
      overrides: [...overrides.cast()],
      size: const Size(1024, 900),
    );
  }

  group('routing', () {
    test('a recruiter without an approved company only sees company set-up', () {
      final pending = sessionFor(
        Role.recruiter,
        membership: const Membership(status: 'PENDING', companyName: 'BhaskyITSolutions', companyApproval: 'APPROVED'),
      );
      expect(authRedirect(SignedIn(pending), '/recruiter'), '/recruiter/setup');
      expect(authRedirect(SignedIn(sessionFor(Role.recruiter)), '/recruiter/setup'), '/recruiter');
    });

    test('shared drive links are open to everyone; seekers get their own view', () {
      expect(authRedirect(const SignedOut(), '/drive/d1'), isNull);
      expect(authRedirect(const SignedOut(), '/privacy'), isNull);
      expect(authRedirect(SignedIn(sessionFor(Role.seeker)), '/drive/d1'), '/seeker/drives/d1');
    });

    test('an admin with a company may open its drives', () {
      final admin = sessionFor(Role.admin, membership: activeMembership);
      expect(authRedirect(SignedIn(admin), '/recruiter'), isNull);
      expect(authRedirect(SignedIn(sessionFor(Role.admin)), '/recruiter'), '/admin');
    });
  });

  group('browsing without an account', () {
    testWidgets('visitors see open drives, and Enroll asks them to create an account', (tester) async {
      final drive = sampleDrive(id: 'd1');
      await pumpApp(
        tester,
        api: api,
        store: store,
        startAtSignIn: false,
        publicDrives: [drive],
        overrides: [publicDriveProvider.overrideWith((ref, id) async => drive)],
        size: const Size(1024, 900),
      );

      await tester.tap(find.bySemanticsLabel(RegExp('^Walk-in drives. Book')));
      await tester.pumpAndSettle();
      expect(find.text('1 opening.'), findsOneWidget);
      await tester.tap(find.text('View and enroll'));
      await tester.pumpAndSettle();

      expect(find.text(drive.title), findsOneWidget);
      await tester.tap(find.text('Enroll in this drive'));
      await tester.pumpAndSettle();

      expect(find.text('Find a job'), findsOneWidget);
      expect(returnToDrive, 'd1');
      returnToDrive = null;
    });

    testWidgets('staff opening a shared drive are told candidates enroll there', (tester) async {
      store.token = 'saved';
      api.refreshable['saved'] = sessionFor(Role.recruiter, email: 'r@x.test', refresh: 'rotated');
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/drive/d1';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      await pumpApp(
        tester,
        api: api,
        store: store,
        overrides: [publicDriveProvider.overrideWith((ref, id) async => sampleDrive(id: id))],
        size: const Size(1024, 900),
      );

      expect(find.textContaining('Candidates see an Enroll button here'), findsOneWidget);
    });
  });

  group('shared links', () {
    testWidgets('a drive link opened at start-up shows that drive, even before sign-in', (tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/drive/d1';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      await pumpApp(
        tester,
        api: api,
        store: store,
        overrides: [publicDriveProvider.overrideWith((ref, id) async => sampleDrive(id: id))],
        size: const Size(1024, 900),
      );

      expect(find.text(sampleDrive().title), findsOneWidget);
      expect(find.text('Enroll in this drive'), findsOneWidget);
    });
  });

  group('company membership', () {
    testWidgets('a new recruiter asks to join a company and waits for approval', (tester) async {
      final company = FakeCompanyApi();
      await signedInAs(
        tester,
        sessionFor(Role.recruiter, membership: Membership.none),
        overrides: [companyApiOverride(company)],
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('Which company do you recruit for?'), findsOneWidget);
      await tester.tap(find.text('BhaskyITSolutions'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ask to join'));
      await tester.pumpAndSettle();

      expect(company.joined, ['c1']);
    });

    testWidgets('a company admin approves a request to join', (tester) async {
      final company = FakeCompanyApi();
      await signedInAs(tester, sessionFor(Role.recruiter), overrides: [companyApiOverride(company)]);
      await tester.tap(find.byTooltip('Company and team'));
      await tester.pumpAndSettle();

      expect(find.text('Tanuja'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Approve Tanuja'));
      await tester.pumpAndSettle();

      expect(company.decisions, [('u-tanuja', 'APPROVE')]);
      expect(find.text('No requests waiting'), findsOneWidget);
    });
  });

  group('drive day', () {
    testWidgets('check in by token, assess, and publish results', (tester) async {
      final recruiter = FakeRecruiterApi();
      await signedInAs(tester, sessionFor(Role.recruiter), recruiter: recruiter);
      await tester.tap(find.text(recruiter.list.first.title));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Check-in desk'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Token number'), '1');
      await tester.tap(find.widgetWithText(FilledButton, 'Find'));
      await tester.pumpAndSettle();
      expect(find.text('#1 · Ravi Kumar'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Check in'));
      await tester.pumpAndSettle();
      expect(recruiter.checkIns, [('e1', true)]);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Assess'));
      await tester.tap(find.text('Assess'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('4 out of 5'));
      await tester.tap(find.text('Selected'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(recruiter.assessed, ['e1:4:SELECTED']);

      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Results'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Results'));
      await tester.pumpAndSettle();
      expect(find.text('Selected (1)'), findsOneWidget);
      await tester.tap(find.text('Publish results'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
      await tester.pumpAndSettle();
      expect(recruiter.published, 1);
    });

    testWidgets('the share kit shows a QR code and the drive link, not the home page', (tester) async {
      final recruiter = FakeRecruiterApi();
      await signedInAs(tester, sessionFor(Role.recruiter), recruiter: recruiter);
      await tester.tap(find.text(recruiter.list.first.title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share drive'));
      await tester.pumpAndSettle();

      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.textContaining('/d/${recruiter.list.first.id}'), findsWidgets);
      expect(find.text('Download flyer'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('WhatsApp'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('WhatsApp'), findsOneWidget);
    });
  });
}

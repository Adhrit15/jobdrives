import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/drives/drive_models.dart';
import 'package:jobdrive/features/share/share_kit.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// Job openings (D-84).
void main() {
  late FakeAuthApi auth;

  setUp(() => auth = FakeAuthApi());

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<FakeSeekerDriveApi> openAsSeeker(WidgetTester tester, {MyEnrollment? mine}) async {
    final api = FakeSeekerDriveApi()
      ..drive_ = sampleJob()
      ..mine = mine;
    auth.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919876543210');
    await pumpApp(
      tester,
      api: auth,
      store: MemoryTokenStore('saved'),
      seekerDriveApi: api,
      size: const Size(360, 1400),
    );
    await tapVisible(tester, find.text('Backend Developer'));
    return api;
  }

  Future<FakeRecruiterApi> openHome(WidgetTester tester, {Size size = const Size(360, 1800)}) async {
    final api = FakeRecruiterApi();
    api.list.add(sampleJob());
    auth.refreshable['saved'] = sessionFor(Role.recruiter, email: 'priya@wipro.com');
    await pumpApp(tester, api: auth, store: MemoryTokenStore('saved'), recruiterApi: api, size: size);
    return api;
  }

  testWidgets('visitors see jobs beside drives and can show only one kind', (tester) async {
    await pumpApp(
      tester,
      api: auth,
      store: MemoryTokenStore(),
      startAtSignIn: false,
      size: const Size(360, 2400),
      publicDrives: [sampleDrive(), sampleJob()],
    );
    await tapVisible(tester, find.text('Find a job'));
    expect(find.text('Wipro walk-in drive'), findsNothing, reason: 'Find a job opens the jobs');
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'All'));
    expect(find.text('2 openings.'), findsOneWidget);
    expect(find.text('Full-time · Hybrid, Bengaluru'), findsOneWidget);
    expect(find.text('6 to 9 LPA'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Jobs'));
    expect(find.text('Backend Developer'), findsOneWidget);
    expect(find.text('Wipro walk-in drive'), findsNothing);
    expect(find.text('View and apply'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Walk-in drives'));
    expect(find.text('Backend Developer'), findsNothing);
  });

  testWidgets('a candidate applies, with nothing about seats, venues or waitlists', (tester) async {
    final api = await openAsSeeker(tester);
    expect(find.textContaining('slots left'), findsNothing);
    expect(find.textContaining('Report by'), findsNothing);
    expect(find.text('Add to calendar'), findsNothing);
    await tapVisible(tester, find.text('Apply for this job').last);
    expect(find.text('Apply for Backend Developer?'), findsOneWidget);
    expect(find.textContaining('may keep a copy of your CV'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(api.enrolled, [('j1', 'r1')]);
    expect(find.text('Your application'), findsOneWidget);
    expect(find.text('Message the recruiter'), findsOneWidget);
    expect(find.text('Apply for this job'), findsNothing);
  });

  testWidgets('a declined application is final', (tester) async {
    await openAsSeeker(
      tester,
      mine: const MyEnrollment('e1', 'r1', 'Backend Developer', 'REJECTED', null, false, null, 1),
    );
    expect(find.text('Not taken forward'), findsOneWidget);
    expect(find.text('Apply for this job'), findsNothing);
    expect(find.text('Withdraw'), findsNothing);
    expect(find.text('TOKEN'), findsNothing);
  });

  testWidgets('a recruiter posts a job without a date or venue', (tester) async {
    final api = await openHome(tester);
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Job opening'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Job title'), 'Backend Developer');
    await tester.enterText(find.widgetWithText(TextFormField, 'Description'), 'Build Java services.');
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Remote'));
    expect(find.text('City'), findsNothing, reason: 'remote work needs no city');
    await tapVisible(tester, find.text('Save and publish'));
    expect(find.text('Please add at least one required skill.'), findsOneWidget);
    expect(api.createdJobs, isEmpty);
    await tapVisible(tester, find.text('Required skills'));
    await tapVisible(tester, find.text('Java').last);
    await tapVisible(tester, find.byType(FilledButton).last);
    await tapVisible(tester, find.text('Save and publish'));
    final body = api.createdJobs.single;
    expect(body['workMode'], 'REMOTE');
    expect(body['city'], isNull);
    expect(body['requiredSkills'], ['JAVA']);
    expect(body.containsKey('enrollmentCap'), isFalse);
    expect(find.text('No one has applied yet. New applications appear here instantly.'), findsNothing);
  });

  testWidgets('a recruiter reads applicants, moves one forward or declines', (tester) async {
    final api = await openHome(tester);
    api.enrollees = [sampleEnrollee('e1', status: 'PENDING', slot: null)];
    await tapVisible(tester, find.text('Backend Developer'));
    expect(find.text('Applicants'), findsOneWidget);
    for (final gone in ['Drive day', 'Check in', 'Assess', 'Change slot', '#1']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.text('CV'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    await tapVisible(tester, find.text('Move forward'));
    expect(api.approved, ['e1']);
    expect(find.text('Moving forward'), findsOneWidget);
    await tapVisible(tester, find.text('Decline'));
    await tester.tap(find.widgetWithText(FilledButton, 'Decline'));
    await tester.pumpAndSettle();
    expect(find.text('Not taken forward'), findsOneWidget);
  });

  test('the share message says what the job is and by when to apply', () {
    final m = driveShareMessage(sampleJob());
    expect(m, contains('BhaskyITSolutions is hiring: Backend Developer'));
    expect(m, contains('Full-time · Hybrid, Bengaluru'));
    expect(m, contains('Apply by'));
    expect(m, isNot(contains('walk-in')));
  });
}

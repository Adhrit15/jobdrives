import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/drives/drive_models.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthApi auth;

  setUp(() => auth = FakeAuthApi());

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  group('seeker', () {
    late FakeSeekerDriveApi drives;

    setUp(() => drives = FakeSeekerDriveApi());

    Future<void> openDrive(WidgetTester tester) async {
      final store = MemoryTokenStore('saved');
      auth.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919876543210');
      await pumpApp(tester, api: auth, store: store, seekerDriveApi: drives, size: const Size(360, 1400));
      expect(find.text('Wipro walk-in drive'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget, reason: 'best match on the card');
      await tapVisible(tester, find.text('Wipro walk-in drive'));
    }

    testWidgets('enrolls in an eligible role after confirming', (tester) async {
      await openDrive(tester);
      await tapVisible(tester, find.text('Enroll as Java Developer'));
      expect(find.text('Enroll as Java Developer?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Enroll'));
      await tester.pumpAndSettle();

      expect(drives.enrolled, [('d1', 'r1')]);
      expect(find.textContaining("You're enrolled"), findsOneWidget);
      expect(find.text('Your place · Java Developer'), findsOneWidget);
      expect(find.text('Enroll as Java Developer'), findsNothing);
    });

    testWidgets('an ineligible role says why and offers no enroll button', (tester) async {
      await openDrive(tester);
      final reason = find.text('• This role needs at least 80% aggregate. You have 72.5%.');
      await tester.ensureVisible(reason);
      expect(reason, findsOneWidget);
      expect(find.text("You can't enroll in this role"), findsOneWidget);
      expect(find.text('Enroll as Technical Support'), findsNothing);
    });

    testWidgets('an enrolled seeker can message the recruiter', (tester) async {
      drives.mine = const MyEnrollment('e1', 'r1', 'Java Developer', 'CONFIRMED', null, false);
      await openDrive(tester);
      expect(find.text('Report at 9:00 at Gate 2'), findsOneWidget, reason: 'announcements show once enrolled');
      await tapVisible(tester, find.text('Ask the recruiter'));
      await tester.enterText(find.widgetWithText(TextField, 'Write a message'), 'Is parking available?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      expect(drives.posted, ['Is parking available?']);
      expect(find.text('Is parking available?'), findsOneWidget);
    });
  });

  group('recruiter', () {
    late FakeRecruiterApi recruiter;
    late FakeLive live;

    setUp(() {
      recruiter = FakeRecruiterApi();
      live = FakeLive();
    });

    Future<void> openHome(WidgetTester tester, {Size size = const Size(360, 640)}) async {
      final store = MemoryTokenStore('saved');
      auth.refreshable['saved'] = sessionFor(Role.recruiter, email: 'priya@wipro.com');
      await pumpApp(tester, api: auth, store: store, recruiterApi: recruiter, live: (_) => live, size: size);
      expect(find.text('My drives'), findsOneWidget);
    }

    testWidgets('creates a drive with two roles on a 360dp phone', (tester) async {
      await openHome(tester);
      await tester.tap(find.text('New drive'));
      await tester.pumpAndSettle();

      Future<void> type(Finder f, String text) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.enterText(f, text);
        await tester.pump();
      }

      await type(find.widgetWithText(TextFormField, 'Drive title'), 'Freshers walk-in');
      await type(find.widgetWithText(TextFormField, 'Description'), 'Java and support roles.');
      await tapVisible(tester, find.text('Choose the date'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await type(find.widgetWithText(TextFormField, 'Venue name'), 'Wipro EC Campus');
      await type(find.widgetWithText(TextFormField, 'Venue address'), 'Electronic City');
      await tapVisible(tester, find.text('City'));
      await tester.scrollUntilVisible(find.text('Bengaluru'), 200, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Bengaluru').last);
      await tester.pumpAndSettle();
      await type(find.widgetWithText(TextFormField, 'Enrollment cap'), '100');

      Future<void> fillRole(String name) async {
        await type(find.widgetWithText(TextFormField, 'Role name').last, name);
        await type(find.widgetWithText(TextFormField, 'Openings').last, '5');
        await tapVisible(tester, find.text('Required skills').last);
        await tester.tap(find.widgetWithText(CheckboxListTile, 'Java'));
        await tester.pump();
        await tester.tap(find.text('Save (1)'));
        await tester.pumpAndSettle();
      }

      await fillRole('Java Developer');
      await tapVisible(tester, find.text('Add another role'));
      await fillRole('Technical Support');

      await tester.scrollUntilVisible(find.text('Save and publish'), 300, scrollable: find.byType(Scrollable).first);
      await tapVisible(tester, find.text('Save and publish'));
      expect(tester.takeException(), isNull);

      final body = recruiter.created.single;
      expect(body['enrollmentCap'], 100);
      expect(body['venueCity'], 'BENGALURU');
      final roles = body['roles'] as List;
      expect(roles.map((r) => (r as Map)['name']), ['Java Developer', 'Technical Support']);
      expect(find.text('Drive published. Candidates can enroll now.'), findsOneWidget);
    });

    Future<void> openRoster(WidgetTester tester) async {
      await openHome(tester, size: const Size(400, 1400));
      await tester.tap(find.text('Wipro walk-in drive'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new enrollment appears live without refreshing', (tester) async {
      await openRoster(tester);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Asha Rao'), findsNothing);

      live.push(LiveUpdate(sampleEnrollee('e2', name: 'Asha Rao', score: 91), 'OPEN', null, 41, 59));
      await tester.pumpAndSettle();

      expect(find.text('Asha Rao'), findsOneWidget);
    });

    testWidgets('approves a pending enrollment', (tester) async {
      recruiter.enrollees = [sampleEnrollee('e1', status: 'PENDING')];
      await openRoster(tester);
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Approve'));

      expect(recruiter.approved, ['e1']);
      expect(find.widgetWithText(FilledButton, 'Approve'), findsNothing);
    });

    testWidgets('sends an announcement to everyone enrolled', (tester) async {
      await openRoster(tester);
      await tapVisible(tester, find.text('Announce'));
      await tester.enterText(find.byType(TextField).last, 'Bring a printed CV');
      await tester.tap(find.text('Send to all'));
      await tester.pumpAndSettle();

      expect(recruiter.announced, ['Bring a printed CV']);
    });
  });
}

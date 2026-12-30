import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/admin/admin_api.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthApi auth;
  late FakeAdminApi admin;
  late MemoryTokenStore store;

  setUp(() {
    auth = FakeAuthApi();
    admin = FakeAdminApi();
    store = MemoryTokenStore('saved');
  });

  Future<void> pumpAsAdmin(WidgetTester tester, {double textScale = 1.0, Size size = const Size(360, 640)}) async {
    auth.refreshable['saved'] = sessionFor(Role.admin, email: 'admin@x.test');
    await pumpApp(tester, api: auth, store: store, adminApi: admin, textScale: textScale, size: size);
  }

  group('CV storage', () {
    testWidgets('before connecting, says where CVs are and offers Google Drive', (tester) async {
      await pumpAsAdmin(tester);
      await tester.tap(find.text('Storage'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Stored in the database: 3 CVs'), findsOneWidget);
      expect(find.text('Database size: 12.0 MB'), findsOneWidget);
      expect(find.text('Connect Google Drive'), findsOneWidget);
    });

    testWidgets("coming back from Google opens the tab with the result, even at 200% text", (tester) async {
      admin.storage = const CvStorageStatus(
        available: true,
        connected: true,
        account: 'storage@site.test',
        folderUrl: 'https://drive.test/f',
        inDrive: 7,
        waiting: 1,
        lastError: 'Google Drive access was removed. Connect the same account again.',
      );
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/admin?storage=wrong-account';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      await pumpAsAdmin(tester, textScale: 2);
      expect(find.textContaining('That was a different Google account'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Reconnect'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('7 in Drive · 1 waiting to move'), findsOneWidget);
      expect(find.textContaining('Connect the same account again'), findsOneWidget);
    });
  });

  group('forced password change', () {
    Future<void> signInWithTemporaryPassword(WidgetTester tester) async {
      auth.staffMustChangePassword = true;
      store = MemoryTokenStore();
      await pumpApp(tester, api: auth, store: store);
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), FakeAuthApi.staffEmail);
      await tester.enterText(find.widgetWithText(TextFormField, 'Password'), FakeAuthApi.staffPassword);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
    }

    Future<void> fill(WidgetTester tester, String current, String next, String confirm) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Temporary password'), current);
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), next);
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirm new password'), confirm);
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
    }

    testWidgets('a temporary password leads straight to "Set your password"', (tester) async {
      await signInWithTemporaryPassword(tester);
      expect(find.text('Set your password'), findsOneWidget);
      expect(find.text('Jobs and drives'), findsNothing);
    });

    testWidgets('mismatch and short passwords are caught on the device', (tester) async {
      await signInWithTemporaryPassword(tester);
      await fill(tester, FakeAuthApi.staffPassword, 'short', 'short');
      expect(find.text('Use at least 10 characters'), findsOneWidget);

      await fill(tester, FakeAuthApi.staffPassword, 'a long enough phrase', 'a different phrase!!');
      expect(find.text("The passwords don't match"), findsOneWidget);
      expect(auth.passwordChanges, isEmpty);
    });

    testWidgets('wrong current password shows the server message', (tester) async {
      await signInWithTemporaryPassword(tester);
      await fill(tester, 'not-the-temp-one', 'a long enough phrase', 'a long enough phrase');
      expect(find.text('Your current password is wrong.'), findsOneWidget);
    });

    testWidgets('saving unlocks the recruiter home', (tester) async {
      await signInWithTemporaryPassword(tester);
      await fill(tester, FakeAuthApi.staffPassword, 'a long enough phrase', 'a long enough phrase');

      expect(auth.passwordChanges, ['a long enough phrase']);
      expect(find.text('Jobs and drives'), findsOneWidget);
      expect(find.text('Priya Sharma'), findsOneWidget);
      expect(store.token, 'after-change', reason: 'the new session replaces the temporary one');
    });
  });

  group('admin: companies', () {
    testWidgets('lists companies and adds one', (tester) async {
      await pumpAsAdmin(tester);
      expect(find.text('Wipro'), findsOneWidget);
      expect(find.text('1 recruiter'), findsOneWidget);

      await tester.tap(find.text('Add company'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Company name'), 'Infosys');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('Infosys'), findsOneWidget);
      expect(find.text('Infosys added'), findsOneWidget);
    });

    testWidgets('duplicate company shows the server message', (tester) async {
      await pumpAsAdmin(tester);
      await tester.tap(find.text('Add company'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Company name'), 'wipro');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.textContaining('already exists'), findsOneWidget);
    });

    testWidgets('deactivating asks for confirmation first', (tester) async {
      await pumpAsAdmin(tester);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Deactivate Wipro?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(admin.companyList.single.active, isTrue);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
      await tester.pumpAndSettle();
      expect(admin.companyList.single.active, isFalse);
      expect(find.text('Inactive'), findsOneWidget);
    });
  });

  group('admin: recruiters', () {
    Future<void> openRecruiters(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(NavigationDestination, 'Recruiters'));
      await tester.pumpAndSettle();
    }

    testWidgets('adding a recruiter shows the temporary password once', (tester) async {
      await pumpAsAdmin(tester);
      await openRecruiters(tester);
      expect(find.text('Priya Sharma'), findsOneWidget);

      await tester.tap(find.text('Add recruiter'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wipro').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Arjun Rao');
      await tester.enterText(find.widgetWithText(TextFormField, 'Work email'), 'arjun@wipro.test');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Temporary password'), findsWidgets);
      expect(find.text('Abcd-Efgh-Jkmn-Pqrs'), findsOneWidget);
      expect(find.text('This password will not be shown again.'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Arjun Rao'), findsOneWidget);
      expect(find.text('Abcd-Efgh-Jkmn-Pqrs'), findsNothing);
    });

    testWidgets('form requires a company and a valid email', (tester) async {
      await pumpAsAdmin(tester);
      await openRecruiters(tester);
      await tester.tap(find.text('Add recruiter'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Arjun Rao');
      await tester.enterText(find.widgetWithText(TextFormField, 'Work email'), 'not-an-email');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a company'), findsOneWidget);
      expect(find.text('Enter a valid email address'), findsOneWidget);
    });

    testWidgets('disable needs confirmation and shows a Disabled label', (tester) async {
      await pumpAsAdmin(tester);
      await openRecruiters(tester);
      await tester.tap(find.byTooltip('Actions for Priya Sharma'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Disable'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Disable'));
      await tester.pumpAndSettle();

      expect(find.text('Disabled'), findsOneWidget);
      expect(admin.recruiterList.single.active, isFalse);
    });
  });

  group('admin: audit log', () {
    testWidgets('shows newest entries and loads older ones on request', (tester) async {
      await pumpAsAdmin(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Audit log'));
      await tester.pumpAndSettle();

      expect(find.text('Company created'), findsWidgets);
      expect(find.textContaining('name: Entry 60'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Load older entries'), 500);
      await tester.tap(find.text('Load older entries'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('End of the log'), 500);
      expect(find.textContaining('name: Entry 1'), findsWidgets);
    });
  });

  group('layout', () {
    testWidgets('admin tabs fit a 360dp phone at 200% text', (tester) async {
      await pumpAsAdmin(tester, textScale: 2.0);
      expect(tester.takeException(), isNull);
      for (final tab in ['Recruiters', 'Audit log']) {
        await tester.tap(find.widgetWithText(NavigationDestination, tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('wide screens get a side rail instead of a bottom bar', (tester) async {
      await pumpAsAdmin(tester, size: const Size(1280, 800));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });
  });
}

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/session.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/cv/cv_api.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

void main() {
  late FakeAuthApi auth;
  late FakeCvApi cvs;
  PickedFile? nextPick;

  setUp(() {
    auth = FakeAuthApi();
    cvs = FakeCvApi();
    nextPick = null;
  });

  Future<void> open(WidgetTester tester) async {
    final store = MemoryTokenStore('saved');
    auth.refreshable['saved'] = sessionFor(Role.seeker, phone: '+919876543210');
    await pumpApp(
      tester,
      api: auth,
      store: store,
      cvApi: cvs,
      overrides: [cvPickerProvider.overrideWithValue(() async => nextPick)],
      size: const Size(400, 1400),
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('uploading asks for consent, then shows the file and found skills', (tester) async {
    await open(tester);
    expect(find.text('No skills yet. Upload your CV or add them yourself.'), findsOneWidget);
    nextPick = PickedFile('Ravi.pdf', Uint8List(2048));
    await tap(tester, find.text('Upload CV'));

    expect(find.text('Share your CV'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Upload')).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Upload'));
    await tester.pumpAndSettle();

    expect(cvs.uploads.single.name, 'Ravi.pdf');
    expect(find.text('Ravi.pdf'), findsOneWidget);
    expect(find.text('CV uploaded. We found 2 skills.'), findsOneWidget);
    expect(find.widgetWithText(Chip, 'Java'), findsOneWidget);
    expect(find.text('Replace CV'), findsOneWidget);
  });

  testWidgets('wrong type and oversized files are stopped on the device', (tester) async {
    await open(tester);
    nextPick = PickedFile('photo.jpg', Uint8List(10));
    await tap(tester, find.text('Upload CV'));
    expect(find.text('Upload your CV as a PDF or a Word (.docx) file.'), findsOneWidget);

    nextPick = PickedFile('cv.pdf', Uint8List(maxCvBytes + 1));
    await tap(tester, find.text('Upload CV'));
    expect(find.text('Your CV must be smaller than 5 MB.'), findsOneWidget);
    expect(cvs.uploads, isEmpty);
  });

  testWidgets('skills can be edited by hand', (tester) async {
    await open(tester);
    await tap(tester, find.text('Edit skills'));
    await tester.tap(find.text('Docker'));
    await tester.tap(find.text('Python'));
    await tester.pump();
    await tester.tap(find.text('Save (2)'));
    await tester.pumpAndSettle();

    expect(cvs.tags.map((t) => t.code), containsAll(['DOCKER', 'PYTHON']));
    expect(find.text('Skills saved'), findsOneWidget);
    expect(find.widgetWithText(Chip, 'Docker'), findsOneWidget);
  });
}

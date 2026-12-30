import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/core/auth/token_store.dart';
import 'package:jobdrive/features/auth/sign_in_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

/// The front page and its three choices.
void main() {
  Future<void> open(WidgetTester tester, Size size, {double textScale = 1}) => pumpApp(
    tester,
    api: FakeAuthApi(),
    store: MemoryTokenStore(),
    startAtSignIn: false,
    size: size,
    textScale: textScale,
    publicDrives: [sampleDrive(), sampleJob()],
  );

  testWidgets('pointing at a choice opens it wide', (tester) async {
    await open(tester, const Size(1280, 800));
    double width(String title) =>
        tester.getSize(find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first).width;
    expect(width('Find a job'), greaterThan(width('Hire people')));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.ancestor(of: find.text('Hire people'), matching: find.byType(InkWell)).first),
    );
    await tester.pumpAndSettle();
    expect(width('Hire people'), greaterThan(width('Find a job')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hire people starts a recruiter account', (tester) async {
    await open(tester, const Size(1280, 800));
    await tester.tap(find.bySemanticsLabel(RegExp('^Hire people')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.textContaining("Next you'll register your company"), findsOneWidget);
  });

  testWidgets('a phone shows every brief, even with large text', (tester) async {
    await open(tester, const Size(360, 640), textScale: 2);
    expect(find.textContaining('Book a seat before you travel'), findsOneWidget);
    expect(find.textContaining('Post a job or run a walk-in drive'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with motion on, the page animates in and settles', (tester) async {
    await open(tester, const Size(1280, 800));
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Your next job, without the queue.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The background keeps drifting; standing still again stops its timer.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
  });
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobdrive/app.dart';
import 'package:jobdrive/features/status/server_status_screen.dart';

/// Every flow is tested on a 360dp-wide phone, at normal and 200% text size.
Future<void> pumpApp(
  WidgetTester tester, {
  required Future<String> Function() status,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [serverStatusProvider.overrideWith((ref) => status())],
      child: const JobDriveApp(),
    ),
  );
}

void main() {
  testWidgets('shows a labelled loading indicator while waiting', (tester) async {
    final never = Completer<String>();
    await pumpApp(tester, status: () => never.future);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Checking the server'), findsOneWidget);
  });

  testWidgets('shows server status when the backend is up', (tester) async {
    await pumpApp(tester, status: () async => 'UP');
    await tester.pumpAndSettle();

    expect(find.text('Server status: UP'), findsOneWidget);
  });

  testWidgets('shows a friendly error and recovers on retry', (tester) async {
    var calls = 0;
    await pumpApp(tester, status: () async {
      calls++;
      if (calls == 1) {
        throw DioException(
          requestOptions: RequestOptions(path: '/actuator/health'),
          type: DioExceptionType.connectionError,
        );
      }
      return 'UP';
    });
    await tester.pumpAndSettle();

    expect(find.textContaining("Can't reach the server"), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Server status: UP'), findsOneWidget);
  });

  testWidgets('error state fits a 360dp screen at 200% text size', (tester) async {
    await pumpApp(
      tester,
      textScale: 2.0,
      status: () async => throw DioException(
        requestOptions: RequestOptions(path: '/actuator/health'),
        type: DioExceptionType.receiveTimeout,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('network is slow'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
    final button = tester.getSize(find.widgetWithText(FilledButton, 'Try again'));
    expect(button.height, greaterThanOrEqualTo(48));
  });
}

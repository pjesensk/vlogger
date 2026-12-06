import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vlogger_app/presentation/screens/home/home_screen.dart';

void main() {
  testWidgets('HomeScreen displays app title and tagline', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HomeScreen())),
    );

    expect(find.text('VLogger'), findsWidgets);
    expect(find.text('Vgate iCar Pro'), findsOneWidget);
    expect(find.text('Tap to connect'), findsOneWidget);
  });

  testWidgets(
    'HomeScreen explains disabled features when no adapter is connected',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: HomeScreen())),
      );

      // Diagnostics and Telemetry need a connection; the user is told why.
      expect(find.text('Connect to the adapter to enable'), findsNWidgets(2));
      expect(find.text('Live data & logging'), findsNothing);
      expect(find.text('Read & clear DTCs'), findsNothing);

      // Features that work offline stay available and are described normally.
      expect(find.text('Logged trip history'), findsOneWidget);
      expect(find.text('Backend & config'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Tapping a disabled feature card does not navigate or crash', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HomeScreen())),
    );

    await tester.tap(find.text('Telemetry'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Connect to the adapter to enable'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}

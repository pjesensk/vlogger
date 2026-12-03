import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vlogger_app/presentation/screens/home/home_screen.dart';

void main() {
  testWidgets('HomeScreen displays app title and tagline', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    expect(find.text('VLogger'), findsWidgets);
    expect(find.text('Vgate iCar Pro'), findsOneWidget);
    expect(find.text('Tap to connect'), findsOneWidget);
  });
}

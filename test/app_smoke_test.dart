import 'package:dinner_deck/app.dart';
import 'package:dinner_deck/data/database.dart';
import 'package:dinner_deck/data/repository.dart';
import 'package:dinner_deck/state/app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('app boots, shows a card and adds it to the week', (
    tester,
  ) async {
    final database = AppDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    final controller = AppController(
      PlanRepository(database),
      clock: DateTime(2026, 1, 7, 12),
    );
    // The FFI database uses a real isolate, so open it outside the fake clock.
    await tester.runAsync(() => controller.initialize());
    expect(controller.startupError, isNull);

    await tester.pumpWidget(DinnerDeckApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('What sounds good?'), findsOneWidget);
    expect(find.text('Add to week'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Add to week'));
      await Future<void>.delayed(const Duration(seconds: 3));
    });
    await tester.pumpAndSettle();
    expect(controller.dinnerCount(), 1);

    // Move to the Week tab and find the planned meal.
    await tester.tap(find.text('Week').last);
    await tester.pumpAndSettle();
    expect(find.text('Your dinner plan'), findsOneWidget);

    // Prep tab opens without a layout error.
    await tester.tap(find.text('Prep').last);
    await tester.pumpAndSettle();
    expect(find.text('Cook once. Eat well.'), findsOneWidget);

    // Shop tab builds a list from the planned meal.
    await tester.tap(find.text('Shop').last);
    await tester.pumpAndSettle();
    expect(find.text('One list for the week'), findsOneWidget);

    // Fridge tab opens.
    await tester.tap(find.text('Fridge').last);
    await tester.pumpAndSettle();
    expect(find.text('What you already have'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(800, 1200));
    await tester.pumpAndSettle();
  });
}

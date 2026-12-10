import 'package:detector_url/widgets/analysis_details_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _title = 'DETALLE DEL ANÁLISIS';

Future<void> _openDetails(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAnalysisDetailsSheet(
              context: context,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              statusIcon: Icons.check_rounded,
              statusColor: Colors.green,
              titleColor: Colors.blue,
              subtleColor: Colors.blueGrey,
              details: [
                for (var index = 1; index <= 20; index++)
                  SizedBox(height: 58, child: Text('Detalle $index')),
              ],
            ),
            child: const Text('Abrir detalle'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir detalle'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('closes with a short pull on the title', (tester) async {
    await _openDetails(tester);

    await tester.timedDrag(
      find.text(_title),
      const Offset(0, 64),
      const Duration(milliseconds: 180),
    );
    await tester.pumpAndSettle();

    expect(find.text(_title), findsNothing);
  });

  testWidgets('closes when a downward pull starts at the top of the body', (
    tester,
  ) async {
    await _openDetails(tester);

    await tester.timedDrag(
      find.text('Detalle 2'),
      const Offset(0, 64),
      const Duration(milliseconds: 180),
    );
    await tester.pumpAndSettle();

    expect(find.text(_title), findsNothing);
  });

  testWidgets('scrolls from below the top and keeps the close button fixed', (
    tester,
  ) async {
    await _openDetails(tester);

    final viewport = find.byType(SingleChildScrollView);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    final close = find.widgetWithIcon(IconButton, Icons.close_rounded);
    final initialClosePosition = tester.getCenter(close);

    await tester.drag(viewport, const Offset(0, -230));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(40));

    // Reaching the top in a single upward scroll through the contents
    // should not close the sheet when the gesture started further down.
    scroll.position.jumpTo(28);
    await tester.pumpAndSettle();
    await tester.timedDrag(
      viewport,
      const Offset(0, 140),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(find.text(_title), findsOneWidget);
    expect(scroll.position.pixels, closeTo(0, 0.5));
    expect(tester.getCenter(close), initialClosePosition);

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.text(_title), findsNothing);
  });
}

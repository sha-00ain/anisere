import 'package:anisere/features/media/presentation/widgets/scroll_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({required int count, bool? showArrows, TargetPlatform? platform}) {
  return MaterialApp(
    theme: ThemeData(platform: platform),
    home: Scaffold(
      body: SizedBox(
        height: 200,
        child: ScrollCarousel(
          itemCount: count,
          showArrows: showArrows,
          itemBuilder: (BuildContext context, int index) =>
              SizedBox(width: 130, child: Text('item $index')),
        ),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('the right button shows first, the left one after scrolling', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 30, showArrows: true));
    await _settle(tester);

    expect(find.byTooltip('Scroll right'), findsOneWidget);
    expect(find.byTooltip('Scroll left'), findsNothing);
    expect(find.text('item 0'), findsOneWidget);

    await tester.tap(find.byTooltip('Scroll right'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Scroll left'), findsOneWidget);
    expect(find.text('item 0'), findsNothing);
  });

  testWidgets('the buttons walk to the end and back to the start', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 30, showArrows: true));
    await _settle(tester);

    int clicks = 0;
    while (find.byTooltip('Scroll right').evaluate().isNotEmpty && clicks < 40) {
      await tester.tap(find.byTooltip('Scroll right'));
      await tester.pumpAndSettle();
      clicks++;
    }
    expect(find.byTooltip('Scroll right'), findsNothing);
    expect(find.text('item 29'), findsOneWidget);

    clicks = 0;
    while (find.byTooltip('Scroll left').evaluate().isNotEmpty && clicks < 40) {
      await tester.tap(find.byTooltip('Scroll left'));
      await tester.pumpAndSettle();
      clicks++;
    }
    expect(find.byTooltip('Scroll left'), findsNothing);
    expect(find.text('item 0'), findsOneWidget);
  });

  testWidgets('no buttons when everything fits on the screen', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 2, showArrows: true));
    await _settle(tester);

    expect(find.byTooltip('Scroll right'), findsNothing);
    expect(find.byTooltip('Scroll left'), findsNothing);
  });

  testWidgets('no buttons when they are switched off', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 30, showArrows: false));
    await _settle(tester);

    expect(find.byTooltip('Scroll right'), findsNothing);
  });

  testWidgets('buttons show by themselves on Windows', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 30, platform: TargetPlatform.windows));
    await _settle(tester);

    expect(find.byTooltip('Scroll right'), findsOneWidget);
  });

  testWidgets('buttons do not show by themselves on a phone', (WidgetTester tester) async {
    await tester.pumpWidget(_app(count: 30, platform: TargetPlatform.android));
    await _settle(tester);

    expect(find.byTooltip('Scroll right'), findsNothing);
  });
}

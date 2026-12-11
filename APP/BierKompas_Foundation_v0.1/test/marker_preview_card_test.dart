import 'package:bierkompas/features/map/marker_preview_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {double width = 400}) => MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: width, child: child))),
    );

void main() {
  testWidgets('onderste kaartje: naam, info, Navigeer, Details en sluiten', (tester) async {
    var navigated = 0, details = 0, closed = 0;
    await tester.pumpWidget(_wrap(MarkerPreviewCard(
      title: 'Brouwerij De Voorbeeld met een hele lange naam',
      subtitle: 'Brouwerij met proeflokaal · Amsterdam',
      info: 'Korte info over de brouwerij.',
      image: const Icon(Icons.sports_bar),
      onNavigate: () => navigated++,
      onDetails: () => details++,
      onClose: () => closed++,
    )));
    expect(find.textContaining('Brouwerij De Voorbeeld'), findsOneWidget);
    expect(find.text('Brouwerij met proeflokaal · Amsterdam'), findsOneWidget);
    expect(find.text('Korte info over de brouwerij.'), findsOneWidget);
    await tester.tap(find.text('Navigeer'));
    await tester.tap(find.text('Details'));
    await tester.tap(find.byIcon(Icons.close));
    expect([navigated, details, closed], [1, 1, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zwevend venster (hover) heeft vaste maat en geen sluitknop', (tester) async {
    await tester.pumpWidget(_wrap(
      MarkerPreviewCard(
        title: 'Bokbierfeest',
        subtitle: '14 mrt 2027 · 13:00 · Brussel',
        info: 'Festival · Een lange beschrijving ' * 10,
        image: const Icon(Icons.event),
        onNavigate: () {},
        onDetails: () {},
        detailsLabel: 'Bekijk in Agenda',
      ),
      width: MarkerPreviewCard.floatingWidth,
    ));
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.text('Bekijk in Agenda'), findsOneWidget);
    expect(find.text('Navigeer'), findsOneWidget);
    expect(tester.takeException(), isNull); // geen overflow
  });

  testWidgets('zonder coördinaten geen Navigeer-knop', (tester) async {
    await tester.pumpWidget(_wrap(MarkerPreviewCard(
      title: 'X',
      subtitle: 'Y',
      info: '',
      image: const SizedBox(),
      onNavigate: null,
      onDetails: () {},
      onClose: () {},
    )));
    expect(find.text('Navigeer'), findsNothing);
  });
}

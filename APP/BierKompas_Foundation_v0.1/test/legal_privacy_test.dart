import 'dart:io';

import 'package:bierkompas/features/auth/auth_service.dart';
import 'package:bierkompas/features/auth/consent_page.dart';
import 'package:bierkompas/features/legal/legal_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Platte tekst uit web/privacybeleid.html: per sectie de titel en alinea's.
List<({String title, List<String> paragraphs})> _sectionsFromHtml(String html) {
  String text(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .trim();
  return [
    for (final m in RegExp(r'<section>(.*?)</section>', dotAll: true).allMatches(html))
      (
        title: text(RegExp(r'<h2>(.*?)</h2>', dotAll: true).firstMatch(m.group(1)!)!.group(1)!),
        paragraphs: [
          for (final p in RegExp(r'<p>(.*?)</p>', dotAll: true).allMatches(m.group(1)!)) text(p.group(1)!),
        ],
      ),
  ];
}

/// Rendert het akkoordscherm en verzamelt fouten. Alleen de bestaande
/// debug-melding over de vinkjes (ListTile in een gekleurde Container, niet
/// door deze wijziging) is toegestaan; elke andere fout laat de test falen.
Future<void> _pumpConsent(WidgetTester tester, Widget page) async {
  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) => errors.add(details.exceptionAsString());
  try {
    await tester.pumpWidget(MaterialApp(home: page));
  } finally {
    FlutterError.onError = previous;
  }
  final unexpected = errors.where((e) => !e.contains('ListTile background color or ink splashes may be invisible'));
  expect(unexpected, isEmpty);
}

void main() {
  test('privacyversie 1.1, voorwaarden ongewijzigd 1.0', () {
    expect(privacyVersion, '1.1');
    expect(termsVersion, '1.0');
  });

  test('privacybeleid noemt pushmeldingen, Firebase en geen berichtinhoud', () {
    final all = privacySectionsForTest.expand((s) => s.paragraphs).join('\n');
    expect(all, contains('meldingscode (push-token) van Google Firebase'));
    expect(all, contains('Google Firebase Cloud Messaging'));
    expect(all, contains('De inhoud van je berichten en wat er gedeeld wordt, sturen wij niet mee.'));
    expect(all, contains('Instellingen > Pushmeldingen'));
    expect(all, contains('de meldingscodes van je apparaten'));
    // Bestaande afspraken staan er nog.
    expect(all, contains('Wij verkopen je gegevens niet'));
    expect(all, contains('Autoriteit Persoonsgegevens'));
    expect(privacySectionsForTest.map((s) => s.title).toList(), [
      '1. Wie zijn wij',
      '2. Welke gegevens wij verwerken',
      '3. Waarvoor wij je gegevens gebruiken',
      '4. Wie je gegevens kan zien',
      '5. Diensten van derden',
      '6. Hoe lang wij je gegevens bewaren',
      '7. Beveiliging',
      '8. Je rechten',
      '9. Wijzigingen',
    ]);
  });

  test('web/privacybeleid.html heeft precies dezelfde tekst en versie als de app', () {
    final html = File('web/privacybeleid.html').readAsStringSync();
    expect(html, contains('Versie $privacyVersion'));
    final web = _sectionsFromHtml(html);
    final app = privacySectionsForTest
        .map((s) => (
              title: s.title,
              paragraphs: [for (final p in s.paragraphs) p.replaceAll(r'$legalContactEmail', legalContactEmail)],
            ))
        .toList();
    expect(web.length, app.length);
    for (var i = 0; i < app.length; i++) {
      expect(web[i].title, app[i].title);
      expect(web[i].paragraphs, app[i].paragraphs, reason: app[i].title);
    }
  });

  testWidgets('privacypagina in de app toont versie 1.1 en de nieuwe tekst', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LegalPage(document: LegalDocument.privacy)));
    expect(find.text('Versie 1.1'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Google Firebase Cloud Messaging'), 300);
    expect(find.textContaining('Google Firebase Cloud Messaging'), findsOneWidget);
  });

  const user = AppUser(id: 'u1', name: 'Anna', email: 'anna@example.com');

  testWidgets('akkoordscherm: bestaande gebruiker ziet uitleg over de wijziging', (tester) async {
    await _pumpConsent(tester, const ConsentPage(user: user, hadEarlierConsent: true));
    expect(find.text('Privacybeleid bijgewerkt'), findsOneWidget);
    expect(find.byKey(const Key('privacy-update-notice')), findsOneWidget);
    expect(find.textContaining('Je instellingen en gegevens blijven zoals ze waren.'), findsOneWidget);
  });

  testWidgets('akkoordscherm: nieuwe gebruiker ziet de gewone tekst', (tester) async {
    await _pumpConsent(tester, const ConsentPage(user: user, hadEarlierConsent: false));
    expect(find.text('Voordat je begint'), findsOneWidget);
    expect(find.byKey(const Key('privacy-update-notice')), findsNothing);
  });
}

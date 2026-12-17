import 'dart:io';

import 'package:bierkompas/shared/sound_effects.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SoundEffect.forMessage', () {
    test('gewoon chatbericht geeft het chatgeluid', () {
      expect(SoundEffect.forMessage({'id': 1, 'message_type': 'text', 'metadata': null}), SoundEffect.chatReceive);
      expect(SoundEffect.forMessage({'id': 2}), SoundEffect.chatReceive);
      expect(SoundEffect.forMessage({'id': 3, 'message_type': 'image', 'metadata': {'image_url': 'x'}}),
          SoundEffect.chatReceive);
    });

    test('gedeeld bier, evenement of locatie geeft het deelgeluid', () {
      expect(SoundEffect.forMessage({'message_type': 'beer_share', 'metadata': {'name': 'Hertog Jan'}}),
          SoundEffect.shareReceive);
      expect(SoundEffect.forMessage({'message_type': 'event_invite'}), SoundEffect.shareReceive);
      expect(SoundEffect.forMessage({'message_type': 'text', 'metadata': {'shared': 'location'}}),
          SoundEffect.shareReceive);
    });
  });

  group('app-geluid en pushmelding nooit samen', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final binding = TestWidgetsFlutterBinding.instance;
    final sounds = SoundEffects.instance;

    tearDown(() {
      sounds.pushHandlesBackground = false;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    test('zonder push klinkt het app-geluid altijd (ook op de achtergrond)', () {
      sounds.pushHandlesBackground = false;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(sounds.canPlayNow, isTrue);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(sounds.canPlayNow, isTrue);
    });

    test('met push: app in beeld wel geluid, op de achtergrond niet', () {
      sounds.pushHandlesBackground = true;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(sounds.canPlayNow, isTrue);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(sounds.canPlayNow, isTrue, reason: 'inactive = nog in beeld, er komt geen melding');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(sounds.canPlayNow, isFalse);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(sounds.canPlayNow, isFalse);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(sounds.canPlayNow, isTrue);
    });
  });

  test('elk geluidsbestand bestaat en staat onder assets/sounds/', () {
    for (final effect in SoundEffect.values) {
      expect(File('assets/${effect.asset}').existsSync(), isTrue, reason: effect.asset);
    }
  });
}

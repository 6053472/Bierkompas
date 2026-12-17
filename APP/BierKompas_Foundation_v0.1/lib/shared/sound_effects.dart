import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Korte geluidjes bij chat en proosten.
///
/// De bestanden komen van de klant en staan in assets/sounds/ (zie
/// assets/sounds/LEESMIJ.txt). Ontbreekt een bestand, dan klinkt er niets en
/// werkt de app gewoon door. Gebruikers zetten geluid aan/uit in
/// Instellingen ([enabled]).
enum SoundEffect {
  // Alleen de ontvanger hoort een geluid (zie home_page.dart en
  // chat_page.dart). Het chatgeluid (inschenken) duurt ruim 12 seconden; bij
  // een chatbericht klinkt alleen het begin, met een korte fade-out.
  chatReceive('sounds/chat_receive.mp3', maxDuration: Duration(seconds: 2)),
  cheer('sounds/cheer.mp3'),
  // "Tik... plop" (0,9 s), geknipt uit het proostgeluid: bij een bier,
  // evenement of locatie die een Biervriend met je deelt.
  shareReceive('sounds/share_receive.wav');

  const SoundEffect(this.asset, {this.maxDuration});

  /// Pad binnen assets/ (audioplayers zet er zelf "assets/" voor).
  final String asset;

  /// Hoe lang het geluid maximaal klinkt (null = het hele bestand).
  final Duration? maxDuration;

  /// Geluid voor een binnenkomend chatbericht (een rij uit `messages`): het
  /// deelgeluid voor een gedeeld bier/evenement/locatie, anders het
  /// chatgeluid. HomePage en ChatPage kiezen zo altijd hetzelfde geluid, dus
  /// het bericht-id als eventKey voorkomt een dubbel geluid.
  static SoundEffect forMessage(Map<String, dynamic> row) {
    final type = row['message_type'];
    final metadata = row['metadata'];
    final shared = type == 'beer_share' ||
        type == 'event_invite' ||
        (metadata is Map && metadata['shared'] != null);
    return shared ? shareReceive : chatReceive;
  }
}

class SoundEffects {
  SoundEffects._();

  static final instance = SoundEffects._();

  static const _prefsKey = 'sound_effects_enabled';

  final Map<SoundEffect, AudioPlayer> _players = {};
  // Telt per geluid hoe vaak het gestart is, zodat een fade-out van een
  // eerdere keer een nieuw gestart geluid niet afkapt.
  final Map<SoundEffect, int> _playCount = {};
  final Set<String> _recentEvents = <String>{};
  final List<String> _recentOrder = <String>[];
  Set<String>? _availableAssets;
  bool _enabled = true;
  bool _loaded = false;
  bool _pushHandlesBackground = false;
  AppLifecycleListener? _lifecycle;

  bool get enabled => _enabled;

  /// Gezet door PushService: true zolang dit apparaat pushmeldingen krijgt.
  /// Dan speelt de melding het geluid als de app niet zichtbaar is, en zwijgt
  /// de app zelf (anders hoor je het dubbel). Een app-geluid dat nog klinkt
  /// als de app naar de achtergrond gaat, stopt.
  bool get pushHandlesBackground => _pushHandlesBackground;
  set pushHandlesBackground(bool value) {
    _pushHandlesBackground = value;
    if (!value) return;
    _lifecycle ??= AppLifecycleListener(onStateChange: (state) {
      if (_pushHandlesBackground && !isVisibleState(state)) _stopAll();
    });
    if (!canPlayNow) _stopAll();
  }

  /// Is de app in beeld? Ook "inactive" telt mee (bijv. het meldingenpaneel
  /// is half open): Android en de browser tonen dan nog geen pushmelding.
  @visibleForTesting
  static bool isVisibleState(AppLifecycleState? state) =>
      state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  /// Mag er nu een app-geluid klinken?
  bool get canPlayNow => !_pushHandlesBackground || isVisibleState(WidgetsBinding.instance.lifecycleState);

  void _stopAll() {
    for (final entry in _players.entries) {
      // Hoger tellen laat een lopende fade-out ophouden.
      _playCount[entry.key] = (_playCount[entry.key] ?? 0) + 1;
      entry.value.stop().catchError((Object _) {});
    }
  }

  /// Leest de instelling en welke geluidsbestanden er zijn. Veilig om vaker
  /// aan te roepen.
  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_prefsKey) ?? true;
    } catch (_) {}
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _availableAssets = manifest.listAssets().toSet();
    } catch (_) {
      _availableAssets = <String>{};
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsKey, value);
    } catch (_) {}
    if (!value) {
      for (final player in _players.values) {
        await player.stop();
      }
    }
  }

  /// Is het bestand voor [effect] aanwezig in de app?
  bool isAvailable(SoundEffect effect) => _availableAssets?.contains('assets/${effect.asset}') ?? false;

  /// Speelt [effect] af. Met [eventKey] (bijv. het id van een bericht) klinkt
  /// hetzelfde voorval nooit twee keer. Fouten (bijv. een browser die geluid
  /// blokkeert tot de gebruiker ergens op heeft geklikt) worden genegeerd: een
  /// geluidje mag de app nooit hinderen.
  Future<void> play(SoundEffect effect, {String? eventKey}) async {
    await init();
    if (!_enabled || !isAvailable(effect)) return;
    if (eventKey != null) {
      final key = '${effect.name}:$eventKey';
      if (!_recentEvents.add(key)) return;
      _recentOrder.add(key);
      if (_recentOrder.length > 200) _recentEvents.remove(_recentOrder.removeAt(0));
    }
    // Na de eventKey-registratie: komt hetzelfde bericht later nog eens
    // langs (bijv. bij terugkeer in de app), dan klinkt het ook dan niet.
    if (!canPlayNow) return;
    try {
      final player = _players.putIfAbsent(effect, () {
        final p = AudioPlayer(playerId: 'sfx_${effect.name}');
        p.setReleaseMode(ReleaseMode.stop);
        return p;
      });
      await player.stop();
      final run = (_playCount[effect] ?? 0) + 1;
      _playCount[effect] = run;
      await player.play(AssetSource(effect.asset), volume: _volume);
      final maxDuration = effect.maxDuration;
      if (maxDuration != null) _fadeOutAfter(effect, player, run, maxDuration);
    } catch (e) {
      debugPrint('Geluid ${effect.name} niet afgespeeld: $e');
    }
  }

  static const double _volume = 0.8;
  static const _fadeSteps = 5;
  static const _fadeStep = Duration(milliseconds: 80);

  /// Laat [effect] na [maxDuration] in ongeveer 0,4 seconde uitfaden en
  /// stopt het dan. Doet niets meer als het geluid intussen opnieuw is
  /// gestart of gestopt.
  Future<void> _fadeOutAfter(SoundEffect effect, AudioPlayer player, int run, Duration maxDuration) async {
    try {
      await Future<void>.delayed(maxDuration - _fadeStep * _fadeSteps);
      for (var step = _fadeSteps - 1; step >= 0; step--) {
        if (_playCount[effect] != run) return;
        await player.setVolume(_volume * step / _fadeSteps);
        await Future<void>.delayed(_fadeStep);
      }
      if (_playCount[effect] != run) return;
      await player.stop();
      await player.setVolume(_volume);
    } catch (_) {
      // Een geluidje mag de app nooit hinderen.
    }
  }
}

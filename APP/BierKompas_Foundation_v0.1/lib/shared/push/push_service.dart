import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../sound_effects.dart';
import 'firebase_web_config.dart'
    if (dart.library.js_interop) 'firebase_web_config_web.dart';

/// Een aangetikte pushmelding: waar ging hij over?
class PushTap {
  /// 'chat', 'share' of 'cheer' (zie de Edge Function push-meldingen).
  final String type;
  final String? senderId;

  const PushTap(this.type, this.senderId);
}

/// Pushmeldingen via Firebase Cloud Messaging (Android en web).
///
/// Werking:
/// - Is Firebase niet ingericht (geen google-services.json op Android, lege
///   web/firebase-config.js op web), dan doet deze klasse niets en werkt de
///   app zoals voorheen.
/// - Na inloggen meldt [start] dit apparaat aan bij Supabase
///   (register_push_token). De server stuurt dan bij een nieuw bericht, een
///   gedeeld item of een proost een melding naar de apparaten van de
///   ONTVANGER. Bij uitloggen meldt [beforeSignOut] het apparaat weer af.
/// - Zolang dit apparaat aangemeld is ([isActive]), neemt de melding het
///   geluid over als de app niet zichtbaar is: [SoundEffects] zwijgt dan, zodat
///   je nooit een app-geluid én een meldingsgeluid hoort. Staat de app open,
///   dan toont Android/de browser geen melding en klinkt het app-geluid.
class PushService {
  PushService._();

  static final instance = PushService._();

  /// false = gebruiker heeft meldingen in Instellingen uitgezet.
  static const _prefEnabled = 'push_enabled';

  /// Android: alleen de eerste keer vraagt de app zelf om toestemming.
  static const _prefAsked = 'push_permission_asked';

  /// Dit apparaat is aangemeld en krijgt meldingen.
  static const _prefActive = 'push_active';

  Future<bool>? _firebase;
  String? _vapidKey;
  String? _token;
  bool _active = false;
  bool _listening = false;
  StreamSubscription<String>? _refreshSub;
  PushTap? _pendingTap;
  final _taps = StreamController<PushTap>.broadcast();

  /// Aangetikte meldingen (HomePage opent dan de juiste chat).
  Stream<PushTap> get taps => _taps.stream;

  /// Een melding die is aangetikt voordat er iemand naar [taps] luisterde.
  PushTap? takePendingTap() {
    final tap = _pendingTap;
    _pendingTap = null;
    return tap;
  }

  /// Krijgt dit apparaat pushmeldingen?
  bool get isActive => _active;

  /// Kan dit platform pushmeldingen krijgen (Firebase ingericht)?
  Future<bool> isSupported() => _ensureFirebase();

  /// Leest snel de laatst bekende status (voor de eerste proost-check).
  Future<void> loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _setActiveLocal(prefs.getBool(_prefActive) ?? false);
    } catch (_) {}
  }

  Future<bool> _ensureFirebase() => _firebase ??= _initFirebase();

  Future<bool> _initFirebase() async {
    try {
      if (kIsWeb) {
        final config = readFirebaseWebConfig();
        if (config == null) return false;
        _vapidKey = config.vapidKey;
        await Firebase.initializeApp(options: config.options);
        if (!await FirebaseMessaging.instance.isSupported()) return false;
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        // Leest google-services.json; ontbreekt die, dan gooit dit een fout
        // en blijven pushmeldingen uit.
        await Firebase.initializeApp();
      } else {
        return false; // iOS volgt later
      }
      return true;
    } catch (e) {
      debugPrint('Pushmeldingen niet beschikbaar: $e');
      return false;
    }
  }

  /// Na inloggen (HomePage). Vraagt op Android één keer zelf om toestemming;
  /// op web alleen via Instellingen (browsers willen dat na een klik).
  Future<void> start() async {
    if (!await _ensureFirebase()) {
      await _setActive(false);
      return;
    }
    _listen();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefEnabled) == false) {
        await _setActive(false);
        return;
      }
      final messaging = FirebaseMessaging.instance;
      var settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined &&
          !kIsWeb &&
          !(prefs.getBool(_prefAsked) ?? false)) {
        await prefs.setBool(_prefAsked, true);
        settings = await messaging.requestPermission();
      }
      if (_allowed(settings)) {
        await _register();
      } else {
        await _setActive(false);
      }
    } catch (e) {
      debugPrint('Pushmeldingen starten mislukt: $e');
      await _setActive(false);
    }
  }

  /// Schakelaar in Instellingen aangezet. False als het niet lukt (toestemming
  /// geweigerd of geen verbinding).
  Future<bool> enable() async {
    if (!await _ensureFirebase()) return false;
    _listen();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefEnabled, true);
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (!_allowed(settings)) {
        await _setActive(false);
        return false;
      }
      return await _register();
    } catch (e) {
      debugPrint('Pushmeldingen aanzetten mislukt: $e');
      await _setActive(false);
      return false;
    }
  }

  /// Schakelaar in Instellingen uitgezet.
  Future<void> disable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefEnabled, false);
    } catch (_) {}
    await _unregister();
  }

  /// Vlak vóór uitloggen of account verwijderen (de sessie is dan nog geldig).
  Future<void> beforeSignOut() => _unregister();

  bool _allowed(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;

  void _listen() {
    if (_listening) return;
    _listening = true;
    FirebaseMessaging.onMessageOpenedApp.listen(_onTap);
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) _onTap(message);
    }).catchError((Object _) {});
    // Uitgelogd zonder beforeSignOut (bijv. sessie verlopen): token wissen,
    // zodat dit apparaat geen meldingen van het vorige account meer krijgt.
    Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) _unregister();
    });
  }

  void _onTap(RemoteMessage message) {
    final tap = PushTap(
      message.data['type'] as String? ?? '',
      message.data['sender_id'] as String?,
    );
    if (_taps.hasListener) {
      _taps.add(tap);
    } else {
      _pendingTap = tap;
    }
  }

  Future<bool> _register() async {
    try {
      final messaging = FirebaseMessaging.instance;
      // Android: auto-init staat in de manifest uit tot de gebruiker meldingen wil.
      await messaging.setAutoInitEnabled(true);
      // De token-API werkt met FCM HTTP v1 (de Edge Function). De nieuwere
      // register()/FID-route vraagt een andere verzendmethode op de server.
      // ignore: deprecated_member_use
      final token = await messaging.getToken(vapidKey: kIsWeb ? _vapidKey : null);
      if (token == null || token.isEmpty) {
        await _setActive(false);
        return false;
      }
      await _sendToken(token);
      // ignore: deprecated_member_use
      _refreshSub ??= messaging.onTokenRefresh.listen((fresh) {
        _sendToken(fresh).catchError((Object e) => debugPrint('Token bijwerken mislukt: $e'));
      });
      await _setActive(true);
      return true;
    } catch (e) {
      // Bijv. de SQL (register_push_token) is nog niet uitgevoerd.
      debugPrint('Apparaat aanmelden voor pushmeldingen mislukt: $e');
      await _setActive(false);
      return false;
    }
  }

  Future<void> _sendToken(String token) async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    await client.rpc('register_push_token', params: {
      'p_token': token,
      'p_platform': kIsWeb ? 'web' : 'android',
    });
    _token = token;
  }

  Future<void> _unregister() async {
    final token = _token;
    _token = null;
    await _setActive(false);
    await _refreshSub?.cancel();
    _refreshSub = null;
    if (!await (_firebase ?? Future.value(false))) return;
    final client = Supabase.instance.client;
    if (token != null && client.auth.currentUser != null) {
      try {
        await client.rpc('unregister_push_token', params: {'p_token': token}).timeout(const Duration(seconds: 5));
      } catch (_) {
        // Lukt het niet (offline), dan maakt deleteToken het token ongeldig en
        // ruimt de server het bij de volgende melding zelf op.
      }
    }
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  void _setActiveLocal(bool value) {
    _active = value;
    SoundEffects.instance.pushHandlesBackground = value;
  }

  Future<void> _setActive(bool value) async {
    _setActiveLocal(value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefActive, value);
    } catch (_) {}
  }
}

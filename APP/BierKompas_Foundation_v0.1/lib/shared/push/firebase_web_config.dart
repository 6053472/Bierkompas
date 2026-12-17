import 'package:firebase_core/firebase_core.dart';

/// Firebase-instellingen voor de website, uit web/firebase-config.js.
class FirebaseWebConfig {
  final FirebaseOptions options;
  final String vapidKey;

  const FirebaseWebConfig(this.options, this.vapidKey);
}

/// Buiten de browser is er geen web-configuratie (Android leest
/// google-services.json).
FirebaseWebConfig? readFirebaseWebConfig() => null;

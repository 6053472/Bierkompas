import 'dart:js_interop';

import 'package:firebase_core/firebase_core.dart';

import 'firebase_web_config.dart' show FirebaseWebConfig;

export 'firebase_web_config.dart' show FirebaseWebConfig;

extension type _BkFirebaseConfig._(JSObject _) implements JSObject {
  external String? get apiKey;
  external String? get authDomain;
  external String? get projectId;
  external String? get storageBucket;
  external String? get messagingSenderId;
  external String? get appId;
  external String? get vapidKey;
}

@JS('BK_FIREBASE_CONFIG')
external _BkFirebaseConfig? get _bkFirebaseConfig;

/// Leest web/firebase-config.js. Null zolang die (deels) leeg is: dan staan
/// webpushmeldingen uit.
FirebaseWebConfig? readFirebaseWebConfig() {
  final c = _bkFirebaseConfig;
  if (c == null) return null;
  String value(String? v) => (v ?? '').trim();
  final apiKey = value(c.apiKey);
  final appId = value(c.appId);
  final senderId = value(c.messagingSenderId);
  final projectId = value(c.projectId);
  final vapidKey = value(c.vapidKey);
  if ([apiKey, appId, senderId, projectId, vapidKey].any((v) => v.isEmpty)) return null;
  final authDomain = value(c.authDomain);
  final storageBucket = value(c.storageBucket);
  return FirebaseWebConfig(
    FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: projectId,
      authDomain: authDomain.isEmpty ? null : authDomain,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
    ),
    vapidKey,
  );
}

// Service worker voor pushmeldingen op de website (Firebase Cloud Messaging).
//
// Toont een melding als BierKompas niet zichtbaar is (ander tabblad,
// geminimaliseerd of gesloten tabblad terwijl de browser draait). Is de site
// wel zichtbaar, dan geeft Firebase het bericht aan de app zelf en speelt de
// app het eigen geluid; er komt dan geen melding, dus nooit dubbel.
// Browsers staan geen eigen meldingsgeluid toe: je hoort het standaard
// meldingsgeluid van Windows, Android of macOS.
//
// Instellingen: firebase-config.js. Zolang die leeg is, doet dit bestand niets.
// Versie gelijk houden met firebase_core_web (supportedFirebaseJsSdkVersion).
importScripts("firebase-config.js");

const config = self.BK_FIREBASE_CONFIG || {};

if (config.apiKey && config.appId && config.messagingSenderId && config.projectId) {
  importScripts(
    "https://www.gstatic.com/firebasejs/13.4.0/firebase-app-compat.js",
    "https://www.gstatic.com/firebasejs/13.4.0/firebase-messaging-compat.js",
  );
  firebase.initializeApp({
    apiKey: config.apiKey,
    authDomain: config.authDomain,
    projectId: config.projectId,
    storageBucket: config.storageBucket,
    messagingSenderId: config.messagingSenderId,
    appId: config.appId,
  });
  // Meldingen met titel/tekst (notification-payload) toont Firebase zelf,
  // inclusief tag (dubbele vervangen elkaar) en de link bij aantikken.
  firebase.messaging();
}

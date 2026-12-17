// Pushmeldingen op de website (Firebase Cloud Messaging).
//
// Gelezen door de app (index.html) en door firebase-messaging-sw.js.
// Zolang apiKey leeg is, staan webpushmeldingen uit en werkt de site precies
// zoals voorheen.
//
// Invullen: Firebase-console > Projectinstellingen > Algemeen > Je apps >
// Web-app > "SDK setup and configuration" (Config). vapidKey: Projectinstellingen
// > Cloud Messaging > Web Push certificates > Key pair (de publieke sleutel).
// Dit zijn GEEN geheimen (ze staan in elke Firebase-website), maar beperk de
// apiKey in Google Cloud tot bierkompas.app (zie het stappenplan).
// Aanpassen kan rechtstreeks op de server; een nieuwe build is niet nodig.
self.BK_FIREBASE_CONFIG = {
  apiKey: "AIzaSyBom8dkt1DayQWNx2Q8tzhfFT-Kpp2_rlw",
  authDomain: "bierkompas-c0f21.firebaseapp.com",
  projectId: "bierkompas-c0f21",
  storageBucket: "bierkompas-c0f21.firebasestorage.app",
  messagingSenderId: "1035005831113",
  appId: "1:1035005831113:web:343fc3b82a9585ac822a18",
  vapidKey: "BAUytw-sm4fjN0oSUj5nRmGvDTw5x87JpqUI0Fl2dkl02BEHeKCUtR_1x_vrXTOrJN35_LxOPBfSz_5OJS775rQ",
};

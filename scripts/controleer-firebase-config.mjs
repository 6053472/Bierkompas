// Controleert de Firebase-configuratie voor pushmeldingen, zonder iets te
// versturen of te wijzigen:
//   - APP/BierKompas_Foundation_v0.1/android/app/google-services.json
//   - APP/BierKompas_Foundation_v0.1/web/firebase-config.js
// Sleutels worden nooit volledig getoond.
//
// Gebruik (vanuit de map bierkompas_app):
//   node scripts/controleer-firebase-config.mjs
// Of met andere paden: node scripts/controleer-firebase-config.mjs <google-services.json> <firebase-config.js>
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const app = path.join(root, "APP", "BierKompas_Foundation_v0.1");
const gsPath = process.argv[2] ?? path.join(app, "android", "app", "google-services.json");
const webPath = process.argv[3] ?? path.join(app, "web", "firebase-config.js");
const swPath = path.join(path.dirname(webPath), "firebase-messaging-sw.js");

const PACKAGE = "com.bierkompas.bierkompas";
const results = [];
const ok = (m) => results.push(["OK  ", m]);
const fout = (m) => results.push(["FOUT", m]);
const let_op = (m) => results.push(["LET OP", m]);
const mask = (v) => (typeof v === "string" && v.length > 8 ? `${v.slice(0, 6)}… (${v.length} tekens)` : "(leeg)");
const looksLikeServiceAccount = (text) => /"private_key"\s*:|BEGIN (RSA )?PRIVATE KEY|"type"\s*:\s*"service_account"/.test(text);

// ---------------------------------------------------------------- Android
let gs = null;
if (!fs.existsSync(gsPath)) {
  fout(`google-services.json ontbreekt (${path.relative(root, gsPath)})`);
} else {
  const text = fs.readFileSync(gsPath, "utf8");
  if (looksLikeServiceAccount(text)) {
    fout("google-services.json bevat een SERVICEACCOUNT (privésleutel). Direct verwijderen; dat bestand hoort alleen in Supabase-secrets.");
  } else {
    try {
      gs = JSON.parse(text);
    } catch (e) {
      fout(`google-services.json is geen geldige JSON: ${e.message}`);
    }
  }
}
let gsProject = null, gsNumber = null;
if (gs) {
  gsProject = gs.project_info?.project_id;
  gsNumber = gs.project_info?.project_number;
  if (!gsProject) fout("google-services.json: project_info.project_id ontbreekt");
  else if (gsProject === "bierkompas-nep-test") fout("google-services.json is het nepbestand van de compileertest");
  else ok(`Android: project ${gsProject}`);
  if (!/^\d{6,}$/.test(gsNumber ?? "")) fout("google-services.json: project_number ontbreekt of is geen getal");
  const client = (gs.client ?? []).find((c) => c.client_info?.android_client_info?.package_name === PACKAGE);
  if (!client) {
    const names = (gs.client ?? []).map((c) => c.client_info?.android_client_info?.package_name).join(", ") || "geen";
    fout(`google-services.json: geen Android-app met pakketnaam ${PACKAGE} (wel: ${names})`);
  } else {
    ok(`Android: pakketnaam ${PACKAGE}`);
    const appId = client.client_info?.mobilesdk_app_id ?? "";
    const m = appId.match(/^1:(\d+):android:[0-9a-f]+$/);
    if (!m) fout("google-services.json: mobilesdk_app_id heeft niet de vorm 1:<nummer>:android:<code>");
    else if (m[1] !== gsNumber) fout("google-services.json: app-id hoort bij een ander projectnummer");
    else ok("Android: app-id past bij het project");
    const key = client.api_key?.[0]?.current_key ?? "";
    if (/^AIza[0-9A-Za-z_-]{35}$/.test(key)) ok(`Android: API-sleutel aanwezig ${mask(key)}`);
    else fout("google-services.json: API-sleutel ontbreekt of heeft een onverwachte vorm");
  }
}

// ---------------------------------------------------------------- web
let web = null;
if (!fs.existsSync(webPath)) {
  fout(`firebase-config.js ontbreekt (${path.relative(root, webPath)})`);
} else {
  const text = fs.readFileSync(webPath, "utf8");
  if (looksLikeServiceAccount(text)) {
    fout("firebase-config.js bevat een SERVICEACCOUNT (privésleutel). Direct verwijderen!");
  } else {
    try {
      const sandbox = { self: {} };
      vm.runInNewContext(text, sandbox, { timeout: 1000 });
      web = sandbox.self.BK_FIREBASE_CONFIG;
      if (!web || typeof web !== "object") fout("firebase-config.js zet self.BK_FIREBASE_CONFIG niet");
    } catch (e) {
      fout(`firebase-config.js is geen geldige JavaScript: ${e.message}`);
    }
  }
}
if (web) {
  const required = ["apiKey", "projectId", "messagingSenderId", "appId", "vapidKey"];
  const empty = required.filter((k) => !String(web[k] ?? "").trim());
  if (empty.length === required.length) {
    fout("firebase-config.js is nog niet ingevuld (webpushmeldingen staan uit)");
  } else {
    if (empty.length) fout(`firebase-config.js: leeg: ${empty.join(", ")}`);
    if (web.apiKey && !/^AIza[0-9A-Za-z_-]{35}$/.test(web.apiKey)) fout("web: apiKey heeft een onverwachte vorm");
    else if (web.apiKey) ok(`web: apiKey aanwezig ${mask(web.apiKey)}`);
    if (web.projectId && gsProject && web.projectId !== gsProject) {
      fout(`web: projectId (${web.projectId}) is een ander project dan Android (${gsProject})`);
    } else if (web.projectId) ok(`web: project ${web.projectId}${gsProject ? " (zelfde als Android)" : ""}`);
    if (web.messagingSenderId && gsNumber && String(web.messagingSenderId) !== gsNumber) {
      fout("web: messagingSenderId hoort bij een ander project dan Android");
    } else if (web.messagingSenderId) ok("web: messagingSenderId past bij het project");
    const m = String(web.appId ?? "").match(/^1:(\d+):web:[0-9a-f]+$/);
    if (web.appId && !m) fout("web: appId heeft niet de vorm 1:<nummer>:web:<code> (is dit de Android-app-id?)");
    else if (m && m[1] !== String(web.messagingSenderId)) fout("web: appId hoort bij een ander projectnummer");
    else if (m) ok("web: appId is een web-app van dit project");
    if (web.authDomain && web.projectId && web.authDomain !== `${web.projectId}.firebaseapp.com`) {
      let_op(`web: authDomain is ${web.authDomain} (verwacht ${web.projectId}.firebaseapp.com)`);
    }
    if (web.vapidKey) {
      let bytes = null;
      try {
        bytes = Buffer.from(String(web.vapidKey).trim(), "base64url");
      } catch {}
      if (bytes && bytes.length === 65 && bytes[0] === 4) ok(`web: web-pushsleutel (VAPID, publiek) geldig ${mask(web.vapidKey)}`);
      else fout("web: vapidKey is geen geldige publieke web-pushsleutel (verwacht ~87 tekens uit 'Web Push certificates')");
    }
  }
}

// ---------------------------------------------------------------- service worker
if (fs.existsSync(swPath)) {
  const sw = fs.readFileSync(swPath, "utf8");
  const swVersion = sw.match(/firebasejs\/([\d.]+)\//)?.[1];
  const lock = fs.readFileSync(path.join(app, "pubspec.lock"), "utf8");
  const coreWeb = lock.match(/\r?\n  firebase_core_web:\r?\n(?:    .*\r?\n)*?    version: "([^"]+)"/)?.[1];
  const cache = process.env.PUB_CACHE ?? path.join(process.env.LOCALAPPDATA ?? "", "Pub", "Cache");
  const sdkFile = path.join(cache, "hosted", "pub.dev", `firebase_core_web-${coreWeb}`, "lib", "src", "firebase_sdk_version.dart");
  const sdk = fs.existsSync(sdkFile) ? fs.readFileSync(sdkFile, "utf8").match(/'([\d.]+)'/)?.[1] : null;
  if (!sdk) let_op(`service worker gebruikt Firebase JS ${swVersion}; versie van firebase_core_web niet te controleren`);
  else if (sdk !== swVersion) fout(`service worker gebruikt Firebase JS ${swVersion}, de app ${sdk}: maak ze gelijk`);
  else ok(`service worker en app gebruiken dezelfde Firebase JS-versie (${sdk})`);
}

// ---------------------------------------------------------------- uitkomst
for (const [status, msg] of results) console.log(`${status.padEnd(6)} ${msg}`);
const errors = results.filter(([s]) => s === "FOUT").length;
console.log(errors ? `\n${errors} probleem/problemen gevonden.` : "\nAlles in orde.");
process.exit(errors ? 1 : 0);

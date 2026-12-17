// BierKompas - Edge Function "push-meldingen"
//
// Verstuurt pushmeldingen via Firebase Cloud Messaging (HTTP v1) voor een
// nieuw chatbericht, een gedeeld bier/evenement/locatie of een proost.
//
// Wordt ALLEEN aangeroepen door de databasetrigger public.push_notify()
// (supabase/pushmeldingen.sql), nooit door de app. De trigger stuurt alleen
// de apparaten van de ontvanger mee; de afzender krijgt dus nooit een melding.
//
// Secrets (Supabase > Edge Functions > Secrets), NIET in de code:
//   PUSH_WEBHOOK_SECRET       zelfde waarde als het Vault-geheim push_webhook_secret
//   FIREBASE_SERVICE_ACCOUNT  de volledige JSON van het Firebase-serviceaccount
// Automatisch aanwezig in Supabase:
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY  (alleen om verlopen tokens op te ruimen)
//
// Deployen (pas na toestemming):
//   supabase functions deploy push-meldingen --no-verify-jwt
// --no-verify-jwt omdat de trigger zich met PUSH_WEBHOOK_SECRET meldt en niet
// met een gebruikerslogin; zonder het juiste geheim weigert de functie (401).

// Inhoud in de melding tonen? Gekozen (december 2026): NEE, privacy gaat voor.
// false: alleen afzender en soort ("Nieuw bericht", "Een bier",
//        "Een evenement", "Een locatie"); tekst en namen van gedeelde items
//        gaan dan niet via Google. De inhoud staat gewoon in de app.
// true:  begin van het chatbericht en naam van het gedeelde item, zoals WhatsApp.
const SHOW_MESSAGE_PREVIEW = false;

const APP_URL = "https://bierkompas.app/";
const TTL_SECONDS = 24 * 60 * 60; // na een dag offline is een melding niet meer zinvol
const MAX_TOKENS = 20;

// Moeten overeenkomen met MainActivity.kt (kanalen) en res/raw (geluiden).
export const CHANNELS = {
  chat: { channelId: "bk_chat_1", sound: "bk_chat" },
  share: { channelId: "bk_gedeeld_1", sound: "bk_gedeeld" },
  cheer: { channelId: "bk_proost_1", sound: "bk_proost" },
} as const;

type Kind = keyof typeof CHANNELS;
type Platform = "android" | "web";

export interface PushRequest {
  kind: Kind;
  source: "message" | "cheer";
  source_id: number;
  sender_id: string;
  receiver_id: string;
  sender_name: string;
  message_type?: string | null;
  preview?: string | null;
  is_reply?: boolean;
  tokens: { token: string; platform: Platform }[];
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

// ---------------------------------------------------------------- inhoud

function shorten(text: string, max: number): string {
  const clean = text.replace(/\s+/g, " ").trim();
  return clean.length <= max ? clean : clean.slice(0, max - 1).trimEnd() + "…";
}

/** Titel en tekst van de melding (Nederlands). */
export function buildContent(p: PushRequest): { title: string; body: string } {
  const name = shorten(p.sender_name || "Een Biervriend", 40);
  const preview = SHOW_MESSAGE_PREVIEW ? shorten(p.preview ?? "", 140) : "";

  if (p.kind === "cheer") {
    return {
      title: "Proost! \u{1F37B}",
      body: p.is_reply ? `${name} proost terug!` : `${name} proost met je!`,
    };
  }

  if (p.kind === "share") {
    const title = `${name} deelde iets met je`;
    if (p.message_type === "beer_share") {
      return { title, body: preview ? `\u{1F37A} ${preview}` : "\u{1F37A} Een bier" };
    }
    if (p.message_type === "event_invite") {
      return { title, body: preview ? `\u{1F4C5} ${preview}` : "\u{1F4C5} Een evenement" };
    }
    // Gedeelde locatie (gewoon tekstbericht met metadata.shared).
    return { title, body: preview || "\u{1F4CD} Een locatie" };
  }

  if (p.message_type === "image") return { title: name, body: "\u{1F4F7} Foto" };
  return { title: name, body: preview || "Nieuw bericht" };
}

/** Het FCM v1-bericht voor één apparaat. */
export function buildFcmMessage(p: PushRequest, token: string, platform: Platform) {
  const { title, body } = buildContent(p);
  const channel = CHANNELS[p.kind];
  // Zelfde tag = zelfde melding: komt hetzelfde bericht toch twee keer aan,
  // dan vervangt de tweede de eerste in plaats van een tweede melding.
  const tag = `${p.source}-${p.source_id}`;
  const data = {
    type: p.kind,
    sender_id: p.sender_id,
    source: p.source,
    source_id: String(p.source_id),
  };

  const message: Record<string, unknown> = { token, notification: { title, body }, data };
  if (platform === "android") {
    message.android = {
      priority: "HIGH",
      ttl: `${TTL_SECONDS}s`,
      notification: {
        channel_id: channel.channelId,
        sound: channel.sound, // alleen Android 7 (ouder dan kanalen)
        tag,
        icon: "ic_notification",
        color: "#D4B28C",
      },
    };
  } else {
    message.webpush = {
      headers: { Urgency: "high", TTL: String(TTL_SECONDS) },
      notification: { icon: `${APP_URL}icons/Icon-192.png`, tag, renotify: true },
      fcm_options: { link: APP_URL },
    };
  }
  return { message };
}

// ---------------------------------------------------------------- Google-login

function base64url(bytes: Uint8Array | string): string {
  const raw = typeof bytes === "string" ? bytes : String.fromCharCode(...bytes);
  return btoa(raw).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): Uint8Array {
  const b64 = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
}

let cachedAccess: { token: string; expiresAt: number; email: string } | null = null;

/** OAuth-toegangstoken voor FCM met het serviceaccount (JWT, RS256). */
export async function getAccessToken(sa: ServiceAccount, now = Date.now()): Promise<string> {
  if (cachedAccess && cachedAccess.email === sa.client_email && cachedAccess.expiresAt - 60_000 > now) {
    return cachedAccess.token;
  }
  const tokenUri = sa.token_uri || "https://oauth2.googleapis.com/token";
  const iat = Math.floor(now / 1000);
  const header = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: tokenUri,
    iat,
    exp: iat + 3600,
  }));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)),
  );
  const assertion = `${header}.${claims}.${base64url(signature)}`;

  const res = await fetch(tokenUri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!res.ok) throw new Error(`Google-login mislukt (${res.status})`);
  const json = await res.json();
  cachedAccess = {
    token: json.access_token,
    expiresAt: now + (Number(json.expires_in) || 3600) * 1000,
    email: sa.client_email,
  };
  return cachedAccess.token;
}

// ---------------------------------------------------------------- versturen

/**
 * Token bestaat niet meer (app verwijderd, uitgelogd, browser gewist). Bewust
 * streng: een instellingsfout (verkeerd project, fout in het bericht) wist
 * nooit tokens. Een gewist token komt bij de volgende app-start vanzelf terug.
 */
export function isDeadToken(status: number, errorBody: unknown): boolean {
  const err = (errorBody as {
    error?: { status?: string; message?: string; details?: { errorCode?: string }[] };
  })?.error;
  const codes = (err?.details ?? []).map((d) => d?.errorCode);
  if (status === 404 && codes.includes("UNREGISTERED")) return true;
  if (status === 400 && codes.includes("INVALID_ARGUMENT") && /registration token/i.test(err?.message ?? "")) {
    return true;
  }
  return false;
}

async function removeTokens(tokens: string[]): Promise<void> {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key || tokens.length === 0) return;
  // Nieuwe sleutels (sb_secret_...) alleen als apikey; oude JWT-sleutels ook als Bearer.
  const headers: Record<string, string> = { apikey: key };
  if (!key.startsWith("sb_")) headers.Authorization = `Bearer ${key}`;
  for (const token of tokens) {
    try {
      await fetch(`${url}/rest/v1/push_tokens?token=eq.${encodeURIComponent(token)}`, { method: "DELETE", headers });
    } catch (e) {
      console.warn("Token opruimen mislukt:", (e as Error).message);
    }
  }
}

function timingSafeEqual(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

function validate(p: unknown): PushRequest | null {
  const r = p as PushRequest;
  if (!r || typeof r !== "object") return null;
  if (!(r.kind in CHANNELS)) return null;
  if (r.source !== "message" && r.source !== "cheer") return null;
  if (!Number.isSafeInteger(Number(r.source_id))) return null;
  if (typeof r.sender_id !== "string" || typeof r.receiver_id !== "string") return null;
  if (r.sender_id === r.receiver_id) return null;
  if (!Array.isArray(r.tokens)) return null;
  r.tokens = r.tokens
    .filter((t) => t && typeof t.token === "string" && t.token.length >= 20 && (t.platform === "android" || t.platform === "web"))
    .slice(0, MAX_TOKENS);
  // Hetzelfde token nooit twee keer.
  r.tokens = r.tokens.filter((t, i, all) => all.findIndex((o) => o.token === t.token) === i);
  return r;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export async function handle(req: Request): Promise<Response> {
  if (req.method !== "POST") return json(405, { error: "Alleen POST" });

  const expected = Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "";
  const given = req.headers.get("x-push-secret") ?? "";
  if (expected.length < 32 || !timingSafeEqual(given, expected)) return json(401, { error: "Niet toegestaan" });

  let payload: PushRequest | null;
  try {
    payload = validate(await req.json());
  } catch {
    payload = null;
  }
  if (!payload) return json(400, { error: "Ongeldige aanvraag" });
  if (payload.tokens.length === 0) return json(200, { sent: 0, removed: 0 });

  let sa: ServiceAccount;
  try {
    sa = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "");
    if (!sa.project_id || !sa.client_email || !sa.private_key) throw new Error("onvolledig");
  } catch {
    console.error("FIREBASE_SERVICE_ACCOUNT ontbreekt of is ongeldig");
    return json(500, { error: "Firebase niet ingericht" });
  }

  let access: string;
  try {
    access = await getAccessToken(sa);
  } catch (e) {
    console.error((e as Error).message);
    return json(502, { error: "Google-login mislukt" });
  }
  const endpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  const dead: string[] = [];
  let sent = 0;

  // Eén verzoek per apparaat; bewust geen automatische herhaling, zodat een
  // melding nooit dubbel aankomt.
  await Promise.all(payload.tokens.map(async ({ token, platform }) => {
    try {
      const res = await fetch(endpoint, {
        method: "POST",
        headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
        body: JSON.stringify(buildFcmMessage(payload!, token, platform)),
      });
      if (res.ok) {
        sent++;
        return;
      }
      const body = await res.json().catch(() => null);
      if (isDeadToken(res.status, body)) {
        dead.push(token);
      } else {
        console.warn(`FCM ${res.status} voor ${platform}-apparaat`, JSON.stringify(body)?.slice(0, 300));
      }
    } catch (e) {
      console.warn("FCM-verzoek mislukt:", (e as Error).message);
    }
  }));

  await removeTokens(dead);
  return json(200, { sent, removed: dead.length });
}

Deno.serve(handle);

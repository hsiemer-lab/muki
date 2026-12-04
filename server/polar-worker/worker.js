// MUKI – Polar-Anmeldedienst (Cloudflare Worker)
//
// Zwei Aufgaben, sonst nichts:
//   GET  /polar/callback  Redirect-URL bei Polar. Leitet den Code an die App (muki://polar-callback)
//                         bzw. beim Mac-Skript (state beginnt mit "cli-") an http://localhost:8765/callback weiter.
//   POST /polar/token     {"code": "..."} → tauscht den Code bei Polar gegen den Zugangsschlüssel.
//                         Nur hier ist das Client Secret bekannt (Cloudflare-Secret POLAR_CLIENT_SECRET).
//
// Der Worker speichert nichts und sieht keine Gesundheitsdaten – die laufen direkt von Polar zur App.

const TOKEN_URL = "https://polarremote.com/v2/oauth2/token";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === "/polar/callback" && request.method === "GET") {
      const state = url.searchParams.get("state") || "";
      const target = state.startsWith("cli-") ? "http://localhost:8765/callback" : "muki://polar-callback";
      return Response.redirect(`${target}?${url.searchParams.toString()}`, 302);
    }

    if (url.pathname === "/polar/token" && request.method === "POST") {
      let code = "";
      try {
        code = (await request.json()).code || "";
      } catch {
        return json({ error: "invalid_json" }, 400);
      }
      if (!code || code.length > 200) return json({ error: "missing_code" }, 400);
      if (!env.POLAR_CLIENT_ID || !env.POLAR_CLIENT_SECRET) return json({ error: "not_configured" }, 500);

      const response = await fetch(TOKEN_URL, {
        method: "POST",
        headers: {
          Authorization: "Basic " + btoa(`${env.POLAR_CLIENT_ID}:${env.POLAR_CLIENT_SECRET}`),
          "Content-Type": "application/x-www-form-urlencoded",
          Accept: "application/json;charset=UTF-8",
        },
        body: new URLSearchParams({ grant_type: "authorization_code", code }),
      });
      return new Response(await response.text(), {
        status: response.status,
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
      });
    }

    return new Response("MUKI Polar-Dienst", { status: 404 });
  },
};

function json(value, status) {
  return new Response(JSON.stringify(value), { status, headers: { "Content-Type": "application/json" } });
}

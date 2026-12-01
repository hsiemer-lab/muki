# MUKI Polar-Anmeldedienst (Cloudflare Worker)

Der Worker hält das Polar **Client Secret** und tauscht den Anmelde-Code gegen den Zugangsschlüssel.
Er speichert nichts und sieht keine Gesundheitsdaten – die laufen direkt von Polar zur App.

## Einrichten im Browser (ohne Terminal)

1. Kostenloses Konto auf **dash.cloudflare.com** anlegen.
2. **Workers & Pages → Erstellen → Worker** („Hello World“), Name `muki-polar`, **Bereitstellen**.
3. **Code bearbeiten** → Inhalt von `worker.js` komplett einfügen → **Bereitstellen**.
4. Worker → **Einstellungen → Variablen und Geheimnisse → Hinzufügen**:
   - `POLAR_CLIENT_ID` (Typ *Text*) = deine Client-ID
   - `POLAR_CLIENT_SECRET` (Typ *Geheimnis*) = dein Client Secret
   → **Bereitstellen**.
5. Adresse des Workers kopieren, z. B. `https://muki-polar.<konto>.workers.dev`.
6. **admin.polaraccesslink.com** → dein Client → Redirect-URL:
   `https://muki-polar.<konto>.workers.dev/polar/callback`
7. In `MUKI/Info.plist` bei `MUKIPolarService` die Worker-Adresse eintragen (ohne `/polar/...`).

## Alternativ per Terminal (Node.js nötig)

```bash
cd server/polar-worker
npx wrangler login
npx wrangler secret put POLAR_CLIENT_ID
npx wrangler secret put POLAR_CLIENT_SECRET
npx wrangler deploy
```

## Prüfen

`https://muki-polar.<konto>.workers.dev/polar/callback?state=x&code=y` muss auf `muki://polar-callback?…` weiterleiten.

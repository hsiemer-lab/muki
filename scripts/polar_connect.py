#!/usr/bin/env python3
"""Polar AccessLink einmalig am Mac verbinden – die App braucht danach keine Anmeldung.

Ablauf:
  1. Client-ID und Secret stehen in .polar-client.plist (nur auf dem Mac, in .gitignore).
     Fehlen sie, fragt das Skript danach (Secret verdeckt).
  2. Der Browser öffnet die Polar-Freigabe. Polar schickt dich an die hinterlegte Redirect-URL
     (MUKI-Anmeldedienst, leitet bei state „cli-…“ an http://localhost:8765/callback weiter), das Skript nimmt den Code dort entgegen.
  3. Das Skript holt den Zugangsschlüssel (läuft nicht ab), registriert dich bei Polar und schreibt
     nur Schlüssel und Nutzer-ID nach MUKI/PolarSecrets.plist. Das Secret kommt nicht in die App.

Aufruf (im Projektordner):
  python3 scripts/polar_connect.py               # verbinden
  python3 scripts/polar_connect.py --disconnect  # Zugang bei Polar widerrufen und Schlüssel entfernen
  python3 scripts/polar_connect.py --check       # Puls von heute testweise abrufen
  python3 scripts/polar_connect.py --with-redirect  # redirect_uri und scope ausdrücklich mitschicken

Nur Python-Standardbibliothek, keine Abhängigkeiten.
"""
import base64
import datetime
import getpass
import http.server
import json
import os
import plistlib
import secrets
import socket
import sys
import threading
import urllib.error
import urllib.parse
import urllib.request
import uuid
import webbrowser

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIENT_FILE = os.path.join(ROOT, ".polar-client.plist")
APP_FILE = os.path.join(ROOT, "MUKI", "PolarSecrets.plist")
PORT = 8765
REDIRECT = f"http://localhost:{PORT}/callback"
AUTH_URL = "https://flow.polar.com/oauth2/authorization"
TOKEN_URL = "https://polarremote.com/v2/oauth2/token"
API = "https://www.polaraccesslink.com/v3"
SEND_REDIRECT = "--with-redirect" in sys.argv


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, "rb") as f:
        return plistlib.load(f)


def save(path, data):
    with open(path, "wb") as f:
        plistlib.dump(data, f)
    os.chmod(path, 0o600)


def client_credentials():
    client = load(CLIENT_FILE)
    # Alte Ablage: Client-Daten standen in MUKI/PolarSecrets.plist → umziehen, damit das Secret nicht in die App kommt.
    legacy = load(APP_FILE)
    for key in ("ClientID", "ClientSecret"):
        if not client.get(key) and legacy.get(key):
            client[key] = legacy[key]
    if not client.get("ClientID"):
        client["ClientID"] = input("Polar Client-ID: ").strip()
    if not client.get("ClientSecret"):
        client["ClientSecret"] = getpass.getpass("Polar Client Secret (wird nicht angezeigt): ").strip()
    save(CLIENT_FILE, client)
    if "ClientID" in legacy or "ClientSecret" in legacy:
        legacy.pop("ClientID", None)
        legacy.pop("ClientSecret", None)
        save(APP_FILE, legacy)
    return client["ClientID"], client["ClientSecret"]


def request(url, method="GET", headers=None, body=None):
    req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


def wait_for_code(state):
    """Wartet auf den Rücksprung von Polar – über localhost (IPv4 und IPv6) oder per Einfügen im Terminal."""
    result = {}
    done = threading.Event()

    def accept(query):
        if done.is_set():
            return
        result.update({k: v[0] for k, v in query.items()})
        done.set()

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if not self.path.startswith("/callback"):
                self.send_response(404)
                self.end_headers()
                return
            query = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            ok = "code" in query and query.get("state", [""])[0] == state
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            text = "MUKI ist mit Polar verbunden. Du kannst dieses Fenster schließen." if ok else "Anmeldung fehlgeschlagen – siehe Terminal."
            self.wfile.write(f"<html><body style='font-family:-apple-system;padding:40px'><h2>{text}</h2></body></html>".encode())
            accept(query)

        def log_message(self, *args):
            pass

    class IPv6Server(http.server.HTTPServer):
        address_family = socket.AF_INET6

    servers = []
    for cls, host in ((http.server.HTTPServer, "127.0.0.1"), (IPv6Server, "::1")):
        try:
            server = cls((host, PORT), Handler)
        except OSError:
            continue
        servers.append(server)
        threading.Thread(target=server.serve_forever, daemon=True).start()
    if not servers:
        print(f"Port {PORT} ist belegt – läuft das Skript noch in einem anderen Fenster?")

    def read_terminal():
        try:
            line = input("Falls der Browser nach „OK“ hängen bleibt: Adresse aus der Adresszeile hier einfügen und Enter drücken.\n> ")
        except EOFError:
            return
        query = urllib.parse.parse_qs(urllib.parse.urlparse(line.strip()).query)
        if "code" in query or "error" in query:
            accept(query)
        else:
            print("In dieser Adresse steht kein Code. Warte weiter auf den Browser …")

    threading.Thread(target=read_terminal, daemon=True).start()
    done.wait()
    for server in servers:
        server.shutdown()
    return result


def connect():
    client_id, client_secret = client_credentials()
    # „cli-“: der MUKI-Anmeldedienst leitet dann an localhost statt an die App weiter.
    state = "cli-" + secrets.token_urlsafe(16)
    # Standard: ohne redirect_uri/scope – Polar nimmt die beim Client hinterlegte Redirect-URL.
    # Eine minimal abweichende Schreibweise führt sonst zu Polars Seite „Hoppla, es ist irgendwo ein Fehler aufgetreten“.
    params = {"response_type": "code", "client_id": client_id, "state": state}
    if SEND_REDIRECT:
        params.update({"redirect_uri": REDIRECT, "scope": "accesslink.read_all"})
    url = AUTH_URL + "?" + urllib.parse.urlencode(params)
    print("Redirect-URL bei Polar: die Adresse des MUKI-Anmeldedienstes (…/polar/callback) oder direkt " + REDIRECT)
    print("Der Browser öffnet die Polar-Freigabe. Melde dich an und erlaube den Zugriff …")
    print(f"(Falls nichts passiert, diese Adresse öffnen: {url})")
    webbrowser.open(url)
    result = wait_for_code(state)
    if "error" in result:
        sys.exit(f"Polar meldet: {result['error']}")
    if result.get("state") != state or "code" not in result:
        sys.exit("Kein gültiger Code von Polar erhalten.")

    basic = base64.b64encode(f"{client_id}:{client_secret}".encode()).decode()
    status, body = request(TOKEN_URL, "POST", {
        "Authorization": f"Basic {basic}",
        "Content-Type": "application/x-www-form-urlencoded",
        "Accept": "application/json;charset=UTF-8",
    }, urllib.parse.urlencode(
        {"grant_type": "authorization_code", "code": result["code"], **({"redirect_uri": REDIRECT} if SEND_REDIRECT else {})}
    ).encode())
    if status != 200:
        sys.exit(f"Schlüsseltausch fehlgeschlagen ({status}): {body.decode(errors='replace')[:300]}")
    token = json.loads(body)
    access_token, user_id = token["access_token"], str(token.get("x_user_id", ""))

    app = load(APP_FILE)
    member_id = app.get("MemberID") or str(uuid.uuid4())
    status, body = request(f"{API}/users", "POST", {
        "Authorization": f"Bearer {access_token}", "Content-Type": "application/json", "Accept": "application/json",
    }, json.dumps({"member-id": member_id}).encode())
    if status not in (200, 201, 409):
        sys.exit(f"Registrierung bei Polar fehlgeschlagen ({status}): {body.decode(errors='replace')[:300]}")

    app.update({"AccessToken": access_token, "UserID": user_id, "MemberID": member_id})
    save(APP_FILE, app)
    print("✓ Verbunden. Schlüssel steht in MUKI/PolarSecrets.plist (nicht in Git).")
    print("  Jetzt in Xcode bauen – MUKI ist dann ohne Anmeldung mit Polar verbunden.")
    check(access_token)


def check(access_token=None):
    access_token = access_token or load(APP_FILE).get("AccessToken")
    if not access_token:
        sys.exit("Nicht verbunden.")
    today = datetime.date.today().isoformat()
    status, body = request(f"{API}/users/continuous-heart-rate/{today}", headers={
        "Authorization": f"Bearer {access_token}", "Accept": "application/json",
    })
    if status == 200:
        samples = json.loads(body).get("heart_rate_samples", [])
        print(f"  Test: {len(samples)} Pulswerte von heute bei Polar.")
    elif status in (204, 404):
        print("  Test: Polar hat für heute noch keine Pulswerte (Polar Flow synchronisieren).")
    else:
        print(f"  Test: Polar antwortet mit {status}.")


def disconnect():
    app = load(APP_FILE)
    token, user_id = app.get("AccessToken"), app.get("UserID")
    if token and user_id:
        status, _ = request(f"{API}/users/{user_id}", "DELETE", {"Authorization": f"Bearer {token}"})
        print(f"Polar-Zugang widerrufen ({status}).")
    for key in ("AccessToken", "UserID"):
        app.pop(key, None)
    save(APP_FILE, app)
    print("Schlüssel entfernt. Nach dem nächsten Bauen ist MUKI von Polar getrennt.")


if __name__ == "__main__":
    if "--disconnect" in sys.argv:
        disconnect()
    elif "--check" in sys.argv:
        check()
    else:
        connect()

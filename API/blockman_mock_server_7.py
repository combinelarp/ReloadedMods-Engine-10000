"""
Mock server for the old Blockman GO client (v1.0.7, ~2017).

Reconstructed from decompiling classes.dex with jadx. Covers the two
REST hosts the client talks to before it tries to join an actual game:

  http://ols.sandboxol.com   -> account/login/version/config
  http://mods.sandboxol.com  -> game list / recommendation / dispatch

Pure stdlib: no Flask, only http.server.

Run:
    python3 blockman_mock_server.py

Then point the client at this server (see the README notes at the
bottom of this file for how to redirect an old APK's HTTP host).
"""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs, unquote
import json
import time
import uuid
import os

# ---------------------------------------------------------------------
# CONFIG
# ---------------------------------------------------------------------
SERVER_HOST = "192.168.1.64"   # <-- poné tu IP LAN real aca
SERVER_PORT = 19130            # port the game (librouter) will use for gAddr
LISTEN_PORT = 8080             # port this HTTP server actually binds to

MAPS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "maps")
os.makedirs(MAPS_DIR, exist_ok=True)


# ---------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------
def ok(data=None, msg=""):
    return {"code": 1, "data": data, "msg": msg}


def fail(msg="error", code=2):
    return {"code": code, "data": None, "msg": msg}


SAMPLE_GAMES = [
    {
        "gameId": "sample-1",
        "gameName": "m1000",
        "gameTitle": "Sample",
        "gameDetail": "BlockyReloaded 1.0.0 testing",
        "gameCoverPic": "",
        "bannerPic": [],
        "gameTypes": [""],
        "gameMode": 1,  # 0 = survival, 1 = creative
        "onlineNumber": 12,
        "praiseNumber": 100,
        "appreciate": False,
    }
]


# ---------------------------------------------------------------------
# Handler
# ---------------------------------------------------------------------
class Handler(BaseHTTPRequestHandler):
    server_version = "BlockmanMock/1.0"

    def log_message(self, fmt, *args):
        print(f"[{self.address_string()}] {fmt % args}")

    # ---------- low-level helpers ----------
    def _read_json(self):
        try:
            length = int(self.headers.get("Content-Length", 0) or 0)
        except (ValueError, TypeError):
            length = 0
        if length <= 0:
            return {}
        raw = self.rfile.read(length)
        try:
            return json.loads(raw.decode("utf-8"))
        except Exception:
            return {}

    def _send_json(self, payload, status=200):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def _serve_map(self, filename):
        filename = os.path.basename(unquote(filename))
        path = os.path.join(MAPS_DIR, filename)
        if not os.path.isfile(path):
            self._send_json(fail("map not found", code=404), status=404)
            return
        size = os.path.getsize(path)
        self.send_response(200)
        self.send_header("Content-Type", "application/zip")
        self.send_header("Content-Length", str(size))
        self.end_headers()
        with open(path, "rb") as f:
            while True:
                chunk = f.read(65536)
                if not chunk:
                    break
                self.wfile.write(chunk)

    # ---------- ols.sandboxol.com ----------
    def _h_check_version(self, q):
        return self._send_json(ok({
            "apkMd5": "", "apkUrl": "", "picUrl": "", "updateInfo": "",
            "newVersionCode": 0, "smallerThanVersion": 0,
            "forceUpdateMinVersionCode": 0, "forceUpdateMaxVersionCode": 0,
            "needTobeForceUpdateVersions": [], "langMap": {},
        }))

    def _h_app_config(self, q):
        return self._send_json(ok({"isShowThirdPart": False}))

    def _h_login_visitor(self, q):
        return self._send_json(ok({
            "id": int(time.time()),
            "accessToken": uuid.uuid4().hex,
            "nickName": "Guest" + str(int(time.time()) % 10000),
        }))

    def _h_login(self, q):
        body = self._read_json()
        account = body.get("uid") or body.get("account") or body.get("username") or "player"
        nick = body.get("nickName") or body.get("nickname") or body.get("name") or "Player1"
        return self._send_json(ok({
            "userId": 1000001,
            "accessToken": uuid.uuid4().hex,
            "account": account,
            "nickName": nick,
            "email": body.get("email", ""),
            "telephone": body.get("telephone", ""),
            "birthday": body.get("birthday", ""),
            "details": body.get("details", ""),
            "picUrl": body.get("picUrl", ""),
            "sex": body.get("sex", 0),
            "golds": 9999,
            "diamonds": 999,
        }))

    def _h_register(self, q):
        body = self._read_json()
        account = body.get("uid") or body.get("account") or body.get("username") or "newplayer"
        nick = body.get("nickName") or body.get("nickname") or body.get("name") or "NewPlayer"
        return self._send_json(ok({
            "userId": 1000002,
            "accessToken": uuid.uuid4().hex,
            "account": account,
            "nickName": nick,
            "email": body.get("email", ""),
            "telephone": body.get("telephone", ""),
            "birthday": body.get("birthday", ""),
            "details": body.get("details", ""),
            "picUrl": body.get("picUrl", ""),
            "sex": body.get("sex", 0),
            "golds": 0,
            "diamonds": 0,
        }))

    # ---------- decoration service ----------
    def _h_decorations_using(self, q):
        return self._send_json(ok([]))

    def _h_decoration_using_one(self, q):
        return self._send_json(ok(True))

    def _h_decoration_versions(self, q):
        try:
            v = int(q.get("version", ["0"])[0])
        except (ValueError, TypeError):
            v = 0
        return self._send_json(ok({"version": v, "commit": ""}))

    def _h_decorations_by_type(self, q):
        return self._send_json(ok([]))

    def _h_shop_decorations_by_type(self, q):
        return self._send_json(ok([]))

    # ---------- mods.sandboxol.com ----------
    def _h_games_list(self, q):
        return self._send_json(ok({
            "data": SAMPLE_GAMES,
            "pageNo": 1,
            "pageSize": 20,
            "totalPage": 1,
        }))

    def _h_games_recommendation(self, q):
        return self._send_json(ok(SAMPLE_GAMES))

    def _h_games_recent(self, q):
        return self._send_json(ok([]))

    def _h_game_detail(self, q, game_id):
        game = dict(SAMPLE_GAMES[0])
        game["gameId"] = game_id
        return self._send_json(ok(game))

    def _h_game_auth(self, q):
        return self._send_json(ok({
            "token": uuid.uuid4().hex,
            "timestamp": int(time.time()),
            "signature": uuid.uuid4().hex,
        }))

    def _h_appreciation(self, q):
        return self._send_json(ok(True))

    def _h_dispatch(self, q):
        # Entity field names: croomid, gaddr, mname, downurl (this build
        # uses raw lowercase keys; the decompiled Dispatch class comment
        # in the Flask version was misleading).
        map_name = "default.zip"
        return self._send_json({
            "code": 1,
            "data": {
                "croomid": "room-1",
                "gaddr": f"{SERVER_HOST}:{SERVER_PORT}",
                "mname": map_name,
                "downurl": f"http://{SERVER_HOST}:{LISTEN_PORT}/maps/{map_name}",
                "name": "TestServer",
                "region": "global",
                "signature": uuid.uuid4().hex,
                "timestamp": int(time.time()),
            },
            "msg": "",
        })

    # ---------- routing ----------
    def _route(self, method):
        parsed = urlparse(self.path)
        path = parsed.path
        q = parse_qs(parsed.query)

        if method == "GET":
            if path == "/api/v1/config/blockymods-check-version":
                return self._h_check_version(q)
            if path == "/api/v1/config/blockmods-config":
                return self._h_app_config(q)
            if path.startswith("/maps/"):
                return self._serve_map(path[len("/maps/"):])

            # Decoration: check specific prefix BEFORE the generic id route.
            if path == "/decoration/api/v1/decorations/using":
                return self._h_decorations_using(q)
            if path.startswith("/decoration/api/v1/decorations/using/"):
                return self._h_decoration_using_one(q)
            if path == "/decoration/api/v1/decoration/versions":
                return self._h_decoration_versions(q)
            if path.startswith("/decoration/api/v1/decorations/"):
                return self._h_decorations_by_type(q)
            if path.startswith("/shop/api/v1/shop/decorations/"):
                return self._h_shop_decorations_by_type(q)

            # Game routes: check the specific subpaths first.
            if path == "/game/api/v1/games":
                return self._h_games_list(q)
            if path == "/game/api/v1/games/recommendation":
                return self._h_games_recommendation(q)
            if path == "/game/api/v1/games/playlist/recently":
                return self._h_games_recent(q)
            if path == "/game/api/v1/game/auth":
                return self._h_game_auth(q)
            if path.startswith("/game/api/v1/games/"):
                game_id = path[len("/game/api/v1/games/"):]
                if game_id and "/" not in game_id:
                    return self._h_game_detail(q, game_id)

        elif method == "POST":
            if path == "/user/api/v1/visitor":
                return self._h_login_visitor(q)
            if path == "/user/api/v1/login":
                return self._h_login(q)
            if path in ("/user/api/v1/user/register", "/user/api/v1/register"):
                return self._h_register(q)
            if path == "/v1/dispatch":
                return self._h_dispatch(q)

        elif method == "PUT":
            if path.startswith("/game/api/v1/games/") and path.endswith("/appreciation"):
                return self._h_appreciation(q)
            if path.startswith("/decoration/api/v1/decorations/using/"):
                return self._h_decoration_using_one(q)

        self._send_json(fail("not found", code=404), status=404)

    # ---------- HTTP verbs ----------
    def do_GET(self):
        self._route("GET")

    def do_POST(self):
        self._route("POST")

    def do_PUT(self):
        self._route("PUT")

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Content-Length", "0")
        self.end_headers()


# ---------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------
if __name__ == "__main__":
    server = ThreadingHTTPServer(("0.0.0.0", LISTEN_PORT), Handler)
    print(f"Listening        : http://0.0.0.0:{LISTEN_PORT}")
    print(f"gAddr (game)     : {SERVER_HOST}:{SERVER_PORT}")
    print(f"Maps directory   : {MAPS_DIR}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down.")
        server.shutdown()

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
import mimetypes
import re
import sys

# ---------------------------------------------------------------------
# CONFIG
# ---------------------------------------------------------------------
SERVER_HOST = "192.168.1.64"   # <-- poné tu IP LAN real aca
SERVER_PORT = 19130            # port the game (librouter) will use for gAddr
LISTEN_PORT = 8080             # port this HTTP server actually binds to

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MAPS_DIR = os.path.join(BASE_DIR, "maps")
FASTDL_DIR = os.path.join(BASE_DIR, "fastdl")  # CDN files served under /fastdl/
os.makedirs(MAPS_DIR, exist_ok=True)
os.makedirs(FASTDL_DIR, exist_ok=True)


# When True, any request that matches no route is logged (with body) and
# answered with {"code":1,"data":null}-style success instead of a 404.
# Handy for discovering which endpoints the client really calls; set to
# False once everything is mapped.
LENIENT_FALLBACK = True

# Every player always has this many diamonds (balance never goes down,
# purchases never deduct). Set UNLIMITED_DIAMONDS = False for normal behaviour.
UNLIMITED_DIAMONDS = True
UNLIMITED_AMOUNT = 999_999_999   # used for diamonds and golds (coins)


# ---------------------------------------------------------------------
# In-memory state (resets on restart)
# ---------------------------------------------------------------------
PROFILE = {
    "userId": 1000001,
    "account": "player",
    "nickName": "Player1",
    "email": "",
    "telephone": "",
    "birthday": "",
    "details": "",
    "picUrl": "",
    "sex": 0,
    "golds": UNLIMITED_AMOUNT if UNLIMITED_DIAMONDS else 9999,
    "diamonds": UNLIMITED_AMOUNT if UNLIMITED_DIAMONDS else 999,
}

# Friend entity (see Friend.java)
def make_friend(uid, nick, **kw):
    f = {
        "userId": uid, "nickName": nick, "alias": "", "black": False,
        "charm": 0, "cupId": "", "details": "", "follow": False,
        "honorNum": 0, "isFriend": True, "isManager": 0, "isSpecial": False,
        "isVip": False, "level": 1, "lv": 1, "picUrl": "", "sex": 0,
        "status": 0, "vip": 0, "vipExpiredAt": "",
    }
    f.update(kw)
    return f

FRIENDS = {}  # userId -> friend dict
PAY_RECORDS = []

# ProductEntity (see ProductEntity.java)
PRODUCTS = [
    {"id": 1, "productId": "diamonds_60", "name": "60 Diamonds", "desc": "",
     "diamonds": 60, "gift": 0, "price": 0.99, "type": "diamonds"},
    {"id": 2, "productId": "diamonds_300", "name": "300 Diamonds", "desc": "",
     "diamonds": 300, "gift": 10, "price": 4.99, "type": "diamonds"},
    {"id": 3, "productId": "diamonds_980", "name": "980 Diamonds", "desc": "",
     "diamonds": 980, "gift": 50, "price": 14.99, "type": "diamonds"},
]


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

    def _serve_fastdl(self, request_path):
        # Serve files from ./fastdl while preventing path traversal.
        relative_path = unquote(request_path).lstrip("/")
        root = os.path.realpath(FASTDL_DIR)
        path = os.path.realpath(os.path.join(root, relative_path))

        if os.path.commonpath((root, path)) != root or not os.path.isfile(path):
            self._send_json(fail("file not found", code=404), status=404)
            return

        content_type, _ = mimetypes.guess_type(path)
        size = os.path.getsize(path)
        self.send_response(200)
        self.send_header("Content-Type", content_type or "application/octet-stream")
        self.send_header("Content-Length", str(size))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "public, max-age=3600")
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
            "userId": PROFILE["userId"],
            "golds": PROFILE["golds"],
            "diamonds": PROFILE["diamonds"],
        }))

    def _h_login(self, q):
        body = self._read_json()
        account = body.get("uid") or body.get("account") or body.get("username") or "player"
        PROFILE["account"] = account
        if body.get("nickName") or body.get("nickname") or body.get("name"):
            PROFILE["nickName"] = body.get("nickName") or body.get("nickname") or body.get("name")
        data = dict(PROFILE)
        data["accessToken"] = uuid.uuid4().hex
        return self._send_json(ok(data))

    def _h_register(self, q):
        body = self._read_json()
        account = body.get("uid") or body.get("account") or body.get("username")
        if account:
            PROFILE["account"] = account
        data = dict(PROFILE)
        data["accessToken"] = uuid.uuid4().hex
        return self._send_json(ok(data))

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

    # ---------- user service: account management ----------
    # (entities: User, ChangePasswordForm, EmailBindForm, PhoneBindForm)
    def _h_user_info(self, q):
        data = dict(PROFILE)
        data["accessToken"] = self.headers.get("Authorization", "") or uuid.uuid4().hex
        return self._send_json(ok(data))

    def _h_user_update(self, q):
        body = self._read_json()
        for key in ("nickName", "sex", "details", "birthday", "picUrl"):
            if key in body:
                PROFILE[key] = body[key]
        return self._send_json(ok(dict(PROFILE)))

    def _h_change_password(self, q):
        body = self._read_json()  # oldPassword / newPassword / confirmPassword
        new, confirm = body.get("newPassword"), body.get("confirmPassword")
        if new is not None and confirm is not None and new != confirm:
            return self._send_json(fail("password mismatch"))
        return self._send_json(ok(True))

    def _h_bind_email(self, q):
        body = self._read_json()  # email / verifyCode / password / confirmPassword
        if body.get("email"):
            PROFILE["email"] = body["email"]
        return self._send_json(ok(True))

    def _h_bind_phone(self, q):
        body = self._read_json()  # phone / verifyCode / password / confirmPassword
        if body.get("phone"):
            PROFILE["telephone"] = body["phone"]
        return self._send_json(ok(True))

    def _h_verify_code(self, q):
        # SMS / e-mail verification code request. Any code is accepted later.
        return self._send_json(ok(True))

    def _h_logout(self, q):
        return self._send_json(ok(True))

    # ---------- friend service (entity: Friend) ----------
    def _h_friends_list(self, q):
        return self._send_json(ok(list(FRIENDS.values())))

    def _h_friend_search(self, q):
        key = (q.get("keyword") or q.get("nickName") or q.get("userId") or [""])[0]
        res = [f for f in FRIENDS.values()
               if not key or key in f["nickName"] or key == str(f["userId"])]
        return self._send_json(ok(res))

    def _h_friend_add(self, q, uid=None):
        body = self._read_json()
        uid = uid or body.get("userId") or body.get("friendId")
        try:
            uid = int(uid)
        except (TypeError, ValueError):
            return self._send_json(fail("bad userId"))
        FRIENDS.setdefault(uid, make_friend(uid, body.get("nickName") or f"Player{uid}"))
        return self._send_json(ok(True))

    def _h_friend_delete(self, q, uid):
        try:
            FRIENDS.pop(int(uid), None)
        except ValueError:
            pass
        return self._send_json(ok(True))

    def _h_friend_detail(self, q, uid):
        try:
            uid = int(uid)
        except ValueError:
            return self._send_json(fail("bad userId"))
        return self._send_json(ok(FRIENDS.get(uid) or make_friend(uid, f"Player{uid}", isFriend=False)))

    # ---------- pay / shop (entities: ProductEntity, BuyParam,
    #            RechargeEntity, PayRecordInfo) ----------
    def _h_products(self, q):
        return self._send_json(ok(PRODUCTS))

    def _h_buy(self, q):
        body = self._read_json()  # BuyParam: sku / purchaseData / signature
        sku = body.get("sku", "")
        prod = next((p for p in PRODUCTS if p["productId"] == sku), None)
        add = (prod["diamonds"] + prod["gift"]) if prod else 0
        if UNLIMITED_DIAMONDS:
            PROFILE["diamonds"] = UNLIMITED_AMOUNT
        else:
            PROFILE["diamonds"] += add
        PAY_RECORDS.insert(0, {
            "created": time.strftime("%Y-%m-%d %H:%M:%S"),
            "currency": 1, "description": sku or "recharge",
            "inoutType": 1, "orderId": uuid.uuid4().hex[:16],
            "qty": add, "status": 1, "transactionType": 1,
            "userId": PROFILE["userId"],
        })
        # RechargeEntity
        return self._send_json(ok({
            "userId": PROFILE["userId"],
            "diamonds": PROFILE["diamonds"],
            "golds": PROFILE["golds"],
        }))

    def _h_pay_records(self, q):
        return self._send_json(ok({
            "data": PAY_RECORDS, "pageNo": 1, "pageSize": 20, "totalPage": 1,
        }))

    def _h_wallet(self, q):
        return self._send_json(ok({
            "userId": PROFILE["userId"],
            "diamonds": PROFILE["diamonds"],
            "golds": PROFILE["golds"],
        }))

    def _h_shop_buy_decoration(self, q):
        return self._send_json(ok(True))

    # ---------- resource update (entities: ResCheckEntity, ResVersion) ----------
    def _h_res_check(self, q):
        return self._send_json(ok({
            "needUpdate": False, "newestVersion": 0,
            "signature": "", "updateUrl": "",
        }))

    def _h_res_version(self, q):
        return self._send_json(ok({"version": 0, "commit": ""}))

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
            "croomid": "room-1",
            "gaddr": f"{SERVER_HOST}:{SERVER_PORT}",
            "mname": map_name,
            "downurl": f"http://{SERVER_HOST}:{LISTEN_PORT}/maps/{map_name}",
            "name": "TestServer",
            "signature": uuid.uuid4().hex,
            "timestamp": int(time.time()),
            "data": {
                "code": 1,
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
    # Order matters: first match wins, so specific routes come before
    # generic ones. Each entry: (method, regex, handler). Captured groups
    # are passed as extra positional args.
    # NOTE: the decompiled archive only had the entity classes, not the
    # Retrofit interfaces, so the paths marked (guess) follow the
    # sandboxol URL scheme and are not confirmed.
    ROUTES = [
        # --- config (ols) ---
        ("GET", r"/api/v1/config/blockymods-check-version", "_h_check_version"),
        ("GET", r"/api/v1/config/blockmods-config", "_h_app_config"),

        # --- user ---
        ("POST", r"/user/api/v1/visitor", "_h_login_visitor"),
        ("POST", r"/user/api/v1/login", "_h_login"),
        ("POST", r"/user/api/v1/(?:user/)?register", "_h_register"),
        ("POST", r"/user/api/v1/(?:user/)?logout", "_h_logout"),               # (guess)
        ("GET",  r"/user/api/v1/(?:user/)?(?:info|detail|details)", "_h_user_info"),  # (guess)
        ("GET",  r"/user/api/v1/users?/\d+", "_h_user_info"),                  # (guess)
        ("PUT",  r"/user/api/v1/(?:user/)?(?:info|detail|details)", "_h_user_update"),  # (guess)
        ("POST", r"/user/api/v1/(?:user/)?(?:info|detail|details)", "_h_user_update"),  # (guess)
        ("PUT",  r"/user/api/v1/(?:user/)?(?:password|pwd|change-?password)", "_h_change_password"),  # (guess)
        ("POST", r"/user/api/v1/(?:user/)?(?:password|pwd|change-?password)", "_h_change_password"),  # (guess)
        ("PUT",  r"/user/api/v1/(?:user/)?(?:bind/?)?email(?:/bind)?", "_h_bind_email"),   # (guess)
        ("POST", r"/user/api/v1/(?:user/)?(?:bind/?)?email(?:/bind)?", "_h_bind_email"),   # (guess)
        ("PUT",  r"/user/api/v1/(?:user/)?(?:bind/?)?(?:phone|telephone)(?:/bind)?", "_h_bind_phone"),  # (guess)
        ("POST", r"/user/api/v1/(?:user/)?(?:bind/?)?(?:phone|telephone)(?:/bind)?", "_h_bind_phone"),  # (guess)
        ("POST", r"/user/api/v1/.*(?:verify|verification|code|sms).*", "_h_verify_code"),  # (guess)
        ("GET",  r"/user/api/v1/.*(?:verify|verification|code|sms).*", "_h_verify_code"),  # (guess)

        # --- friend ---
        ("GET",    r"/friend/api/v1/friends/search", "_h_friend_search"),      # (guess)
        ("GET",    r"/friend/api/v1/friends/(\d+)", "_h_friend_detail"),       # (guess)
        ("GET",    r"/friend/api/v1/friends?", "_h_friends_list"),             # (guess)
        ("POST",   r"/friend/api/v1/friends?/(\d+)", "_h_friend_add"),         # (guess)
        ("POST",   r"/friend/api/v1/friends?", "_h_friend_add"),               # (guess)
        ("PUT",    r"/friend/api/v1/friends?/(\d+)", "_h_friend_add"),         # (guess)
        ("DELETE", r"/friend/api/v1/friends?/(\d+)", "_h_friend_delete"),      # (guess)

        # --- pay / wallet ---
        ("GET",  r"/pay/api/v1/(?:products?|goods|skus?)", "_h_products"),     # (guess)
        ("POST", r"/pay/api/v1/(?:buy|purchase|recharge|google/?(?:pay|verify)?)", "_h_buy"),  # (guess)
        ("GET",  r"/pay/api/v1/(?:records?|orders?|pay-?records?)", "_h_pay_records"),  # (guess)
        ("GET",  r"/pay/api/v1/(?:wallet|balance|account)", "_h_wallet"),      # (guess)

        # --- decoration / shop ---
        ("GET",  r"/decoration/api/v1/decorations/using", "_h_decorations_using"),
        ("GET",  r"/decoration/api/v1/decorations/using/.+", "_h_decoration_using_one"),
        ("PUT",  r"/decoration/api/v1/decorations/using/.+", "_h_decoration_using_one"),
        ("GET",  r"/decoration/api/v1/decoration/versions", "_h_decoration_versions"),
        ("GET",  r"/decoration/api/v1/decorations/.*", "_h_decorations_by_type"),
        ("GET",  r"/shop/api/v1/shop/decorations/.*", "_h_shop_decorations_by_type"),
        ("POST", r"/shop/api/v1/shop/decorations?/?.*", "_h_shop_buy_decoration"),  # (guess)
        ("PUT",  r"/shop/api/v1/shop/decorations?/?.*", "_h_shop_buy_decoration"),  # (guess)

        # --- resource update ---
        ("GET",  r"/(?:resource|res)/api/v1/.*(?:check|update).*", "_h_res_check"),    # (guess)
        ("GET",  r"/(?:resource|res)/api/v1/.*version.*", "_h_res_version"),           # (guess)

        # --- games (mods) ---
        ("GET",  r"/game/api/v1/games", "_h_games_list"),
        ("GET",  r"/game/api/v1/games/recommendation", "_h_games_recommendation"),
        ("GET",  r"/game/api/v1/games/playlist/recently", "_h_games_recent"),
        ("GET",  r"/game/api/v1/game/auth", "_h_game_auth"),
        ("GET",  r"/game/api/v1/games/([^/]+)", "_h_game_detail"),
        ("PUT",  r"/game/api/v1/games/[^/]+/appreciation", "_h_appreciation"),
        ("POST", r"/v1/dispatch", "_h_dispatch"),
    ]
    ROUTES = [(m, re.compile(p + r"$"), h) for m, p, h in ROUTES]

    def _route(self, method):
        parsed = urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        q = parse_qs(parsed.query)

        if method == "GET":
            if path.startswith("/maps/"):
                return self._serve_map(path[len("/maps/"):])
            if path.startswith("/fastdl/"):
                return self._serve_fastdl(path[len("/fastdl/"):])

        for m, rx, handler in self.ROUTES:
            if m != method:
                continue
            match = rx.match(path)
            if match:
                return getattr(self, handler)(q, *match.groups())

        # nothing matched
        body = self._read_json() if method in ("POST", "PUT", "DELETE") else {}
        print(f"  !! UNMAPPED {method} {self.path} body={json.dumps(body, ensure_ascii=False)[:300]}")
        if LENIENT_FALLBACK:
            if method == "GET" and re.search(r"user|account|wallet|balance|asset|money|coin|gold|diamond", path, re.I):
                data = dict(PROFILE)
                data["accessToken"] = self.headers.get("Authorization", "") or uuid.uuid4().hex
                return self._send_json(ok(data))
            return self._send_json(ok(True))
        self._send_json(fail("not found", code=404), status=404)

    # ---------- HTTP verbs ----------
    def do_GET(self):
        self._route("GET")

    def do_POST(self):
        self._route("POST")

    def do_PUT(self):
        self._route("PUT")

    def do_DELETE(self):
        self._route("DELETE")

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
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

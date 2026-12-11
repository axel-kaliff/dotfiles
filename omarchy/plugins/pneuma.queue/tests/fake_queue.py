"""Fake hq queue server for the fault states a real dashboard cannot produce.

GET /api/queue, POST /api/queue/{answer,reject,run} after the real server's
rules (contract.sh compares the two); every POST is appended to posts.log (no
token). The control file `mode` switches behaviour: ok, slow, slow-post,
get-fail (502), refuse-run, refuse-answer.
An accepted run turns "approved", then after runplan.json's delay (default 3 s)
"done" (rc 0) or "failed" with runplan.json's rc and output, as the live server
does when the command ends.
/ctl/load?f=<fixture>, /ctl/settle?id=<id>, /ctl/mutate?id=<id> change state
without being logged as posts (they are logged to ctl.log).
Usage: fake_queue.py <state dir> [port]; the state dir holds token, mode,
runplan.json, the fixtures, posts.log and ctl.log. It listens on 127.0.0.1, on
the port given (ui/, whose harness has the URLs fixed) or one the kernel picks,
and prints its URL; the queue starts empty.
"""

import datetime
import hashlib
import http.server
import json
import pathlib
import re
import sys
import threading
import time
import urllib.parse

STATE_DIR = pathlib.Path(sys.argv[1])
TOKEN = (STATE_DIR / "token").read_text().strip()
POSTS = STATE_DIR / "posts.log"
CTL = STATE_DIR / "ctl.log"
ID_RE = re.compile(r"^[ug][0-9]{1,9}$")
HOST_RE = re.compile(r"(?:127\.0\.0\.1|localhost|\[::1\])(?::[0-9]+)?")
STATE: dict = {"items": [], "gates": [], "name": ""}


def load(name: str) -> None:
    STATE.clear()
    STATE.update(json.loads((STATE_DIR / name).read_text()))
    STATE["name"] = name


def mode() -> str:
    try:
        return (STATE_DIR / "mode").read_text().strip()
    except FileNotFoundError:
        return "ok"


def iso() -> str:
    return datetime.datetime.now().astimezone().isoformat(timespec="microseconds")


def runplan() -> dict:
    try:
        return json.loads((STATE_DIR / "runplan.json").read_text())
    except FileNotFoundError:
        return {}


def finish(card: dict, plan: dict) -> None:
    rc = plan.get("rc", 0)
    card["status"] = "done" if rc == 0 else "failed"
    card["result"] = {"rc": rc, "output": plan.get("output", "done\n"), "at": iso()}


def find(card_id: str):
    for card in STATE["items"] + STATE["gates"]:
        if card["id"] == card_id:
            return card
    return None


def digest(card: dict) -> str:
    return hashlib.sha256(
        f"{card['cwd']}\0{card['command']}\0{card['risk']}".encode()
    ).hexdigest()


def answer(body: dict):
    if set(body) != {"id", "option", "text"} or not all(
        isinstance(body[k], str) for k in body
    ):
        return 400, {"error": "invalid queue fields"}
    if not ID_RE.match(body["id"]):
        return 400, {"error": "invalid queue fields"}
    card = find(body["id"])
    if card is None:
        return 404, {"error": "unknown item"}
    if (
        mode() == "refuse-answer"
        or card["kind"] != "question"
        or card["status"] != "open"
        or body["option"] not in ["", *(card.get("options") or [])]
    ):
        return 409, {"error": "not an open question"}
    if body["option"] == "" and not body["text"].strip():
        return 400, {"error": "choose an option or write an answer"}
    card["status"] = "answered"
    card["answer"] = {"option": body["option"], "text": body["text"]}
    return 200, {"status": "answered"}


def reject(body: dict):
    if (
        set(body) != {"id"}
        or not isinstance(body["id"], str)
        or not ID_RE.match(body["id"])
    ):
        return 400, {"error": "invalid queue fields"}
    card = find(body["id"])
    if card is None:
        return 404, {"error": "unknown item"}
    if card["kind"] == "question" or card["status"] != "open":
        return 409, {"error": "not an open command"}
    card["status"] = "rejected"
    return 200, {"status": "rejected"}


def run(body: dict):
    if set(body) != {"id", "sha256"} or not all(isinstance(body[k], str) for k in body):
        return 400, {"error": "invalid queue fields"}
    card = find(body["id"])
    if card is None:
        return 404, {"error": "unknown item"}
    if mode() == "refuse-run":
        return 409, {"error": "refused: the test server blocks every run in this mode"}
    # The live server runs a gate exactly as a command.
    if card["kind"] not in ("command", "gate") or card["status"] != "open":
        return 409, {"error": "not an open command"}
    if body["sha256"] != card["sha256"] or body["sha256"] != digest(card):
        return 409, {
            "error": "command changed since it was shown; reload and review it again"
        }
    card["status"] = "approved"
    card["approved"] = iso()
    plan = runplan()
    threading.Timer(plan.get("delay", 3), finish, (card, plan)).start()
    return 202, {"status": "approved"}


ROUTES = {
    "/api/queue/answer": answer,
    "/api/queue/reject": reject,
    "/api/queue/run": run,
}


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args) -> None:
        pass

    def reply(self, code: int, payload: dict) -> None:
        data = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def authorised(self) -> bool:
        values = self.headers.get_all("Authorization") or []
        return values == [f"Bearer {TOKEN}"]

    def host_ok(self) -> bool:
        hosts = self.headers.get_all("Host") or []
        return len(hosts) == 1 and HOST_RE.fullmatch(hosts[0]) is not None

    def do_GET(self) -> None:
        url = urllib.parse.urlparse(self.path)
        if url.path.startswith("/ctl/"):
            self.control(url)
            return
        if not self.host_ok():
            self.reply(403, {"error": "forbidden host"})
            return
        if mode() == "slow":
            time.sleep(30)
        if mode() == "get-fail":
            self.reply(502, {"error": "bad gateway"})
            return
        if not self.authorised():
            self.reply(401, {"error": "unauthorized"})
            return
        if url.path != "/api/queue":
            self.reply(404, {"error": "not found"})
            return
        self.reply(200, {"items": STATE["items"], "gates": STATE["gates"]})

    def control(self, url) -> None:
        query = dict(urllib.parse.parse_qsl(url.query))
        if url.path == "/ctl/load":
            load(query["f"])
        elif url.path == "/ctl/settle":
            find(query["id"])["status"] = "closed"
        elif url.path == "/ctl/mutate":
            card = find(query["id"])
            card["command"] = (card.get("command") or "") + " --changed"
            card["sha256"] = digest(card)
        with CTL.open("a") as f:
            f.write(json.dumps({"t": time.time(), "ctl": url.path, "q": query}) + "\n")
        self.reply(200, {"ok": True, "fixture": STATE["name"]})

    def do_POST(self) -> None:
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length <= 8192 else b""
        record = {
            "t": time.time(),
            "path": self.path,
            "auth_ok": self.authorised(),
            "content_type": self.headers.get("Content-Type"),
            "origin": self.headers.get("Origin"),
            "body": raw.decode("utf-8", "replace"),
        }
        # The live server's POST rules, in its order.
        if not self.host_ok():
            code, payload = 403, {"error": "forbidden host"}
        elif not record["auth_ok"]:
            code, payload = 401, {"error": "unauthorized"}
        elif self.headers.get("Origin") != f"http://{self.headers.get('Host')}":
            code, payload = 403, {"error": "forbidden origin"}
        elif self.headers.get("Sec-Fetch-Site") not in (None, "same-origin"):
            code, payload = 403, {"error": "forbidden fetch site"}
        elif self.headers.get("Content-Type") != "application/json":
            code, payload = 415, {"error": "content type must be application/json"}
        elif length > 8192:
            code, payload = 413, {"error": "body exceeds 8192 bytes"}
        elif self.path not in ROUTES:
            code, payload = 404, {"error": "not found"}
        else:
            if mode() == "slow-post":
                time.sleep(5)
            try:
                body = json.loads(raw)
            except ValueError:
                body = None
            code, payload = (
                ROUTES[self.path](body)
                if isinstance(body, dict)
                else (400, {"error": "invalid json"})
            )
        record.update(status=code, response=payload)
        with POSTS.open("a") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")
        self.reply(code, payload)


def main() -> None:
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 0
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"http://127.0.0.1:{server.server_port}/", flush=True)
    server.serve_forever()


main()

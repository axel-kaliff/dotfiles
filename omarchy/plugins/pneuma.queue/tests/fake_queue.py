"""Fake hq queue server for the fault states a real dashboard cannot produce.

GET /api/queue, GET /api/widget (ETag, 304 on a matching If-None-Match),
GET /api/answer?key=<session uuid>, POST /api/queue/{answer,reject,run} and
POST /api/send, /api/send/now, /api/send/cancel after the real server's rules
(contract.sh compares the two); every POST is appended to posts.log and every
API GET to gets.log (no token). The control file `mode` switches behaviour: ok,
slow, slow-post, get-fail (502), refuse-run, refuse-answer, old (a dashboard
without /api/widget: 404), lose-reply (a POST is acted on, then the connection
closes with no reply), refuse-ask (413 for every ask), lost-ask (an ask kept,
its reply 30 s late), slow-ask (GET /api/ask 3 s late), slow-poll (every GET
5 s late, inside queue.sh's 10 s).
/api/widget's cards and runs are the fixture's, picked as the real server
picks them; its sessions, sessionsError and quota are the fixture's as they
are, but a session with a message sent in the last 24 h carries the newest as
`sent`. /api/answer reads answers/<key>.json, as hq's Stop hook writes it.
A message is kept as sends/<id>.json, as hq keeps it, and stays queued: the
fake delivers nothing; /ctl/send?id=<id>&state=<state>[&detail=<why>]
[&delivered=<seconds ago>] moves it on.
A fixture with an "asks" list (records {id, text, asked, answers}) is a
dashboard with asks: POST and GET /api/ask after the real server's rules, and
"asks" rows in /api/widget; without one, /api/ask is not found and the widget
reply has no "asks", as on a dashboard from before them.
An accepted run turns "approved", then after runplan.json's delay (default 3 s)
"done" (rc 0) or "failed" with runplan.json's rc and output, as the live server
does when the command ends.
/ctl/load?f=<fixture>, /ctl/settle?id=<id>, /ctl/mutate?id=<id>, /ctl/send and
/ctl/reply?id=<ask id>&text=<answer> (an answer, as `hq q reply` writes it) and
/ctl/status?id=<ask id>&text=<line> (the O's line, as `hq q status` writes it)
change state without being logged as posts (they are logged to ctl.log).
Usage: fake_queue.py <state dir> [port]; the state dir holds token, mode,
runplan.json, the fixtures, answers/, sends/, posts.log, gets.log and ctl.log. It
listens on 127.0.0.1, on the port given (ui/, whose harness has the URLs fixed)
or one the kernel picks, and prints its URL; the queue starts empty.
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
import unicodedata
import urllib.parse

STATE_DIR = pathlib.Path(sys.argv[1])
TOKEN = (STATE_DIR / "token").read_text().strip()
POSTS = STATE_DIR / "posts.log"
GETS = STATE_DIR / "gets.log"
CTL = STATE_DIR / "ctl.log"
SENDS = STATE_DIR / "sends"
SENDS_LOCK = threading.Lock()
ID_RE = re.compile(r"^[ug][0-9]{1,9}$")
ASK_RE = re.compile(r"q[0-9]{1,9}")
REQUEST_RE = re.compile(r"[0-9a-f]{32}")
# The card store's hidden characters, but newline and tab.
HIDDEN = frozenset(("Cc", "Cf", "Cs", "Zl", "Zp"))
KEY_RE = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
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


def records() -> list:
    return [json.loads(path.read_text()) for path in sorted(SENDS.glob("*.json"))]


def save(record: dict) -> None:
    SENDS.mkdir(mode=0o700, exist_ok=True)
    temp = SENDS / f".{record['id']}.json"
    temp.write_text(json.dumps(record, ensure_ascii=False))
    temp.replace(SENDS / f"{record['id']}.json")


def until(row: dict) -> str:
    """A wait's end as the refusal names it: its clock time here, or nothing."""
    at = row.get("waitUntil")
    return (
        ""
        if at is None
        else " until "
        + datetime.datetime.fromisoformat(at).astimezone().strftime("%H:%M")
    )


def send(body: dict):
    if (
        set(body) != {"id", "key", "text"}
        or not all(isinstance(body[k], str) for k in body)
        or not KEY_RE.fullmatch(body["id"])
        or not KEY_RE.fullmatch(body["key"])
    ):
        return 400, {"error": "invalid send fields"}
    text = body["text"]
    if not text.strip():
        return 400, {"error": "message is empty"}
    if len(text.encode("utf-8", "surrogatepass")) > 6000:
        return 400, {"error": "message exceeds 6000 bytes"}
    if any(unicodedata.category(c) in HIDDEN and c not in "\n\t" for c in text):
        return 400, {"error": "message holds hidden characters"}
    with SENDS_LOCK:
        known = {record["id"]: record for record in records()}
        if body["id"] in known:
            record = known[body["id"]]
            if (record["key"], record["text"]) != (body["key"], text):
                return 409, {"error": "message id already used"}
            return 200, {"id": record["id"], "state": record["state"]}
        rows = STATE.get("sessions", [])
        if STATE.get("sessionsError") and not rows:
            return 503, {"error": STATE["sessionsError"]}
        row = next((row for row in rows if row["key"] == body["key"]), None)
        if row is None:
            return 404, {"error": "no such session on this host"}
        if row.get("terminal"):
            return 409, {"error": "terminal session: type in its terminal"}
        if row["state"] == "limited":
            return 409, {"error": "at the usage limit" + until(row)}
        if any(
            r["key"] == body["key"] and r["state"] in ("queued", "delivering")
            for r in known.values()
        ):
            return 409, {"error": "another message is waiting for this session"}
        save(
            {
                "id": body["id"],
                "key": body["key"],
                "name": row.get("name") or "",
                "text": text,
                "created": iso(),
                "now": False,
                "state": "queued",
                "detail": "",
                "deliveredAt": None,
                "owners": [],
            }
        )
        return 202, {"id": body["id"], "state": "queued"}


def queued(change):
    """A /api/send/now or /cancel route: `change` acts on a queued message."""

    def route(body: dict):
        if (
            set(body) != {"id"}
            or not isinstance(body["id"], str)
            or not KEY_RE.fullmatch(body["id"])
        ):
            return 400, {"error": "invalid send fields"}
        with SENDS_LOCK:
            path = SENDS / f"{body['id']}.json"
            record = json.loads(path.read_text()) if path.exists() else None
            if record is None or record["state"] != "queued":
                return 409, {"error": "not queued"}
            change(record)
            save(record)
            return 200, {"id": record["id"], "state": record["state"]}

    return route


def sent(key: str, answer) -> dict | None:
    """A session's newest message of the last 24 h, as /api/widget shows it."""
    mine = [
        record
        for record in records()
        if record["key"] == key and epoch(record["created"]) > time.time() - 86400
    ]
    if not mine:
        return None
    record = max(mine, key=lambda record: epoch(record["created"]))
    state = record["state"]
    if (
        state == "delivered"
        and answer is not None
        and epoch(answer["at"]) > epoch(record["deliveredAt"])
    ):
        state = "answered"
    return {
        "id": record["id"],
        "at": record["created"],
        "state": state,
        "detail": record["detail"],
        "title": record["text"][:200],
    }


def utc() -> str:
    """A time as hq writes an ask's: UTC, with a Z."""
    return datetime.datetime.now(tz=datetime.UTC).isoformat().replace("+00:00", "Z")


def find_ask(ask_id: str):
    return next((a for a in STATE["asks"] if a["id"] == ask_id), None)


def number() -> int:
    """The next number of hq's counter, which cards and asks share."""
    used = {c["id"] for c in STATE["items"] + STATE["gates"] + STATE["asks"]}
    n = STATE.get("next", 1)
    while f"u{n}" in used or f"q{n}" in used:
        n += 1
    STATE["next"] = n + 1
    return n


def ask(body: dict):
    match body:
        case {"text": str(text), **rest} if not rest or (
            list(rest) == ["request"]
            and isinstance(rest["request"], str)
            and REQUEST_RE.fullmatch(rest["request"])
        ):
            if mode() == "refuse-ask":
                return 413, {"error": "body exceeds 8192 bytes"}
            if not text.strip():
                return 400, {"error": "an ask needs text"}
            hidden = next(
                (
                    c
                    for c in text
                    if c not in "\n\t" and unicodedata.category(c) in HIDDEN
                ),
                "",
            )
            if hidden:
                return 400, {
                    "error": f"the ask holds a character a page cannot show: U+{ord(hidden):04X}"
                }
            if len(text.encode()) > 8000:
                return 400, {"error": "an ask holds at most 8000 bytes"}
            # A request id an ask holds is a retry: that ask, nothing new.
            request = rest.get("request", "")
            held = [a for a in STATE["asks"] if request and a.get("request") == request]
            if held:
                return 200, {"id": held[0]["id"]}
            ask_id = f"q{number()}"
            STATE["asks"].append(
                {"id": ask_id, "text": text, "asked": [utc()], "answers": []}
                | ({"request": request} if request else {})
            )
            if mode() == "lost-ask":
                time.sleep(30)
            return 200, {"id": ask_id}
        case {"id": str(ask_id), **rest} if not rest and ASK_RE.fullmatch(ask_id):
            if mode() == "refuse-ask":
                return 413, {"error": "body exceeds 8192 bytes"}
            record = find_ask(ask_id)
            if record is None:
                return 404, {"error": "unknown ask"}
            record["asked"].append(utc())
            record.pop("status", None)
            return 200, {"id": ask_id}
    return 400, {"error": "invalid queue fields"}


def ask_record(query: str):
    try:
        ids = urllib.parse.parse_qs(
            query, keep_blank_values=True, max_num_fields=10
        ).get("id", [])
    except ValueError:
        return 400, {"error": "invalid query"}
    if len(ids) != 1 or not ASK_RE.fullmatch(ids[0]):
        return 400, {"error": "id must be an ask id"}
    record = find_ask(ids[0])
    if record is None:
        return 404, {"error": "ask not found"}
    return 200, {key: record[key] for key in ("text", "asked", "answers")}


def ask_rows() -> list:
    """One row per ask, the newest ask or re-ask first, as hq lists them."""
    rows = [
        {
            "id": a["id"],
            "title": a["text"].strip().partition("\n")[0][:80],
            "asked": a["asked"][-1],
            "answered": a["answers"][-1]["at"] if a["answers"] else "",
            "answers": len(a["answers"]),
            "status": a.get("status", ""),
        }
        for a in STATE["asks"]
    ]
    return sorted(rows, key=lambda r: (r["asked"], int(r["id"][1:])), reverse=True)


def epoch(text: str) -> float:
    return datetime.datetime.fromisoformat(text).timestamp()


def newest_first(cards: list, key) -> list:
    """jq's `sort_by(key) | reverse`: ties keep jq's order too."""
    return sorted(cards, key=key)[::-1]


def open_card(card: dict) -> dict:
    origin = card.get("for") or ""
    dry = card.get("dry")
    return {
        "id": card.get("id"),
        "kind": card.get("kind"),
        "title": card.get("title"),
        "body": card.get("body") or "",
        "options": card.get("options") or [],
        "links": card.get("links") or [],
        "why": card.get("why") or "",
        "risk": card.get("risk") or "",
        "cwd": card.get("cwd") or "",
        "command": card.get("command") or "",
        "sha256": card.get("sha256") or "",
        "created": card.get("created"),
        "origin": origin
        if isinstance(origin, str)
        else json.dumps(origin, separators=(",", ":"), ensure_ascii=False),
        "dry": {"at": dry.get("at"), "none": dry.get("none")}
        if isinstance(dry, dict)
        else None,
    }


def run_card(card: dict) -> dict:
    result = card.get("result")
    if result is not None:
        output = result.get("output") or ""
        result = {
            "rc": result.get("rc"),
            "at": result.get("at"),
            "cut": len(output) > 8192,
            "output": output[-8192:],
        }
    return {
        "id": card.get("id"),
        "kind": card.get("kind"),
        "title": card.get("title"),
        "risk": card.get("risk") or "",
        "cwd": card.get("cwd") or "",
        "command": card.get("command") or "",
        "status": card.get("status"),
        "approved": card.get("approved") or "",
        "result": result,
    }


def widget() -> bytes:
    """The open cards, oldest first; running commands, then those ended in the
    last 24 h, newest first, at most 20, output cut to its last 8192 characters."""
    cards = STATE["items"] + STATE["gates"]
    commands = [card for card in cards if card["kind"] != "question"]
    running = newest_first(
        [card for card in commands if card["status"] == "approved"],
        lambda card: card["approved"],
    )
    ended = newest_first(
        [
            card
            for card in commands
            if card["status"] in ("done", "failed")
            and isinstance((card.get("result") or {}).get("at"), str)
            and epoch(card["result"]["at"]) > time.time() - 86400
        ],
        lambda card: epoch(card["result"]["at"]),
    )[:20]
    reply = {
        "open": sorted(
            (open_card(card) for card in cards if card["status"] == "open"),
            # A gate may have no created time: first, as jq's sort_by puts null.
            key=lambda card: (card["created"] is not None, card["created"] or ""),
        ),
        "runs": [run_card(card) for card in running + ended],
        "sessions": [
            row
            | ({"sent": mine} if (mine := sent(row["key"], row.get("answer"))) else {})
            for row in STATE.get("sessions", [])
        ],
        "sessionsError": STATE.get("sessionsError"),
        "quota": STATE.get("quota", []),
    }
    if "asks" in STATE:
        reply["asks"] = ask_rows()
    return json.dumps(reply).encode()


def last_answer(query: str):
    keys = urllib.parse.parse_qs(query, keep_blank_values=True).get("key", [])
    if len(keys) != 1 or not KEY_RE.fullmatch(keys[0]):
        return 400, {"error": "key must be a full session UUID"}
    try:
        saved = json.loads((STATE_DIR / "answers" / f"{keys[0]}.json").read_text())
    except FileNotFoundError:
        return 404, {"error": "answer not found"}
    return 200, {
        "key": keys[0],
        "at": saved["at"],
        "text": saved["text"],
        "cut": saved["cut"],
    }


ROUTES = {
    "/api/queue/answer": answer,
    "/api/queue/reject": reject,
    "/api/queue/run": run,
    "/api/send": send,
    "/api/send/now": queued(lambda record: record.update(now=True)),
    "/api/send/cancel": queued(lambda record: record.update(state="cancelled")),
    "/api/ask": ask,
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
        code, body, etag = self.get(url)
        with GETS.open("a") as f:
            f.write(
                json.dumps(
                    {
                        "t": time.time(),
                        "path": self.path,
                        "if_none_match": self.headers.get("If-None-Match"),
                        "status": code,
                    }
                )
                + "\n"
            )
        self.send_response(code)
        if etag is not None:
            self.send_header("ETag", etag)
        if code != 304:
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def get(self, url) -> tuple[int, bytes, str | None]:
        """A GET's status, body and ETag, after the live server's checks in its order."""
        refusal = self.refused()
        if refusal is not None:
            code, payload = refusal
        elif url.path == "/api/widget" and mode() != "old":
            body = widget()
            etag = f'"{hashlib.sha256(body).hexdigest()[:16]}"'
            if self.headers.get("If-None-Match") == etag:
                return 304, b"", etag
            return 200, body, etag
        elif url.path == "/api/queue":
            code, payload = 200, {"items": STATE["items"], "gates": STATE["gates"]}
        elif url.path == "/api/answer":
            code, payload = last_answer(url.query)
        elif url.path == "/api/ask" and "asks" in STATE:
            if mode() == "slow-ask":
                time.sleep(3)
            code, payload = ask_record(url.query)
        else:
            code, payload = 404, {"error": "not found"}
        return code, json.dumps(payload).encode(), None

    def refused(self) -> tuple[int, dict] | None:
        if not self.host_ok():
            return 403, {"error": "forbidden host"}
        if mode() == "slow":
            time.sleep(30)
        if mode() == "slow-poll":
            time.sleep(5)
        if mode() == "get-fail":
            return 502, {"error": "bad gateway"}
        if not self.authorised():
            return 401, {"error": "unauthorized"}
        return None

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
        elif url.path == "/ctl/send":
            with SENDS_LOCK:
                path = SENDS / f"{query['id']}.json"
                record = json.loads(path.read_text())
                record["state"] = query["state"]
                record["detail"] = query.get("detail", "")
                if "delivered" in query:
                    record["deliveredAt"] = (
                        datetime.datetime.now().astimezone()
                        - datetime.timedelta(seconds=float(query["delivered"]))
                    ).isoformat(timespec="microseconds")
                save(record)
        elif url.path == "/ctl/reply":
            find_ask(query["id"])["answers"].append(
                {"at": utc(), "text": query["text"]}
            )
        elif url.path == "/ctl/status":
            find_ask(query["id"])["status"] = query["text"]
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
        elif self.path not in ROUTES or (
            self.path == "/api/ask" and "asks" not in STATE
        ):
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
        if mode() == "lose-reply":
            self.close_connection = True
            return
        self.reply(code, payload)


def main() -> None:
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 0
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"http://127.0.0.1:{server.server_port}/", flush=True)
    server.serve_forever()


main()

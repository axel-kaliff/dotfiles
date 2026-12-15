"""Invented fixtures for the second fake host, pneuma; usage: python3 -I make_pneuma_fixture.py <out dir>.

fixture_pneuma.json: its ids repeat r2d2's fixture_few.json (u3001, u3003) and
fixture_idle.json (u7001, u7002, u7003), its stamps interleave with theirs, and
one card carries a server-side "host" that queue.sh must ignore. Runs are timed
from now. fixture_asks.json: no card, and five asks timed from now, answered,
re-asked, waiting, and one in markup.
"""

import datetime
import hashlib
import json
import pathlib
import sys

OUT = pathlib.Path(sys.argv[1])


def sha(cwd: str, command: str, risk: str) -> str:
    return hashlib.sha256(f"{cwd}\0{command}\0{risk}".encode()).hexdigest()


def iso(ago_s: float) -> str:
    then = datetime.datetime.now().astimezone() - datetime.timedelta(seconds=ago_s)
    return then.isoformat(timespec="microseconds")


def utc(ago_s: float) -> str:
    """A time ago as hq writes an ask's: UTC, with a Z."""
    then = datetime.datetime.now(tz=datetime.UTC) - datetime.timedelta(seconds=ago_s)
    return then.isoformat().replace("+00:00", "Z")


def asked(n: str, text: str, asks: list, answers: list) -> dict:
    return {
        "id": n,
        "text": text,
        "asked": [utc(ago) for ago in asks],
        "answers": [{"at": utc(ago), "text": said} for ago, said in answers],
    }


# By newest activity, an ask or an answer: q1, q3, q4, q2, q5; by last ask,
# as the dashboard lists them: q3, q4, q2, q1, q5. q3 waits for its first
# answer, q4 for one to its re-ask.
ASKS = [
    asked(
        "q1",
        "Why is the sample plot blue?",
        [3000],
        [(300, "The plot is blue by default.\nSet its colour in the config.")],
    ),
    asked(
        "q2",
        "Rename the demo index\nCall it after the sample set, and keep the old name as an alias.",
        [3 * 3600, 1800],
        [
            (9000, "Renamed to sample-index; the old name is an alias."),
            (
                1200,
                "Changed since the first answer: the alias is gone. Re-checked: one name.",
            ),
        ],
    ),
    asked("q3", "Check the laptop disk", [600], []),
    asked("q4", "Sync the laptop notes", [5 * 3600, 900], [(4 * 3600, "Synced.")]),
    asked(
        "q5",
        "<b>not bold</b> &amp; <i>not italic</i>",
        [6 * 3600],
        [
            (
                5 * 3600,
                (
                    '<img src="http://127.0.0.1:18766/canary-ask.png"> <b>not bold</b>\n'
                    "![sample image](http://127.0.0.1:18766/canary-ask-md.png)"
                ),
            )
        ],
    ),
]


def card(n, kind, status, title, created, **kw) -> dict:
    c = {
        "id": n,
        "kind": kind,
        "status": status,
        "title": title,
        "body": kw.pop("body", ""),
        "options": kw.pop("options", None),
        "links": [],
        "why": kw.pop("why", None),
        "cwd": None,
        "command": None,
        "risk": None,
        "sha256": None,
        "created": created,
        "for": "laptop-lane",
    }
    c.update(kw)
    if kind != "question":
        c["sha256"] = sha(c["cwd"], c["command"], c["risk"])
    return c


def cmd(n, status, title, created, command, risk="other", **kw) -> dict:
    return card(
        n,
        "command",
        status,
        title,
        created,
        cwd="/srv/example/laptop",
        command=command,
        risk=risk,
        why="A pretend command on the laptop.",
        **kw,
    )


def main() -> None:
    items = [
        card(
            "u3001",
            "question",
            "open",
            "Name the laptop demo",
            "2026-12-10T17:05:11.000001+01:00",
            body="Which name should the laptop demo use?",
            options=["Ember (recommended)", "Ash"],
        ),
        cmd(
            "u3003",
            "open",
            "Clear the laptop scratch folder",
            "2026-12-10T16:50:02.000002+01:00",
            "echo laptop-scratch-cleared",
        ),
        cmd(
            "u3010",
            "open",
            "Rebuild the laptop index",
            "2026-12-10T17:20:40.000003+01:00",
            "echo laptop-index",
            host="r2d2",
        ),
        cmd(
            "u7001",
            "approved",
            "Sync the laptop notes",
            "2026-12-10T09:00:00.000004+01:00",
            "echo laptop-sync",
            approved=iso(90),
        ),
        cmd(
            "u7002",
            "done",
            "Check the laptop disk",
            "2026-12-10T09:00:01.000005+01:00",
            "echo laptop-disk",
            approved=iso(230),
            result={"rc": 0, "output": "laptop ok\n", "at": iso(200)},
        ),
        cmd(
            "u7003",
            "failed",
            "Rotate the laptop logs",
            "2026-12-10T09:00:02.000006+01:00",
            "echo laptop-logs",
            approved=iso(1030),
            result={"rc": 3, "output": "laptop logs busy\n", "at": iso(1000)},
        ),
        card(
            "u2001",
            "question",
            "answered",
            "Settled: a laptop question",
            "2026-12-10T01:00:00.000007+01:00",
            options=["Yes", "No"],
        ),
    ]
    gates = [
        cmd(
            "g1",
            "open",
            "Push the laptop branch",
            None,
            "echo laptop-push",
            risk="push",
        )
    ]
    gates[0]["kind"] = "gate"
    (OUT / "fixture_pneuma.json").write_text(
        json.dumps({"items": items, "gates": gates}, ensure_ascii=False, indent=1)
    )
    (OUT / "fixture_asks.json").write_text(
        json.dumps(
            {"items": [], "gates": [], "asks": ASKS}, ensure_ascii=False, indent=1
        )
    )


main()

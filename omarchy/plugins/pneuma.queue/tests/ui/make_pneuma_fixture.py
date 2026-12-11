"""Invented fixture for the second fake host, pneuma; usage: python3 -I make_pneuma_fixture.py <out dir>.

Its ids repeat r2d2's fixture_few.json (u3001, u3003) and fixture_idle.json
(u7001, u7002, u7003), its stamps interleave with theirs, and one card carries a
server-side "host" that queue.sh must ignore. Runs are timed from now.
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


main()

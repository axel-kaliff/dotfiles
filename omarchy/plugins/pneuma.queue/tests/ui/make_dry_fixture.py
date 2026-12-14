"""Invented dry-run receipt cards for the pneuma.queue widget tests; usage: python3 -I make_dry_fixture.py <out dir>.

hq's `dry` field on command cards: {path, sha256, at, tail} when a dry run
passed, {none: reason} when the stager declared there is none. The robot cards
also cover no field, neither key, a value that is not an object, an `at` that
is not a time, and receipts that are no pass: a time beside a reason (an
empty or false one too), a time in the future, times not in strict ISO 8601
form, and impossible dates and hours.
"""

import datetime
import hashlib
import json
import pathlib
import sys

OUT = pathlib.Path(sys.argv[1])


def sha(cwd: str, command: str, risk: str) -> str:
    return hashlib.sha256(f"{cwd}\0{command}\0{risk}".encode()).hexdigest()


def card(
    n: int, minute: int, title: str, risk: str, command: str, dry=None, kind="command"
) -> dict:
    cwd = "/srv/example/project"
    c = {
        "id": f"u{n}",
        "kind": kind,
        "status": "open",
        "title": title,
        "body": "",
        "options": None,
        "links": [],
        "why": "A pretend command for the receipt test.",
        "cwd": cwd,
        "command": command,
        "risk": risk,
        "sha256": sha(cwd, command, risk),
        "created": f"2026-12-11T09:{minute:02d}:00.000001+01:00",
        "for": None,
    }
    if dry is not None:
        c["dry"] = dry
    return c


def passed(n: int, days_ago: int) -> dict:
    at = datetime.datetime.now(tz=datetime.UTC) - datetime.timedelta(days=days_ago)
    return {
        "path": f"/srv/example/dry/u{n}.txt",
        "sha256": "0" * 64,
        "at": at.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "tail": "step 1 ok\nstep 2 ok\nDRY PASS 2 of 2",
    }


LONG = (
    "The sample rig has no dry mode, and this filler sentence keeps going past the line end, "
    + "x" * 100
    + " and then some more filler words follow after the run of x; this reason is long on purpose"
)
LONG = (LONG + " " + "y" * 300)[:300]
assert len(LONG) == 300
MARKUP = "<font size='6' color='#c9a55a'>DRY PASS 13:05</font><br>second line"


def main() -> None:
    items = [
        card(
            8001,
            1,
            "Rebuild the sample index",
            "other",
            "echo sample-index",
            passed(8001, 0),
        ),
        card(
            8002,
            2,
            "Comment on the sample issue",
            "github-write",
            "echo sample-comment",
            {"none": "the issue tracker has no dry mode"},
        ),
        card(
            8003,
            3,
            "Move the arm to the sample pose",
            "robot",
            "echo sample-pose",
            {"none": "the sample rig has no dry mode"},
        ),
        card(8004, 4, "Tidy the example cache", "other", "echo sample-cache"),
        card(
            8005,
            5,
            "Refresh the demo API key",
            "credential",
            "echo sample-key",
            {"none": "<b>not bold</b> &amp; <i>not italic</i>"},
        ),
        card(
            8006,
            6,
            "Park the arm at the sample rest pose",
            "robot",
            "echo sample-rest",
            {"none": LONG},
        ),
        card(
            8007,
            7,
            "Replay the sample motion",
            "robot",
            "echo sample-replay",
            passed(8007, 2),
        ),
        {
            "id": "u8008",
            "kind": "question",
            "status": "open",
            "title": "Pick a colour for the sample plot",
            "body": "Which colour?",
            "options": ["Teal (recommended)", "Orange"],
            "links": [],
            "why": None,
            "cwd": None,
            "command": None,
            "risk": None,
            "sha256": None,
            "created": "2026-12-11T09:08:00.000001+01:00",
            "for": None,
        },
        card(8009, 9, "Lift the sample tray", "robot", "echo sample-lift"),
        card(8010, 10, "Lower the sample tray", "robot", "echo sample-lower", {}),
    ] + [
        card(
            n, n - 8000, f"Turn the sample wrist {n}", "robot", f"echo sample-{n}", dry
        )
        for n, dry in [
            (8011, "yes"),
            (8012, 1),
            (8013, ["at"]),
            (8014, True),
            (8015, {"at": "garbage"}),
            (8016, {"at": True}),
            (8017, {"at": "2026-12-11T13:05:42Z", "none": "FAILED: rc 1"}),
            (8018, {"at": "2099-01-01T00:00:00Z"}),
            (8019, {"at": "2026"}),
            (8020, {"at": ["2026-12-11T13:05:42Z"]}),
            (8021, {"at": "2026-12-11T13:05:42Z garbage"}),
            (8027, {"at": "2026-02-30T10:00:00Z"}),
            (8028, {"at": "2026-12-11T24:00:00Z"}),
            (8029, {"at": passed(8029, 0)["at"], "none": ""}),
            (8030, {"at": passed(8030, 0)["at"], "none": False}),
        ]
    ]
    # With no created time the detail line beside its pills is its origin alone,
    # and that origin is markup.
    marked = card(8022, 22, "Check the sample gripper", "robot", "echo sample-grip")
    marked.update({"created": None, "for": MARKUP})
    items.append(marked)
    long_title = "\n".join(f"Line {n} of a long sample title" for n in range(1, 41))
    items.append(card(8023, 23, long_title, "robot", "echo sample-long"))
    # A question long enough to scroll, and the robot card that takes its place.
    choices = [f"Sample choice {n}" for n in range(1, 31)]
    question = card(8024, 24, "Pick a tray for the sample run", "other", "")
    question.update(kind="question", options=choices, why=None, cwd=None)
    question.update(command=None, risk=None, sha256=None)
    items.append(question)
    reasons = "\n".join(f"Sample reason line {n}" for n in range(1, 61))
    swept = card(8025, 25, "Sweep the sample bench", "robot", "echo sample-sweep")
    swept.update(why=reasons)
    items.append(swept)
    archive = card(8026, 26, "Rebuild the sample archive", "other", "echo sample-arc")
    archive.update(dry=passed(8026, 400))
    items.append(archive)
    (OUT / "fixture_dry.json").write_text(
        json.dumps({"items": items, "gates": []}, ensure_ascii=False, indent=1)
    )


main()

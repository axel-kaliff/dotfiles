"""Invented queue fixtures for the pneuma.queue widget tests; usage: python3 -I make_fixtures.py <out dir>."""

import datetime
import hashlib
import json
import pathlib
import random
import sys

OUT = pathlib.Path(sys.argv[1])
random.seed(7)


def sha(cwd: str, command: str, risk: str) -> str:
    return hashlib.sha256(f"{cwd}\0{command}\0{risk}".encode()).hexdigest()


def stamp(minute: int) -> str:
    h, m = divmod(minute, 60)
    return f"2026-12-10T{h:02d}:{m:02d}:{random.randint(0, 59):02d}.{random.randint(0, 999999):06d}+01:00"


LOREM = (
    "The sample pipeline reads the example dataset, groups the rows by week and draws one line per group. "
    "Nothing here touches a real system; it is filler text for the layout test. "
)
LONG_OPTION = (
    "Take the slower path: rebuild the whole example index from scratch, re-run every sample step in order, "
    "compare each output with the stored reference copy, write a short note for every difference found, "
    "and only then publish the refreshed demo page, accepting that this takes most of the afternoon and "
    "that the preview stays out of date until the last comparison has finished and the notes are reviewed "
    "by whoever owns the demo next week, which is the cautious choice if the reference copy is trusted."
)
assert 470 <= len(LONG_OPTION) <= 500, len(LONG_OPTION)

QUESTIONS = [
    (
        "Pick a colour for the sample plot",
        ["Teal (recommended)", "Orange", "Grey"],
        [],
        "Which colour should the demo plot use?",
        "sample-lane",
    ),
    (
        "Which font for the poster draft?",
        ["Serif", "Sans", "Mono (recommended)"],
        [],
        "The poster draft needs one family.",
        "",
    ),
    (
        "Name the new example module",
        ["widgets", "gadgets"],
        [],
        "No strong preference either way.",
        "demo-orch",
    ),
    (
        "How thorough should the demo refresh be?",
        ["Quick refresh (recommended)", LONG_OPTION],
        [],
        "Two ways to refresh the example page.",
        "",
    ),
    (
        "Read the long design note before choosing",
        ["Accept the note (recommended)", "Ask for a shorter one"],
        [],
        (LOREM * 40)[:5100],
        "notes-lane",
    ),
    (
        "Where should the reference links live?",
        ["In the README (recommended)", "In a wiki page"],
        [
            "https://example.com/docs/plan",
            "https://example.org/issue/42",
            "notes/sample-readme.md",
            "https://example.net/a/very/long/path/that/keeps/going/for/the/wrap/test?with=query&and=more",
        ],
        "Four links: three web pages and one repo path.",
        "",
    ),
    (
        "Describe the bug you saw in the demo",
        [],
        [],
        "Free text only: there are no options.",
        "",
    ),
    (
        "Confirm the sample schedule",
        ["Yes, keep Tuesdays (recommended)"],
        [],
        "One option only.",
        "sched-lane",
    ),
    (
        "Choose a size for the example thumbnails",
        ["64 px", "96 px (recommended)", "128 px", "160 px"],
        [],
        "Four sizes.",
        "",
    ),
    (
        "Keep the old demo branch?",
        ["Delete it (recommended)", "Keep it"],
        [],
        "It is a made-up branch.",
        "",
    ),
    (
        "Sort order for the sample table",
        ["Newest first (recommended)", "Oldest first"],
        [],
        "",
        "",
    ),
    (
        "Retry the flaky example test?",
        ["Retry once (recommended)", "Skip it"],
        [],
        "The demo test failed once.",
        "ci-lane",
    ),
    (
        "Pick the tone for the release note",
        ["Plain (recommended)", "Playful"],
        [],
        "Short release note for a fake app.",
        "",
    ),
    (
        "Use tabs or spaces in the sample config?",
        ["Spaces (recommended)", "Tabs"],
        [],
        "",
        "",
    ),
    (
        "Archive last month's demo logs?",
        ["Archive (recommended)", "Leave them"],
        [],
        "They are invented logs.",
        "",
    ),
    (
        "Which example city for the map demo?",
        ["Uppsala", "Lund", "Umeå (recommended)"],
        [],
        "Any city works.",
        "",
    ),
    (
        "Quote style for the example strings",
        ["Double (recommended)", "Single"],
        [],
        "Text with \"quotes\" and a 'single' one.",
        "",
    ),
    (
        "Approve the made-up budget line?",
        ["Approve (recommended)", "Reduce by half"],
        [],
        "A pretend budget line.",
        "",
    ),
]

LONG_COMMAND = "\n".join(
    f"echo 'step {i:02d}: example batch {i}' && echo ./run-step {i}"
    for i in range(1, 61)
)
assert 2900 <= len(LONG_COMMAND) <= 3300, len(LONG_COMMAND)

COMMANDS = [
    (
        "Run the nightly cleanup script",
        "other",
        "/srv/example/project",
        "echo ./scripts/cleanup.sh --dry-run=false --keep 7",
        "Frees space used by old demo builds.",
    ),
    (
        "Rebuild the sample index",
        "other",
        "/srv/example/project",
        "echo make index && echo make check-index",
        "The index is out of date after the fake import.",
    ),
    (
        "Run the 60-step example batch",
        "other",
        "/srv/example/project/batch",
        LONG_COMMAND,
        "A long command for the layout test.",
    ),
    (
        "Comment on the sample issue",
        "github-write",
        "/srv/example/project",
        "echo gh issue comment 1 --body 'A made-up note'",
        "Posts a note on the invented issue.",
    ),
    (
        "Tidy the example cache",
        "other",
        "/srv/example/cache",
        "echo du -sh . && echo rm -f ./tmp-*.bin",
        "Old cache files from the made-up job.",
    ),
    (
        "Push the sample branch",
        "push",
        "/srv/example/project",
        "echo git push origin demo/sample-branch",
        "Publishes the invented branch.",
    ),
    (
        "Refresh the demo API key",
        "credential",
        "/srv/example/keys",
        "echo ./rotate-demo-key --service sample",
        "Rotates a key that does not exist.",
    ),
    (
        "Move the arm to the sample pose",
        "robot",
        "/srv/example/robot",
        "echo ./move --pose sample-home --speed 0.1",
        "A pretend robot motion.",
    ),
]

GATES = [
    (
        "Push the docs fix",
        "push",
        "/srv/example/docs",
        "echo git push origin docs/fix-typo",
    ),
    (
        "Push the sample tests",
        "push",
        "/srv/example/project",
        "echo git push origin test/sample",
    ),
    (
        "Push the example release tag",
        "push",
        "/srv/example/project",
        "echo git push origin v0.0.1-demo",
    ),
    (
        "Open the sample pull request",
        "github-write",
        "/srv/example/project",
        "echo gh pr create --title 'Sample change' --body 'Made up'",
    ),
]

SETTLED_STATUSES = ["answered", "done", "failed", "rejected", "closed", "approved"]


def question(n: int, minute: int, spec, status: str = "open") -> dict:
    title, options, links, body, origin = spec
    return {
        "id": f"u{n}",
        "kind": "question",
        "status": status,
        "title": title,
        "body": body,
        "options": options,
        "links": links,
        "why": None,
        "cwd": None,
        "command": None,
        "risk": None,
        "sha256": None,
        "created": stamp(minute),
        "for": origin or None,
    }


def command(n: int, minute: int, spec, status: str = "open") -> dict:
    title, risk, cwd, cmd, why = spec
    return {
        "id": f"u{n}",
        "kind": "command",
        "status": status,
        "title": title,
        "body": "",
        "options": None,
        "links": [],
        "why": why,
        "cwd": cwd,
        "command": cmd,
        "risk": risk,
        "sha256": sha(cwd, cmd, risk),
        "created": stamp(minute),
        "for": None,
    }


def gate(n: int, minute: int, spec, status: str = "open") -> dict:
    title, risk, cwd, cmd = spec
    return {
        "id": f"g{n}",
        "kind": "gate",
        "status": status,
        "title": title,
        "body": "",
        "options": None,
        "links": [],
        "why": "A made-up gate.",
        "cwd": cwd,
        "command": cmd,
        "risk": risk,
        "sha256": sha(cwd, cmd, risk),
        "created": None,  # the live queue sends null for every gate
        "for": {"lane": "x"} if n == 2 else None,
    }


def settled(start: int) -> list[dict]:
    out = []
    for k in range(60):
        status = SETTLED_STATUSES[k % len(SETTLED_STATUSES)]
        if k % 3 == 0:
            card = command(start + k, 60 + k, COMMANDS[k % len(COMMANDS)], status)
        else:
            card = question(start + k, 60 + k, QUESTIONS[k % len(QUESTIONS)], status)
        card["title"] = "Settled: " + card["title"]
        out.append(card)
    return out


def write(name: str, items: list[dict], gates: list[dict]) -> None:
    random.shuffle(items)
    (OUT / name).write_text(
        json.dumps({"items": items, "gates": gates}, ensure_ascii=False, indent=1)
    )


def main() -> None:
    open_items = []
    n = 1000
    minute = 7 * 60
    order = list(range(len(QUESTIONS))) + [f"c{i}" for i in range(len(COMMANDS))]
    random.shuffle(order)
    for entry in order:
        n += 1
        minute += random.randint(3, 20)
        if isinstance(entry, int):
            open_items.append(question(n, minute, QUESTIONS[entry]))
        else:
            open_items.append(command(n, minute, COMMANDS[int(entry[1:])]))
    # A second robot card, newest, added after the others so their ids and
    # stamps stay as they were.
    robot2 = (
        "Park the arm at the sample rest pose",
        "robot",
        "/srv/example/robot",
        "echo ./move --pose sample-rest --speed 0.1",
        "Another pretend robot motion.",
    )
    open_items.append(command(1031, 12 * 60, robot2))
    gates = [gate(i + 1, 8 * 60 + 40 * i, spec) for i, spec in enumerate(GATES)]
    write("fixture.json", open_items + settled(2000), gates)
    write("fixture_empty.json", settled(2000), [])
    few = [
        question(3001, 17 * 60, QUESTIONS[0]),
        question(3002, 17 * 60 + 9, QUESTIONS[3]),
        command(3003, 17 * 60 + 30, COMMANDS[0]),
    ]
    write("fixture_few.json", few + settled(2000)[:6], [gate(9, 18 * 60, GATES[0])])
    write("fixture_one.json", [question(4001, 18 * 60, QUESTIONS[0])], [])

    # Runs, timed from now.
    big = "\n".join(
        f"line {i:04d}: example output from the made-up batch step {i}"
        for i in range(520)
    )
    hostile = (
        "\x1b[31mred\x1b[0m and \x1b[1mbold\x1b[22m escapes\n<b>not bold</b> &amp; <i>not italic</i>\n"
        + "A" * 5000
        + "\nreplacement \ufffd\ufffd, nul \x00, bell \x07, tab\there\n"
    )
    ended = [
        (5002, "done", 600, 0, "Removed 3 old demo builds\nFreed 120 MB\n"),
        (5003, "done", 1200, 0, big),
        (5004, "done", 1800, 0, ""),
        (5005, "failed", 2400, 2, "make: *** [index] Error 2\n"),
        (5006, "failed", 3000, None, "[hq] cwd /srv/example/gone: no such directory"),
        (5007, "failed", 3600, -9, "step 1 of 3\nstep 2 of 3\n[hq] killed after 600 s"),
        (5008, "failed", 4200, 1, hostile),
    ] + [
        (5010 + k, "done", 7200 + 3600 * k, 0, f"example step {k} finished\n")
        for k in range(16)
    ]
    ended.append((5099, "done", 25 * 3600, 0, "too old to show\n"))
    runs = [ran(5001, COMMANDS[0], "approved", 120)]
    runs += [
        ran(n, COMMANDS[n % 7], status, ago + 30, ago, rc, out)
        for n, status, ago, rc, out in ended
    ]
    old_gate = gate(9, 0, GATES[2], "done")
    old_gate.update(
        approved=iso(5430), result={"rc": 0, "output": "pushed\n", "at": iso(5400)}
    )
    few_open = [
        question(6001, 17 * 60, QUESTIONS[0]),
        command(6002, 17 * 60 + 5, COMMANDS[0]),
        command(6003, 17 * 60 + 9, COMMANDS[1]),
        command(6004, 17 * 60 + 14, COMMANDS[7]),
    ]
    write("fixture_runs.json", few_open + runs + settled(2000)[:6], [old_gate])
    idle = [
        ran(7001, COMMANDS[4], "approved", 60),
        ran(7002, COMMANDS[0], "done", 330, 300, 0, "ok\n"),
        ran(7003, COMMANDS[1], "failed", 930, 900, 1, "error: example index missing\n"),
        ran(7004, COMMANDS[5], "done", 1530, 1500, 0, "pushed\n"),
    ]
    write("fixture_idle.json", idle + settled(2000)[:6], [])
    write("fixture_last.json", [command(8001, 17 * 60, COMMANDS[0])] + idle, [])

    # Sessions and plan usage, timed from now: one session in each display
    # state, seven on r2d2 (with fixture_few's cards) and two on pneuma; none;
    # and sixty. Their answers go to answers/, as hq's Stop hook writes them.
    m = 60
    write_sessions(
        "fixture_sessions.json",
        few,
        [gate(9, 18 * 60, GATES[0])],
        [
            session(
                1,
                "sample-super",
                "super",
                "prompt",
                2 * 3600,
                182000,
                4 * m,
                "permission prompt",
                None,
                (6 * m, SAMPLE_ANSWER, False),
            ),
            session(
                2,
                "demo-lane-b",
                "lane",
                "input",
                3 * 3600,
                96000,
                12 * m,
                "input needed",
                "Which colour should the sample plot use?",
            ),
            session(3, "lorem-lane", "lane", "limited", 30 * m, 74000, 2 * m),
            session(4, "amet-lane", "lane", "failed", 80 * m, None, 15 * m),
            session(5, "dolor-sub", "sub", "working", 3600, 121000),
            session(
                6,
                "ipsum-lane",
                "lane",
                "idle",
                2 * 3600,
                74000,
                answer=(2 * 3600, BIG_ANSWER, True),
            ),
            session(
                7,
                "sit-lane",
                "",
                "done",
                5 * 3600,
                88000,
                answer=(3 * 3600, MARKUP_ANSWER, False),
            ),
        ],
        [
            account("default", (41.2, 2 * 3600), (63.0, 3 * 86400), 100),
            account("work", (91.4, 3600), (22.0, 5 * 86400), 100),
        ],
    )
    write_sessions(
        "fixture_sessions_pneuma.json",
        [],
        [],
        [
            session(8, "consectetur-local", "lane", "stale", 4 * 3600, 50000, 20 * m),
            session(
                9,
                "adipiscing-local",
                "",
                "stopped",
                9 * 3600,
                None,
                answer=(8 * 3600, "Short sample answer\nIt has two lines.", False),
            ),
        ],
        [
            account(
                "default", (70.0, -10 * m), (30.0, 4 * 86400), 50 * m, "login expired"
            ),
            {
                "account": "spare",
                "fiveHour": None,
                "sevenDay": None,
                "at": None,
                "error": "offline",
            },
        ],
    )
    write_sessions(
        "fixture_sessions_none.json",
        [],
        [],
        [],
        [account("default", (12.0, 3 * 3600), (5.0, 6 * 86400), 100)],
    )
    states = [
        "prompt",
        "input",
        "limited",
        "failed",
        "stale",
        "working",
        "idle",
        "done",
        "stopped",
    ]
    write_sessions(
        "fixture_sessions60.json",
        [],
        [],
        [
            session(
                100 + k,
                f"sample-{k:02d}",
                ["super", "sub", "lane", ""][k % 4],
                states[k % 9],
                (k + 1) * 300,
                1000 * k,
                (k + 1) * 60 if k % 9 < 5 else None,
            )
            for k in range(60)
        ],
        [account("default", (12.0, 3 * 3600), (5.0, 6 * 86400), 100)],
    )
    # Sessions with the message fields: one answered 2 minutes ago (warm), one
    # 3 hours ago (cold), one never answered, a terminal one, two at the usage
    # limit (one with its reset time), and one on pneuma.
    write_sessions(
        "fixture_send.json",
        few,
        [],
        [
            fields(
                session(
                    201,
                    "sample-warm",
                    "lane",
                    "idle",
                    3 * 3600,
                    96000,
                    answer=(2 * m, "Warm sample answer\nIt has two lines.", False),
                ),
                cold=0.96,
            ),
            fields(
                session(
                    202,
                    "sample-cold",
                    "lane",
                    "idle",
                    6 * 3600,
                    96000,
                    answer=(3 * 3600, BIG_ANSWER, True),
                ),
                cold=0.96,
            ),
            fields(session(203, "sample-new", "sub", "working", 20 * m, None)),
            fields(
                session(
                    204,
                    "sample-term",
                    "super",
                    "idle",
                    5 * 3600,
                    182000,
                    answer=(30 * m, "Terminal sample answer", False),
                ),
                terminal=True,
            ),
            fields(
                session(205, "sample-wait", "lane", "limited", 2 * 3600, 74000, 25 * m),
                until=-2 * 3600,
            ),
            fields(
                session(206, "sample-limit", "lane", "limited", 2 * 3600, 71000, 30 * m)
            ),
        ],
        [account("default", (100.0, 2 * 3600), (63.0, 3 * 86400), 100)],
    )
    # The same and one session whose answer is markdown, for the window's reader.
    md = json.loads((OUT / "fixture_send.json").read_text())
    md["sessions"].append(
        fields(
            session(
                208,
                "sample-md",
                "lane",
                "idle",
                3600,
                40000,
                answer=(10 * m, MD_ANSWER, False),
            )
        )
    )
    (OUT / "fixture_md.json").write_text(json.dumps(md, ensure_ascii=False, indent=1))
    write_sessions(
        "fixture_send_pneuma.json",
        [],
        [],
        [
            fields(
                session(
                    207,
                    "sample-local",
                    "lane",
                    "idle",
                    3600,
                    50000,
                    answer=(5 * m, "Local sample answer", False),
                ),
                cold=0.5,
            )
        ],
        [],
    )


def fields(row: dict, terminal=False, cold=None, until=None) -> dict:
    """A session row with the fields a dashboard that takes messages adds; until is seconds ago."""
    return row | {
        "terminal": terminal,
        "coldUsd": cold,
        "waitUntil": None if until is None else iso(until),
    }


def iso(ago_s: float) -> str:
    then = datetime.datetime.now().astimezone() - datetime.timedelta(seconds=ago_s)
    return then.isoformat(timespec="microseconds")


def ran(
    n: int,
    spec,
    status: str,
    approved_ago: float,
    ended_ago: float = 0,
    rc=0,
    output: str = "",
) -> dict:
    card = command(n, 9 * 60, spec, status)
    card["approved"] = iso(approved_ago)
    if status != "approved":
        card["result"] = {"rc": rc, "output": output, "at": iso(ended_ago)}
    return card


SAMPLE_ANSWER = "Sample answer title\n\n" + "\n".join(
    f"{i:02d}. {LOREM.strip()}" for i in range(1, 15)
)
# 64 KiB, as hq's Stop hook cuts a longer answer.
BIG_ANSWER = (
    "Long sample answer\n"
    + "".join(f"line {i:04d}: {LOREM.strip()}\n" for i in range(1, 2000))
)[:65536]
# Markup that must show as typed: a fetched image would reach the fake's log.
MARKUP_ANSWER = (
    "Markup sample\n"
    '<img src="http://127.0.0.1:18765/canary-img.png"> <b>not bold</b> &amp; <i>not italic</i>\n'
    "![sample image](http://127.0.0.1:18765/canary-md.png)\n"
    "# not a heading\n"
)
# Markdown with every way to a request or a hidden target: the canaries
# would reach a fake's log, the links show where they go.
MD_ANSWER = (
    "# Heading one\n\n"
    "A bare link: https://example.org/path?q=1&r=2 here.\n"
    "A titled link: [click me](https://example.net/canary-link)\n"
    "A port: [local](http://127.0.0.1:18765/canary-link)\n"
    "An address ends a sentence: https://example.com/end.\n"
    "An e-mail: someone@example.org, a site: www.example.org\n\n"
    "Some **bold**, *italic* and `code` text.\n\n"
    "- item one\n- item two\n\n"
    "| a | b |\n|---|---|\n| https://example.com/cell | 2 |\n\n"
    "An inline image: ![inline](http://127.0.0.1:18765/canary-inline.png)\n"
    "A reference image: ![ref][pic]\n\n"
    "[pic]: http://127.0.0.1:18766/canary-ref.png\n\n"
    'An HTML image: <img src="http://127.0.0.1:18766/canary-html.png">\n'
    '<span style="background-image:url(http://127.0.0.1:18765/canary-css.png)">styled</span>\n'
    "<b>not bold</b> &amp; &copy; <script>alert(1)</script>\n"
    "<!-- a comment -->\n\n"
    "Reversed: \u202egnp.https://example.org/x\n"
)


def session(
    n: int,
    name: str,
    role: str,
    state: str,
    started_ago: float,
    context,
    since_ago=None,
    waiting=None,
    ask=None,
    answer=None,
) -> dict:
    """A row of /api/widget's sessions; answer, (ago, text, cut), is also written to answers/."""
    key = f"00000000-0000-4000-8000-{n:012x}"
    row = {
        "key": key,
        "id": f"{n:08x}",
        "name": name,
        "role": role,
        "state": state,
        "waitingFor": waiting,
        "ask": ask,
        "since": None if since_ago is None else iso(since_ago),
        "started": iso(started_ago),
        "context": context,
        "answer": None,
    }
    if answer is not None:
        ago, text, cut = answer
        at = iso(ago)
        row["answer"] = {
            "at": at,
            "title": text.split("\n")[0][:80],
            "bytes": len(text.encode()),
        }
        (OUT / "answers").mkdir(exist_ok=True)
        (OUT / "answers" / f"{key}.json").write_text(
            json.dumps({"at": at, "text": text, "cut": cut, "context": context})
        )
    return row


def account(name: str, five, seven, ago: float, error=None) -> dict:
    """One account's plan usage: five and seven are (used %, seconds to the reset)."""
    return {
        "account": name,
        "fiveHour": {"used": five[0], "resetsAt": iso(-five[1])},
        "sevenDay": {"used": seven[0], "resetsAt": iso(-seven[1])},
        "at": iso(ago),
        "error": error,
    }


def write_sessions(
    name: str, items: list, gates: list, sessions: list, quota: list
) -> None:
    (OUT / name).write_text(
        json.dumps(
            {
                "items": items,
                "gates": gates,
                "sessions": sessions,
                "sessionsError": None,
                "quota": quota,
            },
            ensure_ascii=False,
            indent=1,
        )
    )


main()

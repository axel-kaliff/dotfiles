"""Load a fixture (fixtures/*.json, {"items": [cards with ids]}) into a server.

  fixture.py store <fixture> <queue store dir>  the cards as hq's store files, <id>.json, replacing those there
  fixture.py fake <fixture> <file>              the fixture as fake_queue.py loads it, with its
                                                sessions, sessionsError and quota if it has them
A string "now-<n>s" becomes the time n seconds ago, as hq writes times.
"""

import datetime
import json
import os
import pathlib
import re
import sys
import tempfile

NOW = datetime.datetime.now(tz=datetime.UTC)
AGO = re.compile(r"now-([0-9]+)s")
CARD = re.compile(r"[ug][0-9]{1,9}\.json")


def resolve(value: object) -> object:
    match value:
        case str(text) if match := AGO.fullmatch(text):
            then = NOW - datetime.timedelta(seconds=int(match[1]))
            return then.isoformat().replace("+00:00", "Z")
        case dict(mapping):
            return {key: resolve(item) for key, item in mapping.items()}
        case list(items):
            return [resolve(item) for item in items]
        case _:
            return value


def write(path: pathlib.Path, value: object) -> None:
    """Write whole or not at all, owner-only, as hq's store requires."""
    descriptor, name = tempfile.mkstemp(dir=path.parent, prefix=".")
    with os.fdopen(descriptor, "w", encoding="utf-8") as output:
        json.dump(value, output, ensure_ascii=False)
    os.replace(name, path)


def main() -> None:
    mode, fixture, target = (
        sys.argv[1],
        pathlib.Path(sys.argv[2]),
        pathlib.Path(sys.argv[3]),
    )
    data = json.loads(fixture.read_text())
    if mode == "fake":
        write(
            target, {key: resolve(value) for key, value in data.items()} | {"gates": []}
        )
        return
    items = resolve(data["items"])
    for old in target.iterdir():
        if CARD.fullmatch(old.name):
            old.unlink()
    for item in items:
        write(target / f"{item.pop('id')}.json", item)


main()

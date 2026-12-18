# Tests

Run a request suite from anywhere: `bash tests/hosts.sh` (also `headers.sh`, `dry.sh`, `contract.sh`,
`sessions.sh`, `send.sh`, `ask.sh`, `notify.sh`, `private.sh`, `qml.sh`); each exits 1 on any FAIL. Notices go to a
`omarchy-notification-send` stub, never the desktop. `ask.sh` needs `strace`.

Needs hq installed at `~/.local/bin/hq` (each suite starts its own `hq dash serve` on a temp
state dir), `python3`, `curl`, `jq`, for `hosts.sh` `unshare` with user namespaces, and for
`qml.sh` `quickshell` and `Xvfb` (it runs `Queue.qml` headless, with its runtime dir under
`TMPDIR`, which must be short enough for quickshell's IPC socket path).

Polls, answers, messages and asks go to the fake (`fake_queue.py`), since the installed hq may not serve
`/api/widget`, `/api/answer`, `/api/send` and `/api/ask` yet; `contract.sh` compares the fake with it on each
route the installed hq serves and prints a SKIP line for the others.

## Panel tests (`ui/`)

Run from inside a Hyprland desktop session: `bash tests/ui/run.sh rest accept runs twohost store sendq
review rows strip theme dry link tabs sessions reader hint message asks stale twoview` (or `shots`). `THEME=eva` for the eva look,
`UI_OUT=<dir>` to keep logs and screenshots. It asks the desktop's Hyprland to start a nested
Hyprland on the hidden special workspace `qtest`, so nothing takes focus. Needs `hyprctl`,
`quickshell`, `wtype`, `grim`, `magick`, `jq`, `wayland-scanner`, `cc` and `pkg-config` with
wayland-client, Omarchy's shell in `/usr/share/omarchy/shell`, and ports 18765 and 18766 free for
its two fake servers.

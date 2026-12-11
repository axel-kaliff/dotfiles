# Tests

Run a request suite from anywhere: `bash tests/hosts.sh` (also `headers.sh`, `dry.sh`, `contract.sh`);
each exits 1 on any FAIL.

Needs hq installed at `~/.local/bin/hq` (each suite starts its own `hq dash serve` on a temp
state dir), `python3`, `curl`, `jq`, and for `hosts.sh` `unshare` with user namespaces.

## Panel tests (`ui/`)

Run from inside a Hyprland desktop session: `bash tests/ui/run.sh rest accept runs twohost sendq
review rows strip theme dry` (or `shots`). `THEME=eva` for the eva look, `UI_OUT=<dir>` to keep
logs and screenshots. It asks the desktop's Hyprland to start a nested Hyprland on the hidden
special workspace `qtest`, so nothing takes focus. Needs `hyprctl`, `quickshell`, `wtype`, `grim`,
`magick`, `jq`, `wayland-scanner`, `cc` and `pkg-config` with wayland-client, Omarchy's shell in
`/usr/share/omarchy/shell`, and ports 18765 and 18766 free for its two fake servers.

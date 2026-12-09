---
name: zellij
description: Use when running inside a zellij pane ($ZELLIJ is set) and a command would block your shell or the user should see it — dev servers, training runs, test watchers, long builds — or when you need to read another pane's output, answer a running program, or ask the user a question in a popup.
---

# zellij as a workbench

Check `[ -n "$ZELLIJ" ]` first; if unset, you are not in zellij, use your normal shell. `$ZELLIJ_PANE_ID` is your own pane number, `$ZELLIJ_SESSION_NAME` your session. Prefix any command with `zellij --session <name>` to target another session; it needs a pane id of its own (`--no-focus` fails outside a pane).

## Rules

- Open helper panes with `--no-focus`; never steal the user's focus.
- Close only panes you opened (ids you captured). Never write to, or close, any other pane unless the user asked.
- One writer per pane: do not send keys to a pane from two commands at once.
- Keep every id you create (`terminal_N`); a finished pane stays on screen ("held") until you close it.

## Start a command, get its pane id

```sh
ID=$(zellij run --no-focus --name devserver --cwd "$PWD" -- npm run dev)   # prints terminal_N
ID=$(zellij run --no-focus --floating -- pytest -x)                          # floating
ID=$(zellij action new-pane --no-focus --name build -- make -j8)             # same, other entry point
```

## Wait for a command and get its exit status

`--block-until-exit` returns when the command exits, with the command's exit code as its own; it prints no pane id.

```sh
zellij run --no-focus --block-until-exit -- make test; echo "exit=$?"
```

- `--block-until-exit-success` returns only on exit 0 (or when the pane is closed): a failure leaves it hanging.
- `--block-until-exit-failure` is the mirror image.
- `--blocking` waits until the pane is closed, not merely exited: avoid it.

To keep the id (for output afterwards), run without a blocking flag and poll:

```sh
until zellij action list-panes --json | python3 -c 'import sys,json; p=[p for p in json.load(sys.stdin) if p["id"]==int(sys.argv[1]) and not p["is_plugin"]][0]; sys.exit(0 if p["exited"] else 1)' "${ID#terminal_}"; do sleep 1; done
zellij action list-panes --json   # pane fields: id, title, exited, exit_status, command_state.last.exit_code, attention.status
```

## Read output

```sh
zellij action dump-screen --pane-id "$ID"          # visible screen to stdout
zellij action dump-screen --pane-id "$ID" --full   # with scrollback
```

## Follow a pane

Needs a client attached (the user's open terminal); a detached session renders nothing.

```sh
zellij subscribe --pane-id "$ID" --format json --scrollback 50   # one JSON line per update: {"event":"pane_update","is_initial":..,"viewport":[...]}
zellij events --type pane_exited --pane-id "$ID"                  # JSON line when it exits: {"event":"pane_exited","exit_status":N}
```

Both run until killed: wrap in `timeout 60`, or run in the background and read the file.

## Send input to a pane you opened

```sh
zellij action write-chars --pane-id "$ID" 'echo hi'   # types text, no Enter
zellij action send-keys --pane-id "$ID" Enter          # also "Ctrl c", "Esc", "F1"
zellij action paste --pane-id "$ID" "$TEXT"            # bracketed paste, for multi-line text
```

## Ask the user

Pops up over your pane and prints the answer. Always pass `--timeout`.

```sh
zellij prompt confirm "Force push?" --yes Push --no Cancel --timeout 60s
zellij prompt choose main dev --timeout 60s             # chosen item on stdout
zellij prompt input "Commit message" --required --timeout 60s
```

Exit codes: 0 answered, 1 cancelled or closed, 2 error, 124 timed out. `--default X` makes a timeout answer X instead of 124. `--json` prints `{"result":...}`.

## Clean up

```sh
zellij action close-pane --pane-id "$ID"
```

"""The queue recovery watcher and window against a real nested Hyprland.

Run with the system python, which has gi for the window:
    QUEUE_RECOVER_TEST_PARENT=<signature of a Hyprland to nest in> PYTHONPATH=scripts/queue-recover \
        /usr/bin/python3 -B -m unittest discover -s scripts/queue-recover/tests

Each test starts its own Hyprland as a window of the parent, on the parent's hidden special workspace rcq, with its
own HOME and config and HYPRLAND_NO_SD_VARS=1, so it never writes the user manager's environment. Real: Hyprland,
hyprctl, the hq CLI and the dashboard server (from hq's checkout) on a test store and token, the window,
omarchy-shell, quickshell and systemd's main pid of a unit. Double: `systemctl --user show-environment`, which names
the nested Hyprland as the desktop.
"""

import json
import os
import secrets
import shlex
import subprocess
import sys
import tempfile
import time
import unittest
from collections.abc import Callable
from pathlib import Path
from threading import Thread
from unittest import mock

import queue_recover

PARENT = os.environ.get("QUEUE_RECOVER_TEST_PARENT", "")
HQ = Path.home() / ".local/share/r1-harness/hq"
CONFIG = """\
hl.config({
  xwayland = { enabled = false },
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
  ecosystem = { no_update_news = true, no_donation_nag = true },
  general = { gaps_out = 37 },
})
hl.monitor({ output = "", mode = "1920x1080@60", position = "auto", scale = 1 })
"""
SHELL = """\
import Quickshell
import Quickshell.Io

ShellRoot {
    IpcHandler {
        target: "shell"
        function ping(): string { return "pong" }
    }
}
"""


def hyprctl(*args: str) -> str:
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=10, check=True).stdout


def instances() -> list[dict[str, str | int]]:
    return json.loads(hyprctl("instances", "-j"))


def wait_for(what: str, check: Callable[[], bool], seconds: float = 30) -> None:
    deadline = time.monotonic() + seconds
    while not check():
        if time.monotonic() > deadline:
            raise AssertionError(f"waited {seconds} s for {what}")
        time.sleep(0.2)


def titles(sig: str) -> list[str]:
    return [client["title"] for client in json.loads(hyprctl("-i", sig, "-j", "clients"))]


def listed() -> list[dict[str, str]]:
    """Return the test store's cards, through the real hq CLI."""
    out = subprocess.run(["hq", "q", "list"], capture_output=True, text=True, timeout=30, check=True).stdout
    return [json.loads(line) for line in out.splitlines()]


def open_titles() -> list[str]:
    return [row["title"] for row in listed() if row["status"] == "open"]


class Recovery(unittest.TestCase):
    """A nested Hyprland named as the desktop, a dashboard on a test store and token, a watcher."""

    safe = False

    def setUp(self) -> None:
        if not PARENT:
            self.skipTest("QUEUE_RECOVER_TEST_PARENT names no Hyprland to nest in")
        self.watcher = queue_recover.Watcher()
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="queue-recover-")))
        self.sig, self.pid, self.wl = self.nest()
        self.omarchy = self.root / "omarchy"
        (self.omarchy / "shell").mkdir(parents=True)
        (self.omarchy / "shell/shell.qml").write_text(SHELL)
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        manager = f"HYPRLAND_INSTANCE_SIGNATURE={self.sig}\nOMARCHY_PATH={self.omarchy}\n"
        (bin_dir / "systemctl").write_text(
            '#!/bin/sh\ncase "$*" in\n'
            f'"--user show-environment") printf %s {shlex.quote(manager)} ;;\n'
            '"--user show --property=MainPID --value "*) exec /usr/bin/systemctl "$@" ;;\n'
            "*) exit 1 ;;\nesac\n"
        )
        (bin_dir / "systemctl").chmod(0o755)
        self.token = secrets.token_urlsafe(32)
        state = self.root / "state/hq-dash"
        state.mkdir(parents=True, mode=0o700)
        (state / "token").write_text(self.token + "\n")
        (state / "token").chmod(0o600)
        port = self.dashboard(state / "queue")
        self.enterContext(
            mock.patch.dict(
                os.environ,
                {
                    "PATH": f"{bin_dir}:{os.environ['PATH']}",
                    "XDG_STATE_HOME": str(self.root / "state"),
                    "XDG_CONFIG_HOME": str(self.root / "home/.config"),
                    "XDG_CACHE_HOME": str(self.root / "cache"),
                    "XDG_DATA_HOME": str(self.root / "data"),
                    "QUEUE_RECOVER_PORT": str(port),
                },
            )
        )

    def nest(self) -> tuple[str, int, str]:
        """Start a nested Hyprland on the parent's hidden workspace; it ends at cleanup or in 300 s."""
        home = self.root / "home"
        (home / ".config/hypr").mkdir(parents=True)
        (home / ".config/hypr/hyprland.lua").write_text(CONFIG)
        before = {instance["instance"] for instance in instances()}
        names = {
            "HOME": home,
            "XDG_CONFIG_HOME": home / ".config",
            "XDG_CACHE_HOME": self.root / "nest-cache",
            "XDG_STATE_HOME": self.root / "nest-state",
        }
        command = " ".join(
            [
                "env -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u HYPRLAND_CMD",
                *(f"{name}={shlex.quote(str(value))}" for name, value in names.items()),
                "HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 timeout 300 Hyprland",
                "--safe-mode" if self.safe else "",
                f">{shlex.quote(str(self.root / 'hypr.log'))} 2>&1 </dev/null",
            ]
        )
        place = '{ workspace = "special:rcq silent" }'
        hyprctl("-i", PARENT, "eval", f"hl.dispatch(hl.dsp.exec_cmd({json.dumps(command)}, {place}))")
        found: list[dict[str, str | int]] = []

        def started() -> bool:
            found[:] = [
                instance
                for instance in instances()
                if instance["instance"] not in before
                and f"HOME={home}".encode() in Path(f"/proc/{instance['pid']}/environ").read_bytes().split(b"\0")
            ]
            return bool(found)

        wait_for("the nested Hyprland", started)
        sig, pid, wl = str(found[0]["instance"]), int(found[0]["pid"]), str(found[0]["wl_socket"])
        self.addCleanup(self.window_ends)  # after the nested Hyprland exits: cleanups run last first
        self.addCleanup(self.unnest, sig, pid)
        hyprctl("-i", sig, "output", "create", "headless", "RA")
        return sig, pid, wl

    def unnest(self, sig: str, pid: int) -> None:
        if Path(f"/proc/{pid}").exists():
            hyprctl("-i", sig, "dispatch", "hl.dsp.exit()")
        wait_for("the nested Hyprland to exit", lambda: not Path(f"/proc/{pid}").exists())

    def dashboard(self, store: Path) -> int:
        """Serve hq's real /queue page and API from its checkout, on the test store and token."""
        sys.path.insert(0, str(HQ))
        from hq.dash.collect import Collector
        from hq.dash.server import make_server

        collector = Collector(None, None)
        server = make_server(0, collector, self.token, store)
        thread = Thread(target=server.serve_forever)
        thread.start()
        self.addCleanup(collector.close)
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join, 5)
        self.addCleanup(server.shutdown)
        return server.server_port

    def window_ends(self) -> None:
        """The window ends with its display."""
        if self.watcher.window:
            self.watcher.window.wait(timeout=20)

    def wait_signed_in(self, count: int) -> None:
        title = f"Queue recovery · hq · Your queue ({count})"
        wait_for(f"a window titled {title}", lambda: title in titles(self.sig), 60)


class SafeMode(Recovery):
    safe = True

    def test_safe_mode_opens_the_window_signed_in_and_stages_three_cards(self) -> None:
        self.watcher.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: load my desktop config on {self.wl}",
                f"Recovery: end the graphical session on {self.wl}",
            ],
        )
        self.wait_signed_in(3)
        window = self.watcher.window
        self.watcher.tick()
        self.assertEqual(len(listed()), 3)
        self.assertIs(self.watcher.window, window)

    def test_load_card_loads_the_config_and_the_watcher_closes_that_card(self) -> None:
        self.watcher.tick()
        load = next(row for row in listed() if row["title"].startswith("Recovery: load"))
        self.assertEqual(len(json.loads(hyprctl("-i", self.sig, "-j", "binds"))), 48)
        subprocess.run(["bash", "-c", load["command"]], cwd=load["cwd"], timeout=30, check=True)
        option = json.loads(hyprctl("-i", self.sig, "-j", "getoption", "autogenerated"))
        self.assertEqual(option["int"], 0)
        self.assertEqual(json.loads(hyprctl("-i", self.sig, "-j", "binds")), [])
        gaps = json.loads(hyprctl("-i", self.sig, "-j", "getoption", "general:gaps_out"))
        self.assertIn("37", json.dumps(gaps))
        self.watcher.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: end the graphical session on {self.wl}",
            ],
        )
        closed = next(row for row in listed() if row["id"] == load["id"])
        self.assertEqual(closed["status"], "closed")

    def test_token_is_in_no_command_line_environment_or_written_file(self) -> None:
        self.watcher.tick()
        self.wait_signed_in(3)
        token = self.token.encode()
        leaks = []
        for proc in Path("/proc").iterdir():
            for part in ("cmdline", "environ"):
                try:
                    if token in (proc / part).read_bytes():
                        leaks.append(f"{proc}/{part}")
                except (FileNotFoundError, ProcessLookupError, PermissionError, NotADirectoryError):
                    continue  # not a process, gone, or another user's
        token_file = self.root / "state/hq-dash/token"
        for path in self.root.rglob("*"):
            written = path.is_file() and not path.is_symlink() and path != token_file
            if written and token in path.read_bytes():
                leaks.append(str(path))
        self.assertEqual(leaks, [])


class Shell(Recovery):
    def test_dead_shell_opens_the_window_after_the_grace_with_two_cards(self) -> None:
        self.enterContext(mock.patch.object(queue_recover, "GRACE_S", 2))
        self.watcher.tick()
        self.assertEqual(listed(), [])
        self.assertIsNone(self.watcher.window)
        time.sleep(2.2)
        self.watcher.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: end the graphical session on {self.wl}",
            ],
        )
        self.wait_signed_in(2)

    def test_answering_shell_opens_nothing(self) -> None:
        log = self.enterContext((self.root / "qs.log").open("w"))
        shell = subprocess.Popen(
            ["timeout", "120", "qs", "-p", str(self.omarchy / "shell")],
            env={**os.environ, "WAYLAND_DISPLAY": self.wl, "QT_QPA_PLATFORM": "wayland"},
            stdin=subprocess.DEVNULL,
            stdout=log,
            stderr=subprocess.STDOUT,
        )
        ping = ["omarchy-shell", "shell", "ping"]
        names = {**os.environ, "OMARCHY_PATH": str(self.omarchy), "WAYLAND_DISPLAY": self.wl}

        def answers() -> bool:
            done = subprocess.run(ping, env=names, capture_output=True, timeout=10, check=False)
            return done.returncode == 0

        wait_for("the test shell to answer", answers)
        self.enterContext(mock.patch.object(queue_recover, "GRACE_S", 0))
        self.watcher.tick()
        time.sleep(1)
        self.watcher.tick()
        self.assertEqual(listed(), [])
        self.assertIsNone(self.watcher.window)
        self.unnest(self.sig, self.pid)
        shell.wait(timeout=20)  # the test shell ends with its display


class Cards(Recovery):
    def test_end_card_is_uwsm_stop_in_a_uwsm_unit_and_hyprland_exit_otherwise(self) -> None:
        parent = next(instance for instance in instances() if instance["instance"] == PARENT)
        cgroup = Path(f"/proc/{parent['pid']}/cgroup").read_text()
        self.assertIn("wayland-wm@", cgroup, "the parent must run in a uwsm unit")
        omarchy = str(self.omarchy)
        uwsm = queue_recover.Desktop(PARENT, int(parent["pid"]), str(parent["wl_socket"]), omarchy)
        self.assertEqual(queue_recover.card(uwsm, "end").command, "uwsm stop")
        nested = queue_recover.Desktop(self.sig, self.pid, self.wl, omarchy)
        end = queue_recover.card(nested, "end").command
        self.assertEqual(end, f"hyprctl -i {self.sig} dispatch 'hl.dsp.exit()'")
        subprocess.run(["bash", "-c", end], timeout=30, check=True)
        wait_for("the nested Hyprland to exit", lambda: not Path(f"/proc/{self.pid}").exists())


if __name__ == "__main__":
    unittest.main()

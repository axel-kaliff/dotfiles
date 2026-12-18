"""The queue recovery watcher and window against a real nested Hyprland.

Run with the system python, which has gi for the window:
    QUEUE_RECOVER_TEST_PARENT=<signature of a Hyprland to nest in> PYTHONPATH=scripts/queue-recover \
        /usr/bin/python3 -B -m unittest discover -s scripts/queue-recover/tests

Each test starts its own Hyprland as a window of the parent, on the parent's hidden special workspace rcq, with its
own HOME and config and HYPRLAND_NO_SD_VARS=1, so it never writes the user manager's environment. Real: Hyprland,
hyprctl, the hq CLI, store, card runner and dashboard server (from hq's checkout) on a test store and token, the
window, omarchy-shell, quickshell, systemd's main pid of a unit, and root's listener on 127.0.0.1 (cups) as another
user's port. Double: `systemctl --user show-environment`, which names the nested Hyprland as the desktop.
"""

import contextlib
import json
import os
import secrets
import shlex
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from collections.abc import Callable
from pathlib import Path
from threading import Thread
from typing import TYPE_CHECKING
from unittest import mock

import queue_recover

if TYPE_CHECKING:
    from http.server import ThreadingHTTPServer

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
    return [json.loads(line) for line in out.split("\n") if line]


def open_titles() -> list[str]:
    return [row["title"] for row in listed() if row["status"] == "open"]


def root_port() -> int | None:
    """Return a port root listens on at 127.0.0.1, if any."""
    for line in Path("/proc/net/tcp").read_text().splitlines()[1:]:
        fields = line.split()
        address, port = fields[1].split(":")
        if fields[3] == "0A" and address == "0100007F" and fields[7] == "0":
            return int(port, 16)
    return None


class Recovery(unittest.TestCase):
    """A nested Hyprland named as the desktop, a dashboard on a test store and token, a watcher."""

    safe = False
    more_names = ""  # more lines of the user manager's environment

    def setUp(self) -> None:
        if not PARENT:
            self.skipTest("QUEUE_RECOVER_TEST_PARENT names no Hyprland to nest in")
        self.watcher = queue_recover.Watcher()
        self.watchers = [self.watcher]
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="queue-recover-")))
        self.sig, self.pid, self.wl = self.nest()
        self.omarchy = self.root / "omarchy"
        (self.omarchy / "shell").mkdir(parents=True)
        (self.omarchy / "shell/shell.qml").write_text(SHELL)
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        manager = f"HYPRLAND_INSTANCE_SIGNATURE={self.sig}\nOMARCHY_PATH={self.omarchy}\n{self.more_names}"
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
        self.server = self.dashboard(state / "queue")
        self.enterContext(
            mock.patch.dict(
                os.environ,
                {
                    "PATH": f"{bin_dir}:{os.environ['PATH']}",
                    "XDG_STATE_HOME": str(self.root / "state"),
                    "XDG_CONFIG_HOME": str(self.root / "home/.config"),
                    "XDG_CACHE_HOME": str(self.root / "cache"),
                    "XDG_DATA_HOME": str(self.root / "data"),
                    "QUEUE_RECOVER_PORT": str(self.server.server_port),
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

    def dashboard(self, store: Path, port: int = 0) -> "ThreadingHTTPServer":
        """Serve hq's real /queue page and API from its checkout, on the test store and token."""
        sys.path.insert(0, str(HQ))
        from hq.dash.collect import Collector
        from hq.dash.server import make_server

        collector = Collector(None, None)
        server = make_server(port, collector, self.token, store)
        thread = Thread(target=server.serve_forever)
        thread.start()
        self.addCleanup(collector.close)
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join, 5)
        self.addCleanup(server.shutdown)
        return server

    def window_ends(self) -> None:
        """Each window ends with its display."""
        for watcher in self.watchers:
            if watcher.window:
                watcher.window.wait(timeout=20)

    def wait_signed_in(self, count: int, watcher: queue_recover.Watcher | None = None) -> None:
        """Wait for the watcher's own window to show the queue signed in, with count open cards."""
        window = (watcher or self.watcher).window
        if window is None:
            self.fail("the watcher opened no window")
        pid, title = window.pid, f"Queue recovery · hq · Your queue ({count})"

        def shown() -> bool:
            clients = json.loads(hyprctl("-i", self.sig, "-j", "clients"))
            return any(client["pid"] == pid and client["title"] == title for client in clients)

        wait_for(f"a window titled {title}", shown, 60)

    def window_titles(self) -> list[str]:
        return [title for title in titles(self.sig) if title.startswith("Queue recovery")]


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

    def test_restarted_watcher_takes_over_its_open_cards_and_closes_what_is_no_longer_needed(self) -> None:
        self.watcher.tick()
        self.wait_signed_in(3)
        load = next(row for row in listed() if row["title"].startswith("Recovery: load"))
        subprocess.run(["bash", "-c", load["command"]], cwd=load["cwd"], timeout=30, check=True)
        restarted = queue_recover.Watcher()  # as systemd starts it again after a crash
        self.watchers.append(restarted)
        restarted.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: end the graphical session on {self.wl}",
            ],
        )
        self.assertEqual(len(listed()), 3)
        self.wait_signed_in(2, restarted)

    def test_card_that_ran_is_staged_again_while_needed_and_a_rejected_one_is_not(self) -> None:
        from hq.dash import queue

        (self.root / "home/.config/hypr/hyprland.lua").write_text('error("a broken config")\n')
        self.watcher.tick()
        store = self.root / "state/hq-dash/queue"
        first = {row["title"]: row for row in listed()}
        load = first[f"Recovery: load my desktop config on {self.wl}"]
        end = first[f"Recovery: end the graphical session on {self.wl}"]
        self.assertEqual(queue.reject(store, end["id"])[0], 200)
        self.assertEqual(queue.run(store, load["id"], load["sha256"])[0], 202)

        def ran() -> bool:
            return next(row for row in listed() if row["id"] == load["id"])["status"] != "approved"

        wait_for("the load card to end", ran)
        option = json.loads(hyprctl("-i", self.sig, "-j", "getoption", "autogenerated"))
        self.assertEqual(option["int"], 1)
        self.watcher.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: load my desktop config on {self.wl}",
            ],
        )
        self.assertEqual(len(listed()), 4)

    def test_watcher_reads_a_queue_row_whose_output_holds_a_line_separator(self) -> None:
        from hq.dash import queue

        add = ["hq", "q", "add", "command", "--title", "prints U+2028", "--why", "a test card", "--cwd", str(self.root)]
        add += ["--risk", "other", "--no-dry", "a test card", r"printf '\342\200\250'"]
        card_id = subprocess.run(add, capture_output=True, text=True, timeout=30, check=True).stdout.strip()
        staged = next(row for row in listed() if row["id"] == card_id)
        self.assertEqual(queue.run(self.root / "state/hq-dash/queue", card_id, staged["sha256"])[0], 202)

        def ran() -> bool:
            return next(row for row in listed() if row["id"] == card_id)["status"] == "done"

        wait_for("the card to run", ran)
        self.watcher.tick()
        self.assertEqual(
            open_titles(),
            [
                f"Recovery: restore the bar on {self.wl}",
                f"Recovery: load my desktop config on {self.wl}",
                f"Recovery: end the graphical session on {self.wl}",
            ],
        )

    def test_close_leaves_a_card_the_user_rejected_first(self) -> None:
        from hq.dash import queue

        self.watcher.tick()
        end = next(row for row in listed() if row["title"].startswith("Recovery: end"))
        self.assertEqual(queue.reject(self.root / "state/hq-dash/queue", end["id"])[0], 200)
        queue_recover.close(end["id"])
        self.assertEqual(next(row for row in listed() if row["id"] == end["id"])["status"], "rejected")


class Window(Recovery):
    safe = True

    def test_window_loads_nothing_from_a_port_another_user_listens_on(self) -> None:
        port = root_port()
        if port is None:
            self.skipTest("root listens on no port at 127.0.0.1")
        self.enterContext(mock.patch.dict(os.environ, {"QUEUE_RECOVER_PORT": str(port)}))
        self.watcher.tick()
        wait_for("the window", lambda: self.window_titles() != [])
        time.sleep(5)
        self.assertEqual(self.window_titles(), ["Queue recovery"])

    def test_window_tries_again_after_a_failed_load_and_signs_in_once_the_dashboard_answers(self) -> None:
        listener = socket.create_server(("127.0.0.1", 0))
        port = listener.getsockname()[1]

        def hang_up() -> None:
            with contextlib.suppress(OSError):  # the listener shut down
                while True:
                    listener.accept()[0].close()

        thread = Thread(target=hang_up)
        thread.start()
        self.enterContext(mock.patch.dict(os.environ, {"QUEUE_RECOVER_PORT": str(port)}))
        self.watcher.tick()
        wait_for("the window", lambda: self.window_titles() != [])
        time.sleep(3)
        self.assertNotIn("Queue recovery · hq · Your queue (3)", self.window_titles())
        listener.shutdown(socket.SHUT_RDWR)
        thread.join(5)
        listener.close()
        self.dashboard(self.root / "state/hq-dash/queue", port)
        self.wait_signed_in(3)

    def test_window_leaves_the_page_while_the_dashboard_is_down_and_signs_in_again(self) -> None:
        self.watcher.tick()
        self.wait_signed_in(3)
        self.server.shutdown()
        self.server.server_close()
        wait_for("the window to leave the page", lambda: self.window_titles() == ["Queue recovery"], 10)
        self.dashboard(self.root / "state/hq-dash/queue", self.server.server_port)
        self.wait_signed_in(3)


class ManagerNames(Recovery):
    safe = True
    more_names = "NOTE=a\N{LINE SEPARATOR}b\n"

    def test_watcher_reads_a_manager_name_whose_value_holds_a_line_separator(self) -> None:
        self.watcher.tick()
        self.assertEqual(len(open_titles()), 3)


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

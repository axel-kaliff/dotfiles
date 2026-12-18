"""Queue recovery window (card u106 A): hq's /queue page, signed in, in a small window of its own.

It reads the dashboard token from the file hq dash serve keeps it in and hands it to the page in memory only: a
script WebKit runs before the page's own sets it in the page's sessionStorage, where queue.js reads it. The token is
in no address, argument, environment or file of this window, and the web context is ephemeral. The page sends the
token with every poll, so the window shows it only while this user's own process alone listens on the port, checked
each second, and shows a blank page otherwise; after a failed load it tries again.
"""

import json
import os
from pathlib import Path

import gi

TITLE = "Queue recovery"


def owned(port: int) -> bool:
    """Whether the port has a listener and every listener on it is this user's, so the token reaches no one else."""
    owners = {
        fields[7]
        for table in ("/proc/net/tcp", "/proc/net/tcp6")
        for fields in (line.split() for line in Path(table).read_text().splitlines()[1:])
        if fields[3] == "0A" and int(fields[1].rsplit(":", 1)[1], 16) == port  # 0A: listening
    }
    return owners == {str(os.getuid())}


def main() -> None:
    # Each of these, set in the user manager's environment, would log or expose the page; this window keeps them off.
    for name in ("WEBKIT_DEBUG", "WEBKIT_INSPECTOR_SERVER", "WEBKIT_INSPECTOR_HTTP_SERVER"):
        os.environ.pop(name, None)
    gi.require_version("Gtk", "3.0")
    gi.require_version("WebKit2", "4.1")
    from gi.repository import GLib, Gtk, WebKit2

    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    token = (state / "hq-dash/token").read_text().strip()
    port = int(os.environ.get("QUEUE_RECOVER_PORT", "8766"))
    origin = f"http://127.0.0.1:{port}"
    page = f"{origin}/queue"
    # WebKit's allow-list patterns cannot name a port (webkit.org/b/112476): the script checks the origin itself.
    script = (
        f"if (location.origin === {json.dumps(origin)}) sessionStorage.setItem('hq-dash-token', {json.dumps(token)});"
    )
    contents = WebKit2.UserContentManager()
    contents.add_script(
        WebKit2.UserScript.new(
            script,
            WebKit2.UserContentInjectedFrames.TOP_FRAME,
            WebKit2.UserScriptInjectionTime.START,
            ["http://127.0.0.1/*"],
            None,
        )
    )
    view = WebKit2.WebView(web_context=WebKit2.WebContext.new_ephemeral(), user_content_manager=contents)
    window = Gtk.Window(title=TITLE)
    window.set_default_size(720, 900)

    def titled(*_: object) -> None:
        shown = view.get_title()  # none on the blank page
        window.set_title(f"{TITLE} · {shown}" if shown else TITLE)

    view.connect("notify::title", titled)
    window.add(view)
    window.connect("destroy", Gtk.main_quit)

    def tend() -> bool:
        if not owned(port):
            if view.get_uri() == page:  # hq-dash stopped, or another user holds its port
                view.load_uri("about:blank")
        elif view.get_uri() != page:
            view.load_uri(page)
        return True  # GLib calls it again in 1 s

    def failed(_view: object, _event: object, uri: str, _error: object) -> bool:
        if uri == page:
            view.load_uri("about:blank")  # the next tend() loads the page again
        return True  # no error page

    view.connect("load-failed", failed)
    tend()
    GLib.timeout_add_seconds(1, tend)
    window.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()

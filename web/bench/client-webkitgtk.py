"""Measures the client in WebKitGTK, the web view of astrum on Linux.

usage: client-webkitgtk.py URL MAP.xy TURN.m1. Opens a window: mise run bench:client puts it on a virtual display.
Needs the system's python3 with PyGObject and WebKit2 4.1.
"""

import pathlib
import sys
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import GLib, Gtk, WebKit2  # noqa: E402

TIMEOUT_SECONDS = 90
SCRIPT = (pathlib.Path(__file__).parent / "client.js").read_text()
status = 1
chosen = 0.0


def choose_files(_, request):
    global chosen
    chosen = time.monotonic()
    request.select_files(sys.argv[2:])
    return True


def run(script, then=None):
    def got(view, result):
        value = view.evaluate_javascript_finish(result)
        if then:
            then(value.to_string())

    web.evaluate_javascript(script, -1, None, None, None, got if then else None)


def loaded(_, event):
    if event == WebKit2.LoadEvent.FINISHED:
        # Not at once: see tests/webkitgtk.py
        GLib.timeout_add(1000, open_turn)


def open_turn():
    run("document.querySelector('button').click()")
    GLib.timeout_add(20, wait_for_map)
    return False


def wait_for_map():
    if started:
        return False
    run("document.querySelector('#map canvas') ? document.querySelector('aside').innerText : ''", map_shown)
    return True


started = False


def map_shown(text):
    global started
    if text and not started:
        started = True
        print(", ".join([line for line in text.split("\n") if line][:3]))
        print(f"opened in {(time.monotonic() - chosen) * 1000:.0f} ms")
        run(SCRIPT + "\n0")


def title_changed(view, _):
    if view.get_title() == "done":
        run("window.report", finished)


def finished(report):
    global status
    print(report)
    status = 0
    Gtk.main_quit()


window = Gtk.Window(title="Speed of the client")
window.set_default_size(1440, 900)
web = WebKit2.WebView()
web.connect("run-file-chooser", choose_files)
web.connect("load-changed", loaded)
web.connect("notify::title", title_changed)
web.load_uri(sys.argv[1])
window.add(web)
window.connect("destroy", Gtk.main_quit)
window.show_all()
GLib.timeout_add_seconds(TIMEOUT_SECONDS, Gtk.main_quit)
print("WebKitGTK", ".".join(str(f()) for f in (WebKit2.get_major_version, WebKit2.get_minor_version, WebKit2.get_micro_version)))
Gtk.main()
if status:
    print("no result in time", file=sys.stderr)
sys.exit(status)

"""Runs the benchmark of the map in WebKitGTK, the web view of astrum on Linux.

usage: webkitgtk.py URL

Opens a window for about 20 seconds: keep it visible, or no frame is drawn.
Needs the system's python3 with PyGObject and WebKit2 4.1.
"""

import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import GLib, Gtk, WebKit2  # noqa: E402

TIMEOUT_SECONDS = 90
status = 1


def finished(view, result):
    global status
    print(view.evaluate_javascript_finish(result).to_string())
    status = 0
    Gtk.main_quit()


def title_changed(view, _):
    if view.get_title() == "done":
        script = "document.getElementById('results').textContent"
        view.evaluate_javascript(script, -1, None, None, None, finished)


def timeout():
    print("no result in time: is the window visible?", file=sys.stderr)
    Gtk.main_quit()


window = Gtk.Window(title="Benchmark of the map")
window.set_default_size(1440, 900)
web = WebKit2.WebView()
web.connect("notify::title", title_changed)
web.load_uri(sys.argv[1])
window.add(web)
window.connect("destroy", Gtk.main_quit)
window.show_all()
GLib.timeout_add_seconds(TIMEOUT_SECONDS, timeout)
print("WebKitGTK", ".".join(str(f()) for f in (WebKit2.get_major_version, WebKit2.get_minor_version, WebKit2.get_micro_version)))
Gtk.main()
sys.exit(status)

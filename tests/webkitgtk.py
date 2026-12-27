"""Opens a turn of testdata/ in WebKitGTK, the web view of astrum on Linux.

usage: webkitgtk.py URL. Opens a window: mise run test:webkitgtk puts it on a virtual display.
Needs the system's python3 with PyGObject and WebKit2 4.1.
"""

import pathlib
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import GLib, Gtk, WebKit2  # noqa: E402

FILES = [str(pathlib.Path(__file__).parents[1] / "testdata" / "map" / name) for name in ("game.xy", "game.m1")]
EXPECTED = ("Minefield01, year 2480", "32 planets, 13 own planets", "14 fleets")
TIMEOUT_SECONDS = 20
page_text = ""


def choose_files(_, request):
    request.select_files(FILES)
    return True


def loaded(_, event):
    if event == WebKit2.LoadEvent.FINISHED:
        # Not at once: the button may not be drawn yet, and WebKitGTK ignores requests to choose
        # files made just after the page is loaded. No player clicks that fast.
        GLib.timeout_add(1000, click)


def click():
    # WebKitGTK treats this script as an action of the user, or no file could be chosen
    web.evaluate_javascript("document.querySelector('button').click()", -1, None, None, None, None)
    return False


def check():
    def got(view, result):
        global page_text
        page_text = view.evaluate_javascript_finish(result).to_string()
        if all(text in page_text for text in EXPECTED):
            Gtk.main_quit()

    web.evaluate_javascript("document.body.innerText", -1, None, None, None, got)
    return True


window = Gtk.Window(title="Test of the client")
window.set_default_size(1000, 700)
web = WebKit2.WebView()
web.connect("run-file-chooser", choose_files)
web.connect("load-changed", loaded)
web.load_uri(sys.argv[1])
window.add(web)
window.connect("destroy", Gtk.main_quit)
window.show_all()
GLib.timeout_add(200, check)
GLib.timeout_add_seconds(TIMEOUT_SECONDS, Gtk.main_quit)
Gtk.main()

missing = [text for text in EXPECTED if text not in page_text]
if missing:
    print("missing in the page:", missing, "\npage:", page_text)
    sys.exit(1)
print("ok: the turn is shown")

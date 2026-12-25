"""Share KWin's per-output desktop coverage with the overlays and audio watcher."""
import json
import os
import signal
from pathlib import Path
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

NAME = "org.sencium.Wallpaper"
SCRIPT = Path(__file__).resolve().parents[1] / "config/kde/wallpaper-visibility.js"


def watch(changed, probe=False):
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    loop = GLib.MainLoop()
    name = dbus.service.BusName(NAME, bus=bus, do_not_queue=True)

    runtime = os.environ.get("XDG_RUNTIME_DIR")
    path = Path(runtime) / "sencium-outputs.json" if runtime and not probe else None

    def stop():
        loop.quit()
        return False

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, stop)

    class Listener(dbus.service.Object):
        pending = None
        outputs = None
        last_audio = None
        locked = False

        def lock_changed(self, locked):
            self.locked = bool(locked)
            if self.outputs is not None:
                self.schedule()

        @dbus.service.method(NAME, in_signature="s", out_signature="", sender_keyword="sender")
        def Outputs(self, snapshot, sender=None):
            if sender != bus.get_name_owner("org.kde.KWin"):
                return
            self.outputs = json.loads(snapshot)
            self.schedule()

        def schedule(self):
            # Share only connector names and visibility. Publish immediately for
            # a pending reveal, debounce changes to Plasma's audio settings.
            if path:
                try:
                    tmp = path.with_suffix(".tmp")
                    tmp.write_text(json.dumps({"outputs": self.outputs, "locked": self.locked}))
                    tmp.replace(path)
                except OSError:
                    pass
            visible = not self.locked and any(self.outputs.values())
            if self.pending:
                GLib.source_remove(self.pending)
                self.pending = None
            if visible != self.last_audio:
                self.pending = GLib.timeout_add(150, self.commit, visible)

        def commit(self, visible):
            self.pending = None
            self.last_audio = visible
            changed(visible)
            if probe:
                loop.quit()
            return False

    listener = Listener(name, "/Wallpaper")
    if path:
        path.unlink(missing_ok=True)
    try:
        saver = bus.get_object("org.freedesktop.ScreenSaver", "/ScreenSaver")
        screen = dbus.Interface(saver, "org.freedesktop.ScreenSaver")
        screen.connect_to_signal("ActiveChanged", listener.lock_changed)
        listener.locked = bool(screen.GetActive())
    except dbus.DBusException:
        pass
    scripting = dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"), "org.kde.kwin.Scripting")
    tag = "sencium-wallpaper-visibility"
    if scripting.isScriptLoaded(tag):
        scripting.unloadScript(tag)
    sid = int(scripting.loadScript(str(SCRIPT), tag, signature="ss"))
    if sid < 0:
        raise RuntimeError("KWin could not load wallpaper visibility script")
    try:
        runner = bus.get_object("org.kde.KWin", f"/Scripting/Script{sid}")
        dbus.Interface(runner, "org.kde.kwin.Script").run()
        if probe:
            GLib.timeout_add_seconds(4, loop.quit)
        loop.run()
    finally:
        if path:
            path.unlink(missing_ok=True)
        listener.remove_from_connection()
        scripting.unloadScript(tag)


if __name__ == "__main__":
    watch(lambda visible: print("Wallpaper visible:", visible), probe=True)

"""Stream fresh MPRIS positions for a single player, in seconds."""
import sys
import time

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

PATH = "/org/mpris/MediaPlayer2"
PLAYER = "org.mpris.MediaPlayer2.Player"


def watch(name):
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    proxy = bus.get_object(name, PATH, introspect=False)
    properties = dbus.Interface(proxy, "org.freedesktop.DBus.Properties")
    loop = GLib.MainLoop()

    def sample(*_):
        # Some players omit Seeked or emit an old value. Use the signal
        # to trigger a read and also poll through the same bus connection.
        begin = time.monotonic()
        try:
            position = int(properties.Get(PLAYER, "Position", timeout=0.35))
        except dbus.DBusException:
            return True
        elapsed = time.monotonic() - begin
        if position >= 0 and elapsed < 0.25:
            stamp = time.time() - elapsed / 2
            print(f"{stamp:.6f} {position / 1e6:.6f}", flush=True)
        return True

    proxy.connect_to_signal("Seeked", sample, dbus_interface=PLAYER)
    sample()
    GLib.timeout_add(250, sample)
    loop.run()


if __name__ == "__main__":
    watch(sys.argv[1])

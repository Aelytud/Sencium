"""Reduce a portal-approved monitor to a coarse local brightness map."""
import json
import os
from pathlib import Path
import signal
import sys

import dbus
from dbus.mainloop.glib import DBusGMainLoop
import gi
import numpy as np

gi.require_version("Gst", "1.0")
gi.require_version("GstApp", "1.0")
from gi.repository import GLib, Gst, GstApp

PORTAL = "org.freedesktop.portal.Desktop"
CAST = "org.freedesktop.portal.ScreenCast"


def brightness(pixels):
    # Median of sparse samples ignores foreground letters and isolated icons.
    h, w = pixels.shape
    y = ((np.arange(90) + .5) * h / 90).astype(int)
    x = ((np.arange(160) + .5) * w / 160).astype(int)
    cells = pixels[np.ix_(y, x)].reshape(9, 10, 16, 10)
    return np.median(cells, axis=(1, 3)).astype(int).tolist()


def status(state):
    print(json.dumps({"status": state}), flush=True)


def watch(token_file):
    DBusGMainLoop(set_as_default=True)
    Gst.init(None)
    loop = GLib.MainLoop()
    bus = dbus.SessionBus()
    portal = dbus.Interface(bus.get_object(PORTAL, "/org/freedesktop/portal/desktop"), CAST)
    session = pipeline = None
    previous = None

    def request(method, callback, *args):
        # CreateSession and SelectSources can respond before the method
        # returns. Subscribe to the predictable request path first.
        token = "sencium_" + callback.__name__
        args[-1]["handle_token"] = token
        sender = bus.get_unique_name()[1:].replace(".", "_")
        path = f"/org/freedesktop/portal/desktop/request/{sender}/{token}"

        status("select-monitor" if callback == started else "connecting")

        def response(code, results):
            if code:
                status("cancelled" if code == 1 else "portal-error")
                loop.quit()
                return
            try:
                callback(results)
            except Exception:
                status("setup-error")
                loop.quit()
                raise
        bus.add_signal_receiver(response, "Response", "org.freedesktop.portal.Request",
                                bus_name=PORTAL, path=path)
        method(*args)

    def created(result):
        nonlocal session
        session = dbus.ObjectPath(result["session_handle"])
        bus.add_signal_receiver(lambda *_: loop.quit(), "Closed", "org.freedesktop.portal.Session",
                                bus_name=PORTAL, path=session)
        options = {"types": dbus.UInt32(1), "persist_mode": dbus.UInt32(2)}
        if token_file.is_file():
            options["restore_token"] = token_file.read_text().strip()
        request(portal.SelectSources, selected, session, options)

    def selected(_):
        request(portal.Start, started, session, "", {})

    def started(result):
        nonlocal pipeline
        node, _ = result["streams"][0]
        if result.get("restore_token"):
            token_file.parent.mkdir(parents=True, exist_ok=True)
            with open(os.open(token_file, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
                f.write(result["restore_token"])
        fd = portal.OpenPipeWireRemote(session, {}).take()
        pipeline = Gst.parse_launch(
            f"pipewiresrc fd={fd} path={int(node)} ! videorate drop-only=true max-rate=4 ! "
            "videoconvert ! video/x-raw,format=GRAY8 ! appsink name=sink max-buffers=1 drop=true sync=false")
        messages = pipeline.get_bus()
        messages.add_signal_watch()
        def failed(_, message):
            status("stream-error")
            loop.quit()
        messages.connect("message::error", failed)
        messages.connect("message::eos", lambda *_: loop.quit())
        status("waiting-for-frame")
        pipeline.set_state(Gst.State.PLAYING)
        GLib.timeout_add(250, read, pipeline.get_by_name("sink"))

    def read(sink):
        nonlocal previous
        sample = sink.try_pull_sample(0)
        if sample is None:
            return True
        caps = sample.get_caps().get_structure(0)
        w, h = caps.get_value("width"), caps.get_value("height")
        buffer = sample.get_buffer()
        ok, data = buffer.map(Gst.MapFlags.READ)
        if ok:
            try:
                frame = np.frombuffer(data.data, np.uint8).reshape(h, -1)[:, :w]
                grid = brightness(frame)
                if grid != previous:
                    print(json.dumps(grid, separators=(",", ":")), flush=True)
                    previous = grid
            finally:
                buffer.unmap(data)
        return True

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, loop.quit)
    request(portal.CreateSession, created, {"session_handle_token": "sencium_music"})
    try:
        loop.run()
    finally:
        if pipeline:
            pipeline.set_state(Gst.State.NULL)
        if session:
            try:
                bus.get_object(PORTAL, session).Close(dbus_interface="org.freedesktop.portal.Session")
            except dbus.DBusException:
                pass


if __name__ == "__main__":
    watch(Path(sys.argv[1]))

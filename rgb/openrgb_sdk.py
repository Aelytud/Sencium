"""Minimal client for the OpenRGB SDK protocol.

Only what sencium-rgbd needs: list controllers (with LEDs and keyboard
matrix), switch them to direct mode, resize zones and push colours. Talks
protocol version 3, which every OpenRGB since 0.7 serves; the server answers
in the version the client asks for, so newer servers work too.

Protocol reference: https://gitlab.com/CalcProgrammer1/OpenRGB/-/wikis/OpenRGB-SDK-Documentation
"""

import socket
import struct

PROTOCOL_VERSION = 3

REQUEST_CONTROLLER_COUNT = 0
REQUEST_CONTROLLER_DATA = 1
REQUEST_PROTOCOL_VERSION = 40
SET_CLIENT_NAME = 50
RGBCONTROLLER_RESIZEZONE = 1000
RGBCONTROLLER_UPDATELEDS = 1050
RGBCONTROLLER_SETCUSTOMMODE = 1100

HEADER = struct.Struct("<4sIII")   # magic, device index, packet id, size


class Zone:
    def __init__(self, name, type_, leds_min, leds_max, leds_count, matrix):
        self.name = name
        self.type = type_
        self.leds_min = leds_min
        self.leds_max = leds_max
        self.leds_count = leds_count
        # matrix: list of rows, each a list of LED indices within the zone
        # (0xFFFFFFFF = no key there), or None for linear zones.
        self.matrix = matrix


class Controller:
    def __init__(self, index, type_, name, zones, leds):
        self.index = index
        self.type = type_
        self.name = name
        self.zones = zones
        self.leds = leds            # LED names, in device order

    def __repr__(self):
        return f"<Controller {self.index} {self.name!r} leds={len(self.leds)}>"


class _Reader:
    def __init__(self, data):
        self.data = data
        self.pos = 0

    def take(self, fmt):
        values = struct.unpack_from("<" + fmt, self.data, self.pos)
        self.pos += struct.calcsize("<" + fmt)
        return values if len(values) > 1 else values[0]

    def string(self):
        length = self.take("H")
        raw = self.data[self.pos:self.pos + length]
        self.pos += length
        return raw.rstrip(b"\0").decode("utf-8", "replace")


def _parse_controller(index, data):
    r = _Reader(data)
    r.take("I")                                  # data size
    type_ = r.take("i")
    name = r.string()
    for _ in range(5):                           # vendor, description, version, serial, location
        r.string()
    num_modes = r.take("H")
    r.take("i")                                  # active mode
    for _ in range(num_modes):
        r.string()                               # mode name
        r.take("iIIIIIIIIIII")                   # value, flags, speed min/max, brightness min/max,
                                                 # colors min/max, speed, brightness, direction, color mode
        num_colors = r.take("H")                 # mode colours (read first: `r.pos +=
        r.pos += 4 * num_colors                  # r.take()` would lose take's advance)
    zones = []
    for _ in range(r.take("H")):
        zname = r.string()
        ztype, lmin, lmax, lcount = r.take("iIII")
        matrix = None
        if r.take("H"):                          # matrix data length
            height, width = r.take("II")
            cells = struct.unpack_from(f"<{height * width}I", r.data, r.pos)
            r.pos += 4 * height * width
            matrix = [list(cells[y * width:(y + 1) * width]) for y in range(height)]
        zones.append(Zone(zname, ztype, lmin, lmax, lcount, matrix))
    leds = []
    for _ in range(r.take("H")):
        leds.append(r.string())
        r.take("I")                              # LED value
    return Controller(index, type_, name, zones, leds)


class Client:
    def __init__(self, host="127.0.0.1", port=6742, name="sencium", timeout=5):
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self._send(0, SET_CLIENT_NAME, name.encode() + b"\0")
        # Announce our version; the server then answers controller data in
        # min(ours, its own).
        self._send(0, REQUEST_PROTOCOL_VERSION, struct.pack("<I", PROTOCOL_VERSION))
        self._recv(REQUEST_PROTOCOL_VERSION)

    def close(self):
        self.sock.close()

    def _send(self, device, packet, payload=b""):
        self.sock.sendall(HEADER.pack(b"ORGB", device, packet, len(payload)) + payload)

    def _recv_exact(self, size):
        buf = bytearray()
        while len(buf) < size:
            chunk = self.sock.recv(size - len(buf))
            if not chunk:
                raise ConnectionError("OpenRGB server closed the connection")
            buf += chunk
        return bytes(buf)

    def _recv(self, packet):
        # The server may push unrelated packets (e.g. device list updates);
        # skip them until the answer we're waiting for arrives.
        while True:
            magic, _, pid, size = HEADER.unpack(self._recv_exact(HEADER.size))
            if magic != b"ORGB":
                raise ConnectionError("bad packet from OpenRGB server")
            data = self._recv_exact(size)
            if pid == packet:
                return data

    def controller_count(self):
        self._send(0, REQUEST_CONTROLLER_COUNT)
        return struct.unpack("<I", self._recv(REQUEST_CONTROLLER_COUNT))[0]

    def controllers(self):
        count = self.controller_count()
        result = []
        for i in range(count):
            self._send(i, REQUEST_CONTROLLER_DATA, struct.pack("<I", PROTOCOL_VERSION))
            result.append(_parse_controller(i, self._recv(REQUEST_CONTROLLER_DATA)))
        return result

    def set_custom_mode(self, device):
        """Switch a controller to its direct/software-controlled mode."""
        self._send(device, RGBCONTROLLER_SETCUSTOMMODE)

    def resize_zone(self, device, zone, size):
        self._send(device, RGBCONTROLLER_RESIZEZONE, struct.pack("<ii", zone, size))

    def update_leds(self, device, colors):
        """colors: sequence of (r, g, b) tuples, one per LED of the device."""
        body = struct.pack("<H", len(colors)) + b"".join(
            struct.pack("<BBBx", r, g, b) for r, g, b in colors)
        self._send(device, RGBCONTROLLER_UPDATELEDS, struct.pack("<I", len(body) + 4) + body)

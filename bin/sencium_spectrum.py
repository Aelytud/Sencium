"""Stream an audio envelope and 16 spectral bands. PCM stays in memory."""
import json
import math
import signal
import subprocess
import sys
import time

import numpy as np

RATE = 24000
BLOCK = 960
WINDOW = np.hanning(BLOCK)
NORMALISE = 2 / (32768 * WINDOW.sum())
EDGES = np.array([1, 2, 3, 5, 7, 10, 14, 20, 28, 40, 56, 80, 112, 160, 224, 320, 480])


def levels(pcm, previous):
    samples = np.frombuffer(pcm, dtype="<i2")
    spectrum = np.abs(np.fft.rfft(samples * WINDOW)) * NORMALISE
    peaks = np.maximum.reduceat(spectrum[:EDGES[-1]], EDGES[:-1])
    db = 20 * np.log10(np.maximum(peaks, 1e-6))
    target = np.clip((db + 68) / 62, 0, 1)
    return np.maximum(target, previous * 0.78)


class Analysis:
    """Separate short attacks from sustained tones and longer changes in texture."""

    def __init__(self):
        self.bands = np.zeros(16)
        self.energy = self.pulse = self.flux = self.last_power = 0.0
        self.cooldown = 0
        self.profile = np.zeros(4)
        self.frames = 0

    def frame(self, pcm):
        current = levels(pcm, self.bands)
        samples = np.frombuffer(pcm, dtype="<i2").astype(float) / 32768
        rms = math.sqrt(samples.dot(samples) / BLOCK)
        power = max(0.0, min(1.0, (20 * math.log10(max(rms, 1e-6)) + 58) / 48))
        self.energy += (power - self.energy) * (0.52 if power > self.energy else 0.16)
        rise = np.maximum(current - self.bands, 0)
        # A kick can lift just a couple of bass bins on a compressed mix.
        # Compare positive changes in dB to the track's recent noise floor.
        bass = max(0.0, float(current[:5].max() - self.bands[:5].max()))
        flux = max(float(rise.mean()) + bass * 0.65, (power - self.last_power) * 0.85)
        self.last_power = power
        self.pulse *= 0.72
        self.cooldown -= 1
        threshold = max(0.028, self.flux * 1.85)
        attack = power > self.energy + 0.012 or (bass > 0.04 and current[:5].max() > current[5:].max())
        if power > 0.08 and attack and flux > threshold and self.cooldown <= 0:
            self.pulse = min(1.0, 0.48 + (flux - threshold) * 7.5)
            self.cooldown = 4
        self.flux += (min(flux, 0.18) - self.flux) * 0.07
        self.bands = current
        # Relative spectral balance remains useful at low playback volume.
        if power > 0.04:
            self.frames += 1
            weights = current ** 3
            total = max(0.01, weights.sum())
            profile = np.array([power, weights[:5].sum() / total,
                                weights[10:].sum() / total, self.pulse])
            self.profile += (profile - self.profile) / min(60, self.frames)
        return {"bands": current.round(3).tolist(), "energy": round(self.energy, 3),
                "pulse": round(self.pulse, 3), "profile": self.profile.round(3).tolist()}


def monitor_args(identity, streams, sinks):
    """Follow the selected application's output when there is a unique match."""
    names = {name.casefold() for name in identity if name}
    matches = []
    for stream in streams:
        props = stream.get("properties", {})
        app = {str(props.get(key, "")).casefold() for key in
               ("application.name", "application.id", "application.process.binary")}
        if names & app and not stream.get("corked"):
            matches.append(stream)
    if len(matches) == 1:
        stream = matches[0]
        for sink in sinks:
            if str(sink["index"]) == str(stream["sink"]):
                return ["--device=" + sink["name"] + ".monitor", "--monitor-stream=" + str(stream["index"])]
    return ["--device=@DEFAULT_MONITOR@"]


def devices(kind):
    return json.loads(subprocess.check_output(["pactl", "-f", "json", "list", kind], timeout=2))


def monitor():
    args = monitor_args(sys.argv[1:], devices("sink-inputs"), devices("sinks"))
    command = ["parec", *args, "--raw", "--format=s16le", "--rate=" + str(RATE),
               "--channels=1", "--latency-msec=40"]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as capture:
        try:
            analysis = Analysis()
            while True:
                pcm = capture.stdout.read(BLOCK * 2)
                if len(pcm) != BLOCK * 2:
                    break
                packet = analysis.frame(pcm)
                packet["isolated"] = len(args) > 1
                print(json.dumps(packet), flush=True)
        finally:
            capture.terminate()


def stop(*_):
    raise SystemExit


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, stop)
    while True:
        try:
            monitor()
        except BrokenPipeError:
            break
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
        print("{}", flush=True)
        time.sleep(1)

"""Run a session-scoped PipeWire smart filter and store its controls."""
import json
import math
import os
from functools import lru_cache
from pathlib import Path
import selectors
import signal
import subprocess
import sys
import tempfile
import time

FREQUENCIES = (31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000)
NAME = "shinonome.equalizer"
PRESETS = {
    "Flat": (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
    "Bass Boost": (4, 5, 4, 2, 0, 0, 0, 0, 0, 0),
    "Deep Bass": (7, 6, 3, 0, 0, 0, 0, 0, 0, 0),
    "Vocal": (-3, -2, -1, 0, 1, 3, 4, 2, 0, -1),
    "Treble Boost": (0, 0, 0, 0, 0, 0, 1, 3, 4, 5),
    "Balanced": (2, 2, 1, 0, -1, -1, 0, 1, 2, 2),
    "Electronic": (5, 4, 2, 0, -2, -1, 1, 2, 4, 3),
    "Rock": (4, 3, 1, -1, -2, 0, 2, 4, 3, 2),
    "Acoustic": (2, 2, 1, 0, 1, 2, 2, 1, 2, 2),
    "Custom": (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
}


def gain(value, low, high):
    if type(value) not in (int, float) or not math.isfinite(value):
        return 0
    return round(max(low, min(high, value)), 1)


def curve(value):
    if not isinstance(value, dict):
        value = {}
    bands = value.get("bands")
    if not isinstance(bands, (list, tuple)) or len(bands) != len(FREQUENCIES):
        bands = PRESETS["Flat"]
    return {"bands": [gain(band, -12, 12) for band in bands],
            "preamp": gain(value.get("preamp"), -24, 6)}


def settings(value):
    if not isinstance(value, dict):
        value = {}
    preset = value.get("preset")
    if not isinstance(preset, str) or preset not in PRESETS:
        preset = "Flat"
    return {**curve(value), "preset": preset, "enabled": value.get("enabled") is True,
            "custom": curve(value.get("custom"))}


def load(path):
    try:
        return settings(json.loads(path.read_text()))
    except (OSError, ValueError):
        return settings({})


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            json.dump(value, output, indent=2)
            output.write("\n")
            output.flush()
            os.fsync(output.fileno())
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


@lru_cache(maxsize=32)
def headroom(bands):
    # Octave-spaced peaking filters overlap. Reserve the peak of their combined
    # response with a 0.5 dB margin before limiting any remaining overshoots.
    amplitudes = [10 ** (db / 20) for db in bands]
    responses = []
    for step in range(181):
        frequency = 20 * 2 ** (step / 18)
        response = 0
        for center, amplitude in zip(FREQUENCIES, amplitudes):
            ratio = frequency / center
            spread = (ratio - 1 / ratio) ** 2
            response += 10 * math.log10((spread + amplitude) / (spread + 1 / amplitude))
        responses.append(response)
    peak = max(responses)
    return math.ceil((peak + 0.5) * 10) / 10 if peak > 0 else 0


def controls(value):
    reserve = headroom(tuple(value["bands"]))
    multiplier = 10 ** ((value["preamp"] - reserve) / 20)
    return {"preamp:Mult": multiplier,
            **{f"band{i}:Gain": db for i, db in enumerate(value["bands"])}}, reserve


def config(params):
    filters = [{"type": "builtin", "name": "preamp", "label": "linear",
                "control": {"Mult": params["preamp:Mult"], "Add": 0}}]
    for i, frequency in enumerate(FREQUENCIES):
        filters.append({"type": "builtin", "name": f"band{i}", "label": "bq_peaking",
                        "control": {"Freq": frequency, "Q": 1.0, "Gain": params[f"band{i}:Gain"]}})
    last_band = filters[-1]["name"]
    links = [(source["name"] + ":Out", target["name"] + ":In")
             for source, target in zip(filters, filters[1:])]
    # Preserve samples up to the knee and compress excess smoothly towards
    # ±0.98. The slope at the knee is one, so the output never hard-clips.
    knee = 0.8
    filters.extend([
        {"type": "builtin", "name": "knee", "label": "clamp", "control": {"Min": -knee, "Max": knee}},
        {"type": "builtin", "name": "excess", "label": "mixer", "control": {"Gain 1": 1, "Gain 2": -1}},
        {"type": "builtin", "name": "magnitude", "label": "abs"},
        {"type": "builtin", "name": "denominator", "label": "linear",
         "control": {"Mult": 1 / (0.98 - knee), "Add": 1}},
        {"type": "builtin", "name": "reduction", "label": "recip"},
        {"type": "builtin", "name": "limited", "label": "mult"},
        {"type": "builtin", "name": "ceiling", "label": "mixer", "control": {"Gain 1": 1, "Gain 2": 1}},
    ])
    links.extend([
        (last_band + ":Out", "knee:In"),
        (last_band + ":Out", "excess:In 1"),
        ("knee:Out", "excess:In 2"),
        ("excess:Out", "magnitude:In"),
        ("magnitude:Out", "denominator:In"),
        ("denominator:Out", "reduction:In"),
        ("excess:Out", "limited:In 1"),
        ("reduction:Out", "limited:In 2"),
        ("limited:Out", "ceiling:In 1"),
        ("knee:Out", "ceiling:In 2"),
    ])
    modules = [{"name": "libpipewire-module-" + module} for module in
               ("protocol-native", "client-node", "adapter")]
    modules.insert(0, {"name": "libpipewire-module-rt", "flags": ["ifexists", "nofail"]})
    modules.append({
        "name": "libpipewire-module-filter-chain",
        "args": {
            "node.name": NAME,
            "node.description": "Shinonome Equalizer",
            "node.link-group": NAME,
            "filter.graph": {"nodes": filters,
                             "links": [{"output": out, "input": into} for out, into in links]},
            "audio.channels": 2,
            "audio.position": ["FL", "FR"],
            "capture.props": {
                "node.name": NAME + ".input", "media.class": "Audio/Sink",
                "filter.smart": True, "filter.smart.disabled": True,
            },
            "playback.props": {
                "node.name": NAME + ".output", "node.passive": True, "media.role": "DSP",
                "node.stream.restore-props": False, "node.stream.restore-target": False,
            },
        },
    })
    module_entries = []
    for module in modules:
        args = " args = " + json.dumps(module["args"]) if "args" in module else ""
        flags = " flags = [ ifexists nofail ]" if "flags" in module else ""
        module_entries.append("{ name = " + module["name"] + args + flags + " }")
    return (
        "context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert "
        "support.* = support/libspa-support }\n"
        "context.modules = [\n" + "\n".join(module_entries) + "\n]\n"
    )


def pipewire(*args):
    result = subprocess.run(args, text=True, capture_output=True, timeout=2, check=True)
    for line in result.stderr.splitlines():
        if line.startswith(("Error:", "error:")):
            raise RuntimeError(line)
    return result.stdout


class Filter:
    def __init__(self, directory):
        self.directory = directory
        self.process = None
        self.node = None
        self.enabled = False
        self.params = None

    def start(self, params):
        graph = json.loads(pipewire("pw-dump"))
        if 'Found "filters" metadata ' not in pipewire("pw-metadata", "-l"):
            raise RuntimeError("WirePlumber smart filter metadata is unavailable")
        if any(obj.get("info", {}).get("props", {}).get("node.name") == NAME + ".input"
               for obj in graph):
            raise RuntimeError("A Shinonome equalizer is already running")
        filename = "shinonome-equalizer.conf"
        (self.directory / filename).write_text(config(params))
        env = {**os.environ, "PIPEWIRE_CONFIG_DIR": str(self.directory)}
        self.process = subprocess.Popen(["pipewire", "-c", filename], env=env,
                                        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        deadline = time.monotonic() + 2
        while self.process.poll() is None and time.monotonic() < deadline:
            graph = json.loads(pipewire("pw-dump"))
            for obj in graph:
                props = obj.get("info", {}).get("props", {})
                if props.get("node.name") == NAME + ".input" and props.get("application.process.id") in (
                    None, self.process.pid, str(self.process.pid)
                ):
                    self.node = str(obj["id"])
                    self.params = params
                    return
            time.sleep(0.05)
        raise RuntimeError("PipeWire did not create the equalizer")

    def toggle(self, enabled):
        result = pipewire("pw-metadata", "-n", "filters", self.node, "filter.smart.disabled",
                          json.dumps(not enabled), "Spa:String:JSON")
        if 'Found "filters" metadata ' not in result:
            raise RuntimeError("WirePlumber smart filter metadata is unavailable")
        self.enabled = enabled

    def apply(self, enabled, params):
        if self.process is not None and self.process.poll() is not None:
            self.close()
        if self.process is None:
            if not enabled:
                return
            self.start(params)
        if self.enabled and not enabled:
            self.toggle(False)
        if enabled and params != self.params:
            values = [item for pair in params.items() for item in pair]
            pipewire("pw-cli", "set-param", self.node, "Props", json.dumps({"params": values}))
            self.params = params
        if enabled and not self.enabled:
            self.toggle(True)

    def close(self):
        if self.process is not None:
            if self.process.poll() is None:
                if self.enabled:
                    try:
                        self.toggle(False)
                    except (OSError, RuntimeError, subprocess.SubprocessError):
                        pass
                self.process.terminate()
                try:
                    self.process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    self.process.kill()
                    self.process.wait()
            self.process = None
        self.node = None
        self.params = None
        self.enabled = False


def report(**values):
    print(json.dumps(values), flush=True)


def main():
    base = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    path = base / "shinonome-shell" / "equalizer.json"
    value = load(path)
    # Treat SIGTERM like EOF so closing the shell also releases the filter.
    signal.signal(signal.SIGTERM, stop)
    with tempfile.TemporaryDirectory(prefix="shinonome-equalizer-") as directory:
        audio = Filter(Path(directory))

        def apply():
            params, reserve = controls(value)
            error = False
            try:
                audio.apply(value["enabled"], params)
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
                print(f"Shinonome equalizer: {exc}", file=sys.stderr, flush=True)
                audio.close()
                error = True
            report(active=audio.enabled, headroom=reserve, audioError=error)

        pending = None
        with selectors.DefaultSelector() as selector:
            selector.register(0, selectors.EVENT_READ)
            buffer = b""
            report(settings=value, presets=PRESETS, frequencies=FREQUENCIES)
            try:
                apply()
                while True:
                    timeout = max(0, pending - time.monotonic()) if pending is not None else None
                    if audio.process is not None:
                        timeout = min(timeout, 1) if timeout is not None else 1
                    if selector.select(timeout):
                        chunk = os.read(0, 65536)
                        if not chunk:
                            break
                        buffer += chunk
                        while b"\n" in buffer:
                            line, buffer = buffer.split(b"\n", 1)
                            try:
                                value = settings(json.loads(line))
                            except ValueError:
                                continue
                            pending = time.monotonic() + 0.35
                        if pending is not None:
                            apply()
                    if audio.process is not None and audio.process.poll() is not None:
                        audio.close()
                        report(active=False, audioError=value["enabled"])
                    if pending is not None and time.monotonic() >= pending:
                        store(path, value)
                        pending = None
            finally:
                try:
                    if pending is not None:
                        store(path, value)
                finally:
                    audio.close()


def store(path, value):
    try:
        save(path, value)
        report(storageError=False)
    except OSError as exc:
        print(f"Shinonome equalizer: {exc}", file=sys.stderr, flush=True)
        report(storageError=True)


def stop(*_):
    raise SystemExit


if __name__ == "__main__":
    main()

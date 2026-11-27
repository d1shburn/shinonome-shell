"""Stream one shared sample for all outputs. Null means unavailable."""
import json
import time
from pathlib import Path


def read(path):
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def cpu_sensor():
    candidates = []
    for hw in Path("/sys/class/hwmon").glob("hwmon*"):
        if read(hw / "name") not in {"coretemp", "k10temp", "zenpower", "cpu_thermal", "cpu_thermal_zone"}:
            continue
        for path in hw.glob("temp*_input"):
            label = read(path.with_name(path.name.replace("_input", "_label")))
            priority = 0 if label.startswith(("Package", "Tctl")) else 1 if label == "Tdie" else 2
            candidates.append((priority, path))
    if candidates:
        return min(candidates)[1]
    return next((z / "temp" for z in Path("/sys/class/thermal").glob("thermal_zone*")
                 if "cpu" in read(z / "type").lower()), None)


def cpu_times():
    try:
        with open("/proc/stat", encoding="ascii") as stat:
            ticks = list(map(int, stat.readline().split()[1:9]))
        return sum(ticks), sum(ticks[3:5])
    except (OSError, ValueError):
        return None


def ram_usage():
    try:
        values = dict(line.split(":", 1) for line in read(Path("/proc/meminfo")).splitlines())
        return 1 - int(values["MemAvailable"].split()[0]) / int(values["MemTotal"].split()[0])
    except (ValueError, KeyError, ZeroDivisionError):
        return None


def samples():
    previous = None
    sensor = cpu_sensor()
    next_scan = time.monotonic() + 30
    while True:
        current = cpu_times()
        usage = None
        if current and previous and current[0] > previous[0]:
            usage = max(0, min(1, 1 - (current[1] - previous[1]) / (current[0] - previous[0])))
        previous = current
        value = read(sensor) if sensor else ""
        temperature = int(value) / 1000 if value.lstrip("-").isdigit() else None
        print(json.dumps({"temperature": temperature, "cpu": usage, "ram": ram_usage()}), flush=True)
        time.sleep(2)
        if not value and time.monotonic() >= next_scan:
            sensor = cpu_sensor()
            next_scan = time.monotonic() + 30


if __name__ == "__main__":
    try:
        samples()
    except BrokenPipeError:
        pass

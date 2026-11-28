"""Resolve synchronized lyrics locally. Requests and replies are newline-delimited JSON."""
import ctypes
import hashlib
import json
import math
import os
import re
import select
import tempfile
import time
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import unquote, urlencode, urlsplit
from urllib.request import Request, urlopen

STAMP = re.compile(r"\[(\d+):(\d{2}(?:[.:]\d{1,3})?)\]")
OFFSET = re.compile(r"\[offset:\s*([+-]?\d+)\s*\]", re.I)
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "shinonome-shell/lyrics"


WORD_STAMP = re.compile(r"<(\d+):(\d{2}(?:[.:]\d{1,3})?)>")
# Character offsets in the wire format index QString/JavaScript UTF-16 strings.
def utf16_length(text):
    return len(text.encode("utf-16-le")) // 2


def word_spans(text, tokens, line_end):
    spans = []
    pos = 0
    for token in tokens or []:
        if not isinstance(token, dict):
            return []
        raw = token.get("x")
        if not isinstance(raw, str) or not raw.strip():
            continue
        word = raw.strip()
        start = token.get("t")
        if not isinstance(start, (int, float)) or not math.isfinite(start):
            return []
        found = text.find(word, pos)
        if found < 0 or any(c.isalnum() for c in text[pos:found]):
            return []
        if spans and start < spans[-1][0]:
            return []
        pos = found + len(word)
        end = token.get("e")
        if not isinstance(end, (int, float)) or not math.isfinite(end) or end <= start:
            end = None
        spans.append([start, end, utf16_length(text[:found]), utf16_length(text[:pos])])
    if not spans or any(c.isalnum() for c in text[pos:]):
        return []
    spans[-1][3] = utf16_length(text)
    for i, span in enumerate(spans):
        limit = spans[i + 1][0] if i + 1 < len(spans) else line_end
        if limit is not None:
            span[1] = min(span[1], limit) if span[1] is not None else limit
    return spans


def seconds(tag):
    return int(tag[1]) * 60 + float(tag[2].replace(":", "."))


def parse_lrc(text):
    offset = OFFSET.search(text)
    shift = int(offset[1]) / 1000 if offset else 0
    lines = []
    for raw in text.splitlines():
        stamps = list(STAMP.finditer(raw))
        if not stamps:
            continue
        content = STAMP.sub("", raw)
        tags = list(WORD_STAMP.finditer(content))
        caption = WORD_STAMP.sub("", content).strip()
        for stamp in stamps:
            start = seconds(stamp) - shift
            delta = start - seconds(stamps[0])
            lead = content[:tags[0].start()] if tags else ""
            tokens = [{"x": lead, "t": start}] if lead.strip() else []
            end = None
            for i, tag in enumerate(tags):
                stop = tags[i + 1].start() if i + 1 < len(tags) else len(content)
                part = content[tag.end():stop]
                t = seconds(tag) + delta
                if part.strip():
                    tokens.append({"x": part, "t": t})
                elif i + 1 == len(tags):
                    end = t
            lines.append([max(0, start), end, caption, word_spans(caption, tokens, end)])
    lines.sort(key=lambda entry: entry[0])
    return lines


def read_json(path):
    try:
        return json.loads(path.read_text()) if path.stat().st_size <= 2_000_000 else {}
    except (OSError, UnicodeError, ValueError):
        return {}


def normalized(text):
    return " ".join(str(text or "").casefold().split())


class Library:
    def __init__(self):
        self.files = {}
        self.retries = {}
        self.online_after = 0

    def online(self, request):
        title, artist = request["title"].strip(), request["artist"].strip()
        duration = round(request["duration"])
        if not title or not artist or not 1 <= duration <= 3600:
            return []
        params = {"track_name": title, "artist_name": artist, "duration": duration}
        if request.get("album"):
            params["album_name"] = request["album"]
        query = urlencode(params)
        key = hashlib.sha256(query.encode()).hexdigest()
        path = CACHE / "lrclib" / (key + ".lrc")
        try:
            return parse_lrc(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeError):
            pass
        now = time.monotonic()
        if os.environ.get("SHINONOME_ONLINE_LYRICS") == "0" or now < self.online_after:
            return []
        self.retries = {track: retry for track, retry in self.retries.items() if retry > now}
        if key in self.retries:
            return []
        self.retries[key] = now + 300
        headers = {"User-Agent": "Shinonome Shell/1 (https://github.com/d1shburn/shinonome-shell)"}
        try:
            with urlopen(Request("https://lrclib.net/api/get?" + query, headers=headers), timeout=4) as response:
                payload = response.read(2_000_001)
            result = json.loads(payload) if len(payload) <= 2_000_000 else {}
        except HTTPError as error:
            if error.code == 429:
                delay = error.headers.get("Retry-After", "")
                self.online_after = now + (int(delay) if delay.isdecimal() else 60)
            error.close()
            return []
        except (OSError, ValueError):
            return []
        lrc = result.get("syncedLyrics") if isinstance(result, dict) else None
        lines = parse_lrc(lrc) if isinstance(lrc, str) else []
        if any(row[2] for row in lines):
            try:
                path.parent.mkdir(parents=True, exist_ok=True)
                with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as output:
                    temporary = Path(output.name)
                    try:
                        output.write(lrc)
                        output.close()
                        temporary.replace(path)
                    finally:
                        temporary.unlink(missing_ok=True)
            except OSError:
                pass
            return lines
        return []

    def cached(self, request):
        wanted = normalized(request["title"]), normalized(request["artist"])
        if not all(wanted):
            return []
        matches = []
        for path in CACHE.glob("*/*.json"):
            try:
                stamp = path.stat().st_mtime_ns
            except OSError:
                continue
            if path not in self.files or self.files[path][0] != stamp:
                data = read_json(path)
                if not isinstance(data, dict):
                    continue
                identity = normalized(data.get("title")), normalized(data.get("artist"))
                duration = data.get("duration_ms")
                seconds = duration / 1000 if isinstance(duration, (float, int)) else 0
                self.files[path] = stamp, identity, seconds
            _, identity, duration = self.files[path]
            if identity == wanted:
                diff = abs(duration - request["duration"]) if duration and request["duration"] else 0
                if diff <= 4:
                    matches.append((diff, path))
        fallback = []
        for _, path in sorted(matches):
            data = read_json(path)
            rows = data.get("synced") if isinstance(data, dict) else None
            if not isinstance(rows, list):
                continue
            lines = []
            for row in rows:
                if not isinstance(row, dict) or row.get("background") is True or not isinstance(row.get("x"), str):
                    continue
                t, end = row.get("t"), row.get("e")
                if isinstance(t, (float, int)) and math.isfinite(t):
                    end = end if isinstance(end, (float, int)) and math.isfinite(end) and end > t else None
                    text = row["x"].strip()
                    lines.append([t, end, text, word_spans(text, row.get("w"), end)])
            lines.sort(key=lambda entry: entry[0])
            if any(row[3] for row in lines):
                return lines
            fallback = fallback or lines
        return fallback

    def resolve(self, request):
        lines = parse_lrc(request.get("embedded") or "")
        if any(line[3] for line in lines):
            return lines
        uri = urlsplit(request.get("url") or "")
        if uri.scheme == "file" and uri.netloc in ("", "localhost") and uri.path:
            path = Path(unquote(uri.path)).with_suffix(".lrc")
            try:
                if path.is_file() and path.stat().st_size <= 2_000_000:
                    local = parse_lrc(path.read_text(encoding="utf-8-sig"))
                    if any(line[3] for line in local):
                        return local
                    lines = lines or local
            except (OSError, UnicodeError):
                pass
        cached = self.cached(request)
        if any(line[3] for line in cached):
            return cached
        return lines or cached


def watch_cache():
    """Watch cache writes in the same worker that reads lyrics."""
    libc = ctypes.CDLL(None, use_errno=True)
    fd = libc.inotify_init1(os.O_CLOEXEC | os.O_NONBLOCK)
    if fd < 0:
        return None, lambda: None
    libc.inotify_add_watch.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32)
    # Close-write, moved-from/to, create, delete, delete-self and move-self.
    mask = 0xFC8

    def refresh():
        root = CACHE
        while not root.is_dir() and root != root.parent:
            root = root.parent
        if root == CACHE:
            paths = [root, *root.glob("[0-9a-f][0-9a-f]")]
        else:
            paths = [root]
        for path in paths:
            if path.is_dir():
                libc.inotify_add_watch(fd, os.fsencode(path), mask)

    refresh()
    return fd, refresh


def serve():
    library = Library()
    fd, refresh = watch_cache()
    inputs = [0] if fd is None else [0, fd]
    request = None
    previous = None
    pending = b""
    lookup_at = None
    while True:
        timeout = None if lookup_at is None else max(0, lookup_at - time.monotonic())
        ready, _, _ = select.select(inputs, [], [], timeout)
        if fd in ready:
            os.read(fd, 65536)
            refresh()
        if 0 in ready:
            data = os.read(0, 65536)
            if not data:
                return
            entries = (pending + data).split(b"\n")
            pending = entries.pop()
            for entry in entries:
                try:
                    candidate = json.loads(entry)
                    if isinstance(candidate, dict):
                        request = candidate
                        lookup_at = time.monotonic() + 0.5
                except (UnicodeError, ValueError):
                    continue
            if not entries and fd not in ready:
                continue
        if request is None:
            continue
        try:
            lines = library.resolve(request)
            if lines:
                lookup_at = None
            elif lookup_at is not None and time.monotonic() >= lookup_at:
                lookup_at = None
                lines = library.online(request)
            elif previous is not None and previous["serial"] == request.get("serial"):
                continue
        except (OSError, TypeError, ValueError, KeyError, OverflowError):
            lines = []
        reply = {"serial": request.get("serial"), "lines": lines}
        if reply != previous:
            print(json.dumps(reply), flush=True)
            previous = reply


if __name__ == "__main__":
    try:
        serve()
    except BrokenPipeError:
        pass

"""Store daily notes."""
import fcntl
import json
import os
from pathlib import Path
import sys
import tempfile
from uuid import uuid4

from gi.repository import GLib

def emit(**values):
    print(json.dumps(values), flush=True)


class Calendar:
    def __init__(self, path):
        self.path = path
        try:
            self.notes = json.loads(path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            self.notes = {}
        self.buffer = b""
        self.loop = GLib.MainLoop()

    def save(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=self.path.parent, delete=False) as output:
            temporary = Path(output.name)
            try:
                json.dump(self.notes, output, ensure_ascii=False)
                output.flush()
                os.fsync(output.fileno())
                output.close()
                temporary.replace(self.path)
            finally:
                temporary.unlink(missing_ok=True)

    def publish(self):
        emit(notes=list(self.notes.values()))

    def change(self, request):
        action = request["action"]
        note_id = request.get("id")
        if action == "create":
            note_id = uuid4().hex
            self.notes[note_id] = {"id": note_id, "day": request["day"], "title": "", "body": "",
                                   "done": False}
        elif note_id in self.notes:
            if action == "remove":
                del self.notes[note_id]
            elif action == "update":
                note = self.notes[note_id]
                for key in ("title", "body", "done"):
                    if key in request:
                        note[key] = request[key]
        self.save()
        self.publish()
        if action == "create":
            emit(created=note_id)

    def receive(self, source, condition):
        data = os.read(source, 65536)
        if not data:
            self.loop.quit()
            return GLib.SOURCE_REMOVE
        *lines, self.buffer = (self.buffer + data).split(b"\n")
        for line in lines:
            try:
                self.change(json.loads(line))
            except (OSError, ValueError, KeyError, TypeError) as error:
                emit(error=str(error))
        return GLib.SOURCE_CONTINUE

    def run(self):
        self.publish()
        GLib.io_add_watch(0, GLib.IO_IN | GLib.IO_HUP, self.receive)
        self.loop.run()


if __name__ == "__main__":
    try:
        path = Path(sys.argv[1])
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.with_suffix(".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            Calendar(path).run()
    except (OSError, ValueError) as error:
        emit(error=str(error))

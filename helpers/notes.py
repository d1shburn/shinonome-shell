"""Read and atomically replace the files used by the standalone notes editor."""
import json
import os
from pathlib import Path
import sys
import tempfile
import time
from uuid import UUID, uuid4


def read_note(path, body=False):
    with path.open(encoding="utf-8") as stream:
        metadata = json.loads(stream.readline())
        if body:
            metadata.update(json.loads(stream.readline()))
        return metadata


class Notes:
    def __init__(self, directory):
        self.directory = directory

    def listing(self, query):
        notes = []
        query = query.casefold().strip()
        for path in self.directory.glob("*.note"):
            try:
                metadata = read_note(path, bool(query))
            except (OSError, ValueError):
                continue
            if query and query not in (metadata["title"] + "\n" + metadata.pop("plain", "")).casefold():
                continue
            metadata.pop("html", None)
            notes.append(metadata)
        return sorted(notes, key=lambda note: (note["pinned"], note["modified"]), reverse=True)

    def save(self, note):
        self.directory.mkdir(parents=True, exist_ok=True)
        metadata = {field: note[field] for field in ("id", "title", "pinned", "modified")}
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=self.directory, delete=False) as stream:
            temp = Path(stream.name)
            try:
                stream.write(json.dumps(metadata, ensure_ascii=False) + "\n")
                stream.write(json.dumps({"html": note["html"], "plain": note["plain"]}, ensure_ascii=False) + "\n")
                stream.flush()
                os.fsync(stream.fileno())
                stream.close()
                temp.replace(self.directory / (note["id"] + ".note"))
            finally:
                temp.unlink(missing_ok=True)

    def handle(self, request):
        action = request["action"]
        if action == "list":
            return {"items": self.listing(request.get("query", "")), "query": request.get("query", "")}
        if action == "create":
            note = {"id": uuid4().hex, "title": "", "html": "", "plain": "", "pinned": False}
        else:
            identifier = UUID(request["id"]).hex
            path = self.directory / (identifier + ".note")
            if action == "delete":
                path.unlink(missing_ok=True)
                return {"deleted": identifier}
            note = read_note(path, True)
        if action == "open":
            return {"note": note}
        if action not in ("create", "save", "pin"):
            raise ValueError("Unknown note operation")
        if action == "save":
            note.update({field: str(request[field]) for field in ("title", "html", "plain")})
        if action == "pin":
            note["pinned"] = bool(request["pinned"])
        if action != "pin":
            note["modified"] = int(time.time() * 1000)
        self.save(note)
        return {"created": note} if action == "create" else {
            "saved": note["id"], "modified": note["modified"], "pinned": note["pinned"]}


if __name__ == "__main__":
    notes = Notes(Path(sys.argv[1]))
    for line in sys.stdin:
        request = {}
        try:
            request = json.loads(line)
            result = notes.handle(request)
        except (OSError, ValueError, KeyError, TypeError) as error:
            print(error, file=sys.stderr, flush=True)
            result = {"error": True, "action": request.get("action", "")}
        result["sequence"] = request.get("sequence")
        print(json.dumps(result, ensure_ascii=False), flush=True)

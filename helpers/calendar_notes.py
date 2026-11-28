"""Store daily notes and deliver scheduled desktop notifications."""
import fcntl
import json
import os
from pathlib import Path
import sys
import tempfile
import time
from uuid import uuid4

import dbus
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

SERVICE = "org.freedesktop.Notifications"
OBJECT = "/org/freedesktop/Notifications"


def emit(**values):
    print(json.dumps(values), flush=True)


class Calendar:
    def __init__(self, path):
        self.path = path
        try:
            self.notes = json.loads(path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            self.notes = {}
        for note in self.notes.values():
            note.setdefault("due", 0)
        self.timer = 0
        self.retry_at = 0
        self.buffer = b""
        self.bus = dbus.SessionBus()
        self.bus.add_signal_receiver(self.action, "ActionInvoked", SERVICE, SERVICE, OBJECT)
        self.bus.watch_name_owner(SERVICE, self.notification_owner_changed)
        try:
            self.system = dbus.SystemBus()
            self.system.add_signal_receiver(self.sleep_changed, "PrepareForSleep",
                                            "org.freedesktop.login1.Manager", "org.freedesktop.login1")
        except dbus.DBusException:
            self.system = None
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
                                   "done": False, "due": 0}
        elif note_id in self.notes:
            if action == "remove":
                del self.notes[note_id]
            elif action == "update":
                note = self.notes[note_id]
                for key in ("title", "body", "done", "due"):
                    if key in request:
                        note[key] = request[key]
                if "due" in request or request.get("done"):
                    note.pop("notification", None)
                if request.get("done"):
                    note["due"] = 0
        self.save()
        self.publish()
        if action == "create":
            emit(created=note_id)
        self.schedule()

    def schedule(self):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = 0
        due = min((note["due"] for note in self.notes.values() if note["due"] and not note["done"]), default=None)
        if due is not None:
            delay = min(3600, max(0, max(due, self.retry_at) - time.time()))
            self.timer = GLib.timeout_add(max(1, round(delay * 1000)), self.deliver)

    def sleep_changed(self, sleeping):
        if not sleeping:
            self.schedule()

    def notification_owner_changed(self, owner):
        if owner:
            self.retry_at = 0
            self.schedule()

    def deliver(self):
        self.timer = 0
        now = time.time()
        for note in self.notes.values():
            if not 0 < note["due"] <= now or note["done"]:
                continue
            try:
                owner = self.bus.get_name_owner(SERVICE)
                bus_id = str(self.bus.call_blocking("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                                   "org.freedesktop.DBus", "GetId", "", (), timeout=2))
                due = note["due"]
                note["due"] = 0
                try:
                    self.save()
                except OSError:
                    note["due"] = due
                    raise
                try:
                    notification = self.bus.call_blocking(
                        SERVICE, OBJECT, SERVICE, "Notify", "susssasa{sv}i",
                        ("Calendar", 0, "x-office-calendar", note["title"] or "Calendar reminder",
                         note["body"], ["open", "Open", "5", "Snooze 5 min", "15", "Snooze 15 min",
                                        "30", "Snooze 30 min", "done", "Done"],
                         {"urgency": dbus.Byte(1), "resident": dbus.Boolean(True)}, 12000), timeout=2)
                except dbus.DBusException:
                    note["due"] = due
                    self.save()
                    raise
                note["notification"] = [bus_id, str(owner), int(notification)]
                self.save()
            except dbus.DBusException:
                self.retry_at = now + 30
                break
            except OSError as error:
                emit(error=str(error))
                self.retry_at = now + 30
                break
        self.publish()
        self.schedule()
        return GLib.SOURCE_REMOVE

    def action(self, notification, action):
        try:
            owner = str(self.bus.get_name_owner(SERVICE))
            bus_id = str(self.bus.call_blocking("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                               "org.freedesktop.DBus", "GetId", "", (), timeout=2))
        except dbus.DBusException:
            return
        note = next((note for note in self.notes.values()
                     if note.get("notification") == [bus_id, owner, int(notification)]), None)
        if not note:
            return
        if action == "open":
            emit(open=note["id"])
            return
        elif action == "done":
            self.change({"action": "update", "id": note["id"], "done": True})
        elif action in ("5", "15", "30"):
            self.change({"action": "update", "id": note["id"], "due": int(time.time()) + int(action) * 60})
        else:
            return
        try:
            self.bus.call_blocking(SERVICE, OBJECT, SERVICE, "CloseNotification", "u",
                                   (notification,), timeout=2)
        except dbus.DBusException:
            pass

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
        self.schedule()
        self.loop.run()


if __name__ == "__main__":
    DBusGMainLoop(set_as_default=True)
    try:
        path = Path(sys.argv[1])
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.with_suffix(".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            Calendar(path).run()
    except (OSError, ValueError, dbus.DBusException) as error:
        emit(error=str(error))

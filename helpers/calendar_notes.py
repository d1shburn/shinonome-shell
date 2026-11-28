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
            stored = json.loads(path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            stored = {}
        self.notes = stored.get("notes", stored)
        self.delivered = stored.get("delivered", {})
        for note in self.notes.values():
            note.setdefault("due", 0)
        self.timer = 0
        self.retry_at = 0
        self.buffer = b""
        self.bus = dbus.SessionBus()
        self.bus.add_signal_receiver(self.action, "ActionInvoked", SERVICE, SERVICE, OBJECT)
        self.bus.add_signal_receiver(self.closed, "NotificationClosed", SERVICE, SERVICE, OBJECT)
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
                json.dump({"notes": self.notes, "delivered": self.delivered}, output, ensure_ascii=False)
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
            try:
                session = self.session_id()
                obsolete = [key for key, note in self.delivered.items()
                            if note["notification"][:2] != [session, str(owner)]]
                if obsolete:
                    for key in obsolete:
                        del self.delivered[key]
                    self.save()
            except (OSError, dbus.DBusException) as error:
                emit(error=str(error))
            self.retry_at = 0
            self.schedule()

    def session_id(self):
        return str(self.bus.call_blocking("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                          "org.freedesktop.DBus", "GetId", "", (), timeout=2))

    def delivered_note(self, notification):
        try:
            identity = [self.session_id(), str(self.bus.get_name_owner(SERVICE)), int(notification)]
        except dbus.DBusException:
            return None
        return next((note for note in self.delivered.values() if note["notification"] == identity), None)

    def closed(self, notification, _reason):
        note = self.delivered_note(notification)
        if note is not None:
            del self.delivered[note["id"]]
            try:
                self.save()
            except OSError as error:
                emit(error=str(error))

    def deliver(self):
        self.timer = 0
        now = time.time()
        for note in list(self.notes.values()):
            if not 0 < note["due"] <= now or note["done"]:
                continue
            try:
                owner = self.bus.get_name_owner(SERVICE)
                bus_id = self.session_id()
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
                except dbus.DBusException as error:
                    if error.get_dbus_name() not in ("org.freedesktop.DBus.Error.NoReply", "org.freedesktop.DBus.Error.Timeout"):
                        note["due"] = due
                        self.save()
                    raise
                note["notification"] = [bus_id, str(owner), int(notification)]
                self.delivered[note["id"]] = self.notes.pop(note["id"])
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
        note = self.delivered_note(notification)
        if note is None:
            return
        if action == "open":
            emit(open={key: note[key] for key in ("id", "day", "title", "body")})
            return
        if action not in ("done", "5", "15", "30"):
            return

        note_id = note["id"]
        if action != "done":
            self.notes[note_id] = {key: value for key, value in note.items() if key != "notification"}
            self.notes[note_id]["due"] = int(time.time()) + int(action) * 60
        del self.delivered[note_id]
        try:
            self.save()
        except OSError as error:
            self.notes.pop(note_id, None)
            self.delivered[note_id] = note
            emit(error=str(error))
            return
        self.publish()
        self.schedule()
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

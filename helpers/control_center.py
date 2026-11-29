"""Session metadata and private, on-demand hardware helpers for Shinonome Shell."""
import array
import ctypes as c
import getpass
import json
import os
from pathlib import Path
import pwd
import re
import select
import shlex
import socket
import shutil
import subprocess
import sys
import tempfile


def emit(**values):
    print(json.dumps(values), flush=True)


def os_identity():
    try:
        return dict(shlex.split(line, comments=True)[0].split("=", 1)
                    for line in Path("/etc/os-release").read_text().splitlines()
                    if "=" in line and not line.startswith("#"))
    except (OSError, ValueError, IndexError):
        return {}


def notification_bus():
    import dbus
    address = os.environ.get("DBUS_SESSION_BUS_ADDRESS") or "unix:path=" + str(
        Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / "bus")
    return dbus.bus.BusConnection(address)


def notification_owner():
    emit(available=not notification_bus().name_has_owner("org.freedesktop.Notifications"))


def backlight_value(path):
    try:
        return int((path / "actual_brightness").read_text())
    except (OSError, ValueError):
        return int((path / "brightness").read_text())


def backlight():
    for path in sorted(Path("/sys/class/backlight").glob("*")):
        try:
            maximum = int((path / "max_brightness").read_text())
            value = backlight_value(path)
            if maximum > 0:
                return {"kind": "backlight", "id": path.name, "value": value, "max": maximum}
        except (OSError, ValueError):
            continue
    return None


def ddc_command(bus, *args):
    return subprocess.run(["ddcutil", "--bus", bus, *args], capture_output=True, text=True,
                          env={**os.environ, "LC_ALL": "C"}, timeout=6, check=True).stdout


def ddc_level(bus):
    output = ddc_command(bus, "getvcp", "10", "--brief")
    level = re.search(r"\bVCP\s+10\s+C\s+(\d+)\s+(\d+)\b", output)
    if not level or int(level[2]) <= 0:
        raise RuntimeError("This display did not report a brightness level.")
    return {"kind": "ddc", "id": bus, "name": "External display",
            "value": int(level[1]), "max": int(level[2])}


def ddc_device():
    if not any(Path("/dev").glob("i2c-*")):
        return None
    try:
        detected = subprocess.run(["ddcutil", "detect", "--brief"], capture_output=True,
                                  env={**os.environ, "LC_ALL": "C"}, text=True, timeout=6, check=True).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    for bus in re.findall(r"^Display \d+\s*\n\s*I2C bus:\s*/dev/i2c-(\d+)", detected, re.MULTILINE):
        try:
            return ddc_level(bus)
        except (OSError, RuntimeError, subprocess.SubprocessError):
            continue
    return None


def brightness(kind, device, target=None, maximum=None):
    import dbus

    try:
        if kind == "ddc":
            if target is not None:
                if maximum is None:
                    maximum = ddc_level(device)["max"]
                ddc_command(device, "--noverify", "setvcp", "10", target)
                emit(brightness={"kind": "ddc", "id": device, "name": "External display",
                                 "value": int(target), "max": int(maximum)})
            else:
                emit(brightness=ddc_level(device))
        else:
            if target is not None:
                dbus.SystemBus().call_blocking(
                    "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                    "org.freedesktop.login1.Session", "SetBrightness", "ssu",
                    ("backlight", device, int(target)), timeout=5)
            path = Path("/sys/class/backlight") / device
            emit(brightness={"kind": "backlight", "id": device, "max": int((path / "max_brightness").read_text()),
                              "value": backlight_value(path)})
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, dbus.DBusException) as error:
        detail = getattr(error, "stderr", None) or str(error)
        print(detail.strip(), file=sys.stderr)
        denied = re.search(r"permission denied|access denied|accessdenied|operation not permitted", detail, re.I)
        emit(error="Brightness access was denied." if denied else "Could not read or set display brightness.")


def info():
    user = getpass.getuser()
    identity = os_identity()
    try:
        full_name = pwd.getpwuid(os.getuid()).pw_gecos.split(",", 1)[0] or user
    except KeyError:
        full_name = user
    target = avatar_path()
    avatar = target.as_uri() if target.is_file() else ""
    disk = os.statvfs("/")
    total = disk.f_blocks * disk.f_frsize
    used = total - disk.f_bfree * disk.f_frsize
    brightness = backlight()
    emit(user=user, name=full_name, host=socket.gethostname(), avatar=avatar,
         distro=identity.get("PRETTY_NAME", "Linux"), distroId=identity.get("ID", ""),
         uptime=int(float(Path("/proc/uptime").read_text().split()[0])),
         diskUsed=used, diskTotal=total, brightness=brightness)
    if not brightness:
        emit(ddc=ddc_device())


def avatar_path():
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    return data / "shinonome-shell" / "avatar"


def set_avatar(path):
    source = Path(path).expanduser().resolve()
    if not source.is_file() or source.suffix.lower() not in {".png", ".jpg", ".jpeg", ".webp", ".bmp"}:
        raise RuntimeError("Select a PNG, JPEG, WebP or BMP image.")
    target = avatar_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    with source.open("rb") as original, tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            shutil.copyfileobj(original, output)
            output.close()
            temporary.replace(target)
        finally:
            temporary.unlink(missing_ok=True)
    emit(avatar=target.as_uri())


def remove_avatar():
    avatar_path().unlink(missing_ok=True)
    emit(avatar="")


def idle():
    import dbus
    bus = dbus.SystemBus()
    proxy = bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1")
    manager = dbus.Interface(proxy, "org.freedesktop.login1.Manager")
    descriptor = manager.Inhibit("idle", "shinonome-shell", "Caffeine is active", "block", timeout=4).take()
    try:
        emit(ready=True)
        sys.stdin.readline()
    finally:
        os.close(descriptor)


def bluetooth(operation, path):
    import dbus

    bus = dbus.SystemBus()
    name = "org.bluez"
    proxy = bus.get_object(name, path)
    props = dbus.Interface(proxy, "org.freedesktop.DBus.Properties")
    device = dbus.Interface(proxy, "org.bluez.Device1")
    try:
        if operation == "connect":
            device.Connect(timeout=30)
        elif operation == "disconnect":
            device.Disconnect(timeout=15)
        elif operation in ("trust", "untrust"):
            props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(operation == "trust"), timeout=5)
        elif operation == "remove":
            adapter_path = props.Get("org.bluez.Device1", "Adapter", timeout=5)
            adapter = dbus.Interface(bus.get_object(name, adapter_path), "org.bluez.Adapter1")
            adapter.RemoveDevice(dbus.ObjectPath(path), timeout=15)
        else:
            raise ValueError("Unknown Bluetooth action.")
    except dbus.DBusException as error:
        raise RuntimeError(bluetooth_error(error, operation)) from error


def bluetooth_error(error, operation):
    reason = error.get_dbus_name().rsplit(".", 1)[-1]
    return {
        "AuthenticationFailed": "The device rejected the pairing code.",
        "AuthenticationRejected": "Pairing was declined on the device.",
        "AuthenticationCanceled": "Pairing was canceled on the device.",
        "AuthenticationTimeout": "The device did not respond to pairing.",
        "InProgress": "BlueZ is already working on this device.",
        "NotReady": "The Bluetooth adapter is not ready.",
        "NotAvailable": "The device is no longer available.",
        "UnknownObject": "The device is no longer available.",
        "NoReply": "The device or adapter did not respond.",
        "NotAuthorized": "BlueZ denied permission for this action.",
    }.get(reason, f"Bluetooth could not {operation} the device.")


def pair(path):
    import dbus
    import dbus.service
    from dbus.mainloop.glib import DBusGMainLoop
    from gi.repository import GLib

    DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    loop = GLib.MainLoop()
    agent_path = "/org/shinonome_shell/PairingAgent"
    device = dbus.Interface(bus.get_object("org.bluez", path), "org.bluez.Device1")
    manager = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1")
    target = "org.bluez.Agent1"

    class Rejected(dbus.DBusException):
        _dbus_error_name = "org.bluez.Error.Rejected"

    class Agent(dbus.service.Object):
        pending = None

        def ask(self, remote, kind, code, reply, reject):
            if str(remote) != path or self.pending:
                reject(Rejected())
                return
            self.pending = kind, reply, reject
            emit(prompt=kind, code=code)

        @dbus.service.method(target, in_signature="ou", out_signature="", async_callbacks=("reply", "reject"))
        def RequestConfirmation(self, remote, passkey, reply, reject):
            self.ask(remote, "confirm", f"{passkey:06}", reply, reject)

        @dbus.service.method(target, in_signature="o", out_signature="", async_callbacks=("reply", "reject"))
        def RequestAuthorization(self, remote, reply, reject):
            self.ask(remote, "confirm", "", reply, reject)

        @dbus.service.method(target, in_signature="os", out_signature="", async_callbacks=("reply", "reject"))
        def AuthorizeService(self, remote, _uuid, reply, reject):
            self.ask(remote, "confirm", "", reply, reject)

        @dbus.service.method(target, in_signature="o", out_signature="s", async_callbacks=("reply", "reject"))
        def RequestPinCode(self, remote, reply, reject):
            self.ask(remote, "pin", "", reply, reject)

        @dbus.service.method(target, in_signature="o", out_signature="u", async_callbacks=("reply", "reject"))
        def RequestPasskey(self, remote, reply, reject):
            self.ask(remote, "passkey", "", reply, reject)

        @dbus.service.method(target, in_signature="ouq", out_signature="")
        def DisplayPasskey(self, remote, passkey, entered):
            if str(remote) == path:
                emit(prompt="display", code=f"{passkey:06}")

        @dbus.service.method(target, in_signature="os", out_signature="")
        def DisplayPinCode(self, remote, code):
            if str(remote) == path:
                emit(prompt="display", code=str(code))

        @dbus.service.method(target, in_signature="", out_signature="")
        def Cancel(self):
            if self.pending:
                self.pending[2](Rejected())
                self.pending = None

        @dbus.service.method(target, in_signature="", out_signature="")
        def Release(self):
            self.Cancel()

    agent = Agent(bus, agent_path)

    def response(*_args):
        raw = sys.stdin.readline()
        update = json.loads(raw) if raw else {"reject": True}
        if update.get("reject"):
            agent.Cancel()
            device.CancelPairing(reply_handler=lambda: None, error_handler=lambda _error: None)
            loop.quit()
            return False
        if agent.pending:
            kind, reply, reject = agent.pending
            agent.pending = None
            secret = str(update.get("value", ""))
            if kind == "confirm":
                reply()
            elif kind == "passkey" and secret.isascii() and secret.isdigit() and 1 <= len(secret) <= 6:
                reply(dbus.UInt32(int(secret)))
            elif kind == "pin" and 1 <= len(secret) <= 16:
                reply(secret)
            else:
                reject(Rejected("Invalid pairing code."))
        return True

    def finished():
        emit(paired=True)
        loop.quit()

    def failed(error):
        emit(error=bluetooth_error(error, "pair with"))
        loop.quit()

    manager.RegisterAgent(agent_path, "KeyboardDisplay")
    try:
        GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, response)
        device.Pair(reply_handler=finished, error_handler=failed, timeout=65)
        loop.run()
    finally:
        manager.UnregisterAgent(agent_path)


class Interface(c.Structure):
    pass


class Message(c.Structure):
    _fields_ = [("name", c.c_char_p), ("signature", c.c_char_p), ("types", c.c_void_p)]


Interface._fields_ = [("name", c.c_char_p), ("version", c.c_int),
                      ("method_count", c.c_int), ("methods", c.POINTER(Message)),
                      ("event_count", c.c_int), ("events", c.POINTER(Message))]


def night():
    """Keep wlr-gamma-control alive until stdin closes. Wayland restores gamma on exit."""
    wl = c.CDLL("libwayland-client.so.0")
    pointer = c.c_void_p
    def native(name, result, args):
        fn = getattr(wl, "wl_" + name)
        fn.restype = result
        fn.argtypes = args
        return fn
    connect = native("display_connect", pointer, [c.c_char_p])
    disconnect = native("display_disconnect", None, [pointer])
    dispatch = native("display_dispatch", c.c_int, [pointer])
    flush = native("display_flush", c.c_int, [pointer])
    fileno = native("display_get_fd", c.c_int, [pointer])
    roundtrip = native("display_roundtrip", c.c_int, [pointer])
    listen = native("proxy_add_listener", c.c_int, [pointer, c.POINTER(pointer), pointer])
    marshal = native("proxy_marshal_flags", pointer, [pointer, c.c_uint32, pointer, c.c_uint32, c.c_uint32])
    registry_iface = Interface.in_dll(wl, "wl_registry_interface")
    output_iface = Interface.in_dll(wl, "wl_output_interface")

    methods = (Message * 2)(Message(b"set_gamma", b"h", None), Message(b"destroy", b"", None))
    events = (Message * 2)(Message(b"gamma_size", b"u", None), Message(b"failed", b"", None))
    gamma_iface = Interface(b"zwlr_gamma_control_v1", 1, 2, methods, 2, events)
    types = (pointer * 2)(c.addressof(gamma_iface), c.addressof(output_iface))
    manager_methods = (Message * 2)(Message(b"get_gamma_control", b"no", c.addressof(types)),
                                    Message(b"destroy", b"", None))
    manager_iface = Interface(b"zwlr_gamma_control_manager_v1", 1, 2, manager_methods, 0, None)
    display = connect(None)
    if not display:
        raise RuntimeError("Wayland is unavailable.")
    outputs, controls = {}, {}
    manager = None
    active = set()

    def bind(name, iface):
        return marshal(registry, 0, c.byref(iface), 1, 0, c.c_uint32(name),
                       iface.name, c.c_uint32(1), pointer())

    @c.CFUNCTYPE(None, pointer, pointer, c.c_uint32)
    def ramp(_data, control, size):
        if not 1 < size <= 65536:
            return
        table = array.array("H", (round(i * 65535 * factor / (size - 1))
                                   for factor in (1, 0.78, 0.54) for i in range(size)))
        fd = os.memfd_create("shinonome-shell-gamma", os.MFD_CLOEXEC)
        try:
            with os.fdopen(fd, "wb") as file:
                file.write(table.tobytes())
                file.flush()
                file.seek(0)
                marshal(control, 0, None, 1, 0, c.c_int(fd))
        except OSError:
            return
        active.add(control)

    @c.CFUNCTYPE(None, pointer, pointer)
    def failed(_data, control):
        active.discard(control)
        marshal(control, 1, None, 1, 1)
        for name, current in list(controls.items()):
            if current == control:
                del controls[name]

    def attach(name):
        control = marshal(manager, 0, c.byref(gamma_iface), 1, 0, pointer(), pointer(outputs[name]))
        if control:
            controls[name] = control
            listen(control, gamma_listeners, None)

    @c.CFUNCTYPE(None, pointer, pointer, c.c_uint32, c.c_char_p, c.c_uint32)
    def announced(_data, _proxy, name, interface, _version):
        nonlocal manager
        if interface == manager_iface.name:
            manager = bind(name, manager_iface)
        elif interface == b"wl_output":
            outputs[name] = bind(name, output_iface)
            if outputs[name]:
                listen(outputs[name], output_listeners, None)
            if outputs[name] and manager and started:
                attach(name)

    @c.CFUNCTYPE(None, pointer, pointer, c.c_uint32)
    def removed(_data, _proxy, name):
        output = outputs.pop(name, None)
        control = controls.pop(name, None)
        if control:
            active.discard(control)
            marshal(control, 1, None, 1, 1)
        if output:
            native("proxy_destroy", None, [pointer])(output)

    def callbacks(*funcs):
        return (pointer * len(funcs))(*(c.cast(fn, pointer) for fn in funcs))

    @c.CFUNCTYPE(None, pointer, pointer, c.c_int, c.c_int, c.c_int, c.c_int,
                 c.c_int, c.c_char_p, c.c_char_p, c.c_int)
    def geometry(*_args):
        pass

    @c.CFUNCTYPE(None, pointer, pointer, c.c_uint32, c.c_int, c.c_int, c.c_int)
    def mode(*_args):
        pass

    started = False
    gamma_listeners = callbacks(ramp, failed)
    output_listeners = callbacks(geometry, mode)
    registry_listeners = callbacks(announced, removed)
    try:
        registry = marshal(display, 1, c.byref(registry_iface), 1, 0, pointer())
        listen(registry, registry_listeners, None)
        if roundtrip(display) < 0 or not manager:
            raise RuntimeError("The compositor does not expose gamma control.")
        started = True
        for name, output in outputs.items():
            if output:
                attach(name)
        if roundtrip(display) < 0 or roundtrip(display) < 0 or not active:
            raise RuntimeError("Gamma control is unavailable or already in use.")
        emit(ready=True)
        fd = fileno(display)
        while active:
            flush(display)
            ready, _, _ = select.select([sys.stdin, fd], [], [])
            if sys.stdin in ready:
                return
            if dispatch(display) < 0:
                return
        raise RuntimeError("The compositor released gamma control.")
    finally:
        disconnect(display)


if __name__ == "__main__":
    try:
        {"info": info, "brightness": lambda: brightness(*sys.argv[2:]), "set-avatar": lambda: set_avatar(sys.argv[2]), "remove-avatar": remove_avatar, "notification-owner": notification_owner, "night": night, "idle": idle, "pair": lambda: pair(sys.argv[2]),
         "bluetooth": lambda: bluetooth(*sys.argv[2:4])}[sys.argv[1]]()
    except Exception as error:
        emit(error=str(error))
        sys.exit(1)

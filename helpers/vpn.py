#!/usr/bin/python3 -I
"""Subscription storage and system TUN control for Shinonome Shell."""

import base64
import binascii
from concurrent.futures import ThreadPoolExecutor
import contextlib
import fcntl
import http.client
import ipaddress
import json
import os
from pathlib import Path
import re
import select
import shutil
import signal
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import time
from urllib.error import URLError
from urllib.parse import parse_qsl, unquote, urlencode, urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener
from uuid import UUID, uuid4

BACKEND = "/usr/bin/sing-box"
XRAY = "/usr/bin/xray"
CONTROLLER = "/usr/libexec/shinonome-vpn"
SERVICE = "shinonome-vpn"
SERVICE_FILE = Path("/etc/init.d") / SERVICE
RUN = Path("/run/shinonome-vpn")
PROFILE = RUN / "private" / "config.json"
SESSION = RUN / "session.json"
INTERFACE = "shinonome-vpn"
NFT_TABLE = "sing-box"
BYPASS_MARK = 0x2024
DNS_SERVER = "1.1.1.1"
MAX_DOWNLOAD = 2 * 1024 * 1024
MAX_LINK = 8192
MAX_SERVERS = 2000
ENV = {"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "LANG": "C"}
UNKNOWN = "Could not complete the VPN request."
PROTOCOLS = {"vless": "VLESS", "vmess": "VMess", "trojan": "Trojan", "shadowsocks": "Shadowsocks"}


class VpnError(Exception):
    pass


def atomic_json(path, value, mode=0o600):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        try:
            os.fchmod(handle.fileno(), mode)
            json.dump(value, handle, ensure_ascii=True)
            handle.flush()
            os.fsync(handle.fileno())
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def load_json(path, default=None):
    try:
        return json.loads(path.read_text())
    except FileNotFoundError:
        return default


def decode64(value):
    value = "".join(value.split())
    return base64.b64decode(value + "=" * (-len(value) % 4), altchars=b"-_", validate=True)


def clean_label(value):
    return "".join(ch for ch in str(value) if ch.isprintable()).strip()[:120]


def endpoint(value):
    if not isinstance(value, str) or not value or len(value) > 253:
        raise ValueError()
    try:
        return str(ipaddress.ip_address(value))
    except ValueError:
        name = value.rstrip(".").encode("idna").decode().lower()
        if not re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)*", name):
            raise ValueError() from None
        return name


def field(value, limit=4096):
    if not isinstance(value, str) or len(value) > limit or any(ord(ch) < 32 or ord(ch) == 127 for ch in value):
        raise ValueError()
    return value


def tls_options(options, security, host):
    if security in ("", "none"):
        return {}
    if security not in ("tls", "reality"):
        raise ValueError()
    tls = {"enabled": True, "server_name": endpoint(options.get("sni") or host)}
    alpn = options.get("alpn")
    if alpn:
        tls["alpn"] = [field(item.strip(), 32) for item in alpn.split(",")]
    fingerprint = options.get("fp") or ("chrome" if security == "reality" else "")
    if fingerprint:
        tls["utls"] = {"enabled": True, "fingerprint": field(fingerprint, 24)}
    if security == "reality":
        key = options.get("pbk", "")
        short_id = options.get("sid", "")
        if len(decode64(key)) != 32 or not re.fullmatch(r"(?:[0-9a-fA-F]{2}){0,8}", short_id):
            raise ValueError()
        tls["reality"] = {"enabled": True, "public_key": key, "short_id": short_id}
    return {"tls": tls}


def transport_options(kind, options):
    if kind in ("", "raw", "tcp"):
        if options.get("headerType", "none") not in ("", "none"):
            raise ValueError()
        return {}
    transport = {"type": kind}
    if kind == "grpc":
        if options.get("mode", "gun") not in ("", "gun"):
            raise ValueError()
        transport["service_name"] = field(options.get("serviceName") or options.get("path", ""), 256)
    elif kind in ("ws", "http", "httpupgrade", "h2"):
        transport["path"] = field(options.get("path") or "/")
        host = options.get("host", "")
        if kind in ("http", "h2"):
            transport["type"] = "http"
            if host:
                transport["host"] = [field(item.strip(), 253) for item in host.split(",")]
        elif host:
            if kind == "ws":
                transport["headers"] = {"Host": field(host, 253)}
            else:
                transport["host"] = field(host, 253)
    elif kind != "quic":
        raise ValueError()
    return {"transport": transport}


def shadowsocks(link):
    body, _, name = link.removeprefix("ss://").partition("#")
    if "@" not in body.split("?", 1)[0]:
        body = decode64(body.split("?", 1)[0].rstrip("/")).decode()
    credentials, sep, address = body.rpartition("@")
    if not sep:
        raise ValueError()
    credentials = unquote(credentials)
    if ":" not in credentials:
        credentials = decode64(credentials).decode()
    method, _, password = credentials.partition(":")
    uri = urlsplit("ss://" + address)
    options = dict(parse_qsl(uri.query, max_num_fields=40))
    plugin = options.get("plugin", "").split(";", 1)
    outbound = {"method": field(method, 64), "password": field(password)}
    if not method or not password:
        raise ValueError()
    if plugin[0]:
        if plugin[0] not in ("obfs-local", "v2ray-plugin"):
            raise ValueError()
        outbound.update(plugin=plugin[0], plugin_opts=field(plugin[1] if len(plugin) > 1 else "", 1024))
    return "shadowsocks", uri.hostname, uri.port, unquote(name), options, outbound


def vmess(link):
    value = json.loads(decode64(link.removeprefix("vmess://")))
    if not isinstance(value, dict):
        raise ValueError()
    host = endpoint(value["add"])
    options = {key: value.get(key, "") for key in ("sni", "fp", "host", "path", "alpn", "country")}
    options["headerType"] = value.get("type") or "none"
    security = field(value.get("scy") or "auto", 32)
    if security not in ("auto", "none", "zero", "aes-128-gcm", "chacha20-poly1305", "aes-128-ctr"):
        raise ValueError()
    alter_id = int(value.get("aid") or 0)
    if not 0 <= alter_id <= 65535:
        raise ValueError()
    outbound = {"uuid": str(UUID(value["id"])), "security": security, "alter_id": alter_id}
    outbound.update(tls_options(options, value.get("tls") or "", host))
    outbound.update(transport_options(value.get("net") or "tcp", options))
    return "vmess", host, value["port"], value.get("ps", ""), options, outbound


def parse_link(link):
    if not isinstance(link, str) or len(link) > MAX_LINK or any(ord(ch) < 32 for ch in link):
        raise ValueError()
    if link.startswith("ss://"):
        kind, host, port, name, options, outbound = shadowsocks(link)
    elif link.startswith("vmess://"):
        kind, host, port, name, options, outbound = vmess(link)
    else:
        uri = urlsplit(link)
        kind, host, port, name = uri.scheme, endpoint(uri.hostname), uri.port, unquote(uri.fragment)
        if kind not in ("vless", "trojan") or uri.password is not None or not uri.username:
            raise ValueError()
        options = dict(parse_qsl(uri.query, max_num_fields=40))
        credential = unquote(uri.username)
        if kind == "vless":
            flow = options.get("flow", "")
            if flow not in ("", "xtls-rprx-vision") or options.get("encryption", "none") not in ("", "none"):
                raise ValueError()
            outbound = {"uuid": str(UUID(credential)), "flow": flow}
        else:
            outbound = {"password": field(credential)}
        outbound.update(tls_options(options, options.get("security", "tls" if kind == "trojan" else ""), host))
        outbound.update(transport_options(options.get("type", "tcp"), options))
    host = endpoint(host)
    port = int(port)
    if not 0 < port <= 65535:
        raise ValueError()
    outbound.update(type=kind, tag="selected", server=host, server_port=port)
    try:
        ipaddress.ip_address(host)
    except ValueError:
        outbound["domain_resolver"] = "bootstrap"
    label = clean_label(name) or host
    country = clean_label(options.get("country", "")).upper()
    if not re.fullmatch(r"[A-Z]{2}", country):
        flag = re.search(r"[🇦-🇿]{2}", label)
        country = "".join(chr(ord(ch) - ord("🇦") + ord("A")) for ch in flag[0]) if flag else ""
    return outbound, {"name": label, "country": country, "protocol": PROTOCOLS[kind]}


def parse_subscription(payload, previous):
    text = payload.decode("utf-8-sig").strip()
    if "://" not in text:
        text = decode64(text).decode("utf-8-sig")
    old = {}
    for server in previous:
        with contextlib.suppress(ValueError, KeyError, TypeError, AttributeError):
            config, _ = parse_link(server["link"])
            old[json.dumps(config, sort_keys=True)] = server["id"]
    found, seen, skipped = [], set(), 0
    for line in text.splitlines():
        link = line.strip()
        if not link or link.startswith("#"):
            continue
        try:
            config, info = parse_link(link)
        except (ValueError, KeyError, TypeError, AttributeError, binascii.Error):
            skipped += 1
            continue
        key = json.dumps(config, sort_keys=True)
        if key not in seen:
            found.append({**info, "id": old.get(key) or uuid4().hex, "link": link})
            seen.add(key)
        if len(found) > MAX_SERVERS:
            raise VpnError("The subscription contains too many servers.")
    if not found:
        raise VpnError("The subscription contains no supported server links.")
    return found, skipped


def subscription_url(value):
    try:
        uri = urlsplit(field(value, MAX_LINK))
        if uri.scheme == "https" and uri.hostname and not uri.username and not uri.password and not uri.fragment:
            return uri
    except ValueError:
        pass
    raise VpnError("Enter an HTTPS subscription URL.")


class HttpsOnly(HTTPRedirectHandler):
    max_redirections = 5

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        subscription_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def download(url, previous):
    uri = subscription_url(url)
    request = Request(url, headers={"User-Agent": "sing-box", "Accept": "text/plain, */*"})
    try:
        deadline = time.monotonic() + 20
        with build_opener(ProxyHandler({}), HttpsOnly()).open(request, timeout=5) as response:
            payload = bytearray()
            while len(payload) <= MAX_DOWNLOAD:
                if time.monotonic() >= deadline:
                    raise VpnError("The subscription download timed out.")
                chunk = response.read1(65536)
                if not chunk:
                    break
                payload.extend(chunk)
        if len(payload) > MAX_DOWNLOAD:
            raise VpnError("The subscription is too large.")
        servers, skipped = parse_subscription(payload, previous)
    except (URLError, TimeoutError, OSError):
        raise VpnError("Could not download the subscription.") from None
    except (ValueError, binascii.Error):
        raise VpnError("The subscription format is not supported.") from None
    return uri.hostname, servers, skipped


def user_store():
    config = os.environ.get("XDG_CONFIG_HOME")
    base = Path(config) if config and Path(config).is_absolute() else Path.home() / ".config"
    path = base / "shinonome-shell" / "vpn"
    path.mkdir(parents=True, mode=0o700, exist_ok=True)
    path.chmod(0o700)
    return path


@contextlib.contextmanager
def locked(directory):
    with (directory / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


def process_start(pid):
    info = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return info[19] if info[0] != "Z" else ""


def process_alive(entry):
    try:
        return bool(entry and entry["start"] and process_start(entry["pid"]) == entry["start"])
    except (OSError, ValueError, KeyError, IndexError):
        return False


def session():
    current = load_json(SESSION, {})
    return current if process_alive(current) else {}


def interface_ready():
    try:
        return socket.if_nametoindex(INTERFACE) > 0
    except OSError:
        return False


def competing_tunnel():
    for entry in Path("/proc/net/dev").read_text().splitlines()[2:]:
        name = entry.rpartition(":")[0].strip()
        if name == INTERFACE:
            continue
        device = Path("/sys/class/net") / name
        with contextlib.suppress(OSError, ValueError):
            if int((device / "tun_flags").read_text(), 16) & 1 and (device / "carrier").read_text().strip() == "1":
                return name
    return ""


def public_status():
    current = session()
    relay = current.get("relay")
    return {"active": current.get("id", "") if interface_ready() else "",
            "interrupted": bool(relay and not process_alive(relay)),
            "available": os.access(BACKEND, os.X_OK) and os.access(CONTROLLER, os.X_OK) and bool(shutil.which("pkexec")),
            "tun": os.path.exists("/dev/net/tun"),
            "competingTunnel": competing_tunnel()}


def public_data(subscriptions):
    return [
        {"id": sub["id"], "name": sub["name"], "skipped": sub.get("skipped", 0),
         "servers": [{key: srv[key] for key in ("id", "name", "protocol", "country")} for srv in sub["servers"]]}
        for sub in subscriptions
    ]


BOOTSTRAP_RESOLVERS = (
    ("1.1.1.1", "one.one.one.one", "/dns-query"),
    ("2606:4700:4700::1111", "one.one.one.one", "/dns-query"),
    ("8.8.8.8", "dns.google", "/resolve"),
    ("2001:4860:4860::8888", "dns.google", "/resolve"),
)


def bootstrap_socket(address, port, system, timeout):
    family = socket.AF_INET6 if address.version == 6 else socket.AF_INET
    sock = socket.socket(family, socket.SOCK_STREAM)
    try:
        sock.settimeout(timeout)
        if system:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_MARK, BYPASS_MARK)
        sock.connect((str(address), port))
        return sock
    except OSError:
        sock.close()
        raise


def bootstrap_query(resolver, name, record_type, system, tls):
    address, hostname, path = resolver
    query = urlencode({"name": name + ".", "type": record_type})
    try:
        with bootstrap_socket(ipaddress.ip_address(address), 443, system, 2) as sock:
            with tls.wrap_socket(sock, server_hostname=hostname) as secure:
                secure.sendall((f"GET {path}?{query} HTTP/1.1\r\nHost: {hostname}\r\n"
                                "Accept: application/dns-json\r\nConnection: close\r\n\r\n").encode("ascii"))
                with http.client.HTTPResponse(secure) as response:
                    response.begin()
                    if response.status != 200:
                        return ()
                    result = json.loads(response.read(65536))
        if result["Status"] != 0:
            return ()
        return tuple(ipaddress.ip_address(row["data"]) for row in result.get("Answer", [])
                     if row["type"] == record_type)
    except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError):
        return ()


def resolve_reality_server(host, port, system):
    try:
        return str(ipaddress.ip_address(host))
    except ValueError:
        pass
    tls = ssl.create_default_context()
    with ThreadPoolExecutor(max_workers=len(BOOTSTRAP_RESOLVERS) * 2) as pool:
        queries = [pool.submit(bootstrap_query, resolver, host, record_type, system, tls)
                   for resolver in BOOTSTRAP_RESOLVERS for record_type in (1, 28)]
        addresses = list(dict.fromkeys(address for job in queries for address in job.result()))
    if not addresses:
        raise VpnError("Bootstrap DNS returned no usable address for the REALITY server.")
    if len(addresses) == 1:
        return str(addresses[0])
    deadline = time.monotonic() + 3
    for address in addresses:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        with contextlib.suppress(OSError):
            with bootstrap_socket(address, port, system, min(0.65, remaining)):
                return str(address)
    raise VpnError("None of the resolved REALITY server addresses could be reached.")


def xray_config(outbound, sock_port, password, system):
    tls = outbound["tls"]
    reality = tls["reality"]
    transport = outbound.get("transport", {})
    stream = {"network": transport.get("type", "raw"), "security": "reality",
              "realitySettings": {"fingerprint": tls["utls"]["fingerprint"],
                                  "serverName": tls["server_name"], "password": reality["public_key"],
                                  "shortId": reality["short_id"]}}
    if transport.get("type") == "grpc":
        stream["grpcSettings"] = {"serviceName": transport["service_name"]}
    address = resolve_reality_server(outbound["server"], outbound["server_port"], system)
    if system:
        stream["sockopt"] = {"mark": BYPASS_MARK}
    return {"log": {"loglevel": "none", "access": "none", "error": "none"},
            "inbounds": [{"protocol": "socks", "listen": "127.0.0.1", "port": sock_port,
                          "settings": {"auth": "password", "accounts": [{"user": "vpn", "pass": password}], "udp": True}}],
            "outbounds": [{"protocol": "vless",
                           "settings": {"address": address, "port": outbound["server_port"], "id": outbound["uuid"],
                                        "flow": outbound["flow"], "encryption": "none"},
                           "streamSettings": stream}]}


def terminate(process, timeout=2, force=False):
    if process and process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            if not force:
                raise
            process.kill()
            process.wait()


def start_relay(config, directory, system):
    outbound = config["outbounds"][0]
    if (not os.access(XRAY, os.X_OK) or outbound["type"] != "vless" or
            not outbound.get("tls", {}).get("reality") or outbound.get("transport", {}).get("type") not in (None, "grpc")):
        return None
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    password = uuid4().hex
    path = directory / "relay.json"
    atomic_json(path, xray_config(outbound, port, password, system))
    process = subprocess.Popen([XRAY, "run", "-c", str(path)], cwd=directory, env=ENV, start_new_session=system,
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        deadline = time.monotonic() + 2
        while process.poll() is None and time.monotonic() < deadline:
            try:
                with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                    config["outbounds"][0] = {"type": "socks", "tag": "selected", "server": "127.0.0.1",
                                              "server_port": port, "version": "5", "username": "vpn",
                                              "password": password}
                    return process
            except OSError:
                time.sleep(0.05)
        raise VpnError("Could not start the Xray REALITY connection.")
    except (OSError, VpnError):
        terminate(process, force=True)
        raise


def latency(link):
    outbound, _ = parse_link(link)
    config = config_for(outbound)
    del config["inbounds"]
    del config["route"]["rules"]
    relay = None
    with tempfile.TemporaryDirectory() as temporary:
        directory = Path(temporary)
        try:
            relay = start_relay(config, directory, False)
            profile = directory / "probe.json"
            atomic_json(profile, config)
            start = time.monotonic()
            subprocess.run([BACKEND, "tools", "fetch", "-c", str(profile), "-o", "selected",
                            "https://" + DNS_SERVER + "/cdn-cgi/trace"],
                           cwd=directory, env=ENV, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=6, check=True)
            return round((time.monotonic() - start) * 1000)
        except (OSError, subprocess.SubprocessError):
            return -1
        finally:
            terminate(relay, force=True)


def control(action, **request):
    if not public_status()["available"]:
        raise VpnError("Install sing-box and the Shinonome VPN integration.")
    result = subprocess.run(["pkexec", CONTROLLER, action], input=json.dumps(request) + "\n",
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
    if result.returncode in (126, 127):
        raise VpnError("VPN authorization was cancelled or unavailable.")
    if result.returncode:
        try:
            error = json.loads(result.stdout)["error"]
        except (ValueError, KeyError):
            error = "The system VPN service failed."
        raise VpnError(error)


def config_for(outbound):
    return {
        "log": {"disabled": True},
        "dns": {"servers": [
            {"type": "https", "tag": "bootstrap", "server": DNS_SERVER},
            {"type": "https", "tag": "tunnel-dns", "server": DNS_SERVER, "detour": "selected"},
        ], "final": "tunnel-dns"},
        "inbounds": [{"type": "tun", "tag": "tun", "interface_name": INTERFACE,
                      "address": ["172.30.255.1/30", "fd12:8ee1:7fb3::1/126"],
                      "auto_route": True, "auto_redirect": True, "auto_redirect_output_mark": BYPASS_MARK,
                      "strict_route": True}],
        "outbounds": [outbound, {"type": "direct", "tag": "direct"}],
        "route": {"auto_detect_interface": True, "default_domain_resolver": "tunnel-dns", "rules": [
            {"action": "sniff"},
            {"protocol": "dns", "action": "hijack-dns"},
            {"ip_is_private": True, "outbound": "direct"},
        ], "final": "selected"},
    }


def stop_record(process):
    if process_alive(process):
        try:
            with os.fdopen(os.pidfd_open(process["pid"]), "rb") as pid:
                if process_alive(process):
                    signal.pidfd_send_signal(pid.fileno(), signal.SIGTERM)
                    if not select.select([pid], [], [], 12)[0]:
                        raise VpnError("The VPN service did not stop.")
        except (ProcessLookupError, FileNotFoundError):
            pass


def root_stop():
    current = load_json(SESSION, {})
    stop_record(current)
    stop_record(current.get("relay"))
    SESSION.unlink(missing_ok=True)


def nft_ready(nft):
    return subprocess.run([nft, "list", "table", "inet", NFT_TABLE], env=ENV,
                          stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, timeout=2).returncode == 0


def verify_tunnel():
    question = b"\x07example\x03com\x00\x00\x01\x00\x01"
    for _ in range(2):
        transaction = os.urandom(2)
        packet = transaction + struct.pack("!5H", 0x0100, 1, 0, 0, 0) + question
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
                probe.settimeout(3)
                probe.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, INTERFACE.encode() + b"\0")
                probe.connect((DNS_SERVER, 53))
                probe.sendall(packet)
                response = probe.recv(4096)
            if len(response) >= 12 and response[:2] == transaction:
                flags, _, answers = struct.unpack_from("!3H", response, 2)
                if flags & 0x8000 and flags & 0xf == 0 and answers:
                    return
        except OSError:
            pass
    raise VpnError("The server did not pass traffic through the TUN. Try another server.")


def require_free_tunnel():
    other = competing_tunnel()
    if other:
        raise VpnError("Disconnect the other active TUN (" + other + ") before connecting.")


def root_start():
    if session():
        return
    nft = shutil.which("nft", path=ENV["PATH"])
    if not nft:
        raise VpnError("Install nftables to start the VPN.")
    require_free_tunnel()
    if interface_ready() or nft_ready(nft):
        raise VpnError("Another sing-box TUN is already active.")
    profile = load_json(PROFILE)
    if not profile:
        raise VpnError("Select a server from the VPN menu first.")
    root_stop()
    process = relay = None
    config = load_json(PROFILE.parent / "sing-box.json")
    with tempfile.TemporaryDirectory(dir=PROFILE.parent) as temporary:
        directory = Path(temporary)
        try:
            relay = start_relay(config, directory, True)
            ready_config = directory / "tun.json"
            atomic_json(ready_config, config)
            process = subprocess.Popen([BACKEND, "run", "-c", str(ready_config)], cwd=PROFILE.parent, env=ENV,
                                       start_new_session=True, stdin=subprocess.DEVNULL,
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            state = {"id": profile["id"], "pid": process.pid, "start": process_start(process.pid)}
            if relay:
                state["relay"] = {"pid": relay.pid, "start": process_start(relay.pid)}
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                if process.poll() is not None:
                    break
                if interface_ready() and nft_ready(nft) and process.poll() is None:
                    verify_tunnel()
                    if process.poll() is not None:
                        break
                    atomic_json(SESSION, state, 0o644)
                    return
                time.sleep(0.05)
            raise VpnError("Could not start the system TUN. Check routing and nftables support.")
        except (OSError, VpnError, subprocess.SubprocessError):
            try:
                terminate(process, timeout=12)
            finally:
                terminate(relay, force=True)
            raise


def openrc(executable, *args):
    return subprocess.run([executable, *args], cwd="/", env=ENV, stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=45)


def service_error(output, action):
    for line in output.splitlines():
        start = line.find('{"error":')
        if start >= 0:
            with contextlib.suppress(ValueError, TypeError, KeyError):
                return json.JSONDecoder().raw_decode(line[start:])[0]["error"]
    return "The OpenRC VPN service could not " + action + "."


def system_service(action):
    rc = shutil.which("rc-service", path=ENV["PATH"])
    if rc and SERVICE_FILE.is_file():
        if action == "start" and not session():
            openrc(rc, "--ifstarted", SERVICE, "stop")
        result = openrc(rc, SERVICE, action)
        if result.returncode or (action == "start" and not session()) or (action == "stop" and session()):
            raise VpnError(service_error(result.stdout, action))
    elif action == "start":
        root_start()
    else:
        root_stop()


def save_profile(profile, config):
    atomic_json(PROFILE.parent / "sing-box.json", config)
    atomic_json(PROFILE, profile)


def root_apply(action, request):
    RUN.mkdir(mode=0o755, exist_ok=True)
    RUN.chmod(0o755)
    PROFILE.parent.mkdir(mode=0o700, exist_ok=True)
    with locked(PROFILE.parent):
        current = session()
        if action == "disconnect":
            if current or PROFILE.exists():
                system_service("stop")
            PROFILE.unlink(missing_ok=True)
            (PROFILE.parent / "sing-box.json").unlink(missing_ok=True)
            return {}
        if not os.path.exists("/dev/net/tun"):
            raise VpnError("The kernel TUN device /dev/net/tun is unavailable.")
        if not os.access(BACKEND, os.X_OK):
            raise VpnError("Install sing-box to start the VPN.")
        nft = shutil.which("nft", path=ENV["PATH"])
        if not nft:
            raise VpnError("Install nftables to start the VPN.")
        require_free_tunnel()
        if not current and (interface_ready() or nft_ready(nft)):
            raise VpnError("Another sing-box TUN is already active.")
        outbound, _ = parse_link(request["link"])
        server_id = UUID(request["id"]).hex
        config = config_for(outbound)
        with tempfile.NamedTemporaryFile(dir=PROFILE.parent, mode="w") as check:
            json.dump(config, check)
            check.flush()
            result = subprocess.run([BACKEND, "check", "-c", check.name], cwd=PROFILE.parent, env=ENV,
                                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                    stderr=subprocess.DEVNULL, timeout=8)
        if result.returncode:
            raise VpnError("sing-box rejected this server configuration.")
        old_profile = load_json(PROFILE) if current else None
        old_config = load_json(PROFILE.parent / "sing-box.json") if old_profile else None
        if current:
            system_service("stop")
        try:
            save_profile({"id": server_id}, config)
            system_service("start")
        except (OSError, VpnError, subprocess.SubprocessError):
            if not session():
                if old_profile and old_config:
                    save_profile(old_profile, old_config)
                    with contextlib.suppress(OSError, VpnError, subprocess.SubprocessError):
                        system_service("start")
                else:
                    PROFILE.unlink(missing_ok=True)
                    (PROFILE.parent / "sing-box.json").unlink(missing_ok=True)
            raise
    return {}


def user_request(action, request):
    if action == "status":
        return public_status()
    path = user_store()
    store = path / "subscriptions.json"
    if action in ("connect", "probe"):
        server = next((srv for sub in load_json(store, []) for srv in sub["servers"]
                       if srv["id"] == request["id"]), None)
        if not server:
            raise VpnError("This server is no longer in the subscription.")
        if action == "probe":
            return {"id": server["id"], "latency": latency(server["link"])}
        control(action, id=server["id"], link=server["link"])
        return public_status()
    if action == "disconnect":
        control(action)
        return public_status()
    if action not in ("list", "add", "refresh", "remove"):
        raise VpnError(UNKNOWN)
    with locked(path):
        subscriptions = load_json(store, [])
        if action == "add":
            url = request["url"].strip()
            if any(sub["url"] == url for sub in subscriptions):
                raise VpnError("This subscription already exists.")
            if len(subscriptions) >= 32:
                raise VpnError("The subscription limit has been reached.")
            name, servers, skipped = download(url, [])
            subscriptions.append({"id": uuid4().hex, "url": url, "name": name, "servers": servers, "skipped": skipped})
        elif action in ("refresh", "remove"):
            sub = next((item for item in subscriptions if item["id"] == request["id"]), None)
            if sub is None:
                raise VpnError("This subscription no longer exists.")
            active = public_status()["active"]
            if action == "refresh":
                _, servers, skipped = download(sub["url"], sub["servers"])
                if any(srv["id"] == active for srv in sub["servers"]) and not any(srv["id"] == active for srv in servers):
                    raise VpnError("Disconnect the active server before replacing it.")
                sub.update(servers=servers, skipped=skipped)
            else:
                if any(srv["id"] == active for srv in sub["servers"]):
                    raise VpnError("Disconnect the active server before removing its subscription.")
                subscriptions.remove(sub)
        if action != "list":
            atomic_json(store, subscriptions)
    return {"subscriptions": public_data(subscriptions), **public_status()}


def main():
    os.umask(0o077)
    try:
        action = sys.argv[1]
        if os.geteuid() == 0:
            if action in ("start-service", "stop-service", "status-service") and "PKEXEC_UID" not in os.environ:
                if action == "start-service":
                    root_start()
                elif action == "stop-service":
                    root_stop()
                elif not session() or not interface_ready():
                    return 1
                return 0
            if action not in ("connect", "disconnect") or "PKEXEC_UID" not in os.environ:
                raise VpnError(UNKNOWN)
        else:
            if action not in ("list", "status", "add", "refresh", "remove", "probe", "connect", "disconnect"):
                raise VpnError(UNKNOWN)
        request = {} if action in ("list", "status", "disconnect") else json.loads(sys.stdin.readline(64 * 1024))
        result = root_apply(action, request) if os.geteuid() == 0 else user_request(action, request)
        print(json.dumps(result, ensure_ascii=True))
        return 0
    except VpnError as error:
        print(json.dumps({"error": str(error)}))
    except Exception:
        print(json.dumps({"error": UNKNOWN}))
    return 1


if __name__ == "__main__":
    sys.exit(main())

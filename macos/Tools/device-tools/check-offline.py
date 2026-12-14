#!/usr/bin/env python3
"""Exercise the candidate through an isolated mock usbmuxd socket."""
import os
from pathlib import Path
import plistlib
import socket
import struct
import subprocess
import sys
import tempfile

runtime = Path(sys.argv[1]).resolve()
udid = "1" * 40
header = struct.Struct("<IIII")
device = {"Properties": {"DeviceID": 1, "ConnectionType": "USB", "SerialNumber": udid}}

def reply_mux(reader, conn, expected, response):
    size, version, message, tag = header.unpack(reader.read(header.size))
    assert (version, message) == (1, 8)
    assert plistlib.loads(reader.read(size - header.size))["MessageType"] == expected
    payload = plistlib.dumps(response)
    conn.sendall(header.pack(header.size + len(payload), 1, 8, tag) + payload)

def reply_lockdown(reader, conn, expected, key=None, **response):
    size, = struct.unpack(">I", reader.read(4))
    request = plistlib.loads(reader.read(size))
    assert request["Request"] == expected and request.get("Key") == key
    payload = plistlib.dumps(dict(Request=expected, **response))
    conn.sendall(struct.pack(">I", len(payload)) + payload)


with tempfile.TemporaryDirectory(prefix="ipa-device-") as temporary:
    path = str(Path(temporary) / "mux")
    env = dict(PATH="/usr/bin:/bin:/usr/sbin:/sbin", HOME=temporary,
               USBMUXD_SOCKET_ADDRESS="UNIX:" + path)
    def run(name, *args):
        return subprocess.run([str(runtime / name), *args], env=env,
                              capture_output=True, text=True, timeout=8)

    result = run("idevice_id", "-l")
    assert result.returncode != 0 and "Unable to retrieve device list" in result.stderr, result
    with socket.socket(socket.AF_UNIX) as server:
        server.bind(path)
        server.listen()
        server.settimeout(8)
        for devices, name, args in [
            ([], "idevice_id", ["-l"]),
            ([device],
             "idevice_id", ["-l"]),
            ([], "ideviceinfo", ["-u", udid, "-k", "DeviceName"]),
            ([device], "ideviceinfo", ["-s", "-u", udid, "-k", "DeviceName"]),
        ]:
            with subprocess.Popen([str(runtime / name), *args], env=env, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE) as child:
                try:
                    conn, _ = server.accept()
                    with conn, conn.makefile("rb") as reader:
                        conn.settimeout(8)
                        reply_mux(reader, conn, "ListDevices", {"DeviceList": devices})
                    if name == "ideviceinfo" and devices:
                        conn, _ = server.accept()
                        with conn, conn.makefile("rb") as reader:
                            conn.settimeout(8)
                            reply_mux(reader, conn, "Connect", {"MessageType": "Result", "Number": 0})
                            reply_lockdown(reader, conn, "QueryType", Type="com.apple.mobile.lockdown")
                            for key, value in [("ProductVersion", "18.0"), ("DeviceClass", "iPhone"),
                                               ("DeviceName", "Synthetic iPhone")]:
                                reply_lockdown(reader, conn, "GetValue", key, Value=value)
                            stdout, stderr = child.communicate(timeout=8)
                    else:
                        stdout, stderr = child.communicate(timeout=8)
                    if name == "idevice_id":
                        assert child.returncode == 0 and stdout.strip() == (udid if devices else ""), (stdout, stderr)
                    elif devices:
                        assert child.returncode == 0 and stdout.strip() == "Synthetic iPhone", (stdout, stderr)
                    else:
                        assert child.returncode != 0 and "not found" in stderr, (stdout, stderr)
                finally:
                    if child.poll() is None:
                        child.kill()
    installer = run("ideviceinstaller", "--help")
    assert installer.returncode == 0 and "install PATH" in installer.stdout + installer.stderr, installer
print("PASS: isolated USB discovery, empty device list, socket failure, iPhone info and missing-device handling and installer CLI")

#!/usr/bin/env python3
"""Test the USB lockdown TLS pin using only locally generated identities."""
import os
from pathlib import Path
import plistlib
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import threading

probe = Path(sys.argv[1]).resolve()
header = struct.Struct("<IIII")
udid = "1" * 40
device = {"Properties": {"DeviceID": 1, "ConnectionType": "USB", "SerialNumber": udid}}

def generate(directory, name, subject):
    cert = directory / (name + ".pem")
    key = directory / (name + ".key")
    subprocess.run(["/usr/bin/openssl", "req", "-new", "-x509", "-newkey", "rsa:2048",
                    "-nodes", "-subj", subject, "-days", "1", "-keyout", str(key),
                    "-out", str(cert)], check=True, capture_output=True)
    return cert, key

def lockdown_packet(reader, conn, expected, **response):
    size, = struct.unpack(">I", reader.read(4))
    request = plistlib.loads(reader.read(size))
    assert request["Request"] == expected, request["Request"]
    payload = plistlib.dumps(dict(Request=expected, **response))
    conn.sendall(struct.pack(">I", len(payload)) + payload)

def run_case(directory, root, peer, paired_cert, expected):
    path = str(directory / "mux")
    record = plistlib.dumps({"HostID": "local-test", "RootCertificate": root[0].read_bytes(),
                             "RootPrivateKey": root[1].read_bytes(), "DeviceCertificate": paired_cert})
    errors = []
    successful_tls = []
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(path)
        listener.listen()
        listener.settimeout(0.2)
        finished = threading.Event()

        def connection(conn):
            conn.settimeout(5)
            with conn, conn.makefile("rb") as reader:
                size, version, message, tag = header.unpack(reader.read(header.size))
                assert (version, message) == (1, 8)
                request = plistlib.loads(reader.read(size - header.size))
                kind = request["MessageType"]
                responses = {"ListDevices": {"DeviceList": [device]},
                             "ReadPairRecord": {"PairRecordData": record},
                             "ReadBUID": {"BUID": "synthetic-buid"},
                             "Connect": {"MessageType": "Result", "Number": 0}}
                payload = plistlib.dumps(responses[kind])
                conn.sendall(header.pack(16 + len(payload), 1, 8, tag) + payload)
                if kind != "Connect":
                    return
                lockdown_packet(reader, conn, "QueryType", Type="com.apple.mobile.lockdown")
                for value in ("18.0", "iPhone"):
                    lockdown_packet(reader, conn, "GetValue", Value=value)
                lockdown_packet(reader, conn, "StartSession", EnableSessionSSL=True, SessionID="fixture")
                context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
                context.maximum_version = ssl.TLSVersion.TLSv1_2
                context.load_cert_chain(*peer)
                try:
                    with context.wrap_socket(conn, server_side=True) as tls, tls.makefile("rb") as tls_reader:
                        successful_tls.append(True)
                        lockdown_packet(tls_reader, tls, "GetValue", Value="Synthetic iPhone")
                        lockdown_packet(tls_reader, tls, "GetValue", Value="18.0")
                        lockdown_packet(tls_reader, tls, "StopSession")
                except (ssl.SSLError, ConnectionResetError, BrokenPipeError):
                    if expected:
                        raise

        def serve():
            workers = []
            def checked(conn):
                try:
                    connection(conn)
                except Exception as error:
                    errors.append(error)
            while not finished.is_set():
                try:
                    conn, _ = listener.accept()
                except socket.timeout:
                    continue
                worker = threading.Thread(target=checked, args=(conn,))
                worker.start()
                workers.append(worker)
            for worker in workers:
                worker.join()

        server = threading.Thread(target=serve)
        server.start()
        try:
            result = subprocess.run([str(probe)], capture_output=True, text=True, timeout=12,
                                    env=dict(PATH="/usr/bin:/bin", HOME=str(directory),
                                             USBMUXD_SOCKET_ADDRESS="UNIX:" + path))
        finally:
            finished.set()
            server.join()
    os.unlink(path)
    assert not errors, errors
    assert bool(successful_tls) == expected, (result.stdout, result.stderr)
    if expected:
        assert result.returncode == 0, result
        assert "device_name=0 has_value=1" in result.stdout, result
        assert "product_version=0 has_value=1" in result.stdout, result
    else:
        assert result.returncode != 0 and "start_session=-5" in result.stdout, result

with tempfile.TemporaryDirectory(prefix="ipa-tls-") as temporary:
    directory = Path(temporary)
    root = generate(directory, "root", "/")
    peer = generate(directory, "peer", "/CN=synthetic-device")
    other = generate(directory, "other", "/CN=synthetic-device")
    run_case(directory, root, peer, peer[0].read_bytes(), True)
    run_case(directory, root, peer, other[0].read_bytes(), False)
    run_case(directory, root, peer, b"malformed", False)
print("PASS: empty issuer, matched pairing key, different key with same CN, malformed pairing certificate")

"""Reproduce an externally signed APK from the exact CI artifact and public signature.

The private key never goes to the build runner. Android's apksigner verifies the
complete output independently in the release job, against the pinned certificate.
"""
import base64
import hashlib
import json
from pathlib import Path
import re
import sys
import zipfile

PIN = "506133b6207fbdbcb23e0ec446323cc9d0e7dc0f847c2bcd5d6783bdcc3c5362"
SELECTION = Path(".github/preview.json")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def payload_size(path):
    with zipfile.ZipFile(path) as apk:
        apk.fp.seek(apk.start_dir - 24)
        length = int.from_bytes(apk.fp.read(8), "little") + 8
        if apk.fp.read(16) != b"APK Sig Block 42" or not 32 <= length <= 1048576:
            raise ValueError("Unexpected signing block")
        offset = apk.start_dir - length
        apk.fp.seek(offset)
        if int.from_bytes(apk.fp.read(8), "little") + 8 != length:
            raise ValueError("Invalid signing block length")
        return offset


def assemble(source, spec, target):
    if digest(source) != spec["input"]:
        raise ValueError("Unexpected input APK")
    length = payload_size(source)
    with source.open("rb") as apk, target.open("wb") as out:
        while length:
            chunk = apk.read(min(length, 1024 * 1024))
            if not chunk:
                raise ValueError("Truncated input APK")
            out.write(chunk)
            length -= len(chunk)
        out.write(base64.b64decode(spec["signed_tail"], validate=True))
    if digest(target) != spec["sha256"]:
        raise ValueError("Signed APK mismatch")


def prepare(source, signed, run, version, code):
    with signed.open("rb") as apk:
        apk.seek(payload_size(source))
        tail = apk.read()
    if not 0 < len(tail) < 1048576:
        raise ValueError("Unexpected ZIP directory size")
    spec = dict(run=run, version=version, code=int(code), input=digest(source),
                sha256=digest(signed), signed_tail=base64.b64encode(tail).decode())
    import tempfile
    with tempfile.TemporaryDirectory() as work:
        assemble(source, spec, Path(work) / "check.apk")
    SELECTION.write_text(json.dumps(spec, indent=2) + "\n")


def publish(source, commit):
    spec = json.loads(SELECTION.read_text())
    if not re.fullmatch(r"[a-f0-9]{40}", commit):
        raise ValueError("Invalid build commit")
    target = Path("recall-universal.apk")
    assemble(source, spec, target)
    metadata = dict(schema=1, package="recall.app", versionCode=spec["code"],
                    versionName=spec["version"], commit=commit, signingCertSha256=PIN,
                    assets=dict(universal=dict(name=target.name, size=target.stat().st_size,
                                               sha256=spec["sha256"])))
    Path("recall-update.json").write_text(json.dumps(metadata, indent=2) + "\n")
    Path("recall-universal.apk.sha256").write_text(spec["sha256"] + "  " + target.name + "\n")


if __name__ == "__main__":
    if sys.argv[1] == "prepare":
        prepare(Path(sys.argv[2]), Path(sys.argv[3]), *sys.argv[4:])
    elif sys.argv[1] == "publish":
        publish(Path(sys.argv[2]), sys.argv[3])
    else:
        sys.exit("Expected prepare or publish")

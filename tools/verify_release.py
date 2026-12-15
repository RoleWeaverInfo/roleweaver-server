"""Verify Role Weaver release archives before they are published."""

import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import tarfile
import zipfile


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def safe_name(name):
    path = PurePosixPath(name)
    return bool(name) and not path.is_absolute() and ".." not in path.parts


def verify_sidecar(path):
    sidecar = path.with_name(path.name + ".sha256")
    if not sidecar.is_file():
        raise ValueError(f"Missing checksum: {sidecar.name}")
    fields = sidecar.read_text(encoding="ascii").strip().split()
    if len(fields) != 2 or fields[1] != path.name:
        raise ValueError(f"Invalid checksum record: {sidecar.name}")
    if fields[0].lower() != digest(path.read_bytes()):
        raise ValueError(f"Checksum mismatch: {path.name}")


def inspect_distribution(raw, kind):
    label = {"addon": "Server-Addon", "demo": "Demo"}[kind]
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as archive:
        members = archive.getmembers()
        if any(not member.isfile() or not safe_name(member.name) for member in members):
            raise ValueError(f"{label} contains an invalid member")
        files = {member.name: archive.extractfile(member).read() for member in members}
        if len(files) != len(members):
            raise ValueError(f"{label} has duplicate file names")
    roots = {PurePosixPath(name).parts[0] for name in files}
    if len(roots) != 1:
        raise ValueError(f"{label} must contain one top-level folder")
    root = roots.pop()
    content = {name[len(root) + 1 :]: value for name, value in files.items()}
    module = (
        "demo/world/YourWorld_Fixed.mod"
        if kind == "demo"
        else "addon/example-world/YourWorld_Fixed.mod"
    )
    required = {
        "setup.sh",
        "tools/setup_gui.py",
        "tools/setup_wizard.py",
        "RELEASE.json",
        "MANIFEST.sha256.json",
        "START_HERE.md",
        "RELEASE_NOTES.md",
        "bridge/rw_slots.nss",
        "bridge/rw_locks.nss",
        "bridge/rw_orders.nss",
        "bridge/rw_party_death.nss",
        "bridge/rw_tick.nss",
        "roleweaver/recollection.py",
        "docs/WORLD-SETTINGS.md",
        "roleweaver/static/module-conversion.js",
        module,
    }
    if kind == "demo":
        required.update({"demo/demo.py", "demo/content.json", "demo/PLAYTEST.md"})
    else:
        required.add("addon/example-world/content.json")
    missing = required - content.keys()
    if missing:
        raise ValueError(f"{label} is missing: " + ", ".join(sorted(missing)))
    if {n for n in content if n.lower().endswith(".mod")} != {module}:
        raise ValueError(f"{label} contains unexpected modules")
    if any(
        name.startswith("integrations/")
        or name.lower().endswith((".hak", ".sav", ".bic", ".db", ".sqlite3"))
        for name in content
    ):
        raise ValueError(f"{label} contains external world data")
    if b"rw_party_use_" in content["bridge/rw_init.nss"]:
        raise ValueError(f"{label} enables custom loot scripts at module startup")
    release = json.loads(content["RELEASE.json"])
    version = release.get("version")
    if (
        not version
        or release.get("kind") != kind
        or root != f"RoleWeaver-{label}-{version}"
        or release.get("distribution") != root
        or release.get("runtime_version") != version
        or release.get("channel") != "stable"
    ):
        raise ValueError(f"{label} name and release metadata disagree")
    manifest = json.loads(content.pop("MANIFEST.sha256.json"))
    if set(manifest) != set(content):
        raise ValueError(f"{label} manifest file list does not match the archive")
    for name, expected in manifest.items():
        if digest(content[name]) != expected:
            raise ValueError(f"{label} manifest mismatch: {name}")
    return version, manifest


def verify_addon(path, demo=None):
    verify_sidecar(path)
    version, addon_files = inspect_distribution(path.read_bytes(), "addon")
    if demo is not None:
        verify_sidecar(demo)
        demo_version, demo_files = inspect_distribution(demo.read_bytes(), "demo")
        if demo_version != version:
            raise ValueError("Demo version differs from the Server Add-on")
        for prefix in ("bridge/", "roleweaver/", "assets/"):
            if {n: h for n, h in addon_files.items() if n.startswith(prefix)} != {
                n: h for n, h in demo_files.items() if n.startswith(prefix)
            }:
                raise ValueError(f"Demo differs from the Server Add-on under {prefix}")
        for example, source in [
            ("YourWorld_Fixed.mod", "world/YourWorld_Fixed.mod"),
            ("content.json", "content.json"),
        ]:
            if (
                addon_files["addon/example-world/" + example]
                != demo_files["demo/" + source]
            ):
                raise ValueError(f"Different example {example} in the two packages")
    return version


def verify_installer(path, addon, version):
    verify_sidecar(path)
    with zipfile.ZipFile(path) as archive:
        names = set(archive.namelist())
        expected_addon = f"RoleWeaver-Server-Addon-{version}.tar.gz"
        required = {
            "Role Weaver Remote Installer.exe",
            "README.txt",
            expected_addon,
            expected_addon + ".sha256",
        }
        missing = required - names
        if missing:
            raise ValueError(
                "Remote Installer is missing: " + ", ".join(sorted(missing))
            )
        if any(not safe_name(name) or "/" in name for name in names):
            raise ValueError("Remote Installer ZIP must contain only top-level files")
        embedded = archive.read(expected_addon)
        if embedded != addon.read_bytes():
            raise ValueError("Remote Installer contains a different Server Add-on")
        fields = archive.read(expected_addon + ".sha256").decode("ascii").split()
        if len(fields) != 2 or fields[0].lower() != digest(embedded):
            raise ValueError("Bundled Server Add-on checksum is invalid")
        if not archive.read("Role Weaver Remote Installer.exe").startswith(b"MZ"):
            raise ValueError("Remote Installer executable is invalid")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--addon", type=Path, required=True)
    parser.add_argument("--installer", type=Path)
    parser.add_argument("--demo", type=Path)
    args = parser.parse_args()
    version = verify_addon(args.addon, args.demo)
    if args.installer:
        verify_installer(args.installer, args.addon, version)
    print(f"Verified Role Weaver {version} release packages")


if __name__ == "__main__":
    main()

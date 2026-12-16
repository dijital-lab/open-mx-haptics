"""Writes the licence notices of every crate the Windows build can link.

A release zip holds a compiled program, and the MIT, BSD and Apache licences
of its dependencies ask that their notices travel with it. Identical texts
are printed once, under the list of crates they belong to.

usage: python packaging/third_party_licenses.py <output file>
"""
import collections
import hashlib
import json
import pathlib
import subprocess
import sys

NAMES = ("LICENSE", "LICENCE", "COPYING", "UNLICENSE", "NOTICE", "COPYRIGHT")


def licence_files(manifest: pathlib.Path, from_git: bool) -> list[pathlib.Path]:
    # A crate from a git workspace keeps its licences at the repository root.
    folders = [manifest.parent]
    if from_git:
        folders += list(manifest.parent.parents)[:3]
    for folder in folders:
        found = sorted(p for p in folder.iterdir() if p.is_file() and p.name.upper().startswith(NAMES))
        if found:
            return found
    return []


def main(out: str) -> None:
    metadata = json.loads(subprocess.run(
        ["cargo", "metadata", "--format-version", "1", "--locked",
         "--filter-platform", "x86_64-pc-windows-msvc"],
        check=True, capture_output=True, text=True, encoding="utf-8").stdout)
    nodes = {node["id"]: node for node in metadata["resolve"]["nodes"]}
    root = metadata["resolve"]["root"]
    wanted: set[str] = set()

    def walk(package_id: str) -> None:
        if package_id in wanted:
            return
        wanted.add(package_id)
        for dep in nodes[package_id]["deps"]:
            if any(kind["kind"] in (None, "normal", "build") for kind in dep["dep_kinds"]):
                walk(dep["pkg"])

    walk(root)
    wanted.discard(root)
    packages = sorted((p for p in metadata["packages"] if p["id"] in wanted),
                      key=lambda p: (p["name"].lower(), p["version"]))

    texts: dict[str, str] = {}
    users: dict[str, list[str]] = collections.defaultdict(list)
    lines = ["Third-party notices for Open MX Haptics", "",
             "mx-haptic.exe is built from the crates below. Each is listed with the licence",
             "its authors chose; the licence texts follow the list.", ""]
    for package in packages:
        label = f"{package['name']} {package['version']}"
        source = package.get("source") or ""
        files = licence_files(pathlib.Path(package["manifest_path"]), source.startswith("git+"))
        lines.append(f"- {label}: {package.get('license') or 'see the texts below'}"
                     + (f" ({package['repository']})" if package.get("repository") else ""))
        if not files:
            lines.append("    ships no licence file of its own; the text of the licence named above applies")
        for file in files:
            text = file.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n").strip()
            key = hashlib.sha256(" ".join(text.split()).encode()).hexdigest()
            texts.setdefault(key, text)
            users[key].append(label)

    for key, text in sorted(texts.items(), key=lambda item: -len(users[item[0]])):
        lines += ["", "=" * 78, "Applies to: " + ", ".join(sorted(set(users[key]))), "=" * 78, "", text]
    pathlib.Path(out).write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\r\n")
    print(f"{len(packages)} crates, {len(texts)} distinct licence texts -> {out}")


if __name__ == "__main__":
    main(sys.argv[1])

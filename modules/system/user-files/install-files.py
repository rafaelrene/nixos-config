"""Validate and install user-owned home symlinks and XDG state aliases."""

import json
import os
import sys
import tempfile
from pathlib import Path


def fail(message):
    print(f"nix-darwin: {message}", file=sys.stderr)
    sys.exit(1)


def effective(home, relative, state_aliases):
    for new, old in state_aliases.items():
        prefix = new + "/"
        if relative.startswith(prefix):
            new_path = home / new
            old_path = home / old
            if (
                not new_path.exists()
                and not new_path.is_symlink()
                and old_path.is_dir()
            ):
                return home / old / relative[len(prefix) :]
    return home / relative


def check_parents(home, path, state_aliases):
    if not path.is_relative_to(home) or ".." in path.parts or path == home:
        fail(f"path outside home: {path}")
    for parent in path.parents:
        if parent == home:
            break
        if parent.is_symlink():
            old = state_aliases.get(str(parent.relative_to(home)))
            if not old or os.readlink(parent) != str(home / old):
                fail(f"unmanaged parent symlink: {parent}")
        elif parent.exists() and not parent.is_dir():
            fail(f"not a directory: {parent}")


def atomic_symlink(target, destination):
    if destination.is_symlink() and os.readlink(destination) == target:
        return
    with tempfile.TemporaryDirectory(dir=destination.parent) as directory:
        link = Path(directory) / "link"
        link.symlink_to(target)
        link.replace(destination)


def main():
    if len(sys.argv) != 4 or sys.argv[3] not in ("check", "apply"):
        fail("usage: install-files.py HOME MANIFEST check|apply")

    home = Path(sys.argv[1])
    manifest = json.loads(Path(sys.argv[2]).read_text())
    mode = sys.argv[3]

    links = manifest["links"]
    state_aliases = manifest["stateAliases"]
    record = home / ".local/state/nix-darwin/links.json"

    check_parents(home, record, state_aliases)
    if record.is_symlink() or (record.exists() and not record.is_file()):
        fail(f"expected a regular manifest: {record}")

    previous = {}
    if record.is_file():
        try:
            previous = json.loads(record.read_text())
        except ValueError:
            fail(f"invalid previous link manifest: {record}")
    if not isinstance(previous, dict) or not all(
        isinstance(k, str)
        and not k.startswith("/")
        and ".." not in k.split("/")
        and isinstance(v, str)
        for k, v in previous.items()
    ):
        fail(f"invalid previous link manifest: {record}")

    for path in previous:
        check_parents(home, home / path, state_aliases)

    for new, old in state_aliases.items():
        new_path = home / new
        old_path = home / old
        check_parents(home, new_path, state_aliases)
        check_parents(home, old_path, state_aliases)
        # A native app may need its default path to alias an existing XDG directory.
        if old_path.is_symlink() and os.readlink(old_path) == str(new_path):
            if not new_path.is_dir() or new_path.is_symlink():
                fail(f"invalid reverse state alias: {old_path}")
            continue
        if new_path.is_symlink():
            if (
                os.readlink(new_path) != str(old_path)
                or not old_path.is_dir()
                or old_path.is_symlink()
            ):
                fail(f"unmanaged state alias: {new_path}")
        elif new_path.is_dir() and old_path.exists():
            fail(
                f"both current and legacy state exist: {new_path} and {old_path}; "
                "reconcile them before switching"
            )
        elif new_path.exists() and not new_path.is_dir():
            fail(f"not a state directory: {new_path}")
        elif not new_path.exists() and old_path.is_symlink():
            fail(f"legacy state is a symlink: {old_path}")

    for path, target in links.items():
        if not os.path.exists(target):
            fail(f"source missing: {target} (check the checkout path)")
        destination = effective(home, path, state_aliases)
        check_parents(home, destination, state_aliases)
        if destination.is_symlink():
            current = os.readlink(destination)
            old_target = previous.get(path)
            if current != target and current != old_target:
                fail(f"unmanaged link: {destination}")
        elif destination.exists():
            fail(
                f"local file would be overwritten: {destination}; "
                "reconcile it before switching"
            )

    if mode != "apply":
        return

    os.umask(0o077)
    for new, old in state_aliases.items():
        new_path = home / new
        old_path = home / old
        if new_path.exists():
            continue
        if old_path.is_dir():
            new_path.parent.mkdir(parents=True, exist_ok=True)
            new_path.symlink_to(old_path)
        else:
            new_path.mkdir(parents=True, exist_ok=True)

    record.parent.mkdir(parents=True, exist_ok=True)
    for path, target in links.items():
        destination = home / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        atomic_symlink(target, destination)

    # Remove only stale links still pointing to our previously recorded target.
    for path, target in previous.items():
        if path not in links:
            destination = home / path
            check_parents(home, destination, state_aliases)
            if destination.is_symlink() and os.readlink(destination) == target:
                destination.unlink()

    if not record.is_file() or previous != links:
        with tempfile.TemporaryDirectory(dir=record.parent) as directory:
            temporary = Path(directory) / "links.json"
            temporary.write_text(json.dumps(links, sort_keys=True, indent=2) + "\n")
            temporary.replace(record)


if __name__ == "__main__":
    main()

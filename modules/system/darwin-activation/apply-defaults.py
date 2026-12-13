"""Apply nix-darwin's user defaults in one login session, preserving other keys."""

import plistlib
import subprocess
import sys


def preferences(domain):
    result = subprocess.run(
        ["/usr/bin/defaults", "export", domain, "-"], capture_output=True, check=False
    )
    if result.returncode:
        return {}
    return plistlib.loads(result.stdout)


def main():
    fields = sys.stdin.buffer.read().split(b"\0")
    if fields.pop() or not fields or len(fields) % 3:
        sys.exit("Incomplete user defaults")
    desired = {}
    for index in range(0, len(fields), 3):
        domain, key, xml = (value.decode() for value in fields[index : index + 3])
        if domain == "-g":
            domain = "NSGlobalDomain"
        desired.setdefault(domain, {})[key] = xml

    restart = False
    for domain, entries in desired.items():
        current = preferences(domain)
        for key, xml in entries.items():
            expected = plistlib.loads(xml.encode())
            # macOS normalizes some integer settings to booleans or floats.
            if current.get(key) == expected:
                continue
            subprocess.run(["/usr/bin/defaults", "write", domain, key, xml], check=True)
            if domain in ("com.apple.dock", "com.apple.spaces"):
                restart = True
    if restart:
        subprocess.run(["/usr/bin/killall", "-qu", sys.argv[1], "Dock"], check=False)


if __name__ == "__main__":
    main()

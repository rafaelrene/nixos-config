import json
import plistlib
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

DOMAIN = "com.superlogical.rex"
KEY = "RexSync.servers"


def configure(manifest, rex):
    """Merge managed GUI hosts into Rex's JSON data preference and host directory."""
    desired = json.loads(Path(manifest).read_text())
    preferences = plistlib.loads(
        subprocess.check_output(["/usr/bin/defaults", "export", DOMAIN, "-"])
    )
    current = json.loads(preferences.get(KEY, b'{"formatVersion":1,"records":[]}'))
    if current["formatVersion"] != 1:
        raise ValueError("Unsupported Rex GUI host format")

    identifiers = {record["id"].lower() for record in desired["records"]}
    endpoints = {url for record in desired["records"] for url in record["locators"]}
    records = [
        record
        for record in current["records"]
        if record["id"].lower() not in identifiers
        and not endpoints.intersection(record.get("locators", []))
    ]
    for peer in desired["records"]:
        previous = next(
            (
                record
                for record in current["records"]
                if record["id"].lower() == peer["id"].lower()
                or set(record.get("locators", [])).intersection(peer["locators"])
            ),
            {},
        )
        records.append({**previous, **peer})

    updated = {**current, "records": records}
    if updated != current:
        subprocess.run(
            [
                "/usr/bin/defaults",
                "write",
                DOMAIN,
                KEY,
                "-data",
                json.dumps(updated, separators=(",", ":")).encode().hex(),
            ],
            check=True,
        )

    socket = Path.home() / "Library/Application Support/rex/server.sock"
    for peer in desired["records"]:
        host = {
            "id": "host:" + peer["id"].lower(),
            "label": peer["name"],
            "endpoints": peer["locators"],
            "icon": peer["icon"],
        }
        subprocess.run(
            [
                rex,
                "--autostart=false",
                "--server",
                "unix://" + quote(str(socket)),
                "api",
                "call",
                "hosts.put",
                "-",
            ],
            input=json.dumps({"host": host}),
            text=True,
            stdout=subprocess.DEVNULL,
            check=True,
        )
    print(
        "Configured Rex GUI hosts: "
        + ", ".join(peer["name"] for peer in desired["records"])
    )


if __name__ == "__main__":
    configure(*sys.argv[1:])

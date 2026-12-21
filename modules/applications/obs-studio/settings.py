"""Seed the Recording setup and merge its audio settings into editable OBS files."""

import configparser
import io
import json
import subprocess
import sys
from pathlib import Path


def configure_source(source, template, mic_name):
    source["mixers"] = template["mixers"]
    if "filters" not in template:
        return
    filters = source.setdefault("filters", [])
    for spec in template["filters"]:
        if "sidechain_source" in spec["settings"]:
            spec["settings"]["sidechain_source"] = mic_name
        existing = next((f for f in filters if f["name"] == spec["name"]), None)
        if existing is None:
            filters.append(spec)
            if "volume" in template and source.get("volume", 1) == 1:
                source["volume"] = template["volume"]
        elif existing["id"] == spec["id"]:
            existing["settings"].update(spec["settings"])
        else:
            raise ValueError(f"Different OBS filter already named {spec['name']}")


def collection_contents(path, template):
    defaults = json.loads(template)
    if not path.exists():
        if sys.platform == "darwin":
            display = next(
                s for s in defaults["sources"] if s["name"] == "Display Capture"
            )
            display["settings"]["display"] = int(
                subprocess.check_output(
                    [
                        "/usr/bin/osascript",
                        "-l",
                        "JavaScript",
                        "-e",
                        'ObjC.import("CoreGraphics"); $.CGMainDisplayID()',
                    ]
                )
            )
        return json.dumps(defaults, indent=2)

    original = path.read_text()
    collection = json.loads(original)
    mic = collection.get("AuxAudioDevice1")
    if not mic:
        return
    configure_source(mic, defaults["AuxAudioDevice1"], mic["name"])
    sources = {s["name"]: s for s in collection["sources"]}
    for spec in defaults["sources"]:
        if "mixers" in spec and spec["name"] in sources:
            configure_source(sources[spec["name"]], spec, mic["name"])
    if collection != json.loads(original):
        return json.dumps(collection, indent=2)


def profile_contents(path, template):
    profile = configparser.ConfigParser(interpolation=None)
    profile.optionxform = str
    profile.read_string(template)
    tracks = profile["SimpleOutput"]["RecTracks"]
    profile.clear()
    profile.read_string(path.read_text())
    if profile["SimpleOutput"].get("RecTracks") != tracks:
        profile["SimpleOutput"]["RecTracks"] = tracks
        buffer = io.StringIO()
        profile.write(buffer, space_around_delimiters=False)
        return buffer.getvalue()


def prepare(templates, directory, replacement):
    writes = []
    for name, template in templates.items():
        path = directory / name
        contents = Path(template).read_text()
        if path.suffix == ".json":
            contents = collection_contents(path, contents)
        elif path.exists():
            if path.name != "basic.ini":
                continue
            contents = profile_contents(path, contents)
        if contents is not None:
            writes.append(replacement(path, contents))
    return writes

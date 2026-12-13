"""Leave account creation, deletion and drift repair to nix-darwin."""

import json
import pwd
import sys
from pathlib import Path


def matches(name, expected):
    try:
        user = pwd.getpwnam(name)
    except KeyError:
        return expected is None
    return expected == [user.pw_uid, user.pw_gid, user.pw_gecos]


users = json.loads(Path(sys.argv[1]).read_text())
sys.exit(0 if all(matches(name, value) for name, value in users.items()) else 1)

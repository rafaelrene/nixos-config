import os
import subprocess
import sys
import termios
import time


def watch(parent, notify):
    """Detect hidden line input without reading the terminal. Ignore raw-mode UIs."""
    hidden = 0
    while os.getppid() == parent:
        flags = termios.tcgetattr(0)[3]
        if (
            os.tcgetpgrp(0) == os.getpgrp()
            and flags & termios.ICANON
            and not flags & termios.ECHO
        ):
            hidden += 1
            if hidden == 2:
                subprocess.run(
                    [
                        notify,
                        "Nix system update",
                        "attention",
                        "Enter your password or sign-in code in the terminal running ns.",
                    ],
                    stdin=subprocess.DEVNULL,
                    timeout=5,
                    check=False,
                )
        else:
            hidden = 0
        time.sleep(0.15)


if __name__ == "__main__":
    try:
        watch(int(sys.argv[1]), sys.argv[2])
    except (OSError, termios.error, subprocess.TimeoutExpired, KeyboardInterrupt):
        pass

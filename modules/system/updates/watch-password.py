import errno
import os
import subprocess
import sys
import termios
import time


COOLDOWN_SECONDS = 5.0


def recently_notified(stamp_file):
    """Avoid duplicate notifications when ns already alerted right before sudo."""
    if not stamp_file:
        return False
    try:
        return (time.time() - os.path.getmtime(stamp_file)) < COOLDOWN_SECONDS
    except OSError:
        return False


def mark_notified(stamp_file):
    """Record the latest password notification time for deduplication."""
    if not stamp_file:
        return
    try:
        with open(stamp_file, "wb"):
            pass
        os.utime(stamp_file, None)
    except OSError:
        pass


def watch(parent, notify, stamp_file=None):
    """Detect hidden line input without reading the terminal. Ignore raw-mode UIs."""
    hidden = 0
    while os.getppid() == parent:
        try:
            flags = termios.tcgetattr(0)[3]
            foreground = os.tcgetpgrp(0) == os.getpgrp()
        except (OSError, termios.error) as err:
            if getattr(err, "errno", None) in (
                errno.EBADF,
                errno.EIO,
                errno.ENXIO,
                errno.ENOTTY,
            ):
                break
            time.sleep(0.15)
            continue
        if foreground and flags & termios.ICANON and not flags & termios.ECHO:
            hidden += 1
            if hidden == 2 and not recently_notified(stamp_file):
                mark_notified(stamp_file)
                try:
                    subprocess.run(
                        [
                            notify,
                            "Nix system update",
                            "attention",
                            "Enter your password or sign-in code in the terminal running ns.",
                        ],
                        stdin=subprocess.DEVNULL,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=5,
                        check=False,
                    )
                except (OSError, subprocess.TimeoutExpired):
                    pass
        else:
            hidden = 0
        time.sleep(0.15)


if __name__ == "__main__":
    try:
        watch(
            int(sys.argv[1]),
            sys.argv[2],
            sys.argv[3] if len(sys.argv) > 3 else None,
        )
    except (OSError, termios.error, KeyboardInterrupt):
        pass

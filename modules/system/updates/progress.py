"""Render the interactive ns checklist separately from its unabridged log."""

import os
import re
import select
import shutil
import sys
import termios
import time
from dataclasses import dataclass, field
from pathlib import Path

PHASES = {
    "checkout": "Sync checkout",
    "inputs": "Refresh inputs",
    "stage": "Stage releases",
    "system": "Build and switch",
    "apps": "Activate apps",
    "xcode": "Xcode and Metal",
    "unreal": "Unreal Engine",
}
VERBS = {"inputs": "checked", "stage": "ready", "apps": "active"}
STORE_ACTION = re.compile(
    rb"(building|copying path) '/nix/store/[0-9a-z]{32}-([\w+.=?-]+)'"
)
UNREAL_DOWNLOAD = re.compile(rb"= Progress: ([\d.]+%).*ETA: ([\d:]+)")
SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
COLORS = {
    "ok": "32",
    "error": "31",
    "idle": "38;2;166;173;200",
    "clock": "36",
    "running": "38;2;203;166;247",
    "highlight": "38;2;203;166;247;48;2;49;50;68",
}


def paint(kind, text):
    if os.environ.get("NO_COLOR"):
        return text
    return f"\033[{COLORS[kind]}m{text}\033[0m"


def clock(seconds):
    minutes, seconds = divmod(int(seconds), 60)
    return f"{minutes}:{seconds:02}"


def duration(seconds):
    if seconds >= 60:
        return clock(seconds)
    return f"{int(seconds)}s" if seconds >= 1 else "<1s"


def fit(text, width):
    if len(text) > width:
        return text[: width - 1] + "…"
    return text.ljust(width)


@dataclass
class Phase:
    key: str
    state: str = "idle"
    detail: str = ""
    start: float = 0
    end: float = 0
    jobs: dict = field(default_factory=dict)
    hint: str = ""

    def observe(self, output):
        """Show recognizable activity without using log text to decide status."""
        if self.key == "unreal":
            if matches := UNREAL_DOWNLOAD.findall(output):
                percent, eta = matches[-1]
                self.detail = f"Downloading {percent.decode()}  ETA {eta.decode()}"
            return
        if self.jobs or self.key not in ("system", "stage"):
            return
        for line in reversed(output.splitlines()):
            if match := STORE_ACTION.match(line):
                verb = "Building" if match[1] == b"building" else "Copying"
                name = match[2].decode().removesuffix(".drv")
                self.hint = f"{verb} {name}"
                return
            if line.startswith(b"Reactivating the current system"):
                self.hint = "Reactivating the current system"
                return
            if line.startswith(b"building the system configuration"):
                self.hint = "Building the system configuration"
                return
            if line.startswith(
                (
                    b"activating the configuration",
                    b"setting up ",
                    b"reloading user service ",
                )
            ):
                self.hint = "Activating system settings and services"
                return

    def status(self):
        if not self.jobs:
            return self.detail
        failed = sum(value == "error" for value in self.jobs.values())
        if self.end and failed:
            return f"{failed} failed"
        count = sum(value == "ok" for value in self.jobs.values())
        return f"{count} of {len(self.jobs)} {VERBS.get(self.key, 'done')}"

    def finish(self, now, detail="", failed=False):
        self.end = now
        self.state = "error" if failed or "error" in self.jobs.values() else "ok"
        self.detail = detail or ("Failed" if failed else "Complete")

    def rows(self, width, now, marks):
        label = f"{marks[self.state]} {PHASES.get(self.key, self.key)}"
        elapsed = duration((self.end or now) - self.start) if self.start else ""
        color = "highlight" if self.state == "running" else self.state
        if width >= 40:
            name = paint(color, fit(label, 22))
            detail = fit(self.status(), width - 28)
            muted = "idle" if self.state == "ok" else color
            yield name + paint(muted, f"{detail}{elapsed:>6}")
        else:
            yield paint(color, fit(label, width - 5) + elapsed.rjust(5))
            if self.state == "running":
                yield paint("running", "  " + fit(self.status(), width - 2))
        if self.hint and not self.jobs and not self.end:
            yield paint("running", "  └─ ") + paint("idle", fit(self.hint, width - 5))
        jobs = [
            (name, state)
            for name, state in self.jobs.items()
            if not self.end or state == "error"
        ]
        for index, (name, activity) in enumerate(jobs):
            branch = "└─" if index == len(jobs) - 1 else "├─"
            state = activity if activity in ("ok", "error") else "running"
            note = {"ok": VERBS.get(self.key, "done"), "error": "failed"}.get(
                state, activity
            )
            text = f"{marks[state]} {name}"
            if len(text) + len(note) + 7 <= width:
                text = text.ljust(width - 5 - len(note)) + note
            yield paint("idle", f"  {branch} ") + paint(state, fit(text, width - 5))


class Checklist:
    def __init__(self):
        self.phases = {}
        self.current = None
        self.height = 0
        self.paused = False
        self.result = None

    def event(self, line, now):
        action, *args = line.rstrip("\n").split("\t")
        if action == "plan":
            self.host, upgrade, xcode, unreal = args
            self.command = "ns -u" if upgrade == "true" else "ns"
            self.start = now
            self.phases = {key: Phase(key) for key in PHASES}
            if upgrade != "true":
                del self.phases["inputs"], self.phases["stage"]
            if xcode != "true":
                del self.phases["xcode"]
            if unreal != "true":
                del self.phases["unreal"]
        elif action == "phase":
            if self.current:
                self.current.finish(now)
            key, detail = args
            self.current = self.phases[key] = Phase(key, "running", detail, now)
        elif action == "job" and self.current:
            name, activity = args
            if activity.isdigit():
                activity = "ok" if activity == "0" else "error"
            self.current.jobs[name] = activity
        elif action == "pause":
            self.paused = True
            self.height = 0
        elif action == "detail" and self.current:
            self.paused = False
            self.current.detail = args[0]
        elif action in ("done", "failed") and self.current:
            self.paused = False
            self.current.finish(now, *args, failed=action == "failed")
            self.current = None
        elif action == "exit":
            self.paused = False
            self.result = int(args[0])
            if self.current:
                self.current.finish(now, failed=self.result != 0)
                self.current = None

    def draw(self, now):
        if not self.phases or self.paused:
            return
        flags = termios.tcgetattr(1)[3]
        if not flags & termios.ECHO:
            self.height = 0
            return
        columns, lines = shutil.get_terminal_size()
        width = min(columns - 1, 84)
        if width < 18 or lines < 3:
            return
        marks = {
            "idle": "○",
            "ok": "✓",
            "error": "×",
            "running": SPINNER[int(now * 10) % len(SPINNER)],
        }
        title = f"❯ {self.command}"
        meta = f"{self.host}  {clock(now - self.start)}"
        if len(meta) + len(title) + 1 > width:
            meta = clock(now - self.start)
        rows = [
            paint("running", title) + paint("clock", meta.rjust(width - len(title))),
            "",
        ]
        for phase in self.phases.values():
            if self.result is not None and phase.state == "idle":
                continue
            rows.extend(phase.rows(width, now, marks))
        if len(rows) >= lines:
            del rows[1]
            if len(rows) >= lines and self.result is None:
                if self.current:
                    rows = [rows[0], *self.current.rows(width, now, marks)]
                rows = rows[: lines - 1]
        previous = f"\033[{self.height}A" if self.height else ""
        sys.stdout.write("\r" + previous + "\033[J" + "\n".join(rows) + "\n")
        sys.stdout.flush()
        self.height = len(rows)


def display(report, log):
    panel = Checklist()
    pending = bytearray()
    next_frame = 0
    with (report / "progress").open() as events:
        while True:
            ready, _, _ = select.select(
                [0], [], [], max(0, next_frame - time.monotonic())
            )
            chunk = os.read(0, 65536) if ready else None
            if chunk:
                pending.extend(chunk)
                if panel.phases:
                    del pending[:-8192]
            now = time.monotonic()
            if chunk and now < next_frame:
                continue
            for line in events:
                panel.event(line, now)
            if panel.phases:
                if panel.current:
                    panel.current.observe(pending)
                pending.clear()
            panel.draw(now)
            next_frame = now + 0.1
            if chunk == b"":
                break
    if not panel.phases:
        sys.stdout.buffer.write(pending)
    elif panel.result == 0:
        if not (report / "log-error").stat().st_size:
            print(paint("ok", f"✓ Update succeeded in {clock(now - panel.start)}."))
    else:
        summary = report / "result"
        message = (
            summary.read_text().strip() if summary.exists() else "Update interrupted."
        )
        print(paint("error", f"× {message}"))
        print(f"  Log: {log}")


if __name__ == "__main__":
    try:
        display(Path(sys.argv[1]), sys.argv[2])
    except KeyboardInterrupt:
        if not os.environ.get("NO_COLOR"):
            sys.stdout.write("\033[0m")

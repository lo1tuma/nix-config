import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import time
import unittest


REMUX, TMUX, SHELL = sys.argv[1:]


class LayoutRestoration(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="remux-layout-")
        self.root = Path(self.directory.name).resolve()
        self.environment = os.environ.copy()
        self.environment.pop("TMUX", None)
        self.environment.update(
            HOME=str(self.root),
            TMUX_TMPDIR=str(self.root),
            XDG_DATA_HOME=str(self.root / "data"),
            XDG_RUNTIME_DIR=str(self.root / "runtime"),
        )
        (self.root / "runtime").mkdir(mode=0o700)
        self.environment["PATH"] = f"{Path(TMUX).parent}:{self.environment['PATH']}"
        version = self.command(TMUX, "-V").split()[1]
        triggers = self.command(
            REMUX, "triggers", f"--tmux-version={version}", f"--bin={REMUX}", "--auto-restore=off"
        )
        self.configuration = self.root / "tmux.conf"
        self.configuration.write_text(
            f"set -g default-shell {shlex.quote(SHELL)}\n"
            f"set -g default-command {shlex.quote(f'exec {SHELL} --noprofile --norc')}\n"
            "set -g @remux_layout_only on\n"
            + triggers
            + "\n"
        )

    def tearDown(self):
        subprocess.run(
            [TMUX, "kill-server"],
            env=self.environment,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        self.directory.cleanup()

    def command(self, *arguments):
        return subprocess.check_output(
            arguments, env=self.environment, text=True, stderr=subprocess.STDOUT
        ).strip()

    def tmux(self, *arguments):
        return self.command(TMUX, "-f", str(self.configuration), *arguments)

    def snapshots(self):
        events = [json.loads(line) for line in self.command(REMUX, "list", "--json").splitlines()]
        return [event for event in events if event["Kind"] == "snapshot"]

    def wait_for_snapshot(self, expected_panes, matches):
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline:
            events = self.snapshots()
            if events:
                manifest = json.loads(max(events, key=lambda event: event["ID"])["ManifestJSON"])
                panes = [
                    pane
                    for session in manifest["sessions"]
                    for window in session["windows"]
                    for pane in window["panes"]
                ]
                if len(panes) == expected_panes and matches(panes):
                    return panes
            time.sleep(0.1)
        self.fail("automatic snapshot did not capture the complete layout")

    def layout(self):
        return self.tmux(
            "list-panes",
            "-a",
            "-F",
            "#{session_name}:#{window_index}:#{window_name}:#{pane_index}:"
            "#{pane_left},#{pane_top},#{pane_width},#{pane_height}:#{pane_current_path}",
        )

    def test_automatic_layout_only_restoration(self):
        first = self.root / "first project"
        second = self.root / "second project"
        first.mkdir()
        second.mkdir()
        self.tmux("new-session", "-d", "-s", "workspace", "-n", "editor", "-c", str(first))
        pane = self.tmux(
            "split-window", "-h", "-t", "workspace:editor", "-c", str(second),
            "-P", "-F", "#{pane_id}", "tail -f /dev/null",
        )
        self.tmux("new-window", "-t", "workspace:", "-n", "terminal", "-c", str(second))
        self.tmux("new-session", "-d", "-s", "idle", "-n", "shell", "-c", str(first))
        panes = self.wait_for_snapshot(4, lambda panes: any(pane["command"] == "tail" for pane in panes))
        self.assertTrue(any(pane["command"] == "tail" for pane in panes))
        sentinel = self.root / "program-was-restarted"
        self.tmux("set-option", "-p", "-t", pane, "@remux_relaunch", f"touch {shlex.quote(str(sentinel))}")
        self.command(REMUX, "save", "--reason=test-relaunch-override")
        panes = self.wait_for_snapshot(4, lambda panes: any(pane.get("relaunch") for pane in panes))
        self.assertTrue(any(pane.get("relaunch") for pane in panes))
        self.assertTrue(all(not pane.get("scrollback_sha") for pane in panes))

        terminal = self.tmux("display-message", "-p", "-t", "workspace:terminal", "#{pane_id}")
        self.tmux("send-keys", "-t", terminal, f"cd {shlex.quote(str(first))}", "Enter")
        deadline = time.monotonic() + 10
        while self.tmux("display-message", "-p", "-t", terminal, "#{pane_current_path}") != str(first):
            self.assertLess(time.monotonic(), deadline, "shell did not change directory")
            time.sleep(0.1)
        self.command(REMUX, "save", "--reason=directory-change")
        self.wait_for_snapshot(
            4, lambda panes: any(pane["id"] == terminal and pane["cwd"] == str(first) for pane in panes)
        )
        expected = self.layout()

        snapshot_ids = {event["ID"] for event in self.snapshots()}
        time.sleep(2)
        self.assertEqual(snapshot_ids, {event["ID"] for event in self.snapshots()})

        self.tmux("kill-server")
        time.sleep(1.1)
        self.tmux("start-server", ";", "set-option", "-s", "exit-empty", "off")
        self.command(REMUX, "restore", "--auto")
        self.assertEqual(expected, self.layout())
        self.assertEqual(
            [Path(SHELL).name] * 4,
            self.tmux("list-panes", "-a", "-F", "#{pane_current_command}").splitlines(),
        )
        self.assertFalse(sentinel.exists())

        self.tmux("kill-session", "-t", "=idle")
        self.tmux("source-file", str(self.configuration))
        time.sleep(1)
        self.assertEqual("workspace", self.tmux("list-sessions", "-F", "#{session_name}"))


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])

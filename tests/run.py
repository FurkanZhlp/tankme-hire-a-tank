"""Runs every test at the same time: python tests/run.py. GPL-3.0-only (see LICENSE)."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TESTS = ("lint.py", "smoke.py", "flow.py", "cases.py", "repairs.py")


def main():
    sys.stdout.reconfigure(errors="backslashreplace")  # (a Windows console cannot write every letter)
    env = dict(os.environ, PYTHONIOENCODING="utf-8")
    running = [
        (name, subprocess.Popen([sys.executable, os.path.join(HERE, name)], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT))
        for name in TESTS
    ]
    failed = []
    for name, process in running:
        output = process.communicate()[0].decode("utf-8", "replace").rstrip()
        print(f"== {name}\n{output}\n")
        if process.returncode:
            failed.append(name)
    print("FAILED: " + ", ".join(failed) if failed else "All tests passed.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

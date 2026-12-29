"""Starts the addon once, opens the window and looks for Lua errors. GPL-3.0-only (see LICENSE).

    python tests/smoke.py                    prints the errors, exit code 1 when there are any
    python tests/smoke.py --picture FILE     also paints the window into FILE
"""
import argparse
import sys

from client import Client


def main():
    parser = argparse.ArgumentParser(description="Starts the addon once and looks for Lua errors.")
    parser.add_argument("--picture", metavar="FILE", help="paint the open window into this file")
    arguments = parser.parse_args()
    sys.stdout.reconfigure(errors="backslashreplace")
    count = 0

    def report(moment):
        nonlocal count
        errors = client.errors()
        count += len(errors)
        print(("FAIL " if errors else "ok   ") + moment, *errors, sep="\n     ")

    client = Client("Hana Swift", "HUNTER", 60)
    report("the addon loads")
    client.tick(1)
    report("the first second")
    client.slash("")
    report("the window opens")
    client.tick(2)
    report("the window stays open")
    if arguments.picture:
        client.paint(arguments.picture, scale=1.5)
        report("the window is painted")

    print(f"smoke: {count} Lua errors")
    return 1 if count else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Run a command again after a failure"""

import argparse
import math
import subprocess
import sys
import time


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--times", required=True, type=int, help="Maximum number of attempts")
    parser.add_argument("--delay", required=True, type=float, help="Seconds to wait between attempts")
    parser.add_argument("command", nargs=argparse.REMAINDER, help="Command to run after --")
    args = parser.parse_args()

    if args.times < 1:
        parser.error("--times must be at least 1")
    if not math.isfinite(args.delay) or args.delay < 0:
        parser.error("--delay must be a non-negative finite number")
    if not args.command or args.command[0] != "--" or len(args.command) == 1:
        parser.error("a command must follow --")

    for attempt in range(args.times):
        try:
            status = subprocess.check_call(args.command[1:], shell=False)
            if status < 0:
                status = 128 - status
        except OSError as error:
            print(f"{args.command[1]}: {error.strerror}", file=sys.stderr)
            status = 127 if isinstance(error, FileNotFoundError) else 126

        if status == 0:
            return 0
        if status != 0:
            status = 1  # If check_call raises CalledProcessError, set status to 1
            if attempt + 1 < args.times:
                print(f"Command failed with status {status}, retrying in {args.delay:g} seconds", file=sys.stderr)
                time.sleep(args.delay)
            else:
                print(f"Command failed with status {status}, no more retries left", file=sys.stderr)

    return status


if __name__ == "__main__":
    sys.exit(main())

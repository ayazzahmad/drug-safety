"""Show a live progress bar for FAERS downloads. Only reads the files.

Usage: python -I scripts/progress.py [--once] 2026q1 2025Q4
"""
import os
import sys
import time
import urllib.request
from pathlib import Path

RAW = Path(__file__).resolve().parent.parent / "data" / "raw"
BASE = "https://fis.fda.gov/content/Exports/faers_ascii_{}.zip"


def full_size(quarter):
    """Ask for one byte; the reply's Content-Range header carries the total."""
    request = urllib.request.Request(BASE.format(quarter), headers={"Range": "bytes=0-0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return int(response.headers["Content-Range"].split("/")[1])


def current_size(quarter):
    try:
        with (RAW / f"faers_ascii_{quarter}.zip").open("rb") as handle:
            return handle.seek(0, 2)
    except FileNotFoundError:
        return 0


def main(args):
    once = "--once" in args
    tty = sys.stdout.isatty()
    if tty:
        os.system("")  # turns on ANSI escape codes in Windows terminals
    quarters = [a for a in args if a != "--once"] or ["2026q1", "2025Q4"]
    totals = {q: full_size(q) for q in quarters}
    previous = {q: current_size(q) for q in quarters}
    previous_time = time.time()
    drawn = False
    while True:
        time.sleep(5)
        elapsed = time.time() - previous_time
        previous_time = time.time()
        if drawn and tty:
            print(f"\033[{len(quarters)}F", end="")  # redraw in place
        for quarter in quarters:
            have, total = current_size(quarter), totals[quarter]
            speed = max(have - previous[quarter], 0) / elapsed
            previous[quarter] = have
            filled = int(30 * have / total)
            if have >= total:
                note = "done"
            elif speed:
                note = f"{speed / 1000:.0f} KB/s, about {(total - have) / speed / 60:.0f} min left"
            else:
                note = "waiting"
            clear = "\033[K" if tty else ""
            print(f"{clear}{quarter}  [{'#' * filled}{'-' * (30 - filled)}] "
                  f"{100 * have / total:5.1f}%  {have / 1e6:5.1f}/{total / 1e6:.1f} MB  {note}")
        drawn = True
        if once or all(current_size(q) >= totals[q] for q in quarters):
            break


if __name__ == "__main__":
    main(sys.argv[1:])

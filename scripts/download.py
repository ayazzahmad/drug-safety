"""Download and unpack FAERS quarterly ASCII files, resuming partial downloads.

Usage: python -I scripts/download.py 2026q3 [2026q2 ...]
"""
import re
import sys
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

RAW = Path(__file__).resolve().parent.parent / "data" / "raw"
BASE = "https://fis.fda.gov/content/Exports/faers_ascii_{}.zip"
ATTEMPTS = 20


def fetch(url: str, dest: Path) -> None:
    for attempt in range(1, ATTEMPTS + 1):
        have = dest.stat().st_size if dest.exists() else 0
        headers = {"User-Agent": "faers-project/0.1"}
        if have:
            headers["Range"] = f"bytes={have}-"
        try:
            request = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(request, timeout=120) as response:
                resumed = response.status == 206
                length = int(response.headers.get("Content-Length", 0))
                total = length + have if resumed else length
                with dest.open("ab" if resumed else "wb") as out:
                    while chunk := response.read(1 << 16):
                        out.write(chunk)
            if not total or dest.stat().st_size >= total:
                return
        except urllib.error.HTTPError as error:
            if error.code == 416:  # nothing left to fetch
                return
            if error.code < 500:
                raise
            print(f"attempt {attempt}: HTTP {error.code}")
        except OSError as error:
            print(f"attempt {attempt}: {error}")
        time.sleep(5)
    raise RuntimeError(f"gave up on {url}")


def main(quarters: list[str]) -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    for quarter in quarters:
        if not re.fullmatch(r"20\d\d[qQ][1-4]", quarter):
            raise SystemExit(f"bad quarter: {quarter}")
        quarter = quarter.lower()
        archive = RAW / f"faers_ascii_{quarter}.zip"
        fetch(BASE.format(quarter), archive)
        with zipfile.ZipFile(archive) as z:  # fails loudly on a partial file
            z.extractall(RAW / quarter)
        print(f"{quarter}: ready ({archive.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main(sys.argv[1:] or ["2026q3"])

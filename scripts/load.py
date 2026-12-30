"""Load one downloaded FAERS quarter into the raw schema. Safe to re-run.

Usage: python -I scripts/load.py 2026q3
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TABLES = ["demo", "drug", "reac", "outc", "rpsr", "ther", "indi"]
PSQL = ["docker", "compose", "exec", "-T", "db",
        "psql", "-U", "faers", "-d", "faers", "-v", "ON_ERROR_STOP=1", "-q"]


def psql(sql: str) -> None:
    subprocess.run(PSQL, input=sql.encode(), cwd=ROOT, check=True)


def copy_statement(table: str, columns: str, path: str, encoding: str, header: bool) -> str:
    # QUOTE is set to a byte that never occurs, so quotes in the data stay literal.
    return (f"COPY raw.{table} ({columns}) FROM '{path}' WITH (FORMAT csv, "
            f"DELIMITER '$', QUOTE E'\\x01', HEADER {header}, ENCODING '{encoding}');\n")


def main(quarter: str) -> None:
    quarter = quarter.lower()
    if not re.fullmatch(r"20\d\dq[1-4]", quarter):
        raise SystemExit(f"bad quarter: {quarter}")
    short = quarter[2:].upper()  # 2026q3 -> 26Q3
    folder = ROOT / "data" / "raw" / quarter

    psql((ROOT / "sql" / "01_raw_tables.sql").read_text(encoding="utf-8"))

    script = ["BEGIN;\n", f"SET LOCAL faers.quarter = '{quarter}';\n"]
    for table in TABLES + ["deleted"]:
        script.append(f"ALTER TABLE raw.{table} ALTER COLUMN source_quarter "
                      "SET DEFAULT current_setting('faers.quarter', true);\n")
        script.append(f"DELETE FROM raw.{table} WHERE source_quarter = '{quarter}';\n")

    files = [(t, folder / "ASCII" / f"{t.upper()}{short}.txt") for t in TABLES]
    files.append(("deleted", folder / "Deleted" / f"DELETE{short}.txt"))
    for table, file in files:
        try:
            file.read_bytes().decode("utf-8")
            encoding = "UTF8"
        except UnicodeDecodeError:
            encoding = "LATIN1"
        with file.open("rb") as handle:
            first_line = handle.readline().decode("latin-1").strip()
        columns = "caseid" if table == "deleted" else first_line.replace("$", ", ")
        path = f"/raw/{file.relative_to(ROOT / 'data' / 'raw').as_posix()}"
        script.append(copy_statement(table, columns, path, encoding, table != "deleted"))

    script.append("DELETE FROM raw.deleted WHERE caseid IS NULL OR btrim(caseid) = '';\n")
    script.append("COMMIT;\n")
    psql("".join(script))

    print(f"{'table':8} {'file rows':>10} {'loaded':>10}")
    for table, file in files:
        with file.open("rb") as handle:
            expected = sum(1 for line in handle if line.strip())
        if table != "deleted":
            expected -= 1  # header
        query = f"SELECT count(*) FROM raw.{table} WHERE source_quarter = '{quarter}';"
        loaded = int(subprocess.run(PSQL + ["-t", "-A", "-c", query], cwd=ROOT,
                                    check=True, capture_output=True).stdout)
        flag = "" if loaded == expected else "  MISMATCH"
        print(f"{table:8} {expected:>10,} {loaded:>10,}{flag}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "2026q3")

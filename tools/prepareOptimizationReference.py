"""Prepare a separate MATLAB namespace from a archived local installer."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
from zipfile import ZipFile


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    args = parser.parse_args()
    archive = args.package.resolve(strict=True)
    folder = (root / "artifacts/optimization_baseline/+benchmarkReference").resolve()
    folder.relative_to(root)
    records = []
    with ZipFile(archive) as saved:
        for name in saved.namelist():
            prefix = next((value for value in ("fsroot/+patworks/", "fsroot/+chemotools/")
                           if name.startswith(value)), None)
            if prefix is None or name.endswith("/"):
                continue
            relative = PurePosixPath(name[len(prefix):])
            if relative.is_absolute() or ".." in relative.parts:
                raise ValueError(f"Unsafe package member: {name}")
            target = (folder / Path(*relative.parts)).resolve()
            target.relative_to(folder)
            target.parent.mkdir(parents=True, exist_ok=True)
            data = saved.read(name)
            if target.suffix in {".m", ".json"}:
                data = re.sub(r"(?:patworks|chemotools)\.", "benchmarkReference.",
                              data.decode("utf-8")).encode("utf-8")
            target.write_bytes(data)
            records.append(str(relative))
    if not records:
        raise ValueError("No supported native namespace payload was found")
    report = {
        "Archive": str(archive),
        "SHA256": hashlib.sha256(archive.read_bytes()).hexdigest(),
        "Namespace": "benchmarkReference",
        "Change": "Only qualified namespace references changed; numerical implementation retained.",
        "FileCount": len(records),
    }
    (folder.parent / "provenance.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(f"Prepared {len(records)} archived files in {folder}")


if __name__ == "__main__":
    main()

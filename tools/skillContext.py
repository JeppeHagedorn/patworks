#!/usr/bin/env python3
"""Print a compact PATworks skill packet, or count file reads from a saved trial.

    python3 tools/skillContext.py
    python3 tools/skillContext.py missing-data
    python3 tools/skillContext.py model-selection validation
    python3 tools/skillContext.py --audit

Standard library only. Nothing is sent to a model or written to disk.
"""
import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "skills" / "patworks-matlab"
TRIAL = ROOT / "tests" / "fixtures" / "skillTrials" / "trial.json"


def audit(files, records):
    """Count current characters for each saved set of distinct files."""
    print("Task                     Files    Characters")
    for task, result in sorted(records.items()):
        names = {name.replace("\\", "/") for name in result["filesRead"]}
        missing = names.difference(files)
        if missing:
            raise ValueError(f"{task} refers to missing skill files {sorted(missing)}")
        print(f"{task:24} {len(names):5d} {sum(len(files[n]) for n in names):13d}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("modules", nargs="*", help="module names, in reading order")
    parser.add_argument("--audit", action="store_true", help="recount the historical trial file lists")
    args = parser.parse_args()
    modules = {p.stem: p for p in sorted((SKILL / "references").glob("*.md"))}
    if args.audit and args.modules:
        parser.error("--audit uses saved file lists. Omit the module names.")
    for name in args.modules:
        if name not in modules:
            parser.error(f"unknown module {name!r}. Choose from {', '.join(modules)}")
    router = (SKILL / "SKILL.md").read_text(encoding="utf-8")
    if args.modules:
        blocks = [router.rstrip()]
        for name in dict.fromkeys(args.modules):
            blocks.append(modules[name].read_text(encoding="utf-8").rstrip())
        print("\n\n".join(blocks))
        return
    files = {"SKILL.md": router}
    for path in modules.values():
        files[path.relative_to(SKILL).as_posix()] = path.read_text(encoding="utf-8")
    if args.audit:
        records = json.loads(TRIAL.read_text(encoding="utf-8"))["results"]
        try:
            audit(files, records)
        except ValueError as exc:
            parser.error(str(exc))
        return
    # No sum over all modules: a task reads the router and one or two of them.
    print(f"Router {len(router)} characters. Each module with the router:")
    for path, text in files.items():
        if path != "SKILL.md":
            print(f"{Path(path).stem:19} {len(router)+len(text):5d}  {text.splitlines()[0].lstrip('# ')}")


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    main()

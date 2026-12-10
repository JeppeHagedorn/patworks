#!/usr/bin/env python3
"""Generate the method catalogue (docs/methods/*.md) from the help text of every public file.

Each public class or function of +patworks (not +internal, not private) is
listed once, with the summary of its help text (the H1 line), the names of its
options (the "Options:" block) and a link to its source. Namespaces, their
order and the grouping of large namespaces come from tools/methodCatalogue.json.

    python3 tools/methodCatalogue.py           # write docs/methods/
    python3 tools/methodCatalogue.py --check   # report stale or missing pages

tools/buildDocs.py runs the same generation first, so running it is enough.
Standard library only.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "+patworks"
OUTPUT = ROOT / "docs" / "methods"
LAYOUT = Path(__file__).with_suffix(".json")
MAX_OPTIONS = 8

H1 = re.compile(r"^\s*%\s*([A-Za-z]\w*)\s+-\s+(.*?)\s*$")
SECTION = re.compile(r"^\s{1,4}[A-Z][^:]*:\s*$")
# One option, or several sharing a line ("Title, Position, Visible - ...").
OPTION = re.compile(r"^(\s+)([A-Z]\w*(?:,\s*[A-Z]\w*)*)\s+-\s")
# "Options:" or "Options (a note):".
OPTIONS_HEADING = re.compile(r"^Options(\s*\(.*\))?$")


class CatalogueError(Exception):
    """The source tree and tools/methodCatalogue.json disagree."""


@dataclass
class Member:
    namespace: str      # "core" for +patworks itself
    name: str
    kind: str           # "class" or "function"
    summary: str
    options: list = field(default_factory=list)
    source: str = ""    # repository-relative path
    example: str = ""   # code of the help text's Example block

    @property
    def qualified(self) -> str:
        prefix = "patworks." if self.namespace == "core" else f"patworks.{self.namespace}."
        return prefix + self.name


def help_lines(text: str) -> list[str]:
    """The first contiguous block of % lines (the help text), without the %."""
    lines = text.splitlines()
    out, started = [], False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("%"):
            started = True
            out.append(stripped[1:])
        elif started:
            break
    return out


def parse_options(lines: list[str]) -> list[str]:
    inside, found = False, []
    for line in lines:
        if SECTION.match(line):
            inside = bool(OPTIONS_HEADING.match(line.strip()[:-1].strip()))
            continue
        if inside:
            match = OPTION.match(line)
            if match:
                for name in re.split(r",\s*", match.group(2)):
                    found.append((len(match.group(1)), name))
    if not found:
        return []
    indent = min(i for i, _ in found)
    return list(dict.fromkeys(name for i, name in found if i == indent))


def read_member(path: Path, namespace: str) -> Member:
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    lines = help_lines(text)
    if not lines:
        raise CatalogueError(f"{path.relative_to(ROOT)} has no help text")
    match = H1.match("%" + lines[0])
    if not match or match.group(1) != path.stem:
        raise CatalogueError(f"{path.relative_to(ROOT)}: the first help line must read "
                             f"'%{path.stem} - <summary>'")
    first_code = next((l.strip() for l in text.splitlines()
                       if l.strip() and not l.strip().startswith("%")), "")
    kind = "class" if first_code.startswith("classdef") else "function"
    return Member(namespace=namespace, name=path.stem, kind=kind, summary=match.group(2),
                  options=parse_options(lines), source=path.relative_to(ROOT).as_posix(),
                  example=help_example(lines))


def help_example(lines: list[str]) -> str:
    """The indented code after "Example:" in help lines (without the %)."""
    try:
        start = next(i for i, l in enumerate(lines) if l.strip() == "Example:")
    except StopIteration:
        return ""
    body: list[str] = []
    for line in lines[start + 1:]:
        if not line.strip():
            if body:
                break
            continue
        if not line.startswith(" " * 7):
            break
        body.append(line[7:].rstrip())
    return "\n".join(body)


def collect(package: Path = PACKAGE) -> dict[str, list[Member]]:
    members: dict[str, list[Member]] = {}
    for path in sorted(package.glob("*.m")):
        if path.name != "Contents.m":
            members.setdefault("core", []).append(read_member(path, "core"))
    for folder in sorted(package.glob("+*")):
        if folder.name == "+internal" or not folder.is_dir():
            continue
        namespace = folder.name[1:]
        files = sorted(folder.glob("*.m"))
        members[namespace] = [read_member(p, namespace) for p in files if p.name != "Contents.m"]
    return members


# ---------------------------------------------------------------- render

def escape_cell(text: str) -> str:
    return text.replace("|", "\\|")


def option_cell(options: list[str]) -> str:
    if not options:
        return ""
    shown = ", ".join(f"`{o}`" for o in options[:MAX_OPTIONS])
    extra = len(options) - MAX_OPTIONS
    return shown + (f", and {extra} more" if extra > 0 else "")


def member_row(m: Member) -> str:
    link = f"[`{m.name}`](../../{m.source})"
    return f"| {link} | {m.kind} | {escape_cell(m.summary)} | {option_cell(m.options)} |"


TABLE_HEAD = "| Name | Kind | What it does | Options |\n| --- | --- | --- | --- |"


def guide_links(guides: list[str], titles: dict[str, str]) -> str:
    return ", ".join(f"[{titles.get(g, g)}](../{g})" for g in guides)


def page_title(path: Path) -> str:
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return path.stem


def namespace_page(key: str, spec: dict, members: list[Member], titles: dict) -> str:
    qualified = "patworks" if key == "core" else f"patworks.{key}"
    out = [f"# {spec['title']}", "",
           f"`{qualified}`: {spec['summary']}", ""]
    if spec.get("guides"):
        out += [f"Guides: {guide_links(spec['guides'], titles)}.", ""]
    out += ["Each name links to its source, whose help text has the full description, "
            f"the options and an example; in MATLAB, `help {qualified}.<name>` shows the same.",
            ""]
    by_name = {m.name: m for m in members}
    groups = spec.get("groups")
    if groups:
        for group in groups:
            out += [f"## {group['title']}", "", group["purpose"], "", TABLE_HEAD]
            out += [member_row(by_name[n]) for n in group["members"]]
            out.append("")
    else:
        out.append(TABLE_HEAD)
        out += [member_row(m) for m in sorted(members, key=lambda m: m.name.lower())]
        out.append("")
    out += ["---", "",
            "Generated from the help text by `tools/methodCatalogue.py`; "
            "edit the help text or `tools/methodCatalogue.json`, not this page.", ""]
    return "\n".join(out)


GALLERY_IMAGES = ROOT / "docs" / "figures" / "gallery"


def gallery_page(members: list[Member], images: Path = GALLERY_IMAGES) -> str:
    plots = [m for m in sorted(members, key=lambda m: m.name.lower())
             if m.kind == "function" and m.example]
    shown = sum((images / f"{m.name}.png").is_file() for m in plots)
    out = ["# Plot gallery", "",
           "Every `patworks.plot` function with the example from its help text, which "
           "runs on the bundled datasets. Paste an example into MATLAB to draw the figure; "
           "the [Plotting](../PLOTTING.md) guide says which plot answers which question.",
           ""]
    if shown < len(plots):
        out += [f"Pictures are shown for {shown} of the {len(plots)} plots; the others "
                "appear here once `tools/renderPlotGallery.m` has rendered them.", ""]
    for m in plots:
        out += [f"## {m.name}", "", f"{escape_cell(m.summary)}. "
                f"[Source](../../{m.source}).", ""]
        if (images / f"{m.name}.png").is_file():
            out += [f"![{m.name}](../figures/gallery/{m.name}.png)", ""]
        out += ["```matlab", m.example, "```", ""]
    out += ["---", "",
            "Generated from the help text by `tools/methodCatalogue.py`; the pictures by "
            "`tools/renderPlotGallery.m`. Edit the help examples, not this page.", ""]
    return "\n".join(out)


def index_page(layout: dict, members: dict[str, list[Member]]) -> str:
    total = sum(len(v) for v in members.values())
    out = ["# Method catalogue", "",
           f"Every public class and function of PATworks ({total} in all), by namespace. "
           "Each namespace page lists its members with a one-line summary, their options "
           "and a link to the source; the [guides](../README.md) explain when to use which. "
           "The [plot gallery](plot-gallery.md) shows every `patworks.plot` function with "
           "its example.",
           ""]
    for category in layout["categories"]:
        out += [f"## {category['title']}", "",
                "| Namespace | Members | What is in it |", "| --- | ---: | --- |"]
        for key in category["namespaces"]:
            spec = layout["namespaces"][key]
            qualified = "patworks" if key == "core" else f"patworks.{key}"
            out.append(f"| [{spec['title']}]({key}.md) (`{qualified}`) | {len(members[key])} "
                       f"| {escape_cell(spec['summary'])} |")
        out.append("")
    out += ["---", "",
            "Generated from the help text by `tools/methodCatalogue.py`; "
            "edit the help text or `tools/methodCatalogue.json`, not this page.", ""]
    return "\n".join(out)


def validate(layout: dict, members: dict[str, list[Member]]) -> None:
    placed = [k for c in layout["categories"] for k in c["namespaces"]]
    problems = []
    for key in sorted(set(members) - set(placed)):
        problems.append(f"namespace {key} is in no category of {LAYOUT.name}")
    for key in sorted(set(placed) - set(members)):
        problems.append(f"{LAYOUT.name} lists namespace {key}, which does not exist")
    for key in sorted(set(placed) - set(layout["namespaces"])):
        problems.append(f"namespace {key} has no entry under 'namespaces' in {LAYOUT.name}")
    duplicates = {k for k in placed if placed.count(k) > 1}
    problems += [f"namespace {k} is in more than one category" for k in sorted(duplicates)]
    for key, spec in layout["namespaces"].items():
        if "groups" not in spec or key not in members:
            continue
        names = {m.name for m in members[key]}
        grouped = [n for g in spec["groups"] for n in g["members"]]
        for name in sorted(names - set(grouped)):
            problems.append(f"patworks.{key}.{name} is in no group of {LAYOUT.name}")
        for name in sorted(set(grouped) - names):
            problems.append(f"{LAYOUT.name} groups patworks.{key}.{name}, which does not exist")
        for name in sorted({n for n in grouped if grouped.count(n) > 1}):
            problems.append(f"patworks.{key}.{name} is in more than one group")
    for key, spec in layout["namespaces"].items():
        for guide in spec.get("guides", []):
            if not (ROOT / "docs" / guide).is_file():
                problems.append(f"{LAYOUT.name}: guide {guide} of {key} does not exist")
    if problems:
        raise CatalogueError("\n".join(problems))


def generate(root: Path = ROOT) -> dict[str, str]:
    """File name (relative to docs/methods) -> markdown."""
    layout = json.loads(LAYOUT.read_text(encoding="utf-8"))
    members = collect(root / "+patworks")
    validate(layout, members)
    titles = {g: page_title(root / "docs" / g)
              for spec in layout["namespaces"].values() for g in spec.get("guides", [])}
    pages = {"README.md": index_page(layout, members),
             "plot-gallery.md": gallery_page(members["plot"])}
    for category in layout["categories"]:
        for key in category["namespaces"]:
            pages[f"{key}.md"] = namespace_page(key, layout["namespaces"][key], members[key], titles)
    return pages


def differences(pages: dict[str, str], folder: Path = OUTPUT) -> list[str]:
    found = []
    for name, text in pages.items():
        path = folder / name
        if not path.is_file():
            found.append(f"missing: docs/methods/{name}")
        elif path.read_text(encoding="utf-8") != text:
            found.append(f"out of date: docs/methods/{name}")
    if folder.is_dir():
        for path in sorted(folder.glob("*.md")):
            if path.name not in pages:
                found.append(f"stale: docs/methods/{path.name}")
    return found


def write(pages: dict[str, str], folder: Path = OUTPUT) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for path in folder.glob("*.md"):
        if path.name not in pages:
            path.unlink()
    for name, text in pages.items():
        (folder / name).write_text(text, encoding="utf-8", newline="\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true",
                        help="report differences instead of writing docs/methods")
    args = parser.parse_args(argv)
    try:
        pages = generate()
    except CatalogueError as err:
        print(err, file=sys.stderr)
        return 2
    if args.check:
        found = differences(pages)
        if found:
            print("docs/methods is out of date; run python3 tools/buildDocs.py", file=sys.stderr)
            print("\n".join(found), file=sys.stderr)
            return 1
        print("docs/methods is up to date")
        return 0
    write(pages)
    print(f"Wrote {len(pages)} catalogue pages to {OUTPUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

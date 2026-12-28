"""Inventory, check and rename PATworks error and warning identifiers.

Every identifier raised from ``+patworks`` has the form
``patworks:<area>:<Reason>``. The area is the public namespace of the file
that raises it (see AREA RULE below); a small set of cross-cutting areas may
be raised from any namespace. This tool lists every identifier literal, the
file and namespace it lives in, whether the line raises it or only refers to
it (catch blocks, ``warning('off', ...)``, lists, help text), and the area
the rule assigns.

Usage (from the repository root)::

    python tools/auditErrorIds.py                 # inventory (TSV) to stdout
    python tools/auditErrorIds.py --summary       # areas raised per namespace
    python tools/auditErrorIds.py --check         # exit 1 on rule violations
    python tools/auditErrorIds.py --mapping       # old -> new table (Markdown)
    python tools/auditErrorIds.py --apply [--namespaces a,b]   # rename

``--apply`` rewrites the old identifiers in ``+patworks``, ``tests``,
``examples``, ``docs`` (not ``docs/design``), ``tools``, ``skills``,
``README.md``, ``CONTRIBUTING.md``, the ``[Unreleased]`` part of
``CHANGELOG.md`` and test fixtures. Released CHANGELOG entries and
``functionSignatures.json`` are left alone. When one old identifier is raised
from several namespaces that map to different areas, raising files get their
own namespace's area and every other occurrence is reported for a manual
decision.

AREA RULE
---------
* ``+patworks/+<ns>/**`` (including ``+<ns>/+internal``) raises
  ``patworks:<ns>:<Reason>``.
* Root files: ``Pipeline`` -> ``pipeline``, ``SpectralData`` -> ``data``,
  ``version`` -> ``version`` (``ROOT_AREA``).
* Cross-cutting areas, allowed in every namespace:
  ``estimator`` (the fit contract shared by every estimator and transformer:
  ``NotFitted``, ``FeatureMismatch``, ``MissingResponses``), ``data`` (input
  unwrapping and spectral-axis checks), ``arguments`` (generic argument
  validators and alias conflicts), ``parallel`` (``NJobs`` and pool
  planning), ``robust`` (shared robust kernels used by RobustPCA and
  RobustPLS), ``missing`` (fitting and projection with missing X in PCA,
  PLS, PLSDA and the multiway models) and ``deprecated`` (deprecation warnings; never renamed).
* Shared helpers in ``+patworks/+internal`` use the area of their concern
  (``FILE_AREA``).
* A raise site that deliberately repeats another namespace's identifier, so
  one ``catch`` or ``warning('off', ...)`` covers both, keeps it
  (``SITE_AREA``).
"""
from __future__ import annotations

import argparse
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "+patworks"

ID_RE = re.compile(r"(?<![\w:])patworks:([A-Za-z]\w*)(?::([A-Za-z]\w*))?(?![\w:])")

CROSS_CUTTING = {"estimator", "data", "arguments", "parallel", "robust", "missing", "deprecated"}

# Bare two-part identifiers of the shared fit contract.
CORE_REASONS = {"NotFitted", "FeatureMismatch", "MissingResponses"}

# Root-level files (+patworks/<File>.m).
ROOT_AREA = {"Curation": "curation", "Pipeline": "pipeline", "SpectralData": "data",
             "Transformer": "estimator", "version": "version"}

# Shared helpers in +patworks/+internal: area of the concern they check.
FILE_AREA = {
    "+internal/+robust/": "robust",
    "+internal/unwrapData.m": "data",
    "+internal/mustBeDataInput.m": "data",
    "+internal/dataResponses.m": "data",
    "+internal/fitSpectralSchema.m": "data",
    "+internal/deprecatedOption.m": "arguments",
    "+internal/mustBeOnOff.m": "arguments",
    "+internal/matrix.m": "arguments",
    "+internal/parallelWorkerLimit.m": "parallel",
    "+internal/parallelPlan.m": "parallel",
    "+internal/mustBeParallelJobs.m": "parallel",
    "+internal/canonicalPath.m": "io",          # only io readers call it
    "+internal/handoffFileHash.m": "io",        # file reading/hashing
    "+internal/sha256File.m": "io",
    "+internal/mcmcDiagnostics.m": "regression",  # only bayesianCLS calls it
}

# Raise sites that deliberately use another area: (path suffix, Reason) ->
# (area, why). These are the documented exceptions to the namespace rule.
SITE_AREA = {
    ("+patworks/Transformer.m", "NormalizationMethod"): (
        "preprocessing",
        "Transformer.normalizeRows is the default hook behind "
        "preprocessing.normalizationReport"),
    ("+modelSelection/+internal/componentPathTask.m", "TooManyComponents"): (
        "regression",
        "path searches record the error PLS raises for an infeasible "
        "component count, so result tables show one identifier"),
    ("+modelSelection/+internal/runCVFolds.m", "UnstableComponents"): (
        "regression",
        "shared PLS paths replay the warning PLS raises for a component count "
        "above the stable rank, so each candidate sees the PLS identifier"),
    ("+modelSelection/+internal/evaluateScreeningUnit.m", "TooManyComponents"): (
        "regression",
        "screenPLS records the error PLS raises for an infeasible component "
        "count, so result tables show one identifier"),
    ("+adaptation/PiecewiseDirectStandardization.m", "UnstableComponents"): (
        "regression",
        "re-raises, once per fit, the PLS warning it silences per window, so "
        "one warning('off', ...) covers both"),
    ("+app/+internal/studyHash.m", "NoJVM"): (
        "io",
        "shares handoffFileHash's backend identifiers so one catch covers both"),
    ("+app/+internal/studyHash.m", "HashBackendUnavailable"): (
        "io",
        "shares handoffFileHash's backend identifiers so one catch covers both"),
    ("+inspector/PLSInspector.m", "SingularScores"): (
        "outliers",
        "the stable-component path of the regression diagnostics raises the "
        "identifier of the detectors it stands in for, so one catch covers both"),
}

# Files that only list identifiers raised elsewhere.
REFERENCE_FILES = {"+report/+internal/notApplicable.m"}

REFERENCE_HINTS = re.compile(
    r"identifier|strcmp|startsWith|contains\(|ismember|\bcase\b|lastwarn|"
    r"warning\(\s*['\"](?:off|on|query|error)['\"]|verify|assume|isequal|==|~=|"
    r"\bcatch\b|matches\(")

# The identifier is the first argument of a raising call on this line.
RAISE_CALL = re.compile(r"(?<![\w.])(?:error|warning|MException)\(\s*(?:char\(\s*)?['\"]$")

# Old ID -> new Reason where keeping the Reason would merge two different IDs.
REASON_RENAMES: dict[str, str] = {}

APPLY_ROOTS = ["+patworks", "tests", "examples", "docs", "tools", "skills",
               "README.md", "CONTRIBUTING.md", "CHANGELOG.md", "SKILLS.md",
               "GettingStarted.m", "buildfile.m", "buildUtilities",
               "runPATworksTests.m", "reportPATworksTests.m", "setup.m"]
APPLY_SUFFIXES = {".m", ".md", ".py", ".json", ".mlx.m", ".txt", ".html", ".js"}
APPLY_EXCLUDE = {"docs/design", "functionSignatures.json", "tools/auditErrorIds.py"}


@dataclass
class Hit:
    file: str
    line: int
    ident: str
    area: str
    reason: str
    namespace: str
    kind: str  # raise | reference | help


def rel(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def home_namespace(path: Path) -> str:
    parts = path.relative_to(PACKAGE).parts
    if len(parts) == 1:
        return "root:" + Path(parts[0]).stem
    if parts[0] == "+internal":
        return "internal"
    return parts[0].lstrip("+")


_HELPER_USERS: dict[str, set[str]] | None = None
CALL_RE = re.compile(r"patworks\.([A-Za-z]\w*)\.internal\.([A-Za-z]\w*)")


def helper_users() -> dict[str, set[str]]:
    """Public namespaces that reach each +<ns>/+internal helper (transitively)."""
    global _HELPER_USERS
    if _HELPER_USERS is not None:
        return _HELPER_USERS
    callers: dict[str, set[str]] = defaultdict(set)
    for path in PACKAGE.rglob("*.m"):
        text = path.read_text(encoding="utf-8")
        for ns, name in set(CALL_RE.findall(text)):
            key = f"+patworks/+{ns}/+internal/{name}"
            callers[key].add(rel(path))
    memo: dict[str, set[str]] = {}

    def users(key, seen):
        if key in memo:
            return memo[key]
        found = set()
        for caller in callers.get(key, ()):
            parts = caller.split("/")
            if len(parts) >= 4 and parts[2] == "+internal" and parts[1] != "+internal":
                inner = "/".join(parts[:3]) + "/" + Path(parts[3]).stem
                if inner not in seen:
                    found |= users(inner, seen | {inner})
            else:
                found.add(home_namespace(ROOT / caller))
        memo[key] = found
        return found

    _HELPER_USERS = {key: users(key, {key}) for key in callers}
    return _HELPER_USERS


def namespace_of(path: Path) -> str:
    """Namespace whose area a file raises.

    A helper in +<ns>/+internal that only one other public namespace reaches
    raises that namespace's area; a helper reached from its own namespace or
    from several keeps its home namespace (see shared_helpers()).
    """
    home = home_namespace(path)
    parts = path.relative_to(PACKAGE).parts
    if len(parts) >= 3 and parts[1] == "+internal" and home != "internal":
        key = f"+patworks/{parts[0]}/+internal/{Path(parts[2]).stem}"
        users = {u for u in helper_users().get(key, set()) if u != "internal"}
        if len(users) == 1:
            only = next(iter(users))
            if not only.startswith("root:"):
                return only
    return home


def shared_helpers() -> dict[str, set[str]]:
    """+<ns>/+internal helpers reached from more than one public namespace."""
    out = {}
    for key, users in helper_users().items():
        home = key.split("/")[1].lstrip("+")
        if home == "internal":
            continue
        others = {u for u in users if u != home and u != "internal"}
        if others and len(users - {"internal"}) > 1:
            out[key] = users
    return out


def split_id(ident: str) -> tuple[str, str]:
    body = ident.split(":")[1:]
    return (body[0], body[1]) if len(body) == 2 else ("", body[0])


def scan_package() -> list[Hit]:
    hits = []
    for path in sorted(PACKAGE.rglob("*.m")):
        r = rel(path)
        ns = namespace_of(path)
        for number, text in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = text.lstrip()
            code = text.split("%", 1)[0] if not stripped.startswith("%") else ""
            for match in ID_RE.finditer(text):
                ident = match.group(0)
                area, reason = split_id(ident)
                if stripped.startswith("%") or match.start() >= len(code):
                    kind = "help"
                elif RAISE_CALL.search(code[:match.start()]):
                    kind = "raise"
                elif any(r.endswith(f) for f in REFERENCE_FILES) or REFERENCE_HINTS.search(code):
                    kind = "reference"
                else:
                    kind = "raise"
                hits.append(Hit(r, number, ident, area, reason, ns, kind))
    return hits


def target_area(hit: Hit) -> str | None:
    """Area the rule assigns to a raise site (None: leave the identifier)."""
    if hit.area == "deprecated":
        return "deprecated"
    for (suffix, reason), (area, _) in SITE_AREA.items():
        if hit.file.endswith(suffix) and hit.reason == reason:
            return area
    if hit.area == "" and hit.reason in CORE_REASONS:
        return "estimator"
    if hit.area in CROSS_CUTTING - {"robust"}:
        return hit.area
    ns = hit.namespace
    if ns.startswith("root:"):
        return ROOT_AREA.get(ns[5:], "estimator")
    if ns == "internal":
        for key, area in FILE_AREA.items():
            if hit.file.startswith("+patworks/" + key):
                return area
        return None
    return ns


def build_mapping(hits: list[Hit]):
    """Return ({old: {area: [files]}}, {old: new}, ambiguous olds)."""
    owners: dict[str, dict[str, list[str]]] = defaultdict(lambda: defaultdict(list))
    for hit in hits:
        if hit.kind != "raise":
            continue
        area = target_area(hit)
        if area is None:
            continue
        owners[hit.ident][area].append(hit.file)
    mapping = {}
    ambiguous = {}
    for old, areas in owners.items():
        news = {}
        for area in areas:
            reason = REASON_RENAMES.get(old, split_id(old)[1])
            news[area] = f"patworks:{area}:{reason}"
        if len(news) == 1:
            new = next(iter(news.values()))
            if new != old:
                mapping[old] = new
        else:
            ambiguous[old] = news
    return owners, mapping, ambiguous


def collisions(hits, mapping, ambiguous):
    """New identifiers that would merge distinct old identifiers."""
    raised = {h.ident for h in hits if h.kind == "raise"}
    final = defaultdict(set)
    for old in raised:
        if old in ambiguous:
            for new in ambiguous[old].values():
                final[new].add(old)
        else:
            final[mapping.get(old, old)].add(old)
    return {new: olds for new, olds in final.items() if len(olds) > 1}


def summary(hits):
    table = defaultdict(lambda: defaultdict(int))
    for hit in hits:
        if hit.kind == "raise":
            table[hit.namespace][hit.area or "(two-part)"] += 1
    return table


def violations(hits):
    out = []
    for hit in hits:
        if hit.kind != "raise":
            continue
        if hit.area == "":
            out.append((hit, "two-part identifier"))
            continue
        expected = target_area(hit)
        if expected is not None and expected != hit.area:
            out.append((hit, f"namespace {hit.namespace} expects area {expected}"))
    return out


def apply_files():
    for entry in APPLY_ROOTS:
        base = ROOT / entry
        paths = [base] if base.is_file() else sorted(base.rglob("*")) if base.exists() else []
        for path in paths:
            if not path.is_file() or path.suffix not in APPLY_SUFFIXES:
                continue
            r = rel(path)
            if any(r == ex or r.startswith(ex + "/") for ex in APPLY_EXCLUDE):
                continue
            yield path


def changelog_split(text: str):
    """Only the [Unreleased] section of CHANGELOG.md is rewritten."""
    start = text.find("## [Unreleased]")
    end = text.find("\n## [", start + 1) if start >= 0 else -1
    if start < 0:
        return "", "", text
    end = len(text) if end < 0 else end
    return text[:start], text[start:end], text[end:]


def apply(hits, mapping, ambiguous, namespaces):
    owners, _, _ = build_mapping(hits)
    selected = {}
    for old, new in mapping.items():
        areas = set(owners[old])
        if namespaces is None or areas & namespaces:
            selected[old] = new
    amb_selected = {}
    for old, news in ambiguous.items():
        keep = {a: n for a, n in news.items() if namespaces is None or a in namespaces}
        if keep:
            amb_selected[old] = keep
    file_ns = {}
    for h in hits:
        file_ns[h.file] = target_area(h) if h.kind == "raise" else file_ns.get(h.file)
    unresolved = []
    changed_files = 0
    renamed = 0

    def replace(text, path_rel):
        nonlocal renamed

        def sub(match):
            nonlocal renamed
            ident = match.group(0)
            if ident in selected:
                renamed += 1
                return selected[ident]
            if ident in amb_selected:
                area = None
                if path_rel.startswith("+patworks/"):
                    probe = Hit(path_rel, 0, ident, *split_id(ident),
                                namespace_of(ROOT / path_rel), "raise")
                    area = target_area(probe)
                news = amb_selected[ident]
                if area in news:
                    renamed += 1
                    return news[area]
                line = text.count("\n", 0, match.start()) + 1
                unresolved.append(f"{path_rel}:{line}: {ident} -> one of {sorted(news.values())}")
            return ident
        return ID_RE.sub(sub, text)

    for path in apply_files():
        r = rel(path)
        text = path.read_text(encoding="utf-8")
        if r == "CHANGELOG.md":
            head, body, tail = changelog_split(text)
            new_text = head + replace(body, r) + tail
        else:
            new_text = replace(text, r)
        if new_text != text:
            path.write_text(new_text, encoding="utf-8", newline="")
            changed_files += 1
    return renamed, changed_files, unresolved


def mapping_markdown(hits, mapping, ambiguous):
    owners, _, _ = build_mapping(hits)
    rows = []
    for old in sorted(set(mapping) | set(ambiguous), key=str.lower):
        for area, files in sorted(owners[old].items()):
            new = ambiguous[old][area] if old in ambiguous else mapping[old]
            if new == old:
                continue
            names = sorted({f.replace("+patworks/", "") for f in files})
            rows.append(f"| `{old}` | `{new}` | {', '.join(names)} |")
    return "\n".join(["| Old identifier | New identifier | Raised in (`+patworks/...`) |",
                      "| --- | --- | --- |"] + rows)


def exceptions_markdown(hits):
    """Raise sites whose area is not their file's namespace."""
    lines = ["| Identifier | Raised in (`+patworks/...`) | Why |", "| --- | --- | --- |"]
    seen = defaultdict(set)
    for hit in hits:
        if hit.kind != "raise" or hit.area in CROSS_CUTTING - {"robust"}:
            continue
        home = home_namespace(ROOT / hit.file)
        if home.startswith("root:"):
            home = ROOT_AREA.get(home[5:], "estimator")
        if hit.area == home:
            continue
        why = ""
        for (suffix, reason), (area, text) in SITE_AREA.items():
            if hit.file.endswith(suffix) and hit.reason == reason:
                why = text
        if not why and hit.namespace != home_namespace(ROOT / hit.file):
            why = f"helper used only by {hit.namespace}"
        if not why and home == "internal":
            why = "+patworks/+internal helper: area of its concern (FILE_AREA)"
        seen[(hit.ident, why)].add(hit.file.replace("+patworks/", ""))
    for (ident, why), files in sorted(seen.items()):
        lines.append(f"| `{ident}` | {', '.join(sorted(files))} | {why} |")
    lines += ["", "Shared `+<ns>/+internal` helpers (raise their home area for every caller):", ""]
    raising = {h.file for h in hits if h.kind == "raise"}
    for key, users in sorted(shared_helpers().items()):
        if any(f == key + ".m" or f.startswith(key + "/") for f in raising):
            name = key.replace("+patworks/", "")
            lines.append(f"- `{name}` (home `{key.split('/')[1].lstrip('+')}`), "
                         f"reached from {', '.join(sorted(users))}")
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--summary", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--mapping", action="store_true")
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--exceptions", action="store_true",
                        help="list raise sites outside their namespace's area")
    parser.add_argument("--namespaces", default=None,
                        help="comma-separated target areas to rename with --apply")
    args = parser.parse_args(argv)

    hits = scan_package()
    owners, mapping, ambiguous = build_mapping(hits)

    if args.summary:
        for ns, areas in sorted(summary(hits).items()):
            listed = ", ".join(f"{a} {n}" for a, n in sorted(areas.items(), key=lambda x: -x[1]))
            print(f"{ns:18s} {listed}")
        return 0
    if args.mapping:
        print(mapping_markdown(hits, mapping, ambiguous))
        clash = collisions(hits, mapping, ambiguous)
        for new, olds in sorted(clash.items()):
            print(f"<!-- collision: {new} <- {sorted(olds)} -->")
        return 0
    if args.exceptions:
        print(exceptions_markdown(hits))
        return 0
    if args.check:
        bad = violations(hits)
        for hit, why in bad:
            print(f"{hit.file}:{hit.line}: {hit.ident} ({why})")
        clash = collisions(hits, mapping, ambiguous)
        for new, olds in sorted(clash.items()):
            print(f"collision: {new} <- {sorted(olds)}")
        print(f"{len(bad)} violation(s), {len(clash)} collision(s)")
        return 1 if bad or clash else 0
    if args.apply:
        namespaces = set(args.namespaces.split(",")) if args.namespaces else None
        renamed, files, unresolved = apply(hits, mapping, ambiguous, namespaces)
        print(f"renamed {renamed} occurrence(s) in {files} file(s)")
        for item in unresolved:
            print("UNRESOLVED " + item)
        return 0

    print("file\tline\tnamespace\tkind\tidentifier\ttarget")
    for hit in hits:
        target = ""
        if hit.kind == "raise":
            area = target_area(hit)
            target = "" if area is None else f"patworks:{area}:{REASON_RENAMES.get(hit.ident, hit.reason)}"
        print(f"{hit.file}\t{hit.line}\t{hit.namespace}\t{hit.kind}\t{hit.ident}\t{target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

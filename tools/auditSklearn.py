"""Inventory sklearn references without importing or executing upstream code.

Production Python imports, production docstrings, tests, documentation source,
notebook source cells, and benchmark imports are recorded separately. Notebook
outputs are excluded so generated sklearn HTML/CSS is not mistaken for usage.
The inventory is dependency evidence; it does not prove MATLAB feature parity.
"""
from __future__ import annotations

import argparse
import ast
import collections
import json
import re
import subprocess
import textwrap
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = ROOT / "upstream" / "chemotools"
EXPECTED_COMMIT = "d6e26c5bd5e652722e74d242021f8b327de34599"
IMPORT_START = re.compile(r"^\s*(?:from\s+sklearn(?:\.[\w]+)*\s+import\s+|import\s+sklearn(?:\.[\w]+)*)")
RELEVANT_NAMES = {
    "GridSearchCV", "RandomizedSearchCV", "cross_validate", "cross_val_score",
    "cross_val_predict", "train_test_split", "KFold", "GroupKFold",
    "StratifiedKFold", "TimeSeriesSplit", "StandardScaler", "MinMaxScaler",
    "LabelEncoder", "PCA", "ColumnTransformer", "FeatureUnion", "clone",
    "get_params", "set_params", "set_output", "set_fit_request",
    "set_transform_request", "MetadataRequest", "label_binarize", "make_scorer",
}


class ImportVisitor(ast.NodeVisitor):
    def __init__(self, path, area, records, offset=0, cell=None):
        self.path, self.area, self.records = path, area, records
        self.offset, self.cell = offset, cell
        self.scopes = []
        self.type_only = False

    def record(self, node, symbol):
        entry = {
            "area": self.area, "path": self.path,
            "line": node.lineno+self.offset, "symbol": symbol,
            "scope": ".".join(self.scopes) or "module",
            "typeCheckingOnly": self.type_only,
        }
        if self.cell is not None:
            entry["notebookCell"] = self.cell
        self.records.append(entry)

    def visit_ImportFrom(self, node):
        if (node.module or "").startswith("sklearn"):
            for alias in node.names:
                self.record(node, f"{node.module}.{alias.name}")

    def visit_Import(self, node):
        for alias in node.names:
            if alias.name == "sklearn" or alias.name.startswith("sklearn."):
                self.record(node, alias.name)

    def visit_If(self, node):
        previous = self.type_only
        if "TYPE_CHECKING" in ast.unparse(node.test):
            self.type_only = True
        for child in node.body:
            self.visit(child)
        self.type_only = previous
        for child in node.orelse:
            self.visit(child)

    def visit_FunctionDef(self, node):
        self.scopes.append(node.name)
        self.generic_visit(node)
        self.scopes.pop()

    visit_AsyncFunctionDef = visit_FunctionDef

    def visit_ClassDef(self, node):
        self.scopes.append(node.name)
        self.generic_visit(node)
        self.scopes.pop()


def textual_imports(text, path, area, records, *, offset=0, cell=None):
    """Parse isolated import statements in RST/Markdown/docstring examples."""
    lines = text.splitlines()
    index = 0
    while index < len(lines):
        line = re.sub(r"^(\s*)(?:>>>|\.\.\.) ?", r"\1", lines[index])
        if not IMPORT_START.match(line):
            index += 1
            continue
        first = index
        statement = line
        while (statement.count("(") > statement.count(")") or statement.rstrip().endswith("\\")) and index+1 < len(lines):
            index += 1
            statement += "\n"+re.sub(r"^(\s*)(?:>>>|\.\.\.) ?", r"\1", lines[index])
        try:
            parsed = ast.parse(textwrap.dedent(statement))
        except SyntaxError:
            index += 1
            continue
        ImportVisitor(path, area, records, first+offset, cell).visit(parsed)
        index += 1


def python_file(path, area, records):
    relative = path.relative_to(UPSTREAM).as_posix()
    text = path.read_text(encoding="utf-8-sig")
    tree = ast.parse(text)
    ImportVisitor(relative, area, records).visit(tree)
    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            doc = ast.get_docstring(node, clean=False)
            if doc:
                first = node.body[0]
                textual_imports(doc, relative, area.removesuffix("Code")+"Docstrings", records, offset=first.lineno-1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts" / "sklearn_dependency_inventory.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to((ROOT / "artifacts").resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside artifacts")
    commit = subprocess.run(["git", "-C", str(UPSTREAM), "rev-parse", "HEAD"],
                            check=True, text=True, capture_output=True).stdout.strip()
    if commit != EXPECTED_COMMIT:
        raise RuntimeError(f"Expected pinned source {EXPECTED_COMMIT}, found {commit}")
    records = []
    for folder, area in (("chemotools", "productionCode"), ("tests", "testsCode"), ("benchmarks", "benchmarksCode")):
        for path in sorted((UPSTREAM / folder).rglob("*.py")):
            python_file(path, area, records)
    mentions = []
    for path in sorted((UPSTREAM / "docs").rglob("*")):
        if path.suffix not in {".rst", ".md", ".py", ".ipynb"}:
            continue
        relative = path.relative_to(UPSTREAM).as_posix()
        text = path.read_text(encoding="utf-8-sig")
        if path.suffix == ".ipynb":
            notebook = json.loads(text)
            source = []
            for cell_index, cell in enumerate(notebook.get("cells", []), start=1):
                content = "".join(cell.get("source", []))
                source.append(content)
                textual_imports(content, relative, "notebookSource", records, cell=cell_index)
            text = "\n".join(source)
        elif path.suffix == ".py":
            python_file(path, "documentationCode", records)
        else:
            textual_imports(text, relative, "documentationExamples", records)
        for name in sorted(RELEVANT_NAMES):
            count = len(re.findall(r"\b"+re.escape(name)+r"\b", text))
            if count:
                mentions.append({"path": relative, "name": name, "count": count})
    records.sort(key=lambda item: (item["area"], item["path"], item.get("notebookCell", 0), item["line"], item["symbol"]))
    areas = {}
    for area in sorted({entry["area"] for entry in records}):
        entries = [entry for entry in records if entry["area"] == area]
        areas[area] = {
            "fileCount": len({entry["path"] for entry in entries}),
            "distinctImportCount": len({entry["symbol"] for entry in entries}),
            "importOccurrenceCount": len(entries),
        }
    symbols = collections.defaultdict(list)
    for entry in records:
        symbols[entry["symbol"]].append(entry)
    inventory = {
        "sourceCommit": commit,
        "method": "Static AST imports plus parsed documentation-source import statements; notebook outputs excluded; no upstream execution.",
        "limitations": [
            "Imported symbols are dependency evidence, not proof a branch executes or a numerical algorithm relies on it.",
            "Docstring/example line offsets are approximate; production Python import locations are AST line numbers.",
            "Counts keep sklearn re-export paths distinct, e.g. utils.check_array versus utils.validation.check_array.",
        ],
        "areas": areas,
        "symbols": [{"symbol": symbol, "occurrences": occurrences} for symbol, occurrences in sorted(symbols.items())],
        "documentationMentions": mentions,
    }
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(inventory, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(areas, indent=2))
    print(destination)


if __name__ == "__main__":
    main()

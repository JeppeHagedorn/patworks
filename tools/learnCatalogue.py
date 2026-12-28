"""Generate the MATLAB Learn finder from the shipped curriculum and lesson questions."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "docs" / "LEARN.md"

INTRO = """# Learn PATworks by doing

Choose a question below and copy its `open` command into MATLAB R2026b.
Run the sections in order in the Live Editor. Each lesson leaves
`learnResult` in the workspace. Its fields contain the results to inspect.
Use the page's Find command to search for a dataset, method or lesson name.

## Pick a starting point

| I want to | Start with | Then try |
| --- | --- | --- |
| Understand a spectral dataset | `open exploreDatasets` | [Read the axis and sample roles](DATA.md) |
| Build my first calibration | `open beerPreprocessing` | `open beerPLSCalibration` |
| Check whether a model generalizes | `open glucoseValidationDesign` | [Plan validation](MODEL_SELECTION.md) |
| Work with incomplete spectra | `open beerMissingBands` | `open beerImputationCheck` |
| Classify samples | `open coffeeClassification` | `open coffeeSVMTuning` |
| Explain a prediction | `open beerExplainingPredictions` | [Explainability](EXPLAINABILITY.md) |
| Find the best setting of a process | `open experimentalDesignPlanning` | `open experimentalOptimization` |
| Hand a calibration to a colleague | `open tabletsFromModelToReport` | [Reports](REPORTS.md) |

## Find a lesson on your installation

An installed toolbox includes the lessons on the path. From a checkout,
run `patworks.setup` at the repository root and add only the lesson folder
with `addpath(fullfile(pwd,'examples','learn'))`. Check the resolved file
with `which beerMissingBands -all` if MATLAB opens an older copy.

Try a short lesson without opening an editor. The first table identifies
the hidden wavelengths. The next one compares two ways of handling the
gaps. Read [Missing values in PCA and PLS](MISSING_DATA.md) for the method
calls and the warnings that merit investigation.

```matlab
root = fileparts(fileparts(which("patworks.version")));
run(fullfile(root,"examples","learn","beerMissingBands.m"))
disp(learnResult.Comparison)
```

## Look up a method while working

Use `help patworks.regression.PLS` for the calling syntax in MATLAB.
For an explanation of the options, open [Models](MODELS.md).
Browse [the method catalogue](methods/README.md) to find related functions
and [the glossary](GLOSSARY.md) to interpret unfamiliar statistics.

## All lessons

| Open in MATLAB | Question or activity |
| --- | --- |
"""


def generate(root: Path = ROOT) -> str:
    """Fail on any mismatch between opening instructions and package inputs."""
    directory = root / "examples" / "learn"
    catalog = json.loads((root / "docs" / "LEARN_CURRICULUM.json").read_text(encoding="utf-8"))
    entries = catalog["Sheets"]
    names = catalog["ExistingSheets"] + [entry["Name"] for entry in entries]
    if catalog["NewSheetCount"] != len(entries) or len(set(names)) != len(names):
        raise ValueError("Check NewSheetCount and duplicate lesson names in LEARN_CURRICULUM.json")
    for record in entries:
        name = record["Name"]
        if record["File"] != f"examples/learn/{name}.m":
            raise ValueError(f"{name} has a different file in LEARN_CURRICULUM.json")
    actual = {f.stem for f in directory.glob("*.m")}
    if actual != set(names):
        raise ValueError(f"Learn files and curriculum disagree on {sorted(actual ^ set(names))}")

    lines = (directory / "README.md").read_text(encoding="utf-8").splitlines()
    questions = {}
    for line in lines:
        match = re.fullmatch(r"\|\s*\[.+?\]\((\w+)\.m\)\s*\|\s*(.+?)\s*\|", line)
        if match:
            name, question = match.groups()
            if name in questions:
                raise ValueError(f"{name} appears twice in the Learn lesson table")
            questions[name] = question
    if set(questions) != actual:
        raise ValueError(f"Update examples/learn/README.md for {sorted(set(questions) ^ actual)}")
    for name in re.findall(r"`open (\w+)`", INTRO):
        if name not in actual:
            raise ValueError(f"Unknown Learn shortcut {name} in tools/learnCatalogue.py")
    return INTRO + "".join(f"| `open {name}` | {q} |\n" for name, q in questions.items())

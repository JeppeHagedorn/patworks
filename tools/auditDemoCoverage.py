"""Report static executable constructor coverage for the MATLAB method demos.

Only literal patworks.package.Class(...) calls outside comments and strings
count. Catalog mentions in help, README files, or output text do not count.
Existing demo runtime reports are linked separately; this script does not run
MATLAB or prove that every constructor branch or numerical option executed.
"""
from __future__ import annotations

import argparse
import bisect
import datetime as dt
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "+patworks" / "+utils" / "+internal" / "discovery.json"
CALL = re.compile(r"\b(?P<name>patworks(?:\.[A-Za-z]\w*)+)\s*\(")
CLASSDEF = re.compile(r"^\s*classdef\s*(?:\([^)]*\)\s*)?(?P<name>[A-Za-z]\w*)", re.MULTILINE)
NATIVE_COMPANION_TYPES = {
    "patworks.Pipeline": ["transformer"],
    "patworks.adaptation.PiecewiseSpectralRegistration": ["transformer"],
    "patworks.adaptation.SpectralRegistration": ["transformer"],
    "patworks.classification.CNN1D": ["classifier"],
    "patworks.classification.DiscriminantAnalysis": ["classifier"],
    "patworks.classification.GradientBoosting": ["classifier"],
    "patworks.classification.KNN": ["classifier"],
    "patworks.classification.MLP": ["classifier"],
    "patworks.classification.RandomForest": ["classifier"],
    "patworks.classification.SIMCA": ["classifier"],
    "patworks.classification.SVMDA": ["classifier"],
    "patworks.compose.ColumnTransformer": ["transformer"],
    "patworks.compose.FeatureUnion": ["transformer"],
    "patworks.compose.MatlabEstimator": ["classifier", "regressor"],
    "patworks.decomposition.Autoencoder": ["transformer"],
    "patworks.decomposition.ConvAutoencoder": ["transformer"],
    "patworks.decomposition.KernelPCA": ["transformer"],
    "patworks.decomposition.MCR": ["regressor"],
    "patworks.decomposition.PCA": ["transformer"],
    "patworks.decomposition.RobustPCA": ["transformer"],
    "patworks.decomposition.RotatedPCA": ["transformer"],
    "patworks.decomposition.RotatedPredictor": ["transformer"],
    "patworks.decomposition.SparsePCA": ["transformer"],
    "patworks.decomposition.TSNE": ["transformer"],
    "patworks.decomposition.UMAP": ["transformer"],
    "patworks.doe.GaussianProcessModel": ["regressor"],
    "patworks.doe.ResponseSurfaceModel": ["regressor"],
    "patworks.featureSelection.CARSSelector": ["transformer", "selector"],
    "patworks.featureSelection.CovSelSelector": ["transformer", "selector"],
    "patworks.featureSelection.FoldPLSSelector": ["transformer", "selector"],
    "patworks.featureSelection.MCUVESelector": ["transformer", "selector"],
    "patworks.featureSelection.RecursivePLSSelector": ["transformer", "selector"],
    "patworks.featureSelection.SPASelector": ["transformer", "selector"],
    "patworks.io.FeatureSchema": ["transformer"],
    "patworks.monitoring.BatchMonitor": ["outlier"],
    "patworks.monitoring.ResidualControlChart": ["outlier"],
    "patworks.multiway.MLPCA": ["transformer"],
    "patworks.multiway.MultiwayPCA": ["transformer"],
    "patworks.multiway.NPLS": ["regressor", "transformer"],
    "patworks.multiway.PARAFAC": ["transformer"],
    "patworks.multiway.Tucker": ["transformer"],
    "patworks.outliers.OneClassSVM": ["outlier"],
    "patworks.preprocessing.BlockScaler": ["transformer"],
    "patworks.preprocessing.CenteredVectorNormalizer": ["transformer"],
    "patworks.preprocessing.FeatureModeScaler": ["transformer"],
    "patworks.preprocessing.FittedImputer": ["transformer"],
    "patworks.preprocessing.GLSW": ["transformer"],
    "patworks.preprocessing.GroupCenter": ["transformer"],
    "patworks.preprocessing.HampelFilter": ["transformer"],
    "patworks.preprocessing.MeanCenter": ["transformer"],
    "patworks.preprocessing.MinMaxScaler": ["transformer"],
    "patworks.preprocessing.PQN": ["transformer"],
    "patworks.preprocessing.PoissonScaler": ["transformer"],
    "patworks.preprocessing.SIMCADerivative": ["transformer"],
    "patworks.preprocessing.SpectralBandFeatures": ["transformer"],
    "patworks.preprocessing.StandardScaler": ["transformer"],
    "patworks.preprocessing.SubsetSNV": ["transformer"],
    "patworks.preprocessing.VSN": ["transformer"],
    "patworks.preprocessing.VastScaler": ["transformer"],
    "patworks.regression.BiasCorrectedRegressor": ["regressor"],
    "patworks.regression.CLS": ["regressor"],
    "patworks.regression.CNN1D": ["regressor"],
    "patworks.regression.ConsistencyRegressor": ["regressor"],
    "patworks.regression.DomainInvariantPLS": ["regressor"],
    "patworks.regression.GaussianProcess": ["regressor"],
    "patworks.regression.GradientBoosting": ["regressor"],
    "patworks.regression.HuberPLS": ["regressor", "transformer"],
    "patworks.regression.KNN": ["regressor"],
    "patworks.regression.KernelPLS": ["regressor"],
    "patworks.regression.LSSVM": ["regressor"],
    "patworks.regression.LocallyWeightedPLS": ["regressor"],
    "patworks.regression.MLP": ["regressor"],
    "patworks.regression.MLR": ["regressor"],
    "patworks.regression.MultiBlockRegressor": ["regressor"],
    "patworks.regression.PCR": ["regressor", "transformer"],
    "patworks.regression.PairedBarlowRegressor": ["regressor"],
    "patworks.regression.PredictionEnsemble": ["regressor"],
    "patworks.regression.PredictorEnvelope": ["regressor"],
    "patworks.regression.RandomForest": ["regressor"],
    "patworks.regression.RobustPLS": ["regressor", "transformer"],
    "patworks.regression.SBC": ["regressor"],
    "patworks.regression.SPORT": ["regressor"],
    "patworks.regression.SVR": ["regressor"],
    "patworks.regression.SplitConformalRegressor": ["regressor"],
}
COMPANIONS = sorted(NATIVE_COMPANION_TYPES)


def native_companion_records():
    """Keep source-parity discovery separate from PATworks-native additions."""
    return [{"name": name.rsplit(".", 1)[-1], "matlab": name,
             "types": NATIVE_COMPANION_TYPES[name],
             "requiredProducts": (["Statistics and Machine Learning Toolbox"]
                                  if name == "patworks.compose.MatlabEstimator" else []),
             "discoveryScope": "native-companion"}
            for name in COMPANIONS]


def executable_text(source):
    """Blank comments/literals while preserving character and line offsets.

    The lexer handles percent comments, standalone percent-brace blocks,
    ellipsis continuation comments, single/double quoted strings and escaped
    quotes. Adjacent identifier/bracket/dot quotes remain transpose operators.
    It is a small source scanner, not a complete MATLAB parser.
    """
    output = ["\n" if char == "\n" else " " for char in source]
    index = 0
    state = "code"
    while index < len(source):
        char = source[index]
        if state == "block":
            line_start = source.rfind("\n", 0, index)+1
            line_end = source.find("\n", index)
            line_end = len(source) if line_end == -1 else line_end
            if char == "%" and source[line_start:line_end].strip() == "%}":
                index = line_end
                state = "code"
            else:
                index += 1
            continue
        if state in {"single", "double"}:
            quote = "'" if state == "single" else '"'
            if char == quote:
                if index+1 < len(source) and source[index+1] == quote:
                    index += 2
                    continue
                state = "code"
            index += 1
            continue
        if char == "%":
            line_start = source.rfind("\n", 0, index)+1
            line_end = source.find("\n", index)
            line_end = len(source) if line_end == -1 else line_end
            state = "block" if source[line_start:line_end].strip() == "%{" else "code"
            index = line_end
            continue
        if source.startswith("...", index):
            line_end = source.find("\n", index)
            index = len(source) if line_end == -1 else line_end
            continue
        if char == '"':
            state = "double"
            index += 1
            continue
        if char == "'":
            previous = source[index-1] if index else ""
            transpose = bool(previous) and (previous.isalnum() or previous in "_)]}.")
            if not transpose:
                state = "single"
                index += 1
                continue
        output[index] = char
        index += 1
    return "".join(output)


def native_class_files():
    classes = {}
    for path in (ROOT / "+patworks").rglob("*.m"):
        source = path.read_text(encoding="utf-8-sig")
        definition = CLASSDEF.search(executable_text(source))
        if not definition or definition["name"] != path.stem:
            continue
        packages = [part[1:] for part in path.relative_to(ROOT).parts[:-1] if part.startswith("+")]
        name = ".".join(packages+[path.stem])
        classes[name] = path.relative_to(ROOT).as_posix()
    return classes


def calls_in_file(path, classes):
    source = path.read_text(encoding="utf-8-sig")
    code = executable_text(source)
    newlines = [index for index, char in enumerate(source) if char == "\n"]
    calls = []
    for match in CALL.finditer(code):
        name = match["name"]
        if name not in classes:
            continue
        line_index = bisect.bisect_right(newlines, match.start())
        previous = newlines[line_index-1] if line_index else -1
        calls.append({"matlab": name, "demo": path.stem,
                      "file": path.relative_to(ROOT).as_posix(),
                      "line": line_index+1, "column": match.start()-previous})
    return calls


def runtime_reports(paths):
    reports, records = [], []
    for path in paths:
        relative = path.relative_to(ROOT).as_posix() if path.is_relative_to(ROOT) else str(path)
        try:
            payload = json.loads(path.read_text(encoding="utf-8-sig"))
        except (OSError, json.JSONDecodeError) as problem:
            reports.append({"file": relative, "readError": str(problem)})
            continue
        entries = payload.get("Results", [])
        if isinstance(entries, dict):
            entries = [entries]
        reports.append({"file": relative, "release": payload.get("Release"),
                        "demoCount": payload.get("DemoCount"), "passed": payload.get("Passed"),
                        "skipped": payload.get("Skipped"), "failed": payload.get("Failed"),
                        "lastModifiedUtc": dt.datetime.fromtimestamp(path.stat().st_mtime, dt.timezone.utc).isoformat()})
        for entry in entries:
            records.append({"demo": entry.get("Name"), "status": entry.get("Status"),
                            "report": relative, "seconds": entry.get("Seconds"),
                            "figureFiles": entry.get("FigureFiles", []),
                            "note": entry.get("Note", "")})
    return reports, records


def self_check():
    source = '''% patworks.fake.HelpOnly()
    %{ 
    patworks.fake.BlockOnly()
    %}
    message = "patworks.fake.StringOnly()";
    other = 'patworks.fake.CharOnly()';
    escaped = 'it''s patworks.fake.EscapedOnly()';
    actual = patworks.preprocessing.SNV(); % patworks.fake.Tail()
    transformed = actual.transform(X.');
    continued = patworks.preprocessing.ParetoScaler ... ignored patworks.fake.Ellipsis()
        (P=0.5);
    '''
    names = [match["name"] for match in CALL.finditer(executable_text(source))]
    assert names == ["patworks.preprocessing.SNV", "patworks.preprocessing.ParetoScaler"], names


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts" / "demo_method_coverage.json")
    parser.add_argument("--runtime-report", type=Path, action="append", default=[],
                        help="Link an existing runDemos report; default discovers artifacts/**/demo_report.json")
    args = parser.parse_args()
    destination = args.output.resolve()
    if not destination.is_relative_to((ROOT / "artifacts").resolve()) or destination.suffix != ".json":
        parser.error("--output must name a JSON file inside artifacts")
    self_check()
    catalog = json.loads(CATALOG.read_text(encoding="utf-8-sig"))
    estimators = catalog["estimators"]
    if len(estimators) != 53 or len({entry["matlab"] for entry in estimators}) != 53:
        raise RuntimeError("Expected the pinned catalog of 53 unique canonical source estimators")
    classes = native_class_files()
    demos = sorted((ROOT / "examples").glob("demo*.m"))
    calls = [call for path in demos for call in calls_in_file(path, classes)]
    paths = [path.resolve() for path in args.runtime_report] or sorted((ROOT / "artifacts").rglob("demo_report.json"))
    reports, runtime = runtime_reports(paths)

    def coverage(name):
        occurrences = [call for call in calls if call["matlab"] == name]
        names = sorted({entry["demo"] for entry in occurrences})
        evidence = [entry for entry in runtime if entry["demo"] in names]
        return {"name": name.rsplit(".", 1)[-1], "matlab": name,
                "implementationFile": classes.get(name), "covered": bool(occurrences),
                "constructorCallCount": len(occurrences),
                "files": sorted({entry["file"] for entry in occurrences}),
                "demos": names, "constructorCalls": occurrences,
                "demoRuntimeEvidence": evidence,
                "hasPassedDemoRuntimeEvidence": any(entry["status"] == "passed" for entry in evidence)}

    canonical = [coverage(entry["matlab"]) for entry in estimators]
    missing = [entry["matlab"] for entry in canonical if not entry["covered"]]
    companion_coverage = [coverage(name) for name in COMPANIONS]
    canonical_names = {entry["matlab"] for entry in estimators}
    other_names = sorted({call["matlab"] for call in calls}-canonical_names-set(COMPANIONS))
    for entry in companion_coverage:
        entry.update(next(record for record in native_companion_records() if record["matlab"] == entry["matlab"]))
    report = {
        "schemaVersion": 1, "sourceCommit": catalog["sourceCommit"],
        "generatedUtc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "method": "Static literal qualified constructor calls in executable examples/demo*.m source; comments and strings excluded.",
        "limitations": [
            "Coverage means a constructor call appears in executable source, not that its branch, fit, transform, or all options executed.",
            "Runtime evidence is linked at demo-function level and retains passed/skipped/failed statuses; it is not per-method instrumentation or numerical parity proof.",
            "Existing runtime reports may predate the scanned source; no source-hash freshness binding is inferred.",
            "Dynamic str2func/feval construction, constructor handles, and MATLAB constructor syntax without parentheses are intentionally not counted.",
            "The lightweight lexer is not a full MATLAB parser; source line locations are preserved for review.",
            "Native companions, including native VSN and tensor/robust models, are reported separately from the 53 canonical source estimators.",
        ],
        "summary": {"demoFileCount": len(demos), "canonicalEstimatorCount": len(canonical),
                    "coveredCanonicalEstimatorCount": len(canonical)-len(missing),
                    "missingCanonicalEstimatorCount": len(missing),
                    "canonicalEstimatorsWithPassedDemoRuntimeEvidence": sum(entry["hasPassedDemoRuntimeEvidence"] for entry in canonical),
                    "nativeCompanionCount": len(companion_coverage),
                    "coveredNativeCompanionCount": sum(entry["covered"] for entry in companion_coverage)},
        "canonicalEstimators": canonical, "missingCanonicalEstimators": missing,
        "nativeCompanions": companion_coverage,
        "otherNativeClassCoverage": [coverage(name) for name in other_names],
        "demos": [{"name": path.stem, "file": path.relative_to(ROOT).as_posix(),
                   "constructors": sorted({call["matlab"] for call in calls if call["demo"] == path.stem})}
                  for path in demos],
        "runtimeReports": reports,
    }
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8")
    print(f"Static coverage: {len(canonical)-len(missing)}/53 canonical estimators across {len(demos)} demos.")
    print(f"Missing: {', '.join(missing) if missing else 'none'}")
    print(f"Passed demo-level runtime evidence: {report['summary']['canonicalEstimatorsWithPassedDemoRuntimeEvidence']}/53 canonical estimators.")
    print(destination)


if __name__ == "__main__":
    main()

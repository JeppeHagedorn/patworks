"""Inventory the pinned public Python API and its current MATLAB evidence.

This is a coverage inventory, not a completion verifier. File presence and a
few numerical fixtures do not prove complete option or workflow parity.

Historical: it needs the upstream checkout under upstream/, which is not in the
repository. reference_discovery.py still imports PYTHON_SYMBOL_MAP from here.
"""
from __future__ import annotations

import ast
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "upstream" / "chemotools" / "chemotools"
TARGET = ROOT / "+patworks"
FUNCTION_NAMES = {
    "load_coffee": "loadCoffee",
    "load_fermentation_train": "loadFermentationTrain",
    "load_fermentation_test": "loadFermentationTest",
    "all_estimators": "allEstimators",
    "all_displays": "allDisplays",
    "all_functions": "allFunctions",
    "is_displayable": "isDisplayable",
    "setup_figure": "setupFigure",
    "get_colors_from_labels": "getColorsFromLabels",
    "add_confidence_ellipse": "addConfidenceEllipse",
    "annotate_points": "annotatePoints",
    "calculate_ylim_for_xlim": "calculateYLimForXLim",
    "check_metadata_function": "checkMetadataFunction",
    "add_offset": "addOffset",
    "divide_by_reference": "divideByReference",
    "scale_by_factor": "scaleByFactor",
    "subtract_reference": "subtractReference",
}
PYTHON_SYMBOL_MAP = {
    ("baseline", "AirPls"): ("preprocessing", "AirPLS"),
    ("baseline", "ArPls"): ("preprocessing", "ArPLS"),
    ("baseline", "AsLs"): ("preprocessing", "AsLS"),
    ("baseline", "ConstantBaselineCorrection"): ("preprocessing", "ConstantBaseline"),
    ("baseline", "CubicSplineCorrection"): ("preprocessing", "SplineBaseline"),
    ("baseline", "LinearCorrection"): ("preprocessing", "LinearBaseline"),
    ("baseline", "NonNegative"): ("preprocessing", "NonNegativeClip"),
    ("baseline", "PolynomialCorrection"): ("preprocessing", "PolynomialBaseline"),
    ("baseline", "RubberbandCorrection"): ("preprocessing", "RubberbandBaseline"),
    ("baseline", "SubtractReference"): ("preprocessing", "ReferenceBaseline"),
    ("scatter", "ExtendedMultiplicativeScatterCorrection"): ("preprocessing", "EMSC"),
    ("scatter", "MultiplicativeScatterCorrection"): ("preprocessing", "MSC"),
    ("scatter", "RobustNormalVariate"): ("preprocessing", "RNV"),
    ("scatter", "StandardNormalVariate"): ("preprocessing", "SNV"),
    ("scatter", "SubsetStandardNormalVariate"): ("preprocessing", "SubsetSNV"),
    ("scatter", "VariableSortingNormalization"): ("preprocessing", "VSN"),
    ("smooth", "MeanFilter"): ("preprocessing", "MeanFilter"),
    ("smooth", "MedianFilter"): ("preprocessing", "MedianFilter"),
    ("smooth", "ModifiedSincFilter"): ("preprocessing", "ModifiedSincFilter"),
    ("smooth", "SavitzkyGolayFilter"): ("preprocessing", "SavGol"),
    ("smooth", "WhittakerSmooth"): ("preprocessing", "WhittakerFilter"),
    ("derivative", "NorrisWilliams"): ("preprocessing", "NorrisWilliamsDerivative"),
    ("derivative", "SavitzkyGolay"): ("preprocessing", "SavGol"),
    ("scale", "BandScaler"): ("preprocessing", "BandNormalizer"),
    ("scale", "MinMaxScaler"): ("preprocessing", "RangeNormalizer"),
    ("scale", "NormScaler"): ("preprocessing", "VectorNormalizer"),
    ("scale", "ParetoScaler"): ("preprocessing", "ParetoScaler"),
    ("scale", "PointScaler"): ("preprocessing", "PeakNormalizer"),
    ("scale", "StandardScaler"): ("preprocessing", "StandardScaler"),
    ("physics", "IntensityConversion"): ("preprocessing", "IntensityConverter"),
    ("feature_selection", "IndexSelector"): ("preprocessing", "IndexSelector"),
    ("feature_selection", "RangeCut"): ("preprocessing", "RangeSelector"),
    ("feature_selection", "SRSelector"): ("featureSelection", "SRSelector"),
    ("feature_selection", "VIPSelector"): ("featureSelection", "VIPSelector"),
    ("projection", "DirectOrthogonalization"): ("preprocessing", "DirectOrthogonalization"),
    ("projection", "ExternalParameterOrthogonalization"): ("preprocessing", "EPO"),
    ("projection", "OrthogonalPLS"): ("preprocessing", "OPLSFilter"),
    ("projection", "OrthogonalSignalCorrection"): ("preprocessing", "OSC"),
    ("regression", "PLSRegression"): ("regression", "PLS"),
    ("models", "PLSRegression"): ("regression", "PLS"),
    ("cross_decomposition", "PLSRegression"): ("regression", "PLS"),
    ("models", "OrthogonalPLS"): ("preprocessing", "OPLSFilter"),
    ("cross_decomposition", "OrthogonalPLS"): ("preprocessing", "OPLSFilter"),
    ("inspector", "PLSRegressionInspector"): ("inspector", "PLSInspector"),
}
FEATURE_NAME_TARGETS = {
    "snv": "patworks.preprocessing.SNV",
    "pareto": "patworks.preprocessing.ParetoScaler",
    "standard": "patworks.preprocessing.StandardScaler",
    "linear": "patworks.preprocessing.LinearBaseline",
    "pds": "patworks.adaptation.PiecewiseDirectStandardization",
    "pca": "patworks.decomposition.PCA",
    "pls": "patworks.regression.PLS",
    "plsda": "patworks.classification.PLSDA",
    "interpolator": "patworks.adaptation.XAxisInterpolator",
    "pipeline_pca": "patworks.Pipeline",
    "pipeline_pls": "patworks.Pipeline",
}


def exports(init_file: Path) -> list[str]:
    module = ast.parse(init_file.read_text(encoding="utf-8-sig"))
    for node in module.body:
        if isinstance(node, (ast.Assign, ast.AnnAssign)):
            names = node.targets if isinstance(node, ast.Assign) else [node.target]
            if any(isinstance(name, ast.Name) and name.id == "__all__" for name in names):
                return ast.literal_eval(node.value)
    return []


def main() -> None:
    fixture_file = ROOT / "tests" / "fixtures" / "upstream_reference.json"
    fixture = json.loads(fixture_file.read_text(encoding="utf-8"))
    numerical_cases: dict[str, list[str]] = {}
    for case in fixture["cases"]:
        numerical_cases.setdefault(case["matlabClass"], []).append(case["name"])
        if case["matlabClass"] == "patworks.adaptation.MetadataFunctionTransformer":
            function_name = case["options"].get("Func", "")
            mapped_fn = FUNCTION_NAMES.get(function_name, function_name)
            if mapped_fn in {"subtractReference", "divideByReference", "scaleByFactor", "addOffset"}:
                target = f"patworks.adaptation.{mapped_fn}"
                numerical_cases.setdefault(target, []).append(case["name"])
    # Dedicated reference payloads rebuild fitted models and graphics classes.
    # Their presence is reference evidence, never a claim that tests passed.
    dedicated = {
        "models_reference.json": lambda case: "patworks.regression.PLS" if case["kind"] == "regression" else "patworks.classification.PLSDA",
        "model_selection_reference.json": lambda case: "patworks.featureSelection." + case["selector"],
        "outliers_reference.json": lambda case: "patworks.outliers." + case["detectorKind"],
        "plotting_reference.json": lambda case: "patworks.plotting." + case["className"],
        "plotting_diagnostics_reference.json": lambda case: "patworks.plotting." + case.get("className", case.get("class", "")),
        "augmentation_reference.json": lambda case: case.get("matlabClass", "patworks.augmentation." + case.get("kind", "")),
        "inspectors_reference.json": lambda case: "patworks.inspector.PCAInspector" if case["kind"] == "pca" else "patworks.inspector.PLSInspector",
        "preprocessing_inspector_reference.json": lambda case: "patworks.inspector.PreprocessingInspector",
        "metadata_validation_reference.json": lambda case: "patworks.adaptation.checkMetadataFunction",
        "feature_names_reference.json": lambda case: FEATURE_NAME_TARGETS[case["name"]],
    }
    for filename, get_target in dedicated.items():
        path = ROOT / "tests" / "fixtures" / filename
        if not path.is_file():
            continue
        payload = json.loads(path.read_text(encoding="utf-8"))
        if payload.get("metadata", {}).get("sourceCommit") != fixture["metadata"]["sourceCommit"]:
            continue
        for case in payload.get("cases", []):
            target = get_target(case)
            numerical_cases.setdefault(target, []).append(f"{filename}:{case['name']}")
    symbols = []
    for init_file in sorted(SOURCE.glob("*/__init__.py")):
        package = init_file.parent.name
        for name in exports(init_file):
            if package == "adaptation" and name == "functions":
                continue
            alias = package in {"models", "cross_decomposition"}
            canonical_package, target_name = PYTHON_SYMBOL_MAP.get(
                (package, name),
                (package, FUNCTION_NAMES.get(name, name)),
            )
            member = ""
            if name in {"DATASET_COLORS", "DATASET_MARKERS"}:
                target_name = "Style"
                member = ".DatasetColors" if name.endswith("COLORS") else ".DatasetMarkers"
            matlab_name = f"patworks.{canonical_package}.{target_name}{member}"
            implementation = TARGET / f"+{canonical_package}" / f"{target_name}.m"
            symbols.append({
                "python": f"chemotools.{package}.{name}",
                "matlab": matlab_name,
                "implementationFile": implementation.relative_to(ROOT).as_posix(),
                "implementationPresent": implementation.is_file(),
                "numericalFixtureCases": numerical_cases.get(matlab_name, []),
                "deprecatedPythonAlias": alias,
                "completionProven": False,
            })
    functions_file = SOURCE / "adaptation" / "functions.py"
    for node in ast.parse(functions_file.read_text(encoding="utf-8-sig")).body:
        if isinstance(node, ast.FunctionDef) and not node.name.startswith("_"):
            target_name = FUNCTION_NAMES.get(node.name, node.name)
            implementation = TARGET / "+adaptation" / f"{target_name}.m"
            matlab_name = f"patworks.adaptation.{target_name}"
            symbols.append({
                "python": f"chemotools.adaptation.functions.{node.name}",
                "matlab": matlab_name,
                "implementationFile": implementation.relative_to(ROOT).as_posix(),
                "implementationPresent": implementation.is_file(),
                "numericalFixtureCases": numerical_cases.get(matlab_name, []),
                "deprecatedPythonAlias": False,
                "completionProven": False,
            })
    # Public helper documented in adaptation.validation without an __all__.
    implementation = TARGET / "+adaptation" / "checkMetadataFunction.m"
    symbols.append({
        "python": "chemotools.adaptation.validation.check_metadata_function",
        "matlab": "patworks.adaptation.checkMetadataFunction",
        "implementationFile": implementation.relative_to(ROOT).as_posix(),
        "implementationPresent": implementation.is_file(),
        "numericalFixtureCases": numerical_cases.get("patworks.adaptation.checkMetadataFunction", []),
        "deprecatedPythonAlias": False,
        "completionProven": False,
    })
    canonical = [symbol for symbol in symbols if not symbol["deprecatedPythonAlias"]]
    report = {
        "sourceCommit": fixture["metadata"]["sourceCommit"],
        "scope": "Public package __all__ exports, adaptation.functions public functions, and adaptation.validation.check_metadata_function",
        "warning": "This automated inventory does not infer complete equivalence from file or fixture counts. completionProven is not computed by this tool; consult the separate contract audit and runtime validation scope.",
        "canonicalPublicSymbolCount": len(canonical),
        "implementationFilesPresent": sum(symbol["implementationPresent"] for symbol in canonical),
        "symbols": symbols,
    }
    validation_path = ROOT / "artifacts" / "validation.json"
    if validation_path.is_file():
        validation = json.loads(validation_path.read_text(encoding="utf-8"))
        report["historicalRuntimeValidation"] = {
            key: validation[key]
            for key in ("release", "testFileCount", "testCount", "passed", "failed", "incomplete")
            if key in validation
        }
        report["historicalRuntimeValidation"]["sourceReport"] = "artifacts/validation.json"
    discovery_path = ROOT / "tests" / "fixtures" / "discovery_reference.json"
    if discovery_path.is_file():
        discovery = json.loads(discovery_path.read_text(encoding="utf-8"))
        report["discoveryAdapterDifferences"] = discovery["adapterDifferences"]
        report["sourceDiscoveredFunctionsNotExposedAsPublicNativeCallables"] = [
            entry for entry in discovery["sourceFunctions"] if entry["nativePublicCallable"] is None
        ]
        report["sourceDiscoveredFunctionCount"] = len(discovery["sourceFunctions"])
        report["nativeDiscoveredPublicFunctionCount"] = len(discovery["functions"])
    destination = ROOT / "docs" / "history" / "API_STATUS.json"
    destination.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"{report['implementationFilesPresent']}/{len(canonical)} canonical public symbols have implementation files; consult the contract audit and runtime evidence for validated scope.")
    print(destination)


if __name__ == "__main__":
    main()

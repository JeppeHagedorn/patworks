"""Build a complete Learn course pack from verified local MATLAB evidence.

This tool never runs MATLAB. --check-only verifies without creating output.
The new live documents must be clean; their separately executed
copies and all licensed dataset outputs remain in local artifacts only.
Existing release files and an existing course-pack destination are immutable.
"""
from __future__ import annotations

import argparse
import base64
import binascii
from datetime import datetime, timezone
import hashlib
import html
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import struct
import tempfile
from urllib.parse import unquote
from xml.etree import ElementTree as ET
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
ARCHIVE_ROOT = "PATworks_Learn_15_2026-11-14"
DEFAULT_OUTPUT = "release/learn/" + ARCHIVE_ROOT + ".zip"
NEW_SHEETS = frozenset({
    "beerPreprocessing", "beerPLSCalibration", "beerInnerRelations",
    "beerInfluenceDiagnostics", "beerIntervalSelection", "beerSelectionStability",
    "beerPredictionIntervals",
    "cornCalibrationTransfer", "cornGLSWFiltering", "cornMultiblockFusion",
    "fluorescenceMultiwayModels", "cornDeploymentMonitoring", "experimentalDesignPlanning"})
OLD_SHEETS = frozenset({"exploreDatasets", "glucoseMonitoring", "coffeeClassification"})
NEW_COUNT = len(NEW_SHEETS)
TOTAL_COUNT = NEW_COUNT + len(OLD_SHEETS)
DEMO_NAMES = frozenset({
    "demoInnerRelations", "demoSelectionExpansion", "demoUncertaintyFusion",
    "demoModelExpansion", "demoMultiBlockExpansion", "demoHandoffExpansion",
    "demoInfluenceExplorer", "demoSpectralExplainability", "demoExperimentalDesign",
    "demoFutureBatchMonitoring", "demoSelectionStability", "demoMultiwayModels",
    "demoParallelWorkflows"})
NATIVE_RESOURCES = frozenset({
    "+patworks/+utils/+internal/discovery.json",
    "+patworks/+plotting/+internal/colormaps.json",
    *["+patworks/+datasets/data/" + name + ".csv" for name in (
        "coffee_labels", "coffee_spectra", "train_hplc", "train_spectra",
        "fermentation_hplc", "fermentation_spectra")]})
SKILL_CORE_FILES = frozenset({"skills/patworks-matlab/" + name for name in (
    "SKILL.md", "scripts/patworksRecipe.m")})
ROOT_FILES = frozenset({"README.md", "SKILLS.md", "LICENSE", "functionSignatures.json", "demos.xml"})
REQUIRED_ROOT_FILES = ROOT_FILES - {"demos.xml", "functionSignatures.json"}
SEALED_INSTALLER = "release/0.6.0/Chemotools_MATLAB_0.6.0.mltbx"
SEALED_INSTALLER_SHA = "c5e480a57790c33e410716e9b44a28c9d7baa692d92f1972194c693ce6ab3ad9"
DENIED_PARTS = frozenset({".git", ".venv", "__pycache__", "upstream", "tests", "tools",
                          "artifacts", "release", "executed", "node_modules"})
EVIDENCE_FILES = (
    "docs/LEARN_CURRICULUM.json", "artifacts/learn_extended/package_manifest.json",
    "artifacts/learn_extended/report.json", "artifacts/ci/R2024b_learn_full/summary.json",
    "artifacts/ci/R2024b_learn_full/tests.xml", "artifacts/ci/R2024b_learn_full/source_hashes.json",
    "artifacts/ci/R2024b_learn_full/discovery.json", SEALED_INSTALLER)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def course_configuration(*, revision=None, ci_profile=None):
    if revision is not None:
        require(isinstance(revision,str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]{0,63}",revision),
                "Revision must be a simple filename suffix")
    if ci_profile is None:
        ci_profile="R2024b_learn_full" if revision is None else f"R2024b_learn_{revision}_full"
    require(isinstance(ci_profile,str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,95}",ci_profile),
            "CI profile must be a simple folder name")
    archive_root=ARCHIVE_ROOT if revision is None else ARCHIVE_ROOT+"_"+revision
    evidence_files=tuple(name.replace("artifacts/ci/R2024b_learn_full/",f"artifacts/ci/{ci_profile}/")
                         for name in EVIDENCE_FILES)
    return dict(ArchiveRoot=archive_root,Output="release/learn/"+archive_root+".zip",
                CIProfile=ci_profile,EvidenceFiles=evidence_files,Revision=revision,
                RequireLiveBeforeSource=revision is not None)


def sha_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha_file(path):
    return sha_bytes(Path(path).read_bytes())


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def safe_member(value):
    require(isinstance(value, str) and value and value == value.strip(), "Invalid relative file name")
    name = value.replace("\\", "/")
    require(not name.startswith("/") and not re.search(r"[:\x00-\x1f]", name), "Absolute, drive or control-character path")
    parts = name.split("/")
    require(all(part not in ("", ".", "..") and part == part.rstrip(" .") for part in parts),
            "Unsafe relative path segment")
    require(not any(re.fullmatch(r"(?i)(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\..*)?", p) for p in parts),
            "Reserved Windows file name")
    return PurePosixPath(name).as_posix()


def workspace_file(root, name):
    name = safe_member(name)
    root = Path(root).resolve(strict=True)
    path = (root / name).resolve(strict=True)
    require(path.is_relative_to(root) and path.is_file(), "File escapes the workspace or is not a file: " + name)
    return path


def allowed_payload(value):
    name = safe_member(value)
    path = PurePosixPath(name)
    require(not any(part.casefold() in DENIED_PARTS for part in path.parts), "Development or execution material in payload")
    suffix = path.suffix.lower()
    top = path.parts[0]
    if top == "+patworks":
        allowed = suffix == ".m" or name in NATIVE_RESOURCES
    elif top == "examples":
        allowed = suffix == ".m" or path.name == "README.md" or name in {
            "examples/learn/" + sheet + ".mlx" for sheet in OLD_SHEETS | NEW_SHEETS}
    elif top == "docs":
        allowed = suffix in {".md", ".json"}
    elif top == "third_party":
        allowed = suffix in {".md", ".txt"}
    elif top == "skills":
        allowed = name in SKILL_CORE_FILES or name.startswith("skills/patworks-matlab/references/") and suffix == ".md"
    else:
        allowed = name in ROOT_FILES
    require(allowed, "File is outside the independent runtime allowlist: " + name)
    return name


def privacy_check(value, label="portable content"):
    text = value.decode("utf-8", errors="ignore") if isinstance(value, bytes) else str(value)
    for _ in range(4):
        text = html.unescape(unquote(text))
        text = re.sub(r"\\u([0-9a-fA-F]{4})", lambda m: chr(int(m[1], 16)), text)
        text = text.replace("\\\\", "\\").replace("\\/", "/")
    normalized = text.replace("\\", "/")
    private = re.search(r"(?i)(?:[a-z]:/+Users/+|(?<![a-z0-9:])/(?:Users|home)/[^/\s\"']+|OneDrive - [^/\\]+)", normalized)
    require(private is None, "Private workstation path found in " + label)


def xml_tree(data, label):
    require(b"<!DOCTYPE" not in data.upper() and b"<!ENTITY" not in data.upper(), "Unsafe XML declaration in " + label)
    return ET.fromstring(data)


def png_dimensions(uri):
    require(isinstance(uri, str) and uri.startswith("data:image/png;base64,"), "Inline figure is not a PNG data URI")
    try:
        raw = base64.b64decode(re.sub(r"\s+", "", uri.split(",", 1)[1]), validate=True)
    except (binascii.Error, ValueError) as error:
        raise ValueError("Inline PNG has invalid base64 data") from error
    require(len(raw) >= 33 and raw[:8] == b"\x89PNG\r\n\x1a\n", "Inline PNG signature/header is invalid")
    require(struct.unpack(">I", raw[8:12])[0] == 13 and raw[12:16] == b"IHDR", "Inline PNG lacks its first IHDR chunk")
    require(struct.unpack(">I", raw[29:33])[0] == binascii.crc32(raw[12:29]) & 0xffffffff,
            "Inline PNG IHDR checksum is invalid")
    width, height = struct.unpack(">II", raw[16:24])
    require(width > 0 and height > 0, "Inline PNG dimensions must be positive")
    return width, height


def check_mlx(path, *, require_clean, check_private=True, minimum_figure_width=None):
    try:
        with ZipFile(path) as archive:
            names = []
            kinds = []
            figure_uris = []
            total = 0
            for info in archive.infolist():
                if info.is_dir():
                    safe_member(info.filename.rstrip("/"))
                    continue
                name = safe_member(info.filename)
                require(not info.flag_bits & 1, "Encrypted MLX member")
                names.append(name)
                total += info.file_size
                require(total <= 256 * 1024 * 1024, "MLX exceeds the inspection size bound")
                if PurePosixPath(name).suffix.lower() in {".xml", ".json"}:
                    data = archive.read(info)
                    if check_private:
                        privacy_check(data, "MLX " + name)
                    if name == "matlab/output.xml":
                        output = xml_tree(data, name)
                        kinds = [node.text or "" for node in output.iter() if node.tag.rsplit("}", 1)[-1] == "type"]
                        figure_uris = [node.text or "" for node in output.iter() if node.tag.rsplit("}", 1)[-1] == "figureUri"]
            require(names and len(names) == len({name.casefold() for name in names}), "MLX has duplicate file members")
            require("matlab/document.xml" in names, "MLX lacks a document")
            require("error" not in kinds, "MLX contains saved execution errors")
            if require_clean:
                require(not kinds and not figure_uris, "New distributed MLX must be clean of execution output")
                require(not any(name.startswith("matlab/figures/") or name.startswith("matlab/figure_") for name in names),
                        "Clean MLX contains execution figure assets")
            minimum_width = None
            if minimum_figure_width is not None:
                require(figure_uris and len(figure_uris) == kinds.count("figure"), "Inline PNG count differs from saved figures")
                dimensions = [png_dimensions(uri) for uri in figure_uris]
                minimum_width = min(width for width, _ in dimensions)
                require(minimum_width >= minimum_figure_width,
                        "Actual saved inline PNG width is below the readable lesson minimum")
            return dict(Clean=not kinds, FigureCount=kinds.count("figure"), Members=len(names),
                        MinimumFigureWidth=minimum_width)
    except BadZipFile as error:
        raise ValueError("MLX is not a valid ZIP document") from error


def _listed_files(value, label):
    require(isinstance(value, list) and value, label + " needs a nonempty Files list")
    names = [safe_member(name) for name in value]
    require(len(names) == len({name.casefold() for name in names}), label + " contains duplicate paths")
    return names


def _expected_payload(root):
    files = set()
    for directory in ("+patworks", "examples", "docs", "third_party", "skills"):
        for path in (root / directory).rglob("*"):
            if not path.is_file():
                continue
            name = path.relative_to(root).as_posix()
            try:
                allowed_payload(name)
            except ValueError:
                continue
            files.add(name)
    files.update(name for name in ROOT_FILES if (root / name).is_file())
    return files


def _junit(path):
    document = xml_tree(path.read_bytes(), "JUnit")
    suites = [document] if document.tag == "testsuite" else list(document.iter("testsuite"))
    names = []
    classes = set()
    for suite in suites:
        cases = suite.findall("testcase")
        actual = {"failures":sum(case.find("failure") is not None for case in cases),
                  "errors":sum(case.find("error") is not None for case in cases),
                  "skipped":sum(case.find("skipped") is not None for case in cases)}
        require(int(suite.get("tests", "-1")) == len(cases), "JUnit test counters disagree")
        require(all(int(suite.get(key, "0")) == count == 0 for key, count in actual.items()),
                "JUnit contains failed, skipped or incomplete cases")
        for case in cases:
            classname, name = case.get("classname"), case.get("name")
            require(classname and name, "JUnit testcase lacks an identity")
            classes.add(classname)
            names.append(classname + "/" + name)
    require(names and len(names) == len(set(names)), "JUnit has duplicate or missing testcase identities")
    return dict(Tests=len(names), Classes=classes, Names=names)


def _strict_discovery(root, discovery, junit, tests):
    require(discovery.get("StrictDiscoveryPassed") is True, "Complete strict discovery did not pass")
    names = discovery["Names"]
    require(isinstance(names, list) and len(names) == len(set(names)) == discovery["Tests"] == junit["Tests"]
            and set(names) == set(junit["Names"]), "Complete discovery and JUnit testcase identities differ")
    files = []
    for value in discovery["Files"]:
        file = Path(value)
        file = file.resolve(strict=True) if file.is_absolute() else workspace_file(root, value)
        require(file.is_relative_to(root), "Discovery file escapes the workspace")
        files.append(file.relative_to(root).as_posix())
    current = {file.relative_to(root).as_posix() for file in (root / "tests").rglob("*Test.m")}
    require(len(files) == len(set(files)) == discovery["TestFiles"] == tests["Files"]
            and set(files) == current, "Complete current test-file discovery differs from its evidence")


def _approved_existing_sheets(root, installer_hash):
    require(installer_hash == SEALED_INSTALLER_SHA, "Approved sealed 0.6.0 installer hash differs")
    payload = {}
    with ZipFile(workspace_file(root, SEALED_INSTALLER)) as archive:
        for name in OLD_SHEETS:
            for relative in (f"examples/learn/source/{name}.m", f"examples/learn/{name}.mlx"):
                payload[relative] = archive.read("fsroot/" + relative)
    return payload


def _source_snapshot(root, records):
    require(isinstance(records, list) and records, "Full-suite source snapshot is empty")
    expected = {}
    for row in records:
        name = safe_member(row["File"])
        require(name.endswith(".m") and PurePosixPath(name).parts[0] in {"+patworks", "tests"},
                "Unexpected full-suite source snapshot file")
        require(name.casefold() not in {key.casefold() for key in expected}, "Duplicate source snapshot record")
        expected[name] = row["SHA256"].lower()
    actual = {path.relative_to(root).as_posix():sha_file(workspace_file(root, path.relative_to(root).as_posix()))
              for directory in ("+patworks", "tests") for path in (root / directory).rglob("*.m")}
    require(actual == expected, "Full-suite source snapshot differs from current runtime/tests")
    return len(actual)


def inspect_evidence(root=ROOT, *, revision=None, ci_profile=None):
    root = Path(root).resolve(strict=True)
    config=course_configuration(revision=revision,ci_profile=ci_profile)
    evidence_files=config["EvidenceFiles"]
    evidence_hashes = {name:sha_file(workspace_file(root, name)) for name in evidence_files}
    catalog = read_json(root / evidence_files[0])
    specs = catalog["Sheets"]
    require(catalog.get("NewSheetCount") == NEW_COUNT and catalog.get("MinimumMATLABRelease") == "R2024b"
            and set(catalog.get("ExistingSheets", [])) == OLD_SHEETS, "Curriculum identity differs")
    require(isinstance(specs, list) and len(specs) == NEW_COUNT and {row["Name"] for row in specs} == NEW_SHEETS,
            f"Curriculum must name exactly the {NEW_COUNT} new sheets")
    for spec in specs:
        name = spec["Name"]
        require(spec["Source"] == f"examples/learn/source/{name}.m" and spec["LiveScript"] == f"examples/learn/{name}.mlx",
                "Curriculum lesson paths differ from their declared names")
    manifest = read_json(root / evidence_files[1])
    files = sorted(_listed_files(manifest["Files"], "Payload manifest"))
    for name in files:
        allowed_payload(name)
    required = (set(REQUIRED_ROOT_FILES) | set(NATIVE_RESOURCES) | set(SKILL_CORE_FILES) |
                {f"examples/{name}.m" for name in DEMO_NAMES} |
                {f"examples/learn/{name}.mlx" for name in OLD_SHEETS | NEW_SHEETS} |
                {f"examples/learn/source/{name}.m" for name in OLD_SHEETS | NEW_SHEETS} |
                {"+patworks/setup.m", "+patworks/GettingStarted.m", "+patworks/Pipeline.m", "docs/LEARN_CURRICULUM.json"})
    require(required.issubset(files) and set(files) == _expected_payload(root),
            "Payload manifest is incomplete or differs from the complete allowed workspace")
    historical_payload = _approved_existing_sheets(root, evidence_hashes[SEALED_INSTALLER])
    workspace_hashes = {}
    hashes = {}
    for name in files:
        path = workspace_file(root, name)
        workspace_data = path.read_bytes()
        workspace_hashes[name] = sha_bytes(workspace_data)
        data = historical_payload.get(name, workspace_data)
        hashes[name] = sha_bytes(data)
        if path.suffix.lower() == ".mlx":
            check_mlx(io.BytesIO(data), require_clean=path.stem in NEW_SHEETS)
        else:
            privacy_check(data, name)
    report = read_json(root / evidence_files[2])
    records = report["Sheets"]
    require(report.get("Status") == "passed" and report.get("Passed") == NEW_COUNT and report.get("Failed") == 0,
            f"Learn report has not passed all {NEW_COUNT} sheets")
    require(len(records) == NEW_COUNT and {row["Name"] for row in records} == NEW_SHEETS,
            "Learn report has duplicate, missing or unexpected sheets")
    if config["RequireLiveBeforeSource"]:
        require(report.get("ExecutionOrder")=="live-before-source",
                "Revised course must verify live execution before source execution")
    by_name = {row["Name"]:row for row in records}
    public_sheets = []
    for spec in specs:
        name = spec["Name"]
        row = by_name[name]
        require(all(row.get(key) == spec.get(key) for key in ("Source", "LiveScript", "Title", "Dataset")),
                "Lesson report differs from the current curriculum")
        require(row.get("SourceStatus") == row.get("LiveStatus") == "passed" and not row.get("Error"),
                "Lesson source or executed copy did not pass")
        if config["RequireLiveBeforeSource"]:
            require(row.get("LiveBeforeSource") is True,
                    "Every revised live sheet must run before its source companion")
        for field, relative in (("SourceSHA256", spec["Source"]), ("LiveSHA256", spec["LiveScript"])):
            require(row.get(field, "").lower() == hashes[relative], "Lesson " + field + " hash is stale or changed")
        executed = f"artifacts/learn_extended/executed/{name}.mlx"
        require(row.get("ExecutedLiveScript") == executed, "Unexpected local executed-copy path")
        executed_file = workspace_file(root, executed)
        require(row.get("ExecutedSHA256", "").lower() == sha_file(executed_file), "Lesson executed-copy hash is stale")
        executed_info = check_mlx(executed_file, require_clean=False, check_private=False, minimum_figure_width=800)
        require(row.get("CleanFigureCount") == 0 and row.get("LiveFigureCount") == executed_info["FigureCount"]
                and 1 <= row.get("FigureCount", 0) <= 4 and row["LiveFigureCount"] >= row["FigureCount"],
                "Lesson clean/executed figure evidence disagrees")
        require(row.get("LiveMinimumFigureWidth") == executed_info["MinimumFigureWidth"],
                "Reported live minimum figure width differs from actual PNG headers")
        evidence_hashes[executed] = sha_file(executed_file)
        public_sheets.append({"Name":name, "Title":spec["Title"], "Dataset":spec["Dataset"],
                              "Source":spec["Source"], "LiveScript":spec["LiveScript"],
                              "SourceSHA256":hashes[spec["Source"]], "LiveSHA256":hashes[spec["LiveScript"]],
                              "SourceAndExecutedLiveVerified":True, "DistributedLiveIsClean":True,
                              "SourceFigures":row["FigureCount"], "SavedLiveSnapshots":row["LiveFigureCount"],
                              "LiveMinimumFigureWidth":executed_info["MinimumFigureWidth"]})
        if config["RequireLiveBeforeSource"]:
            public_sheets[-1]["LiveBeforeSource"]=True
    summary = read_json(root / evidence_files[3])
    tests = summary["Tests"]
    require(summary.get("Status") == "passed" and summary.get("Profile") == config["CIProfile"]
            and summary.get("Release", "").lstrip("R") == "2024b"
            and tests.get("Failed") == tests.get("Incomplete") == 0,
            "Full suite is not passed without incomplete cases")
    require(summary.get("Analysis", {}).get("Errors") == 0, "Full-suite analysis has errors")
    junit = _junit(workspace_file(root, evidence_files[4]))
    require(junit["Tests"] == tests.get("Discovered") == tests.get("ExecutedResults") == tests.get("Passed"),
            "Full-suite summary and JUnit test counts disagree")
    require(tests.get("Files") == len(junit["Classes"]), "Full-suite JUnit class count disagrees")
    _strict_discovery(root, read_json(root / evidence_files[6]), junit, tests)
    source_count = _source_snapshot(root, read_json(root / evidence_files[5])["Files"])
    validation = dict(SchemaVersion=1, Package=config["ArchiveRoot"], NewLearnSheets=NEW_COUNT, TotalLearnSheets=TOTAL_COUNT,
                      GeneratedUTC=datetime.now(timezone.utc).isoformat(), MinimumMATLABRelease="R2024b",
                      FullSuite=dict(Profile=summary["Profile"], Release=summary["Release"],
                                     MATLABVersion=summary.get("MATLABVersion", ""), Tests=junit["Tests"],
                                     Passed=tests["Passed"], Failed=0, Incomplete=0, SourceHashFiles=source_count,
                                     SummarySHA256=evidence_hashes[evidence_files[3]],
                                     JUnitSHA256=evidence_hashes[evidence_files[4]],
                                     SourceSnapshotSHA256=evidence_hashes[evidence_files[5]]),
                      Sheets=public_sheets, PayloadFiles=len(files), MinimumNewLiveFigureWidthRequired=800,
                      HistoricalLearn=dict(Version="0.6.0", SourceAndLiveDocuments=6,
                                           Origin="sealed 0.6.0 installer", PayloadMatchesApprovedSealedInstaller=True,
                                           CurrentLocalEditsIncluded=False, WorkspaceFilesModified=False,
                                           InstallerSHA256=SEALED_INSTALLER_SHA),
                      DataPolicy=f"The {NEW_COUNT} new live documents have no saved outputs; licensed executed copies/data stay local. Three historical public-data live documents retain approved outputs.",
                      Scope="Executed R2024b source/live lessons and full MATLAB regression evidence; no new timing, instrument-transfer or scientific coverage guarantee.")
    if config["RequireLiveBeforeSource"]:
        validation["Revision"]=revision
        validation["ExecutionOrder"]="live-before-source"
    privacy_check(json.dumps(validation), "generated validation")
    return dict(Files=files, WorkspaceHashes=workspace_hashes, PayloadHashes=hashes,
                HistoricalPayload=historical_payload, EvidenceHashes=evidence_hashes,
                Sheets=public_sheets, Validation=validation, Configuration=config)


def _start_here(evidence):
    lines = [f"# PATworks: {NEW_COUNT} more Learn sheets", "",
             "This folder includes the complete native runtime, all eighteen Learn documents, thirteen workflow demos, documentation and the usage skill.", "",
             "Use MATLAB R2024b or later and your own licensed PLS_Toolbox installation for its local beer, corn and fluorescence datasets. No licensed data or executed new lesson outputs are included. Optional Statistics and Machine Learning Toolbox sections state their dependency.", "",
             "Extract the whole folder, make it the current MATLAB folder, and use this runtime as the active PATworks copy:", "", "```matlab",
             "courseRoot = pwd;", "addpath(courseRoot)", "patworks.setup", "addpath(fullfile(courseRoot,'examples'))",
             "open(fullfile(courseRoot,'examples','learn','beerPreprocessing.mlx'))", "```", "",
             "Run each live document section by section. Its readable `.m` companion is under `examples/learn/source`. Retained data/model variables support further experiments. The new sheets use serial, seeded teaching calculations; this pack makes no speed claim.", "",
             f"The {NEW_COUNT} new lessons are:", ""]
    for index, sheet in enumerate(evidence["Sheets"], 1):
        lines.append(f"{index}. [{sheet['Title']}]({sheet['LiveScript']}) — `{sheet['Dataset']}`.")
    lines += ["", "The existing coffee, glucose and dataset-exploration lessons are included exactly as released in the sealed 0.6.0 installer. Their approved public-data outputs are retained. Any current local edits to those historical files were left untouched and are not included in this pack. The new fifteen documents are clean and generate outputs only when you run them.", "",
              "`VALIDATION.json` records the verified local execution and full-suite counts. `SHA256SUMS.txt` covers every other archive file, including these instructions and validation. Historical 0.6.0 installers and share archives are unchanged.", ""]
    return "\n".join(lines).encode("utf-8")


def _verify_snapshot(root, evidence):
    for name, expected in (evidence["WorkspaceHashes"] | evidence["EvidenceHashes"]).items():
        require(sha_file(workspace_file(root, name)) == expected, "Source or evidence changed after inspection: " + name)
    require(set(evidence["Files"]) == _expected_payload(root), "Complete payload changed after inspection")
    source_snapshot=evidence.get("Configuration",course_configuration())["EvidenceFiles"][5]
    _source_snapshot(root, read_json(root / source_snapshot)["Files"])


def build_course_pack(root=ROOT, *, revision=None, ci_profile=None):
    root = Path(root).resolve(strict=True)
    config=course_configuration(revision=revision,ci_profile=ci_profile)
    destination = root / config["Output"]
    if destination.exists():
        raise FileExistsError("Existing course pack will not be overwritten")
    evidence = (inspect_evidence(root) if revision is None and ci_profile is None else
                inspect_evidence(root,revision=revision,ci_profile=ci_profile))
    _verify_snapshot(root, evidence)
    generated = {"START_HERE.md":_start_here(evidence),
                 "VALIDATION.json":(json.dumps(evidence["Validation"], indent=2, ensure_ascii=False) + "\n").encode("utf-8")}
    for name, data in generated.items():
        privacy_check(data, name)
    require(destination.parent.resolve().is_relative_to(root), "Release destination escapes the workspace")
    destination.parent.mkdir(parents=True, exist_ok=True)
    require(destination.parent.resolve().is_relative_to(root), "Release destination escapes the workspace")
    descriptor, temporary_name = tempfile.mkstemp(prefix=".learn-course-", suffix=".zip", dir=destination.parent)
    os.close(descriptor)
    temporary = Path(temporary_name)
    try:
        checksums = {}
        with ZipFile(temporary, "w", compression=ZIP_DEFLATED, compresslevel=6) as archive:
            for name in evidence["Files"]:
                data = evidence["HistoricalPayload"].get(name)
                if data is None:
                    data = workspace_file(root, name).read_bytes()
                require(sha_bytes(data) == evidence["PayloadHashes"][name], "Payload hash changed during packing")
                archive.writestr(config["ArchiveRoot"] + "/" + name, data)
                checksums[name] = sha_bytes(data)
            for name, data in generated.items():
                archive.writestr(config["ArchiveRoot"] + "/" + name, data)
                checksums[name] = sha_bytes(data)
            sums = "".join(f"{checksums[name]}  {name}\n" for name in sorted(checksums)).encode("utf-8")
            archive.writestr(config["ArchiveRoot"] + "/SHA256SUMS.txt", sums)
        with ZipFile(temporary) as archive:
            prefix = config["ArchiveRoot"] + "/"
            expected = {prefix + name for name in checksums} | {prefix + "SHA256SUMS.txt"}
            require(set(archive.namelist()) == expected and len(archive.namelist()) == len(expected),
                    "Written archive member set differs")
            require(archive.read(prefix + "SHA256SUMS.txt") == sums, "Written checksum index differs")
            for name, expected_hash in checksums.items():
                require(sha_bytes(archive.read(prefix + name)) == expected_hash, "Written archive member hash mismatch")
        _verify_snapshot(root, evidence)
        # A same-directory hard link publishes atomically and refuses an
        # existing destination on both Windows and POSIX, including races.
        os.link(temporary, destination)
        return dict(Passed=True, Archive=config["Output"], SHA256=sha_file(destination),
                    PayloadFiles=len(evidence["Files"]), NewLearnSheets=NEW_COUNT, TotalLearnSheets=TOTAL_COUNT)
    finally:
        temporary.unlink(missing_ok=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--check-only", action="store_true")
    parser.add_argument("--revision", help="New immutable archive suffix, for example fix1")
    parser.add_argument("--ci-profile", help="Folder name for the complete fresh MATLAB CI evidence")
    options = parser.parse_args(argv)
    config=course_configuration(revision=options.revision,ci_profile=options.ci_profile)
    extra={}
    if options.revision is not None:
        extra["revision"]=options.revision
    if options.ci_profile is not None:
        extra["ci_profile"]=options.ci_profile
    if options.check_only:
        evidence = inspect_evidence(options.root,**extra)
        result = dict(Passed=True, CheckOnly=True, PayloadFiles=len(evidence["Files"]),
                      NewLearnSheets=NEW_COUNT, TotalLearnSheets=TOTAL_COUNT,
                      NewLiveMinimumFigureWidth=min(sheet["LiveMinimumFigureWidth"] for sheet in evidence["Sheets"]),
                      FullSuiteTests=evidence["Validation"]["FullSuite"]["Tests"], Output=config["Output"])
    else:
        result = build_course_pack(options.root,**extra)
    print(json.dumps(result, indent=2))
    return result


if __name__ == "__main__":
    main()

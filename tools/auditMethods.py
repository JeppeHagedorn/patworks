"""Reconcile the public Methods website with native mappings and evidence.

Use --refresh to download public pages into the ignored audit cache. Offline
runs use that explicit cache and never silently substitute browser snapshots.
Inventory checks do not establish exhaustive numerical or backend parity.

Historical: the audit of the original method port (docs/history). It needs the
cached upstream snapshots under artifacts/ and release/0.3.0/, which are not in
a checkout. The current method inventory is docs/methods (tools/buildDocs.py).
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import hashlib
from html import unescape
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import time
from urllib.parse import unquote, urljoin, urlparse
from urllib.request import Request, urlopen

from auditDemoCoverage import calls_in_file, native_class_files, native_companion_records

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "artifacts/methods_audit"
BASE = "https://chemotools.org/methods/"
VOID_TAGS = {"br", "img", "input", "hr", "wbr", "meta", "link"}
CATEGORIES = {
    "augmentation": ["augmentation_methods"],
    "preprocessing": ["baseline", "projection", "derivative", "scale", "scatter", "smooth"],
    "feature_selection": ["feature_selection_methods"],
    "outliers": ["outliers_methods"],
    "plotting": ["plotting_methods"],
    "inspector": ["inspector_methods"],
    "physics": ["physics_methods"],
    "adaptation": ["adaptation_methods"],
}
PACKAGES = {key: (["baseline", "projection", "derivative", "scale", "scatter", "smooth"]
                  if key == "preprocessing" else [key]) for key in CATEGORIES}
SOURCE_ONLY = {
    "chemotools.augmentation.ScatterShift": "Public __all__ export omitted from the website augmentation table.",
    **{"chemotools.plotting." + name: "Public plotting infrastructure outside the ten concrete plot classes."
       for name in ["Display", "BasePlot", "is_displayable", "setup_figure", "get_colors_from_labels",
                    "add_confidence_ellipse", "annotate_points", "calculate_ylim_for_xlim",
                    "DATASET_COLORS", "DATASET_MARKERS"]},
}


class Page(HTMLParser):
    def __init__(self, html):
        super().__init__(convert_charrefs=True)
        self.links = []
        self.signatures = {}
        self.signature_id = None
        self.text = []
        self.depth = 0
        article = re.search(r"<article\b[^>]*>(.*?)</article>", html, re.S)
        if not article:
            raise ValueError("Public page has no main article; refusing navigation-only inventory")
        self.autosummary_names = []
        # Sphinx sometimes emits unresolved class xrefs without <a> links.
        # The visible first-column names still define the Methods inventory.
        for table in re.findall(r'''<table\b[^>]*class=['"][^'"]*\bautosummary\b[^'"]*['"][^>]*>(.*?)</table>''',
                                article.group(1), re.S):
            for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", table, re.S):
                first = re.search(r"<td\b[^>]*>(.*?)</td>", row, re.S)
                if first:
                    text = unescape(re.sub(r"<[^>]+>", "", first.group(1))).strip()
                    if not re.fullmatch(r"[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*", text):
                        raise ValueError(f"Unrecognized autosummary method cell: {text!r}")
                    self.autosummary_names.append(text)
        self.feed(article.group(1))

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "a" and "href" in attrs:
            self.links.append(attrs["href"])
        if tag == "dt" and "sig-object" in attrs.get("class", ""):
            self.signature_id = attrs.get("id", "")
            self.text = []
            self.depth = 1
        elif self.signature_id is not None and tag not in VOID_TAGS:
            self.depth += 1

    def handle_endtag(self, tag):
        if tag in VOID_TAGS:
            return
        if self.signature_id is not None:
            self.depth -= 1
            if self.depth == 0:
                signature = re.sub(r"\s+", " ", "".join(self.text)).strip()
                # Current class pages omit dt IDs; helper pages include them.
                match = re.match(r"(?:class\s+)?([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)", signature)
                key = self.signature_id or (match.group(1) if match else f"signature_{len(self.signatures)}")
                if key in self.signatures:
                    key += f"_{len(self.signatures)}"
                self.signatures[key] = signature
                self.signature_id = None

    def handle_data(self, data):
        if self.signature_id is not None:
            self.text.append(data)


def cache_name(url):
    path = unquote(urlparse(url).path).strip("/") or "index.html"
    return CACHE / path


def download(url):
    error = None
    for attempt in range(3):
        try:
            request = Request(url, headers={"User-Agent": "PATworks-method-audit/0.11",
                                            "Cache-Control": "no-cache"})
            with urlopen(request, timeout=35) as response:
                data = response.read()
                metadata = dict(URL=url, FinalURL=response.url, HTTPStatus=response.status,
                                RetrievedUTC=datetime.now(timezone.utc).isoformat(),
                                SHA256=hashlib.sha256(data).hexdigest(), Bytes=len(data),
                                LastModified=response.headers.get("Last-Modified"),
                                ETag=response.headers.get("ETag"))
            target = cache_name(url)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            return metadata
        except Exception as problem:
            error = problem
            if attempt < 2:
                time.sleep(.5 * (attempt + 1))
    return dict(URL=url, Error=f"{type(error).__name__}: {error}")


def page(url):
    return Page(cache_name(url).read_text(encoding="utf-8"))


def symbols(url):
    found = {}
    parsed = page(url)
    module = Path(urlparse(url).path).stem.removesuffix("_methods")
    for name in parsed.autosummary_names:
        if name.startswith("chemotools."):
            qualified = name
        elif name == "check_metadata_function":
            qualified = "chemotools.adaptation.validation." + name
        elif module == "adaptation" and name[0].islower():
            qualified = "chemotools.adaptation.functions." + name
        else:
            qualified = "chemotools." + module + "." + name
        found.setdefault(qualified, BASE + "generated/" + qualified + ".html")
    return found


def cache_errors(manifest, urls):
    """Require a successful manifest entry and exact bytes for each input."""
    indexed = {entry["URL"]: entry for entry in manifest}
    errors = []
    for url in sorted(set(urls)):
        entry = indexed.get(url)
        path = cache_name(url)
        if not entry or entry.get("HTTPStatus") != 200 or "Error" in entry:
            errors.append(f"No successful snapshot entry: {url}")
        elif not path.is_file():
            errors.append(f"Missing cached snapshot: {url}")
        else:
            data = path.read_bytes()
            if len(data) != entry["Bytes"] or hashlib.sha256(data).hexdigest() != entry["SHA256"]:
                errors.append(f"Cached snapshot differs from manifest: {url}")
    return errors


def wrapper_disagreement(category, listed_names):
    """Cross-check child tables against the independent category wrapper."""
    wrapper_url = BASE + category + ".html"
    linked_names, subpages = set(), set()
    for link in page(wrapper_url).links:
        absolute = urljoin(wrapper_url, link).split("#")[0]
        match = re.search(r"/generated/(chemotools\.[A-Za-z0-9_.]+)\.html$", urlparse(absolute).path)
        if match and absolute.startswith(BASE):
            linked_names.add(match.group(1))
        elif absolute.startswith(BASE) and absolute.endswith(".html") and absolute != wrapper_url:
            subpages.add(Path(urlparse(absolute).path).stem)
    expected_pages = set(CATEGORIES[category])
    if linked_names != set(listed_names) or subpages != expected_pages:
        return dict(Category=category, WrapperOnly=sorted(linked_names - set(listed_names)),
                    TableOnly=sorted(set(listed_names) - linked_names),
                    MissingSubpages=sorted(expected_pages - subpages),
                    UnexpectedSubpages=sorted(subpages - expected_pages))
    return None


def fetch_many(urls):
    with ThreadPoolExecutor(max_workers=4) as pool:
        return list(pool.map(download, sorted(set(urls))))


def write_markdown(report):
    """Render current source inventory without turning historical runs green."""
    lines = ["# PATworks method and native model inventory", "",
             "Historical: this audit of the original method port is not maintained. "
             "The current inventory is [docs/methods](../methods/) "
             "(generated by `tools/buildDocs.py`).", "",
             f"Generated **{report['GeneratedUTC'][:10]}** from the maintained source. "
             f"The original [Chemotools Methods index]({BASE}index.html) is credited "
             f"through verified cached snapshots dated **{report['AuditDate']}**. "
             "Regeneration without `--refresh` does not check for newer upstream changes.", "",
             f"Current MATLAB mappings cover {report['WebsiteSymbols']-len(report['MissingMappings'])} "
             f"of {report['WebsiteSymbols']} listed symbols "
             f"({report['WebsiteClasses']} classes and {report['WebsiteHelpers']} helpers). "
             "PATworks-native extensions are listed separately, preserving the original "
             "53-estimator discovery contract and author/source provenance.", "",
             "## Original method categories", "",
             "| Category | Classes | Helpers | Current implementation files present |",
             "|---|---:|---:|---|"]
    for category, value in report["Categories"].items():
        lines.append(f"| {category} | {value['WebsiteClassCount']} | {value['WebsiteHelperCount']} | "
                     f"{'Yes' if value['AllImplementationsPresent'] else 'No'} |")
    lines += ["", "The [machine-readable inventory](METHODS_COVERAGE.json) retains each "
              "original symbol, credited source URL, captured documentation signatures, "
              "snapshot hashes, source-reference fixture IDs and current demo constructor locations.", "",
              "## Native model and workflow additions", "",
              "These maintained additions execute native numeric MATLAB code. Serial native "
              "algorithms need no PLS_Toolbox or DataSet installation. "
              "The explicit `MatlabEstimator` adapter requires the named MathWorks product; "
              "optional parallel scheduling requires Parallel Computing Toolbox.", "",
              "| Native addition | Interface types | Demonstrations with literal constructor calls |",
              "|---|---|---|"]
    for entry in report["NativeCompanions"]:
        demos = ", ".join(f"[{name}](../../examples/{name}.m)" for name in entry["LiteralConstructorDemos"])
        lines.append(f"| [{entry['name']}](../../{entry['ImplementationFile']}) | "
                     f"{', '.join(entry['types'])} | {demos or 'No literal demo constructor recorded'} |")
    lines += ["", "NPLS keeps separate tensor-mode covariance factors and a fitted interaction "
              "core; MLPCA uses explicit entrywise measurement uncertainties. RobustPCA and "
              "RobustPLS implement ROBPCA/RSIMPLS natively from the published papers. See [Models](../MODELS.md) "
              "and [Preprocessing](../PREPROCESSING.md) for algorithm scope, author credits and limitations.", "",
              "## Evidence boundaries", "",
              f"Linked demo report: `{report['DemoRuntimeEvidence']['Path']}`. Its exact SHA256 "
              "is recorded in JSON. Existing runtime evidence can predate the scanned source; "
              "this generator does not run MATLAB or infer source freshness from a matching name.", "",
              "The historical release and focused validation records retained in JSON describe "
              "their original runs. They are not a new validation of the current toolbox. "
              "Current release validation is reported separately by the release gate.", "",
              "A source constructor call is static coverage, rather than proof that every branch, "
              "fit or option ran. Mappings and fixture counts do not establish exhaustive numerical "
              "parity. One-based indexing, value fitting, explicit metadata and MATLAB graphics "
              "are documented adaptations. No external engine is selected to fill a missing native method.", "",
              "## Regenerate", "", "```powershell", "python -B tools/auditMethods.py --check",
              "python -B tools/auditDemoCoverage.py",
              "python -B -m unittest discover -s tools -p test_auditMethods.py", "```", "",
              "Use `--runtime-report PATH` to link a specific completed `runDemos` report. "
              "Use `--refresh` only when intentionally refreshing the public website snapshots. "
              "Offline checks verify cached HTTP status, exact bytes and SHA256 against the manifest. "
              "They fail on missing mappings, malformed inventory, unreviewed source supplements, "
              "category disagreement, missing declared evidence or snapshot drift.", ""]
    (ROOT / "docs/history/METHODS_COVERAGE.md").write_text("\n".join(lines), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--runtime-report", type=Path, default=ROOT / "artifacts/demos/demo_report.json")
    args = parser.parse_args()
    CACHE.mkdir(parents=True, exist_ok=True)
    manifest_file = CACHE / "http_manifest.json"
    indexes = [BASE + "index.html"] + [BASE + key + ".html" for key in CATEGORIES]
    indexes += [BASE + name + ".html" for pages in CATEGORIES.values() for name in pages]
    if args.refresh:
        manifest = fetch_many(indexes)
        failed = [entry for entry in manifest if "Error" in entry]
        if failed:
            manifest_file.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            raise RuntimeError(f"Could not capture {len(failed)} current category pages: {failed}")
    else:
        manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
    initial_errors = cache_errors(manifest, indexes)
    if initial_errors:
        raise RuntimeError("Invalid category snapshots: " + "; ".join(initial_errors))
    actual_categories = {Path(urlparse(urljoin(BASE + "index.html", link)).path).stem
                         for link in page(BASE + "index.html").links}
    missing_categories = set(CATEGORIES) - actual_categories
    unexpected_categories = actual_categories - set(CATEGORIES) - {"index", "methods"}
    category_symbols = {}
    for category, indexes_in_category in CATEGORIES.items():
        category_symbols[category] = {}
        for index in indexes_in_category:
            category_symbols[category].update(symbols(BASE + index + ".html"))
        if not category_symbols[category]:
            raise RuntimeError(f"Category {category} produced no method names; refusing vacuous success")
    leaves = {name: url for entries in category_symbols.values() for name, url in entries.items()}
    disagreements = [result for category, entries in category_symbols.items()
                     if (result := wrapper_disagreement(category, entries))]
    if args.refresh:
        manifest += fetch_many(leaves.values())
        # Public repository metadata only; no credentials, clone or Git mutation.
        head = download("https://api.github.com/repos/paucablop/chemotools/commits/main")
        manifest.append(head)
        manifest_file.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    fetched = {entry["URL"]: entry for entry in manifest}
    inventory = json.loads((ROOT / "docs/history/API_STATUS.json").read_text(encoding="utf-8-sig"))
    mappings = {entry["python"]: entry for entry in inventory["symbols"]
                if not entry["deprecatedPythonAlias"]}
    classes = native_class_files()
    calls = [call for path in sorted((ROOT / "examples").glob("demo*.m"))
             for call in calls_in_file(path, classes)]
    runtime_report = args.runtime_report.resolve()
    runtimes = json.loads(runtime_report.read_text(encoding="utf-8-sig"))
    runtime_entries = runtimes["Results"]
    if isinstance(runtime_entries, dict):
        runtime_entries = [runtime_entries]
    passed_demos = {entry["Name"] for entry in runtime_entries if entry["Status"] == "passed"}
    results = {}
    missing = []
    missing_signatures = []
    missing_supplements = []
    unreviewed_supplements = []
    missing_class_references = []
    missing_class_demos = []
    for category, entries in category_symbols.items():
        records = []
        for name, url in sorted(entries.items()):
            mapping = mappings.get(name)
            exists = bool(mapping and (ROOT / mapping["implementationFile"]).is_file())
            if not exists:
                missing.append(name)
            linked = sorted({call["demo"] for call in calls if mapping and call["matlab"] == mapping["matlab"]})
            evidence = fetched.get(url, {})
            public_signatures = page(url).signatures if "Error" not in evidence and cache_name(url).exists() else {}
            if not public_signatures:
                missing_signatures.append(name)
            if mapping and mapping["matlab"] in classes:
                if not mapping["numericalFixtureCases"]:
                    missing_class_references.append(name)
                if not set(linked) & passed_demos:
                    missing_class_demos.append(name)
            records.append(dict(Python=name, MATLAB=mapping["matlab"] if mapping else None,
                                ImplementationFile=mapping["implementationFile"] if mapping else None,
                                ImplementationPresent=exists, WebsiteURL=url,
                                ListingPages=[BASE + index + ".html" for index in CATEGORIES[category]
                                              if name in symbols(BASE + index + ".html")],
                                WebsiteSnapshot=evidence,
                                DocumentedSignatures=public_signatures,
                                LinkedSourceReferenceCases=mapping["numericalFixtureCases"] if mapping else [],
                                LiteralConstructorDemos=linked,
                                PassedDemoFunctions=sorted(set(linked) & passed_demos)))
        supplements = [entry for name, entry in mappings.items()
                       if name.split(".")[1] in PACKAGES[category] and name not in entries]
        for entry in supplements:
            if not (ROOT / entry["implementationFile"]).is_file():
                missing_supplements.append(entry["python"])
            if entry["python"] not in SOURCE_ONLY:
                unreviewed_supplements.append(entry["python"])
        supplements = [dict(entry, WebsiteOmissionReason=SOURCE_ONLY.get(entry["python"])) for entry in supplements]
        results[category] = dict(WebsiteClassCount=sum(record["MATLAB"] in classes for record in records),
                                 WebsiteHelperCount=sum(record["MATLAB"] not in classes for record in records),
                                 ListedSymbols=records, AdditionalPublicSourceSymbols=supplements,
                                 AllImplementationsPresent=all(record["ImplementationPresent"] for record in records))
    commit_file = cache_name("https://api.github.com/repos/paucablop/chemotools/commits/main")
    current_head = json.loads(commit_file.read_text(encoding="utf-8")).get("sha") if commit_file.exists() else None
    release = json.loads((ROOT / "release/0.3.0/VALIDATION.json").read_text(encoding="utf-8-sig"))
    # Public audit records must not expose the owner's absolute workspace.
    for key in ["Package", "LifecycleReport"]:
        if key in release:
            release[key] = Path(release[key]).resolve().relative_to(ROOT).as_posix()
    native = []
    for entry in native_companion_records():
        implementation = classes.get(entry["matlab"])
        if implementation is None:
            raise RuntimeError(f"Native companion implementation is missing: {entry['matlab']}")
        native.append(dict(entry, ImplementationFile=implementation,
                           ImplementationPresent=True,
                           ImplementationSHA256=hashlib.sha256((ROOT / implementation).read_bytes()).hexdigest(),
                           LiteralConstructorDemos=sorted({call['demo'] for call in calls
                                                           if call['matlab'] == entry['matlab']})))
    runtime_path = runtime_report.relative_to(ROOT).as_posix() if runtime_report.is_relative_to(ROOT) else str(runtime_report)
    report = dict(AuditDate=max(entry["RetrievedUTC"][:10] for entry in manifest if "RetrievedUTC" in entry),
                  GeneratedUTC=datetime.now(timezone.utc).isoformat(), SourceCommit=inventory["sourceCommit"],
                  ObservedUpstreamHead=current_head, UpstreamMatchesPinned=current_head == inventory["sourceCommit"],
                  WebsiteRoot=BASE + "index.html", CategoryCount=len(results),
                  WebsiteSymbols=len(leaves), WebsiteClasses=sum(item["WebsiteClassCount"] for item in results.values()),
                  WebsiteHelpers=sum(item["WebsiteHelperCount"] for item in results.values()),
                  MissingMappings=missing, MissingCategories=sorted(missing_categories),
                  MissingSupplementMappings=missing_supplements,
                  MissingDocumentedSignatures=missing_signatures,
                  UnreviewedSourceOnlySymbols=unreviewed_supplements,
                  WrapperInventoryDisagreements=disagreements,
                  MissingClassReferenceEvidence=missing_class_references,
                  MissingClassDemoEvidence=missing_class_demos,
                  SnapshotIntegrityErrors=cache_errors(manifest, indexes + list(leaves.values()) + ["https://api.github.com/repos/paucablop/chemotools/commits/main"]),
                  SourceSnapshots=manifest,
                  DemoRuntimeEvidence=dict(Path=runtime_path,
                                           SHA256=hashlib.sha256(runtime_report.read_bytes()).hexdigest()),
                  UnexpectedCategories=sorted(unexpected_categories),
                  DetailFetchFailures=[entry for entry in manifest if "Error" in entry],
                  Categories=results, NativeCompanions=native,
                  NativeCompanionCount=len(native), ExistingReleaseValidation=release,
                  AdditionalFocusedValidation=dict(
                      Path="artifacts/metadata_validation_nov3.json",
                      Report=json.loads((ROOT / "artifacts/metadata_validation_nov3.json").read_text(encoding="utf-8-sig")),
                      Scope="13 new actual-source metadata-validator cases plus 68 adaptation/context regression tests; native runtime code unchanged."),
                  Scope="Verified cached original-source website inventory, current native mappings and companion classifications, declared source-reference cases and explicitly linked demo-function evidence; no new runtime or option-parity claim.",
                  Limitations=["File mappings and fixture IDs do not prove exhaustive numerical parity.",
                               "Constructor calls and passing demo functions are not per-option execution instrumentation.",
                               "Linked release tests were executed on 2 November 2026; this inventory does not rerun MATLAB.",
                               "One-based indices, value fitting, explicit metadata and native graphics are documented MATLAB adaptations."])
    output = ROOT / "docs/history/METHODS_COVERAGE.json"
    output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    write_markdown(report)
    print(f"Website: {len(results)} categories, {report['WebsiteClasses']} classes, {report['WebsiteHelpers']} helpers")
    for name, value in results.items():
        print(f"  {name}: {value['WebsiteClassCount']} classes + {value['WebsiteHelperCount']} helpers; "
              f"mapped={value['AllImplementationsPresent']}; source supplements={len(value['AdditionalPublicSourceSymbols'])}")
    print(f"Missing mappings: {missing}; detail fetch failures: {len(report['DetailFetchFailures'])}")
    print(f"Cached upstream HEAD snapshot matches pinned source: {report['UpstreamMatchesPinned']}")
    if args.check and (missing or missing_supplements or missing_signatures or missing_categories
                       or unreviewed_supplements or disagreements or missing_class_references or missing_class_demos
                       or report["SnapshotIntegrityErrors"] or unexpected_categories or report["DetailFetchFailures"]
                       or not report["UpstreamMatchesPinned"]):
        raise SystemExit("Methods audit needs review; see docs/history/METHODS_COVERAGE.json")


if __name__ == "__main__":
    main()

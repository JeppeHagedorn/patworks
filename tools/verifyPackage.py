"""Verify allowlisted package bytes and the observed R2026b resource schema."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import posixpath
import re
from stat import S_ISLNK
from xml.etree import ElementTree as ET
from zipfile import ZipFile

GENERATED = {"resources/extensions.json", "resources/mpackage.json"}
OUTER = {"[Content_Types].xml", "_rels/.rels", "_xmlsignatures/_rels/origin.sigs.rels",
         "_xmlsignatures/origin.sigs", "_xmlsignatures/sig1.xml", "metadata/addonProperties.xml",
         "metadata/configuration.xml", "metadata/coreProperties.xml", "metadata/filesystemManifest.xml",
         "metadata/mwcoreProperties.xml", "metadata/mwcorePropertiesExtension.xml",
         "metadata/mwcorePropertiesReleaseInfo.xml", "metadata/systemRequirements.xml"}
OPTIONAL_OUTER = {"metadata/primaryScreenShot.png"}
FORBIDDEN = {"upstream", ".venv", ".git", "artifacts", "release", "tests"}


def safe_relative(name, *, root_ok=False):
    if root_ok and name in ("", "/", "."):
        return ""
    if not isinstance(name, str) or not name or "\\" in name or ":" in name or "\x00" in name:
        raise ValueError(f"Unsafe archive or report path: {name!r}")
    path = PurePosixPath(name)
    if path.is_absolute() or any(part in {"..", "."} for part in path.parts) or path.as_posix() != name:
        raise ValueError(f"Unsafe archive or report path: {name!r}")
    return name


def xml(package, name):
    raw = package.read(name)
    if len(raw) > 4 * 1024 * 1024 or b"<!DOCTYPE" in raw.upper() or b"<!ENTITY" in raw.upper():
        raise ValueError("Unsupported XML metadata size or external entity declaration")
    return ET.fromstring(raw)


def local_tag(element):
    return element.tag.rsplit("}", 1)[-1]


def single_text(document, name):
    matches = [node.text or "" for node in document.iter() if local_tag(node) == name]
    if len(matches) != 1:
        raise ValueError(f"Expected one XML identity field: {name}")
    return matches[0]


def public_paths(report, stage):
    paths = report.get("MatlabPath", [str(stage)])
    if isinstance(paths, str):
        paths = [paths]
    result = []
    for value in paths:
        path = Path(value).resolve()
        if path != stage and not path.is_relative_to(stage):
            raise ValueError("Public MATLAB path escapes the stage root")
        relative = "" if path == stage else path.relative_to(stage).as_posix()
        safe_relative(relative, root_ok=True)
        result.append(relative)
    if len(result) != len(set(result)) or "" not in result:
        raise ValueError("Public MATLAB path definitions must uniquely include the package root")
    return result


def platforms(report):
    configured = report.get("SupportedPlatforms", dict(Win64=True, Glnxa64=False, Mac=False, MatlabOnline=False))
    normalized = dict(win=bool(configured.get("Win64", False)), linux=bool(configured.get("Glnxa64", False)),
                      mac=bool(configured.get("Mac", configured.get("Maci64", False))),
                      MATLABOnline=bool(configured.get("MatlabOnline", False)))
    if normalized != dict(win=True, linux=False, mac=False, MATLABOnline=False):
        raise ValueError("The release report must retain the reviewed Windows-only platform declaration")
    return {key: str(value).lower() for key, value in normalized.items()}


def release_expression(minimum, maximum):
    match = re.fullmatch(r"R(20\d\d)([ab])", minimum)
    if not match:
        raise ValueError("Invalid minimum MATLAB release in report")
    version = f"{int(match[1]) % 100}.{1 if match[2] == 'a' else 2}"
    expressions = {f">={minimum}", f">={version}.0", f">={version}.*"}
    if maximum:
        raise ValueError("A finite maximum MATLAB release requires a reviewed metadata comparison")
    return expressions


def validate_generated(package, report, expected, paths, guide, image):
    definitions = {}
    for name in GENERATED:
        raw = package.read("fsroot/" + name)
        if len(raw) > 1024 * 1024:
            raise ValueError("Generated resource metadata is unexpectedly large")
        definitions[name] = json.loads(raw.decode("utf-8-sig"))
    definition = definitions["resources/mpackage.json"]
    allowed = {"name", "version", "id", "formerNames", "displayName", "summary", "tags", "readme",
               "provider", "folders", "dependencies", "releaseCompatibility", "supportedPlatforms", "schemaVersion"}
    if set(definition) != allowed or definition["schemaVersion"] != "1.2.0":
        raise ValueError("Unreviewed generated package-definition schema")
    identity = {"name": report.get("PackageName", "patworks"), "version": report["Version"],
                "id": report["Identifier"], "displayName": report["Name"]}
    if any(definition[key] != value for key, value in identity.items()):
        raise ValueError("Generated package identity/name/version differs from report")
    if "Summary" in report and definition["summary"] != report["Summary"]:
        raise ValueError("Generated package summary differs from report")
    if definition["dependencies"] not in ([], ""):
        raise ValueError("A native package must have no required external package dependencies")
    if definition["formerNames"] or definition["tags"]:
        raise ValueError("Unreviewed generated package aliases or tags")
    if definition["readme"] != "" and not (definition["readme"] == "README.md" and "README.md" in expected):
        raise ValueError("Generated readme must name the byte-verified allowlisted root README.md")
    if not isinstance(definition["provider"], dict) or set(definition["provider"]) - {"name", "organization", "email", "url"}:
        raise ValueError("Unreviewed package provider metadata")
    if any(not isinstance(value, str) for value in definition["provider"].values()):
        raise ValueError("Invalid package provider metadata")
    folders = []
    for folder in definition["folders"]:
        if set(folder) != {"path", "languages"} or folder["languages"] != ["matlab"]:
            raise ValueError("Package folders must declare only the MATLAB language; Java is unsupported")
        folders.append(safe_relative(folder["path"]))
    if len(folders) != len(set(folders)) or set(folders) != set(paths) - {""}:
        raise ValueError("Generated package folder paths differ from the public root/path definitions")
    minimum = report.get("MinimumMatlabRelease", "R2024b")
    maximum = report.get("MaximumMatlabRelease", "")
    if definition["releaseCompatibility"].replace(" ", "") not in release_expression(minimum, maximum):
        raise ValueError("Generated release compatibility differs from report")
    if definition["supportedPlatforms"] != [dict(platform="windows", architectures=["any"])]:
        raise ValueError("Generated package platform definition differs from Windows-only report")
    extension = definitions["resources/extensions.json"]
    if not isinstance(extension, dict) or set(extension) != {"mw"} or set(extension["mw"]) != {"addons"}:
        raise ValueError("Unreviewed generated extension hooks")
    addon = extension["mw"]["addons"]
    if not isinstance(addon, dict) or set(addon) - {"identifier", "provider", "gettingStarted", "previewImage"}:
        raise ValueError("Unreviewed generated extension declarations")
    if addon.get("identifier") != report["Identifier"]:
        raise ValueError("Generated extension identity differs from report")
    if addon.get("provider") != {"name": definition["provider"].get("name", "")}:
        raise ValueError("Generated extension provider differs from package definition")
    if guide:
        if set(addon.get("gettingStarted", {})) != {"file"}:
            raise ValueError("Missing or unreviewed getting-started extension")
        reference = addon["gettingStarted"]["file"]
        if not isinstance(reference, str) or "\\" in reference or ":" in reference:
            raise ValueError("Unsafe getting-started extension path")
        resolved = posixpath.normpath("resources/" + reference)
        if safe_relative(resolved) != guide or resolved not in expected:
            raise ValueError("Getting-started extension escapes or differs from packaged guide")
    elif "gettingStarted" in addon:
        raise ValueError("Unexpected getting-started extension")
    if "previewImage" in addon:
        if addon["previewImage"] != "screenshot.png" or "metadata/primaryScreenShot.png" not in package.namelist():
            raise ValueError("Unreviewed generated preview-image extension")
    if bool(image) != ("previewImage" in addon):
        raise ValueError("Generated preview-image extension differs from the bound source image")
    return {name: hashlib.sha256(package.read("fsroot/" + name)).hexdigest() for name in sorted(GENERATED)}


def verify_report(report, root):
    root = Path(root).resolve()
    archive = Path(report["OutputFile"]).resolve();stage = Path(report["StageRoot"]).resolve()
    source = Path(report.get("PayloadRoot", root)).resolve()
    if not archive.is_relative_to(root / "release") or not stage.is_relative_to(root / "artifacts"):
        raise ValueError("Archive and stage must remain in this workspace's release/artifacts folders")
    if source != root and not source.is_relative_to(root / "artifacts"):
        raise ValueError("Payload source must be the workspace or a verified artifacts snapshot")
    values = report["Files"]
    if isinstance(values, str):
        values = [values]
    names = [safe_relative(str(value).replace("\\", "/")) for value in values]
    if not names or len(names) != len({name.casefold() for name in names}):
        raise ValueError("The explicit file allowlist is empty or has duplicate names")
    expected = set(names)
    if expected & GENERATED:
        raise ValueError("Generated metadata must remain separate from the original manifest allowlist")
    if int(report.get("FileCount", len(names))) != len(names):
        raise ValueError("Report file count differs from the explicit allowlist")
    paths = public_paths(report, stage);expected_platforms = platforms(report)
    generated_hashes = {};payload_hashes = {};image_hash=""
    with ZipFile(archive) as package:
        infos = package.infolist();all_names = [item.filename for item in infos]
        for item in infos:
            safe_relative(item.filename.rstrip("/"))
            if S_ISLNK(item.external_attr >> 16):
                raise ValueError("Archive symbolic links are unsupported")
        if len(all_names) != len({name.casefold() for name in all_names}):
            raise ValueError("Duplicate archive member names")
        outer = {item.filename for item in infos if not item.is_dir() and not item.filename.startswith("fsroot/")}
        if not OUTER <= outer or outer - OUTER - OPTIONAL_OUTER:
            raise ValueError("Unreviewed outer archive metadata members")
        payload = {item.filename.removeprefix("fsroot/") for item in infos
                   if item.filename.startswith("fsroot/") and not item.is_dir()}
        generated = payload & GENERATED
        release = str(report.get("MatlabRelease", "")).removeprefix("R")
        if generated and generated != GENERATED or release >= "2026b" and generated != GENERATED:
            raise ValueError("R2026b requires exactly the two reviewed generated resources")
        if payload != expected | generated:
            raise ValueError("Archive payload differs from the explicit allowlist plus generated resources")
        allowed_directories = {str(parent) for name in all_names if not name.endswith("/")
                               for parent in PurePosixPath(name).parents if str(parent) != "."}
        if any(item.is_dir() and item.filename.rstrip("/") not in allowed_directories for item in infos):
            raise ValueError("Unexpected empty archive directory")
        for name in sorted(expected):
            if any(part.casefold() in FORBIDDEN for part in PurePosixPath(name).parts):
                raise ValueError("Developer/environment material was included in the archive")
            stage_file = (stage / name).resolve();source_file = (source / name).resolve()
            if not stage_file.is_relative_to(stage) or not source_file.is_relative_to(source):
                raise ValueError("Unsafe stage or source file outside the designated root")
            member = package.getinfo("fsroot/" + name)
            if member.file_size != stage_file.stat().st_size:
                raise ValueError(f"Archive size differs from stage: {name}")
            content = package.read(member)
            if content != stage_file.read_bytes():
                raise ValueError(f"Archive bytes differ from stage: {name}")
            if content != source_file.read_bytes():
                raise ValueError(f"Archive bytes differ from payload source: {name}")
            payload_hashes[name] = hashlib.sha256(content).hexdigest()
        image = report.get("ToolboxImageFile", "docs/branding/patworks-logo-v1.png" if "docs/branding/patworks-logo-v1.png" in expected else "")
        if image:
            image = safe_relative(image)
            if image not in expected or "metadata/primaryScreenShot.png" not in outer:
                raise ValueError("The archive preview image is not bound to an original manifest image")
            screenshot = package.read("metadata/primaryScreenShot.png")
            if screenshot != package.read("fsroot/" + image):
                raise ValueError("Archive preview image bytes differ from the staged/source image")
            image_hash=hashlib.sha256(screenshot).hexdigest()
        elif "metadata/primaryScreenShot.png" in outer:
            raise ValueError("Unexpected unbound archive preview image")
        core = xml(package, "metadata/coreProperties.xml")
        version = single_text(core, "version")
        addon_properties = xml(package, "metadata/addonProperties.xml")
        if {local_tag(node) for node in addon_properties} != {"identifier", "description"}:
            raise ValueError("Unreviewed addon identity/dependency declarations")
        identifier = single_text(addon_properties, "identifier")
        if version != report["Version"] or identifier != report["Identifier"] or single_text(core, "title") != report["Name"]:
            raise ValueError("Archive identity/version differs from release report")
        requirements = xml(package, "metadata/systemRequirements.xml")
        requirement_nodes = list(requirements)
        if sorted(local_tag(node) for node in requirement_nodes) != ["platformCompatibility", "releaseCompatibility"]:
            raise ValueError("XML requirements must contain exactly one platformCompatibility and one releaseCompatibility declaration")
        if requirements.attrib or any(list(node) for node in requirement_nodes):
            raise ValueError("Unreviewed nested or attributed XML requirement declarations")
        platform = next(node for node in requirements if local_tag(node) == "platformCompatibility")
        minimum = next(node for node in requirements if local_tag(node) == "releaseCompatibility")
        if platform.attrib != expected_platforms:
            raise ValueError("Archive platform declaration differs from report")
        if minimum.attrib != dict(start=report.get("MinimumMatlabRelease", "R2024b"), end=report.get("MaximumMatlabRelease") or "latest"):
            raise ValueError("Archive release declaration differs from report")
        configuration = xml(package, "metadata/configuration.xml")
        configured = []
        for node in configuration.iter():
            if local_tag(node) == "matlabPath":
                configured.append(safe_relative((node.text or "").strip("/"), root_ok=True))
        if len(configured) != len(set(configured)) or set(configured) != set(paths):
            raise ValueError("XML public MATLAB root/path definitions differ from report")
        if {local_tag(node) for node in configuration} - {"matlabPaths", "gettingStartedDocPath"}:
            raise ValueError("Unexpected executable or Java configuration declarations")
        guides = [node.text or "" for node in configuration if local_tag(node) == "gettingStartedDocPath"]
        if len(guides) > 1:
            raise ValueError("Duplicate getting-started path definitions")
        guide = safe_relative(guides[0]) if guides else ""
        if guide and (guide not in expected or PurePosixPath(guide).suffix not in {".m", ".mlx"}):
            raise ValueError("Getting-started path does not identify an allowlisted MATLAB guide")
        if generated:
            generated_hashes = validate_generated(package, report, expected, paths, guide, image)
        manifest = xml(package, "metadata/filesystemManifest.xml")
        entries = [node for node in manifest if local_tag(node) == "fileEntry"]
        represented = []
        for entry in entries:
            if entry.get("type") != "File" or not entry.get("content", "").startswith("/fsroot/"):
                raise ValueError("Unexpected filesystem manifest entry")
            relative = safe_relative(entry.get("content").removeprefix("/fsroot/"))
            if entry.get("name") != "/" + relative:
                raise ValueError("Filesystem manifest path definitions disagree")
            represented.append(relative)
        if len(represented) != len(set(represented)) or set(represented) != payload:
            raise ValueError("Filesystem manifest differs from verified payload")
    return dict(Passed=True, Package=str(archive), Version=version, Identifier=identifier,
                PackageName=report.get("PackageName", "patworks"), Bytes=archive.stat().st_size,
                FileCount=len(expected), ArchivePayloadFileCount=len(payload),
                SHA256=hashlib.sha256(archive.read_bytes()).hexdigest(), PayloadMatchesStage=True,
                PayloadMatchesSource=True, GeneratedResources=sorted(generated_hashes),
                GeneratedResourceSHA256=generated_hashes, PayloadSHA256=payload_hashes,
                PreviewImageFile=image, PreviewImageSHA256=image_hash, PreviewImageMatchesSource=bool(image),
                MissingFiles=[], UnexpectedFiles=[],
                Scope="Original manifest files byte-identical to stage and payload source; two R2026b generated resources validated against identity/path/dependency/release/platform policy; no runtime claim")


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, default=root / "artifacts/package_report.json")
    args = parser.parse_args()
    report = json.loads(args.report.read_text(encoding="utf-8-sig"))
    result = verify_report(report, root)
    output = root / "artifacts/package_archive_verification.json"
    output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({key: value for key, value in result.items() if key != "PayloadSHA256"}, indent=2))


if __name__ == "__main__":
    main()

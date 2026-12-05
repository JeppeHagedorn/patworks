"""Stage the verified Learn fix1 payload for the 0.7.0 MATLAB installer.

Only README and documentation overlays are taken from the current workspace.
Historical live documents come from the approved immutable course archive.
No existing stage, report, installer, source file or user document is replaced.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import re
import stat
from zipfile import ZipFile


ROOT=Path(__file__).resolve().parents[1]
_spec=importlib.util.spec_from_file_location("installer_course_guards",Path(__file__).with_name("buildLearnCoursePack.py"))
COURSE=importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(COURSE)
VERSION="0.7.0"
ARCHIVE_ROOT="PATworks_Learn_15_2026-11-14_fix1"
SOURCE_ARCHIVE="release/learn/"+ARCHIVE_ROOT+".zip"
SOURCE_ARCHIVE_SHA256="e35e933460d799dd4404fcc02c2b29546900742831b90d2dd975eb549f8fddee"
SOURCE_SNAPSHOT="artifacts/ci/R2024b_learn_fix1_full/source_hashes.json"
EXPECTED_PAYLOAD_FILES=432
STAGE_RELATIVE="artifacts/installer070/payload"
REPORT_RELATIVE="artifacts/installer070/stage_report.json"
GENERATED={"START_HERE.md","VALIDATION.json","SHA256SUMS.txt"}
HELPERS={
    "styleFigures","restoreSession","newFigure","beerRecipe",
    "beerIntervalSearch","selectBeerSubsample"}


def require(condition,message):
    if not condition:raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def _contained_file(root,name):
    relative=COURSE.safe_member(name)
    path=root/relative
    _no_symlink_parents(root,path)
    resolved=path.resolve(strict=True)
    require(resolved.is_relative_to(root) and resolved.is_file(),"File escapes the workspace: "+relative)
    return resolved


def _no_symlink_parents(root,path):
    require(path.is_relative_to(root),"Path escapes the workspace")
    current=root
    for part in path.relative_to(root).parts:
        current=current/part
        require(not current.is_symlink(),"Symlink in installer path: "+str(current))


def _source_snapshot(root,validation):
    path=_contained_file(root,SOURCE_SNAPSHOT)
    raw=path.read_bytes()
    require(sha(raw)==validation["FullSuite"]["SourceSnapshotSHA256"],"Validated source snapshot hash differs")
    records=json.loads(raw)["Files"]
    expected={}
    for row in records:
        name=COURSE.safe_member(row["File"])
        require(name not in expected and name.endswith(".m") and name.split("/")[0] in {"+patworks","tests"},
                "Invalid or duplicate source snapshot entry")
        expected[name]=row["SHA256"]
    actual={p.relative_to(root).as_posix():sha(_contained_file(root,p.relative_to(root).as_posix()).read_bytes())
            for folder in ("+patworks","tests") for p in (root/folder).rglob("*.m")}
    require(actual==expected,"Current runtime/test source snapshot differs from validated code")
    return len(actual)


def inspect_payload(root=ROOT):
    root=Path(root).resolve(strict=True)
    archive_path=_contained_file(root,SOURCE_ARCHIVE)
    archive_bytes=archive_path.read_bytes()
    require(sha(archive_bytes)==SOURCE_ARCHIVE_SHA256,"Source archive SHA256 hash differs from verified fix1")
    prefix=ARCHIVE_ROOT+"/"
    members={}
    with ZipFile(io.BytesIO(archive_bytes)) as archive:
        for info in archive.infolist():
            name=COURSE.safe_member(info.filename)
            require(not info.is_dir() and name.startswith(prefix),"Unexpected archive root/directory")
            relative=COURSE.safe_member(name[len(prefix):])
            require(not stat.S_ISLNK(info.external_attr>>16),"Symlink archive member")
            require(not info.flag_bits&1,"Encrypted archive member")
            require(relative.casefold() not in {n.casefold() for n in members},"Duplicate archive member")
            members[relative]=archive.read(info)
    require(GENERATED.issubset(members),"Course archive lacks its validation/checksum records")
    checksums={}
    for line in members["SHA256SUMS.txt"].decode("ascii").splitlines():
        digest,name=line.split("  ",1)
        name=COURSE.safe_member(name)
        require(re.fullmatch(r"[0-9a-f]{64}",digest) and name not in checksums,"Invalid checksum index")
        checksums[name]=digest
    require(set(members)==set(checksums)|{"SHA256SUMS.txt"},"Archive checksum member set differs")
    require(all(sha(members[n])==h for n,h in checksums.items()),"Archive entry checksum mismatch")
    validation=json.loads(members["VALIDATION.json"])
    payload={n:b for n,b in members.items() if n not in GENERATED}
    require(len(payload)==EXPECTED_PAYLOAD_FILES==validation["PayloadFiles"],"Unexpected runtime payload file count")
    require(validation["NewLearnSheets"]==15 and validation["TotalLearnSheets"]==18,"Unexpected curriculum counts")
    suite=validation["FullSuite"]
    require(suite["Tests"]==suite["Passed"]==2136 and suite["Failed"]==suite["Incomplete"]==0,
            "Canonical archive lacks the approved passing regression evidence")
    required={"README.md","SKILLS.md","LICENSE","+patworks/Pipeline.m","+patworks/setup.m","+patworks/GettingStarted.m"}
    required|={f"examples/learn/{n}.mlx" for n in COURSE.NEW_SHEETS|COURSE.OLD_SHEETS}
    required|={f"examples/learn/source/{n}.m" for n in COURSE.NEW_SHEETS|COURSE.OLD_SHEETS}
    required|={f"+patworks/+internal/+learn/{n}.m" for n in HELPERS}
    require(required.issubset(payload),"Canonical course lacks required runtime or Learn files")
    historical_sources={f"examples/learn/source/{n}.m" for n in COURSE.OLD_SHEETS}
    for name,data in payload.items():
        COURSE.allowed_payload(name)
        if name.endswith(".mlx"):
            COURSE.check_mlx(io.BytesIO(data),require_clean=Path(name).stem in COURSE.NEW_SHEETS)
        else:
            COURSE.privacy_check(data,name)
        if name.endswith(".m") and name not in historical_sources:
            require(_contained_file(root,name).read_bytes()==data,"Current code differs from verified archive: "+name)
    source_count=_source_snapshot(root,validation)
    overlays={"README.md":_contained_file(root,"README.md").read_bytes()}
    for path in (root/"docs").rglob("*"):
        if path.is_file() and path.suffix.lower() in {".md",".json"}:
            name=path.relative_to(root).as_posix()
            overlays[name]=_contained_file(root,name).read_bytes()
    for name,data in overlays.items():
        COURSE.allowed_payload(name);COURSE.privacy_check(data,name)
    payload.update(overlays)
    files=sorted(payload)
    report=dict(Passed=True,Version=VERSION,SourceArchive=SOURCE_ARCHIVE,
                SourceArchiveSHA256=SOURCE_ARCHIVE_SHA256,StageRoot=str(root/STAGE_RELATIVE),
                FileCount=len(files),Files=files,Hashes={n:sha(payload[n]) for n in files},
                DocumentationOverlays=sorted(overlays),ValidatedSourceFiles=source_count,
                HistoricalLearnOrigin="Approved sealed copies in the immutable fix1 course archive; local edits untouched")
    return dict(**report,Payload=payload)


def stage_payload(root=ROOT):
    root=Path(root).resolve(strict=True)
    stage=root/STAGE_RELATIVE;report_path=root/REPORT_RELATIVE
    _no_symlink_parents(root,stage);_no_symlink_parents(root,report_path)
    if stage.exists() or report_path.exists():raise FileExistsError("Existing installer stage/report will not be replaced")
    evidence=inspect_payload(root)
    stage.mkdir(parents=True,exist_ok=False)
    for name in evidence["Files"]:
        target=stage/name
        _no_symlink_parents(root,target)
        require(target.resolve().is_relative_to(stage.resolve()),"Staged member escapes payload")
        target.parent.mkdir(parents=True,exist_ok=True)
        with target.open("xb") as stream:stream.write(evidence["Payload"][name])
        require(sha(target.read_bytes())==evidence["Hashes"][name],"Written stage checksum differs")
    report={key:value for key,value in evidence.items() if key!="Payload"}
    with report_path.open("x",encoding="utf-8") as stream:json.dump(report,stream,indent=2);stream.write("\n")
    return report


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=ROOT)
    parser.add_argument("--check-only",action="store_true")
    args=parser.parse_args(argv)
    evidence=inspect_payload(args.root) if args.check_only else stage_payload(args.root)
    print(json.dumps({"Passed":True,"CheckOnly":args.check_only,"Version":VERSION,
                      "FileCount":evidence["FileCount"],"StageRoot":evidence["StageRoot"],
                      "SourceArchiveSHA256":evidence["SourceArchiveSHA256"]},indent=2))


if __name__=="__main__":main()

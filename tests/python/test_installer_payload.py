"""Installer staging checks using isolated standard-library fixtures."""
from __future__ import annotations

import hashlib
import importlib.util
import io
import json
from pathlib import Path
import stat
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile


MODULE=Path(__file__).resolve().parents[2]/"tools/prepareInstallerPayload.py"
HELPERS={
    "styleFigures","restoreSession","newFigure","beerRecipe",
    "beerIntervalSearch","selectBeerSubsample"}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def mlx(output=""):
    buffer=io.BytesIO()
    with ZipFile(buffer,"w") as archive:
        archive.writestr("matlab/document.xml","<document><code>x=1;</code></document>")
        archive.writestr("matlab/output.xml","<outputs>"+output+"</outputs>")
    return buffer.getvalue()


class InstallerPayloadTest(unittest.TestCase):
    def setUp(self):
        self.assertTrue(MODULE.is_file(),"The installer staging helper is missing")
        spec=importlib.util.spec_from_file_location("installer_payload",MODULE)
        self.stage=importlib.util.module_from_spec(spec);spec.loader.exec_module(self.stage)
        temporary=tempfile.TemporaryDirectory();self.addCleanup(temporary.cleanup)
        self.root=Path(temporary.name)
        self.files={"README.md":b"Approved course README\n","SKILLS.md":b"Skill guide\n",
                    "LICENSE":b"MIT license\n","docs/guide.md":b"Approved guide\n"}
        for name in ("setup","GettingStarted","Pipeline"):
            self.files[f"+patworks/{name}.m"]=f"function {name}\nend\n".encode()
        for name in HELPERS:
            self.files[f"+patworks/+internal/+learn/{name}.m"]=f"function {name}\nend\n".encode()
        for name in self.stage.COURSE.NEW_SHEETS|self.stage.COURSE.OLD_SHEETS:
            self.files[f"examples/learn/{name}.mlx"]=mlx("<type>text</type>" if name in self.stage.COURSE.OLD_SHEETS else "")
            self.files[f"examples/learn/source/{name}.m"]=b"%% Lesson\nx=1;\n"
        catalog={"Sheets":[{"Name":n} for n in self.stage.COURSE.NEW_SHEETS]}
        self.files["docs/LEARN_CURRICULUM.json"]=json.dumps(catalog).encode()
        for name,data in self.files.items():self.write(name,data)
        self.write("tests/NativeTest.m",b"classdef NativeTest\nend\n")
        snapshot={"Files":[{"File":p.relative_to(self.root).as_posix(),"SHA256":sha(p.read_bytes())}
                           for folder in ("+patworks","tests") for p in (self.root/folder).rglob("*.m")]}
        snapshot_bytes=json.dumps(snapshot).encode()
        self.write(self.stage.SOURCE_SNAPSHOT,snapshot_bytes)
        self.validation={"PayloadFiles":len(self.files),"NewLearnSheets":15,"TotalLearnSheets":18,
                         "FullSuite":{"Tests":2136,"Passed":2136,"Failed":0,"Incomplete":0,
                                      "SourceSnapshotSHA256":sha(snapshot_bytes)}}
        self.archive=self.root/self.stage.SOURCE_ARCHIVE
        self.publish_archive()
        self.count_patch=patch.object(self.stage,"EXPECTED_PAYLOAD_FILES",len(self.files));self.count_patch.start();self.addCleanup(self.count_patch.stop)
        self.write("README.md",b"Installable 0.7.0 README\n")
        self.write("docs/INSTALLATION.md",b"Double-click the installer.\n")
        self.edited=self.write("examples/learn/glucoseMonitoring.mlx",b"User edited historical document")

    def write(self,name,data):
        path=self.root/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data);return path

    def publish_archive(self,extra=None,wrong_checksum=False):
        self.archive.parent.mkdir(parents=True,exist_ok=True)
        prefix=self.stage.ARCHIVE_ROOT+"/"
        members=dict(self.files)
        members["START_HERE.md"]=b"Read the course guide\n"
        members["VALIDATION.json"]=json.dumps(self.validation).encode()
        sums="".join(f"{'0'*64 if wrong_checksum and n=='LICENSE' else sha(d)}  {n}\n" for n,d in sorted(members.items())).encode()
        members["SHA256SUMS.txt"]=sums
        with ZipFile(self.archive,"w") as z:
            for n,d in members.items():z.writestr(prefix+n,d)
            if extra:
                name,data,mode=extra
                from zipfile import ZipInfo
                info=ZipInfo(prefix+name);info.create_system=3;info.external_attr=mode<<16
                z.writestr(info,data)
        self.hash_patch=patch.object(self.stage,"SOURCE_ARCHIVE_SHA256",sha(self.archive.read_bytes()))
        self.hash_patch.start();self.addCleanup(self.hash_patch.stop)

    def test_inspection_is_read_only_and_preserves_historical_edits(self):
        before=self.edited.read_bytes()
        evidence=self.stage.inspect_payload(self.root)
        self.assertEqual(evidence["FileCount"],len(self.files)+1)
        self.assertFalse((self.root/self.stage.STAGE_RELATIVE).exists())
        self.assertEqual(self.edited.read_bytes(),before)

    def test_stage_uses_verified_archive_with_only_documentation_overlays(self):
        report=self.stage.stage_payload(self.root)
        payload=self.root/self.stage.STAGE_RELATIVE
        self.assertEqual((payload/"examples/learn/glucoseMonitoring.mlx").read_bytes(),self.files["examples/learn/glucoseMonitoring.mlx"])
        self.assertEqual(self.edited.read_bytes(),b"User edited historical document")
        self.assertEqual((payload/"README.md").read_bytes(),b"Installable 0.7.0 README\n")
        self.assertTrue((payload/"docs/INSTALLATION.md").is_file())
        self.assertNotIn("START_HERE.md",report["Files"])
        self.assertTrue(all(sha((payload/n).read_bytes())==report["Hashes"][n] for n in report["Files"]))
        self.assertTrue((self.root/self.stage.REPORT_RELATIVE).is_file())

    def test_existing_stage_is_not_overwritten_or_deleted(self):
        sentinel=self.write(self.stage.STAGE_RELATIVE+"/keep.txt",b"keep")
        with self.assertRaises(FileExistsError):self.stage.stage_payload(self.root)
        self.assertEqual(sentinel.read_bytes(),b"keep")

    def test_wrong_archive_identity_is_rejected(self):
        with patch.object(self.stage,"SOURCE_ARCHIVE_SHA256","0"*64):
            with self.assertRaisesRegex(ValueError,"archive.*hash|archive.*SHA"):
                self.stage.inspect_payload(self.root)

    def test_entry_checksum_mismatch_is_rejected(self):
        self.publish_archive(wrong_checksum=True)
        with self.assertRaisesRegex(ValueError,"checksum"):
            self.stage.inspect_payload(self.root)

    def test_unsafe_symlink_or_developer_archive_members_are_rejected(self):
        for name,mode in (("../escape.m",stat.S_IFREG|0o600),("docs/link.md",stat.S_IFLNK|0o777),("tools/vendor.mat",stat.S_IFREG|0o600)):
            with self.subTest(name=name):
                self.publish_archive(extra=(name,b"outside",mode))
                with self.assertRaises(ValueError):self.stage.inspect_payload(self.root)

    def test_saved_execution_output_in_new_live_document_is_rejected(self):
        name=sorted(self.stage.COURSE.NEW_SHEETS)[0]
        self.files[f"examples/learn/{name}.mlx"]=mlx("<type>figure</type>")
        self.publish_archive()
        with self.assertRaisesRegex(ValueError,"clean|execution"):
            self.stage.inspect_payload(self.root)

    def test_changed_current_runtime_or_snapshot_is_rejected(self):
        self.write("+patworks/Pipeline.m",b"Changed runtime\n")
        with self.assertRaisesRegex(ValueError,"code|runtime|snapshot"):
            self.stage.inspect_payload(self.root)


if __name__=="__main__":unittest.main()

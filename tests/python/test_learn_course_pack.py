"""Course-pack release guards using isolated stdlib fixtures, never MATLAB."""
from __future__ import annotations

from contextlib import redirect_stdout
from copy import deepcopy
import base64
import binascii
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile


MODULE = Path(__file__).resolve().parents[2] / "tools/buildLearnCoursePack.py"
NEW = ["beerPreprocessing", "beerPLSCalibration", "beerInnerRelations",
       "beerInfluenceDiagnostics", "beerIntervalSelection", "beerSelectionStability",
       "beerPredictionIntervals",
       "cornCalibrationTransfer", "cornGLSWFiltering", "cornMultiblockFusion",
       "fluorescenceMultiwayModels", "cornDeploymentMonitoring", "experimentalDesignPlanning"]
OLD = ["exploreDatasets", "glucoseMonitoring", "coffeeClassification"]
DEMOS = ["demoInnerRelations", "demoSelectionExpansion", "demoUncertaintyFusion",
         "demoModelExpansion", "demoMultiBlockExpansion", "demoHandoffExpansion",
         "demoInfluenceExplorer", "demoSpectralExplainability", "demoExperimentalDesign",
         "demoFutureBatchMonitoring", "demoSelectionStability", "demoMultiwayModels",
         "demoParallelWorkflows"]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def png_uri(width=1200,height=500):
    header=struct.pack('>IIBBBBB',width,height,8,2,0,0,0)
    raw=b'\x89PNG\r\n\x1a\n'+struct.pack('>I',13)+b'IHDR'+header
    raw+=struct.pack('>I',binascii.crc32(b'IHDR'+header)&0xffffffff)
    return 'data:image/png;base64,'+base64.b64encode(raw).decode('ascii')


class LearnCoursePackTest(unittest.TestCase):
    def setUp(self):
        self.assertTrue(MODULE.is_file(), "The focused course-pack builder is missing")
        spec = importlib.util.spec_from_file_location("learn_course_pack", MODULE)
        self.bundle = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.bundle)
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def write(self, name, data):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data if isinstance(data, bytes) else data.encode("utf-8"))
        return path

    def write_json(self, name, value):
        return self.write(name, json.dumps(value))

    def mlx(self, name, output="", extra=None):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if '<type>figure</type>' in output and '<figureUri>' not in output:
            output += ''.join('<figureUri>'+png_uri()+'</figureUri>' for _ in range(output.count('<type>figure</type>')))
        with ZipFile(path, "w") as archive:
            archive.writestr("matlab/document.xml", "<document><paragraph>Original lesson</paragraph></document>")
            archive.writestr("matlab/output.xml", "<outputs>" + output + "</outputs>")
            for member, value in (extra or {}).items():
                archive.writestr(member, value)
        return path

    def fixture(self):
        catalog = dict(NewSheetCount=len(NEW), MinimumMATLABRelease="R2024b", ExistingSheets=OLD,
                       Sheets=[dict(Name=name, Title=name, Dataset="beer" if name.startswith("beer") else "local",
                                    Source=f"examples/learn/source/{name}.m", LiveScript=f"examples/learn/{name}.mlx")
                               for name in NEW])
        self.write_json("docs/LEARN_CURRICULUM.json", catalog)
        self.write("README.md", "PATworks MATLAB runtime and tutorials.\n")
        self.write("SKILLS.md", "Read the bundled usage skill.\n")
        self.write("LICENSE", "Native license.\n")
        self.write("functionSignatures.json", "{}")
        self.write("demos.xml", "<demos/>")
        self.write("+patworks/setup.m", "function setup\nend\n")
        self.write("+patworks/GettingStarted.m", "% Start with the examples.\n")
        self.write("+patworks/Pipeline.m", "classdef Pipeline\nend\n")
        for name in self.bundle.NATIVE_RESOURCES:
            self.write(name, "{}" if name.endswith(".json") else "1,2\n")
        for name in self.bundle.SKILL_CORE_FILES:
            self.write(name, "Portable skill instructions.\n")
        self.write("third_party/COLORMAPS_NOTICE.txt", "Colormap notice.\n")
        self.write("examples/README.md", "Open the examples.\n")
        for name in DEMOS:
            self.write(f"examples/{name}.m", "% Native generated-data demonstration.\n")
        for name in OLD + NEW:
            self.write(f"examples/learn/source/{name}.m", "% Original narrative\n%% Lesson\nx=1;\n")
            self.mlx(f"examples/learn/{name}.mlx", "<type>text</type><text>Approved public data</text>" if name in OLD else "")
        sheets = []
        for spec in catalog["Sheets"]:
            executed = f"artifacts/learn_extended/executed/{spec['Name']}.mlx"
            self.mlx(executed, "<type>figure</type><type>text</type>")
            sheets.append(dict(**spec, SourceStatus="passed", LiveStatus="passed",
                               SourceSHA256=digest(self.root / spec["Source"]),
                               LiveSHA256=digest(self.root / spec["LiveScript"]),
                               ExecutedLiveScript=executed, ExecutedSHA256=digest(self.root / executed),
                               FigureCount=1, LiveFigureCount=1, CleanFigureCount=0,
                               LiveMinimumFigureWidth=1200,
                               Metrics={"CalibrationRows":40,"RMSE":.2}, Error=""))
        self.write_json("artifacts/learn_extended/report.json", dict(
            Status="passed", Passed=len(NEW), Failed=0, Release="2024b", MATLABVersion="24.2 test",
            Sheets=sheets))
        self.write("tests/LearnBeerSheetsTest.m", "classdef LearnBeerSheetsTest\nend\n")
        self.write_json("artifacts/ci/R2024b_learn_full/summary.json", dict(
            Profile="R2024b_learn_full", Release="2024b", Status="passed",
            MATLABVersion="24.2 test", Analysis={"Errors":0,"Warnings":2},
            Tests={"Files":1,"Discovered":2,"ExecutedResults":2,"Passed":2,
                   "Failed":0,"Incomplete":0,"ExpectedOptionalSkips":0,"UnexpectedIncomplete":0}))
        self.write("artifacts/ci/R2024b_learn_full/tests.xml",
                   '<testsuites><testsuite tests="2" failures="0" errors="0" skipped="0">'
                   '<testcase classname="LearnBeerSheetsTest" name="lesson"/>'
                   '<testcase classname="LearnBeerSheetsTest" name="runtime"/>'
                   '</testsuite></testsuites>')
        self.write_json("artifacts/ci/R2024b_learn_full/discovery.json", {
            "Files":[str(self.root/"tests/LearnBeerSheetsTest.m")],"TestFiles":1,"Tests":2,
            "Names":["LearnBeerSheetsTest/lesson","LearnBeerSheetsTest/runtime"],"StrictDiscoveryPassed":True})
        sealed=self.root/"release/0.6.0/Chemotools_MATLAB_0.6.0.mltbx"
        sealed.parent.mkdir(parents=True,exist_ok=True)
        with ZipFile(sealed,"w") as archive:
            for name in OLD:
                for relative in (f"examples/learn/source/{name}.m",f"examples/learn/{name}.mlx"):
                    archive.writestr("fsroot/"+relative,(self.root/relative).read_bytes())
        self.bundle.SEALED_INSTALLER_SHA=digest(sealed)
        self.snapshot()
        self.manifest()
        return catalog

    def manifest(self):
        files = [p.relative_to(self.root).as_posix() for p in self.root.rglob("*") if p.is_file()
                 and p.relative_to(self.root).parts[0] not in {"artifacts", "tests", "release"}]
        self.write_json("artifacts/learn_extended/package_manifest.json", {"Files":sorted(files)})

    def snapshot(self):
        files = sorted(p for directory in ("+patworks", "tests") for p in (self.root / directory).rglob("*.m"))
        self.write_json("artifacts/ci/R2024b_learn_full/source_hashes.json", {
            "Files":[{"File":p.relative_to(self.root).as_posix(),"SHA256":digest(p)} for p in files]})

    def edit_json(self, name, callback):
        path = self.root / name
        value = json.loads(path.read_text())
        callback(value)
        path.write_text(json.dumps(value), encoding="utf-8")

    def revision_fixture(self, profile="R2024b_learn_fix1_full"):
        self.fixture()
        old=self.root/"artifacts/ci/R2024b_learn_full"
        new=self.root/"artifacts/ci"/profile
        new.mkdir(parents=True)
        for name in ("summary.json","tests.xml","source_hashes.json","discovery.json"):
            (new/name).write_bytes((old/name).read_bytes())
        self.edit_json(f"artifacts/ci/{profile}/summary.json",lambda d:d.__setitem__("Profile",profile))
        def live_first(report):
            report["ExecutionOrder"]="live-before-source"
            for row in report["Sheets"]:
                row["LiveBeforeSource"]=True
        self.edit_json("artifacts/learn_extended/report.json",live_first)

    def test_default_configuration_preserves_original_archive_and_evidence(self):
        config=self.bundle.course_configuration()
        self.assertEqual(config["ArchiveRoot"],self.bundle.ARCHIVE_ROOT)
        self.assertEqual(config["Output"],self.bundle.DEFAULT_OUTPUT)
        self.assertEqual(config["EvidenceFiles"],self.bundle.EVIDENCE_FILES)
        self.assertFalse(config["RequireLiveBeforeSource"])

    def test_revision_configuration_selects_a_new_archive_and_fresh_profile(self):
        config=self.bundle.course_configuration(revision="fix1")
        self.assertEqual(config["ArchiveRoot"],self.bundle.ARCHIVE_ROOT+"_fix1")
        self.assertEqual(config["Output"],"release/learn/"+self.bundle.ARCHIVE_ROOT+"_fix1.zip")
        self.assertEqual(config["CIProfile"],"R2024b_learn_fix1_full")
        self.assertIn("artifacts/ci/R2024b_learn_fix1_full/source_hashes.json",config["EvidenceFiles"])
        self.assertTrue(config["RequireLiveBeforeSource"])

    def test_revision_and_ci_profile_reject_path_or_filename_injection(self):
        for value in ("../fix1","fix1/new",r"fix1\new","fix1.zip",""):
            with self.subTest(revision=value),self.assertRaises(ValueError):
                self.bundle.course_configuration(revision=value)
        for value in ("../full","a/b",r"a\b","C:full",""):
            with self.subTest(profile=value),self.assertRaises(ValueError):
                self.bundle.course_configuration(revision="fix1",ci_profile=value)

    def test_revision_requires_live_execution_before_source_for_the_whole_course(self):
        self.revision_fixture()
        self.edit_json("artifacts/learn_extended/report.json",lambda d:d.__setitem__("ExecutionOrder","source-before-live"))
        with self.assertRaisesRegex(ValueError,"[Oo]rder|before|[Ll]ive"):
            self.bundle.inspect_evidence(self.root,revision="fix1")

    def test_revision_requires_each_sheet_to_have_run_live_first(self):
        self.revision_fixture()
        self.edit_json("artifacts/learn_extended/report.json",lambda d:d["Sheets"][0].__setitem__("LiveBeforeSource",False))
        with self.assertRaisesRegex(ValueError,"[Oo]rder|before|[Ll]ive"):
            self.bundle.inspect_evidence(self.root,revision="fix1")

    def test_revision_build_preserves_original_pack_and_is_itself_immutable(self):
        self.revision_fixture()
        original=self.write(self.bundle.DEFAULT_OUTPUT,b"Original immutable course pack")
        result=self.bundle.build_course_pack(self.root,revision="fix1")
        expected="release/learn/"+self.bundle.ARCHIVE_ROOT+"_fix1.zip"
        self.assertEqual(result["Archive"],expected)
        self.assertEqual(original.read_bytes(),b"Original immutable course pack")
        with ZipFile(self.root/expected) as archive:
            validation=json.loads(archive.read(self.bundle.ARCHIVE_ROOT+"_fix1/VALIDATION.json"))
        self.assertEqual(validation["FullSuite"]["Profile"],"R2024b_learn_fix1_full")
        self.assertEqual(validation["ExecutionOrder"],"live-before-source")
        self.assertTrue(all(row["LiveBeforeSource"] for row in validation["Sheets"]))
        archive_hash=digest(self.root/expected)
        with self.assertRaises(FileExistsError):
            self.bundle.build_course_pack(self.root,revision="fix1")
        self.assertEqual(digest(self.root/expected),archive_hash)

    def test_revision_cli_check_only_uses_explicit_ci_profile_without_writing(self):
        self.revision_fixture(profile="R2024b_learn_fix1_verified")
        with patch.object(self.bundle,"build_course_pack") as writer,redirect_stdout(io.StringIO()) as output:
            self.bundle.main(["--root",str(self.root),"--revision","fix1",
                              "--ci-profile","R2024b_learn_fix1_verified","--check-only"])
        writer.assert_not_called()
        result=json.loads(output.getvalue())
        self.assertEqual(result["FullSuiteTests"],2)
        self.assertTrue(result["Output"].endswith("_fix1.zip"))
        self.assertFalse((self.root/result["Output"]).exists())

    def test_valid_evidence_binds_all_sources_and_retains_only_portable_summary(self):
        self.fixture()
        evidence = self.bundle.inspect_evidence(self.root)
        self.assertEqual(len(evidence["Sheets"]),len(NEW))
        self.assertEqual(evidence["Validation"]["FullSuite"]["Passed"],2)
        self.assertEqual(evidence["Validation"]["FullSuite"]["SourceHashFiles"],4)
        self.assertNotIn(str(self.root),json.dumps(evidence["Validation"]))
        self.assertFalse((self.root / self.bundle.DEFAULT_OUTPUT).exists())

    def test_safe_members_reject_traversal_drives_unc_and_windows_aliases(self):
        for name in ("../private", "a/../b", "/etc/file", r"C:\Users\user\data", r"\\server\share\data",
                     "a//b", "a/./b", "a/", " a", "a\0b", "a:stream", "docs./x.md", "docs/README.md "):
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.bundle.safe_member(name)
        self.assertEqual(self.bundle.safe_member(r"+patworks\setup.m"),"+patworks/setup.m")

    def test_independent_allowlist_excludes_vendor_data_and_development_material(self):
        for name in ("tools/run.m", "tests/T.m", "artifacts/executed/x.mlx", "release/old.zip",
                     "+patworks/data/beer.mat", "+patworks/data/private.csv", "docs/private.html",
                     "examples/learn/unknown.mlx", "third_party/vendor.m", "skills/private.py"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.bundle.allowed_payload(name)
        self.assertEqual(self.bundle.allowed_payload("examples/learn/beerInnerRelations.mlx"),
                         "examples/learn/beerInnerRelations.mlx")

    def test_manifest_cannot_omit_current_runtime_or_any_of_eighteen_live_sheets(self):
        self.fixture()
        self.edit_json("artifacts/learn_extended/package_manifest.json",lambda d:d["Files"].remove("+patworks/Pipeline.m"))
        with self.assertRaisesRegex(ValueError,"complete|missing|differs"):
            self.bundle.inspect_evidence(self.root)

    def test_optional_demos_xml_is_not_required_when_it_is_absent(self):
        self.fixture()
        (self.root/"demos.xml").unlink()
        self.manifest()
        evidence=self.bundle.inspect_evidence(self.root)
        self.assertNotIn("demos.xml",evidence["Files"])

    def test_optional_function_signatures_are_not_required_when_absent(self):
        self.fixture()
        (self.root/"functionSignatures.json").unlink()
        self.manifest()
        evidence=self.bundle.inspect_evidence(self.root)
        self.assertNotIn("functionSignatures.json",evidence["Files"])

    def test_manifest_rejects_case_collisions_and_unsafe_entries(self):
        self.fixture()
        self.edit_json("artifacts/learn_extended/package_manifest.json",lambda d:d["Files"].append("EXAMPLES/learn/beerInnerRelations.mlx"))
        with self.assertRaises(ValueError):
            self.bundle.inspect_evidence(self.root)

    def test_incomplete_or_duplicate_lesson_report_is_rejected(self):
        self.fixture()
        self.edit_json("artifacts/learn_extended/report.json",lambda d:d["Sheets"].__setitem__(1,deepcopy(d["Sheets"][0])))
        with self.assertRaisesRegex(ValueError,"lesson|sheet|Sheet|duplicate"):
            self.bundle.inspect_evidence(self.root)

    def test_report_success_does_not_hide_stale_source_live_or_executed_hash(self):
        self.fixture()
        for field in ("SourceSHA256","LiveSHA256","ExecutedSHA256"):
            with self.subTest(field=field):
                report_path=self.root/"artifacts/learn_extended/report.json"
                original=report_path.read_bytes()
                self.edit_json("artifacts/learn_extended/report.json",lambda d:d["Sheets"][0].__setitem__(field,"0"*64))
                with self.assertRaisesRegex(ValueError,"hash|SHA|stale|changed"):
                    self.bundle.inspect_evidence(self.root)
                report_path.write_bytes(original)

    def test_new_clean_mlx_rejects_saved_licensed_output_even_with_updated_digest(self):
        self.fixture()
        live=self.mlx("examples/learn/beerPreprocessing.mlx","<type>text</type><text>Measured spectrum</text>")
        self.edit_json("artifacts/learn_extended/report.json",lambda d:d["Sheets"][0].__setitem__("LiveSHA256",digest(live)))
        with self.assertRaisesRegex(ValueError,"output|clean|Clean"):
            self.bundle.inspect_evidence(self.root)

    def test_existing_three_public_mlx_outputs_are_preserved(self):
        self.fixture()
        evidence=self.bundle.inspect_evidence(self.root)
        self.assertIn("examples/learn/coffeeClassification.mlx",evidence["Files"])

    def test_historical_payload_uses_sealed_bytes_and_preserves_local_user_edits(self):
        self.fixture()
        live_name="examples/learn/glucoseMonitoring.mlx"
        source_name="examples/learn/source/glucoseMonitoring.m"
        sealed_live=(self.root/live_name).read_bytes()
        sealed_source=(self.root/source_name).read_bytes()
        self.mlx(live_name,"<type>text</type><text>Current user edit with unshipped local data</text>")
        self.write(source_name,"% User selected a different local colormap\n")
        local_live=(self.root/live_name).read_bytes()
        local_source=(self.root/source_name).read_bytes()
        evidence=self.bundle.inspect_evidence(self.root)
        self.assertNotEqual(evidence['WorkspaceHashes'][live_name],evidence['PayloadHashes'][live_name])
        self.bundle.build_course_pack(self.root)
        with ZipFile(self.root/self.bundle.DEFAULT_OUTPUT) as archive:
            prefix=self.bundle.ARCHIVE_ROOT+'/'
            self.assertEqual(archive.read(prefix+live_name),sealed_live)
            self.assertEqual(archive.read(prefix+source_name),sealed_source)
            self.assertIn(b'sealed 0.6.0',archive.read(prefix+'START_HERE.md'))
        self.assertEqual((self.root/live_name).read_bytes(),local_live)
        self.assertEqual((self.root/source_name).read_bytes(),local_source)

    def test_historical_payload_still_rejects_the_wrong_sealed_installer_hash(self):
        self.fixture()
        self.bundle.SEALED_INSTALLER_SHA='0'*64
        with self.assertRaisesRegex(ValueError,'sealed|approved|hash'):
            self.bundle.inspect_evidence(self.root)

    def test_complete_discovery_rejects_a_matching_but_partial_junit_suite(self):
        self.fixture()
        new=self.write("tests/NativeCompleteTest.m","classdef NativeCompleteTest\nend\n")
        self.snapshot()
        self.edit_json("artifacts/ci/R2024b_learn_full/discovery.json",lambda d:d.update(
            Files=d["Files"]+[str(new)],TestFiles=2,Tests=3,Names=d["Names"]+["NativeCompleteTest/works"]))
        with self.assertRaisesRegex(ValueError,"discovery|Discovery|complete"):
            self.bundle.inspect_evidence(self.root)

    def test_live_snapshots_can_exceed_the_number_of_unique_source_figures(self):
        self.fixture()
        executed=self.mlx("artifacts/learn_extended/executed/beerPreprocessing.mlx", "<type>figure</type><type>figure</type>")
        def update(report):
            report["Sheets"][0]["LiveFigureCount"]=2
            report["Sheets"][0]["ExecutedSHA256"]=digest(executed)
        self.edit_json("artifacts/learn_extended/report.json",update)
        evidence=self.bundle.inspect_evidence(self.root)
        self.assertEqual(len(evidence["Sheets"]),len(NEW))

    def test_tiny_actual_inline_png_is_rejected_despite_a_large_reported_width(self):
        self.fixture()
        executed=self.mlx('artifacts/learn_extended/executed/beerPreprocessing.mlx',
            '<type>figure</type><figureUri>'+png_uri(467,200)+'</figureUri>')
        self.edit_json('artifacts/learn_extended/report.json',lambda d:d['Sheets'][0].__setitem__('ExecutedSHA256',digest(executed)))
        with self.assertRaisesRegex(ValueError,'width|Width|PNG|inline'):
            self.bundle.inspect_evidence(self.root)

    def test_every_inline_figure_is_checked_including_later_snapshots(self):
        self.fixture()
        executed=self.mlx('artifacts/learn_extended/executed/beerPreprocessing.mlx',
            '<type>figure</type><type>figure</type><figureUri>'+png_uri()+
            '</figureUri><figureUri>'+png_uri(467,200)+'</figureUri>')
        self.edit_json('artifacts/learn_extended/report.json',lambda d:d['Sheets'][0].update(
            ExecutedSHA256=digest(executed),LiveFigureCount=2))
        with self.assertRaisesRegex(ValueError,'width|Width|PNG|inline'):
            self.bundle.inspect_evidence(self.root)

    def test_reported_inline_width_must_match_the_actual_png_header(self):
        self.fixture()
        self.edit_json('artifacts/learn_extended/report.json',lambda d:d['Sheets'][0].__setitem__('LiveMinimumFigureWidth',1400))
        with self.assertRaisesRegex(ValueError,'width|Width|PNG|inline'):
            self.bundle.inspect_evidence(self.root)

    def test_corrupt_inline_png_data_is_not_accepted_as_a_figure(self):
        self.fixture()
        executed=self.mlx('artifacts/learn_extended/executed/beerPreprocessing.mlx',
            '<type>figure</type><figureUri>data:image/png;base64,YmFk</figureUri>')
        self.edit_json('artifacts/learn_extended/report.json',lambda d:d['Sheets'][0].__setitem__('ExecutedSHA256',digest(executed)))
        with self.assertRaisesRegex(ValueError,'width|Width|PNG|inline'):
            self.bundle.inspect_evidence(self.root)

    def test_mlx_rejects_private_paths_in_xml_and_json(self):
        for text in (r"C:\Users\Scientist\private", "C%3A%5CUsers%5CScientist%5Cprivate",
                     "C&#58;&#92;Users&#92;Scientist&#92;private", r'C:\\Users\\Scientist\\private'):
            with self.subTest(text=text):
                path=self.mlx("sample.mlx",extra={"metadata/state.json":json.dumps({"value":text})})
                with self.assertRaisesRegex(ValueError,"[Pp]rivate"):
                    self.bundle.check_mlx(path,require_clean=True)

    def test_mlx_rejects_duplicate_zip_names_and_traversal(self):
        path=self.mlx("sample.mlx",extra={"../outside.xml":"<x/>"})
        with self.assertRaises(ValueError):
            self.bundle.check_mlx(path,require_clean=True)

    def test_failed_or_incomplete_full_suite_blocks_packaging(self):
        self.fixture()
        self.edit_json("artifacts/ci/R2024b_learn_full/summary.json",lambda d:d["Tests"].__setitem__("Incomplete",1))
        with self.assertRaisesRegex(ValueError,"suite|Suite|incomplete"):
            self.bundle.inspect_evidence(self.root)

    def test_junit_actual_failures_are_checked_even_if_summary_passes(self):
        self.fixture()
        self.write("artifacts/ci/R2024b_learn_full/tests.xml",'<testsuite tests="1" failures="0"><testcase classname="T" name="x"><failure/></testcase></testsuite>')
        with self.assertRaisesRegex(ValueError,"JUnit"):
            self.bundle.inspect_evidence(self.root)

    def test_full_suite_snapshot_rejects_changed_added_and_deleted_runtime_sources(self):
        self.fixture()
        self.write("+patworks/setup.m","function setup\nx=2;\nend\n")
        with self.assertRaisesRegex(ValueError,"snapshot|source|Source"):
            self.bundle.inspect_evidence(self.root)

    def test_source_snapshot_cannot_ignore_new_tests(self):
        self.fixture()
        self.write("tests/NewLearnTest.m","classdef NewLearnTest\nend\n")
        with self.assertRaisesRegex(ValueError,"snapshot|source|Source|discovery"):
            self.bundle.inspect_evidence(self.root)

    def test_payload_content_privacy_is_checked(self):
        self.fixture()
        self.write("docs/private.md",r"Internal C:\Users\Scientist\OneDrive\note")
        self.manifest()
        with self.assertRaisesRegex(ValueError,"[Pp]rivate"):
            self.bundle.inspect_evidence(self.root)

    def test_check_only_has_no_release_writer_or_filesystem_side_effect(self):
        self.fixture()
        before={path.relative_to(self.root).as_posix() for path in self.root.rglob('*') if path.is_file()}
        with patch.object(self.bundle,"build_course_pack") as writer, redirect_stdout(io.StringIO()) as output:
            self.bundle.main(["--root",str(self.root),"--check-only"])
        writer.assert_not_called()
        self.assertTrue(json.loads(output.getvalue())["CheckOnly"])
        after={path.relative_to(self.root).as_posix() for path in self.root.rglob('*') if path.is_file()}
        self.assertEqual(before,after)
        self.assertFalse((self.root/self.bundle.DEFAULT_OUTPUT).exists())

    def test_archive_has_exact_payload_and_valid_per_member_hashes(self):
        self.fixture()
        result=self.bundle.build_course_pack(self.root)
        archive=self.root/self.bundle.DEFAULT_OUTPUT
        self.assertTrue(archive.is_file())
        self.assertEqual(result["SHA256"],digest(archive))
        with ZipFile(archive) as package:
            prefix=self.bundle.ARCHIVE_ROOT+"/"
            names=package.namelist()
            checksums=package.read(prefix+"SHA256SUMS.txt").decode().splitlines()
            indexed={line.split("  ",1)[1]:line.split("  ",1)[0] for line in checksums}
            self.assertEqual(set(indexed),{name.removeprefix(prefix) for name in names}-{ "SHA256SUMS.txt" })
            for name,expected in indexed.items():
                self.assertEqual(hashlib.sha256(package.read(prefix+name)).hexdigest(),expected)
            self.assertTrue(all(not any(part in {"artifacts","tests","tools"} for part in Path(name).parts) for name in names))
            validation=json.loads(package.read(prefix+"VALIDATION.json"))
            self.assertEqual(validation["NewLearnSheets"],len(NEW))
            self.assertNotIn("ExecutedLiveScript",json.dumps(validation))

    def test_existing_destination_and_previous_releases_are_never_overwritten(self):
        self.fixture()
        old=self.write("release/0.6.0/old-share.zip",b"existing sealed release")
        destination=self.write(self.bundle.DEFAULT_OUTPUT,b"existing colleague course pack")
        with self.assertRaises(FileExistsError):
            self.bundle.build_course_pack(self.root)
        self.assertEqual(destination.read_bytes(),b"existing colleague course pack")
        self.assertEqual(old.read_bytes(),b"existing sealed release")

    def test_evidence_failure_does_not_leave_a_partial_final_archive(self):
        self.fixture()
        self.edit_json("artifacts/learn_extended/report.json",lambda d:d.__setitem__("Status","started"))
        with self.assertRaises(ValueError):
            self.bundle.build_course_pack(self.root)
        self.assertFalse((self.root/self.bundle.DEFAULT_OUTPUT).exists())

    def test_source_change_between_preflight_and_publish_is_rejected(self):
        self.fixture()
        original=self.bundle.inspect_evidence
        def inspect_then_change(root):
            evidence=original(root)
            self.write("+patworks/setup.m","changed after evidence inspection")
            return evidence
        with patch.object(self.bundle,"inspect_evidence",side_effect=inspect_then_change),self.assertRaisesRegex(ValueError,"changed|hash|mismatch"):
            self.bundle.build_course_pack(self.root)
        self.assertFalse((self.root/self.bundle.DEFAULT_OUTPUT).exists())

    def test_new_payload_file_after_preflight_blocks_publish(self):
        self.fixture()
        original=self.bundle.inspect_evidence
        def inspect_then_add(root):
            evidence=original(root)
            self.write("docs/AddedAfterPreflight.md","New documentation must be included or rejected")
            return evidence
        with patch.object(self.bundle,"inspect_evidence",side_effect=inspect_then_add),self.assertRaisesRegex(ValueError,"changed|payload|complete"):
            self.bundle.build_course_pack(self.root)
        self.assertFalse((self.root/self.bundle.DEFAULT_OUTPUT).exists())

    def test_new_matlab_test_after_preflight_blocks_publish(self):
        self.fixture()
        original=self.bundle.inspect_evidence
        def inspect_then_add(root):
            evidence=original(root)
            self.write("tests/AddedAfterPreflightTest.m","classdef AddedAfterPreflightTest\nend\n")
            return evidence
        with patch.object(self.bundle,"inspect_evidence",side_effect=inspect_then_add),self.assertRaisesRegex(ValueError,"snapshot|changed|source"):
            self.bundle.build_course_pack(self.root)
        self.assertFalse((self.root/self.bundle.DEFAULT_OUTPUT).exists())


if __name__=="__main__":
    unittest.main()

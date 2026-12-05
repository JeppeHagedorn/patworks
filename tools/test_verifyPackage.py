"""Independent synthetic archive tests for the release payload verifier."""
from __future__ import annotations

from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest
import warnings
from zipfile import ZipFile, ZipInfo

from verifyPackage import verify_report


class PackageVerificationTest(unittest.TestCase):
    def setUp(self):
        artifacts = Path(__file__).resolve().parents[1] / "artifacts"
        self.temporary = tempfile.TemporaryDirectory(dir=artifacts)
        self.root = Path(self.temporary.name).resolve()
        self.assertTrue(self.root.is_relative_to(artifacts.resolve()))
        self.addCleanup(self.temporary.cleanup)
        self.stage = self.root / "artifacts/stage"
        self.source = self.root / "artifacts/source"
        self.archive = self.root / "release/0.11.0/PATworks.mltbx"
        self.archive.parent.mkdir(parents=True)
        self.payload = {"+patworks/fixture.m": b"function y=fixture;y=42;end\n",
                        "examples/intro.m": b"answer=42;\n",
                        "examples/learn/intro.mlx": b"synthetic independent resource\n"}
        for name, content in self.payload.items():
            for parent in (self.stage, self.source):
                path = parent / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(content)
        self.report = dict(Name="PATworks (Preview)", PackageName="patworks", Version="0.11.0",
                           Identifier="c34a7296-2a27-41f3-8e54-fa8f047b7224", Summary="Native study",
                           OutputFile=str(self.archive), StageRoot=str(self.stage), PayloadRoot=str(self.source),
                           MinimumMatlabRelease="R2024b", MaximumMatlabRelease="",
                           SupportedPlatforms=dict(Win64=True, Glnxa64=False, Mac=False, MatlabOnline=False),
                           MatlabRelease="2026b", FileCount=len(self.payload), Files=list(self.payload),
                           MatlabPath=[str(self.stage), str(self.stage / "examples"),
                                       str(self.stage / "examples/learn")])
        self.definition = dict(name="patworks", version="0.11.0", id=self.report["Identifier"],
                               formerNames=[], displayName="PATworks (Preview)", summary="Native study",
                               tags=[], readme="", provider=dict(name="", organization="", email="", url=""),
                               folders=[dict(path="examples", languages=["matlab"]),
                                        dict(path="examples/learn", languages=["matlab"])],
                               dependencies=[], releaseCompatibility=">=24.2.0",
                               supportedPlatforms=[dict(platform="windows", architectures=["any"])],
                               schemaVersion="1.2.0")
        self.extensions = {"mw": {"addons": {"identifier": self.report["Identifier"],
                                               "provider": {"name": ""}}}}

    def write_archive(self, extra=None, replace=None, duplicate=None):
        members = {"fsroot/" + key: value for key, value in self.payload.items()}
        members["fsroot/resources/mpackage.json"] = json.dumps(self.definition).encode()
        members["fsroot/resources/extensions.json"] = json.dumps(self.extensions).encode()
        members.update({"[Content_Types].xml": b"<Types/>", "_rels/.rels": b"<Relationships/>",
                        "_xmlsignatures/_rels/origin.sigs.rels": b"<Relationships/>",
                        "_xmlsignatures/origin.sigs": b"", "_xmlsignatures/sig1.xml": b"<Signature/>",
                        "metadata/coreProperties.xml": b'<core xmlns="urn:test"><title>PATworks (Preview)</title><version>0.11.0</version></core>',
                        "metadata/addonProperties.xml": f'<addon xmlns="urn:test"><identifier>{self.report["Identifier"]}</identifier><description/></addon>'.encode(),
                        "metadata/configuration.xml": b'<configuration><matlabPaths><matlabPath>/</matlabPath><matlabPath>/examples</matlabPath><matlabPath>/examples/learn</matlabPath></matlabPaths></configuration>',
                        "metadata/systemRequirements.xml": b'<systemRequirements><platformCompatibility MATLABOnline="false" linux="false" mac="false" win="true"/><releaseCompatibility start="R2024b" end="latest"/></systemRequirements>',
                        "metadata/mwcoreProperties.xml": b'<mwcore><matlabRelease>R2026b</matlabRelease></mwcore>',
                        "metadata/mwcorePropertiesExtension.xml": b"<extension/>",
                        "metadata/mwcorePropertiesReleaseInfo.xml": b"<release/>"})
        files = [name.removeprefix("fsroot/") for name in members if name.startswith("fsroot/")]
        manifest = "".join(f'<fileEntry content="/fsroot/{name}" name="/{name}" type="File"/>' for name in files)
        members["metadata/filesystemManifest.xml"] = ("<fileEntries>" + manifest + "</fileEntries>").encode()
        members.update(extra or {})
        members.update(replace or {})
        with ZipFile(self.archive, "w") as archive:
            for name, content in members.items():
                archive.writestr(name, content)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore", UserWarning)
                    archive.writestr(duplicate, members[duplicate])

    def verify(self):
        return verify_report(self.report, self.root)

    def test_original_payload_and_two_generated_resources_pass(self):
        self.write_archive()
        result = self.verify()
        self.assertTrue(result["Passed"])
        self.assertTrue(result["PayloadMatchesSource"])
        self.assertEqual(result["FileCount"], 3)
        self.assertEqual(result["ArchivePayloadFileCount"], 5)
        self.assertEqual(set(result["GeneratedResources"]),
                         {"resources/mpackage.json", "resources/extensions.json"})

    def test_unknown_payload_file_is_rejected(self):
        self.write_archive(extra={"fsroot/resources/extra.json": b"{}"})
        with self.assertRaisesRegex(ValueError, "allowlist"):
            self.verify()

    def test_traversal_and_absolute_members_are_rejected(self):
        for name in ["fsroot/../escape.m", "fsroot/C:/escape.m", "metadata/../../escape", "/absolute"]:
            with self.subTest(name=name):
                self.write_archive(extra={name: b"bad"})
                with self.assertRaisesRegex(ValueError, "Unsafe"):
                    self.verify()

    def test_unexpected_outer_metadata_is_rejected(self):
        self.write_archive(extra={"metadata/install.m": b"bad"})
        with self.assertRaisesRegex(ValueError, "outer"):
            self.verify()

    def test_duplicate_archive_members_are_rejected(self):
        self.write_archive(duplicate="fsroot/+patworks/fixture.m")
        with self.assertRaisesRegex(ValueError, "[Dd]uplicate"):
            self.verify()

    def test_symbolic_link_archive_member_is_rejected(self):
        self.write_archive()
        link = ZipInfo("fsroot/link.m");link.create_system = 3;link.external_attr = 0o120777 << 16
        with ZipFile(self.archive, "a") as archive:
            archive.writestr(link, b"../../outside")
        with self.assertRaisesRegex(ValueError, "symbolic"):
            self.verify()

    def test_archive_byte_change_is_rejected(self):
        self.write_archive(replace={"fsroot/+patworks/fixture.m": b"changed\n"})
        with self.assertRaisesRegex(ValueError, "[Bb]ytes|[Ss]ize"):
            self.verify()

    def test_archive_and_stage_changes_cannot_hide_source_drift(self):
        self.payload["+patworks/fixture.m"] = b"changed together\n"
        (self.stage / "+patworks/fixture.m").write_bytes(self.payload["+patworks/fixture.m"])
        self.write_archive()
        with self.assertRaisesRegex(ValueError, "source"):
            self.verify()

    def test_generated_identity_fields_are_bound_to_the_report(self):
        for field, value in [("name", "wrong"), ("version", "0.11.1"), ("id", "wrong"),
                             ("displayName", "wrong")]:
            with self.subTest(field=field):
                original = deepcopy(self.definition)
                self.definition[field] = value;self.write_archive()
                with self.assertRaisesRegex(ValueError, "identity|[Nn]ame|version|[Ii][Dd]"):
                    self.verify()
                self.definition = original

    def test_external_required_dependency_is_rejected(self):
        self.definition["dependencies"] = [dict(name="external", id="unknown")]
        self.write_archive()
        with self.assertRaisesRegex(ValueError, "dependenc"):
            self.verify()

    def test_platform_and_release_cannot_be_weakened(self):
        self.definition["supportedPlatforms"].append(dict(platform="macos", architectures=["any"]))
        self.write_archive()
        with self.assertRaisesRegex(ValueError, "platform"):
            self.verify()
        self.definition["supportedPlatforms"].pop()
        self.definition["releaseCompatibility"] = ">=R2026b"
        self.write_archive()
        with self.assertRaisesRegex(ValueError, "release"):
            self.verify()

    def test_duplicate_contradictory_requirement_nodes_are_rejected(self):
        original = '<systemRequirements><platformCompatibility MATLABOnline="false" linux="false" mac="false" win="true"/><releaseCompatibility start="R2024b" end="latest"/>{}</systemRequirements>'
        for duplicate in ['<releaseCompatibility start="R2026b" end="latest"/>',
                          '<platformCompatibility MATLABOnline="true" linux="true" mac="true" win="false"/>']:
            with self.subTest(duplicate=duplicate):
                self.write_archive(replace={"metadata/systemRequirements.xml": original.format(duplicate).encode()})
                with self.assertRaisesRegex(ValueError, "exactly one|[Dd]uplicate"):
                    self.verify()

    def test_folder_definitions_reject_escape_extra_paths_and_java(self):
        for folder in [dict(path="../escape", languages=["matlab"]),
                       dict(path="examples/learn/source", languages=["matlab"]),
                       dict(path="examples", languages=["java"])]:
            with self.subTest(folder=folder):
                original = deepcopy(self.definition["folders"])
                self.definition["folders"] = [folder];self.write_archive()
                with self.assertRaisesRegex(ValueError, "[Ff]older|[Pp]ath|[Jj]ava|Unsafe"):
                    self.verify()
                self.definition["folders"] = original

    def test_extensions_reject_wrong_identity_or_executable_hooks(self):
        self.extensions["mw"]["addons"]["identifier"] = "wrong";self.write_archive()
        with self.assertRaisesRegex(ValueError, "[Ii]dent"):
            self.verify()
        self.extensions["mw"]["addons"]["identifier"] = self.report["Identifier"]
        self.extensions["mw"]["startup"] = {"command": "bad()"};self.write_archive()
        with self.assertRaisesRegex(ValueError, "extension"):
            self.verify()

    def test_noncanonical_report_paths_are_rejected(self):
        self.report["Files"][0] = "../outside.m";self.write_archive()
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            self.verify()

    def test_generated_readme_accepts_only_the_bound_root_readme(self):
        self.payload["README.md"] = b"Independent native package readme\n"
        self.report["Files"] = list(self.payload);self.report["FileCount"] = len(self.payload)
        for folder in (self.stage, self.source):
            (folder / "README.md").write_bytes(self.payload["README.md"])
        self.definition["readme"] = "README.md";self.write_archive()
        self.assertTrue(self.verify()["Passed"])
        for unknown in ["../README.md", "+patworks/fixture.m", "missing.md"]:
            with self.subTest(readme=unknown):
                self.definition["readme"] = unknown;self.write_archive()
                with self.assertRaisesRegex(ValueError, "readme"):
                    self.verify()
        self.definition["readme"] = "README.md";del self.payload["README.md"]
        self.report["Files"] = list(self.payload);self.report["FileCount"] = len(self.payload)
        self.write_archive()
        with self.assertRaisesRegex(ValueError, "readme"):
            self.verify()

    def test_observed_full_options_extensions_bind_guide_and_image(self):
        self.report["ToolboxImageFile"] = "logo.png"
        self.payload["logo.png"] = b"independent-image-bytes"
        self.report["Files"] = list(self.payload);self.report["FileCount"] = len(self.payload)
        for folder in (self.stage, self.source):
            (folder / "logo.png").write_bytes(self.payload["logo.png"])
        self.extensions["mw"]["addons"].update(
            gettingStarted=dict(file="../examples/learn/intro.mlx"), previewImage="screenshot.png")
        self.definition["releaseCompatibility"] = ">=24.2.*"
        configuration = b'<configuration><matlabPaths><matlabPath/><matlabPath>/examples</matlabPath><matlabPath>/examples/learn</matlabPath></matlabPaths><gettingStartedDocPath>examples/learn/intro.mlx</gettingStartedDocPath></configuration>'
        self.write_archive(extra={"metadata/primaryScreenShot.png": self.payload["logo.png"]},
                           replace={"metadata/configuration.xml": configuration})
        result = self.verify()
        self.assertTrue(result["PreviewImageMatchesSource"])
        self.write_archive(extra={"metadata/primaryScreenShot.png": b"changed-icon"},
                           replace={"metadata/configuration.xml": configuration})
        with self.assertRaisesRegex(ValueError, "image bytes"):
            self.verify()


if __name__ == "__main__":
    unittest.main()

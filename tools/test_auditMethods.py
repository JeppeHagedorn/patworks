"""Regression checks for nonvacuous Methods inventory and snapshot evidence."""
from pathlib import Path
import hashlib
import tempfile
import unittest
from unittest.mock import patch

import auditMethods as audit


class MethodsAuditTest(unittest.TestCase):
    def test_unlinked_and_linked_rows_in_both_quote_styles(self):
        html = """<article><table class='autosummary longtable'><tr>
        <td><code><span>AddNoise</span></code></td><td>Description</td></tr>
        <tr><td><a href='generated/chemotools.augmentation.IndexShift.html'>
        <code>IndexShift</code></a></td><td>Other</td></tr></table>
        <table class="longtable autosummary"><tr><td>SpectrumScale</td>
        <td>Third</td></tr></table></article>"""
        self.assertEqual(audit.Page(html).autosummary_names,
                         ["AddNoise", "IndexShift", "SpectrumScale"])

    def test_navigation_and_see_also_are_not_inventory_rows(self):
        html = """<nav><a href='generated/chemotools.augmentation.IndexShift.html'>Nav</a></nav>
        <article><table class='autosummary'><tr><td>AddNoise</td></tr></table>
        <a href='generated/chemotools.augmentation.BaselineShift.html'>See also</a></article>"""
        with patch.object(audit, "page", return_value=audit.Page(html)):
            self.assertEqual(set(audit.symbols(audit.BASE + "augmentation_methods.html")),
                             {"chemotools.augmentation.AddNoise"})

    def test_helper_names_are_qualified(self):
        html = """<article><table class='autosummary'>
        <tr><td>check_metadata_function</td></tr><tr><td>add_offset</td></tr>
        <tr><td>chemotools.adaptation.functions.subtract_reference</td></tr>
        </table></article>"""
        with patch.object(audit, "page", return_value=audit.Page(html)):
            self.assertEqual(set(audit.symbols(audit.BASE + "adaptation_methods.html")), {
                "chemotools.adaptation.validation.check_metadata_function",
                "chemotools.adaptation.functions.add_offset",
                "chemotools.adaptation.functions.subtract_reference"})

    def test_idless_signatures_and_void_elements(self):
        html = """<article><dt class='sig sig-object py'><span>class </span>
        <span>chemotools.scatter.StandardNormalVariate</span></dt>
        <dt class='sig sig-object py'><span>fit</span>(<em>X<wbr/>, y<br> = None</em>)</dt>
        <dt id='transform' class='sig sig-object py'><span>transform</span>(X)</dt></article>"""
        signatures = audit.Page(html).signatures
        self.assertEqual(set(signatures), {"chemotools.scatter.StandardNormalVariate", "fit", "transform"})
        self.assertEqual(signatures["fit"], "fit(X, y = None)")

    def test_malformed_rows_and_missing_article_fail(self):
        for html in ["<nav>only navigation</nav>",
                     "<article><table class='autosummary'><tr><td>Class with ?</td></tr></table></article>"]:
            with self.subTest(html=html), self.assertRaises(ValueError):
                audit.Page(html)

    def test_wrapper_detects_dropped_rows_and_new_subgroups(self):
        html = """<article><a href='augmentation_methods.html'>Methods</a>
        <a href='extra.html'>New subgroup</a>
        <a href='generated/chemotools.augmentation.AddNoise.html'>Noise</a>
        <a href='generated/chemotools.augmentation.IndexShift.html'>Shift</a></article>"""
        with patch.object(audit, "page", return_value=audit.Page(html)):
            result = audit.wrapper_disagreement("augmentation", ["chemotools.augmentation.AddNoise"])
            self.assertEqual(result["WrapperOnly"], ["chemotools.augmentation.IndexShift"])
            self.assertEqual(result["UnexpectedSubpages"], ["extra"])

    def test_matching_wrapper_passes_and_empty_wrapper_fails(self):
        html = """<article><a href='augmentation_methods.html'>Methods</a>
        <a href='generated/chemotools.augmentation.AddNoise.html'>Noise</a></article>"""
        with patch.object(audit, "page", return_value=audit.Page(html)):
            self.assertIsNone(audit.wrapper_disagreement("augmentation", ["chemotools.augmentation.AddNoise"]))
        with patch.object(audit, "page", return_value=audit.Page("<article></article>")):
            self.assertIsNotNone(audit.wrapper_disagreement("augmentation", []))

    def test_unrecorded_missing_and_modified_snapshot_fail(self):
        url = audit.BASE + "index.html"
        data = b"<article>snapshot</article>"
        entry = dict(URL=url, HTTPStatus=200, SHA256=hashlib.sha256(data).hexdigest(), Bytes=len(data))
        (audit.ROOT / "artifacts").mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=audit.ROOT / "artifacts") as folder:
            with patch.object(audit, "CACHE", Path(folder)):
                self.assertTrue(audit.cache_errors([], [url]))
                self.assertTrue(audit.cache_errors([entry], [url]))
                path = audit.cache_name(url)
                path.parent.mkdir(parents=True)
                path.write_bytes(data)
                self.assertEqual(audit.cache_errors([entry], [url]), [])
                path.write_bytes(data.replace(b"snapshot", b"tampered"))
                self.assertTrue(audit.cache_errors([entry], [url]))


if __name__ == "__main__":
    unittest.main()

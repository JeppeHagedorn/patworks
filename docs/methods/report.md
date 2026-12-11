# Reports

`patworks.report`: One-call calibration and classification reports, and a report builder.

Guides: [Reports: hand over a calibration in one file](../REPORTS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.report.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`calibration`](../../+patworks/+report/calibration.m) | function | Report a fitted regression model in one call: data, errors, diagnostics | `CrossValidation`, `Splits`, `Template`, `Search`, `Bootstrap`, `Response`, `Units`, `GroupColumn`, and 10 more |
| [`classification`](../../+patworks/+report/classification.m) | function | Report a fitted classifier in one call: confusion, class metrics | `CrossValidation`, `ClassColumn`, `GroupColumn`, `Title`, `Author`, `Notes`, `Sections`, `OutputFile`, and 5 more |
| [`Report`](../../+patworks/+report/Report.m) | class | Build a report from text, tables, figures and metrics, then save it | `Subtitle`, `Author`, `Resolution` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.

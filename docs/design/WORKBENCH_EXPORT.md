# Workbench study export: a portable, auditable bundle

**Methods:** `exportStudy(ws, folder, Name=Value)` of
`patworks.app.WorkflowState` (and so of the Workbench's state) and
`patworks.app.replayStudy(folder, Data=d)`.
**Scope:** the non-visual export of one workflow and its verified replay in a
fresh MATLAB session. Desktop behaviour (exposure tracking when results are
first shown, redraw failures, cancellation and identity across windows) needs
a graphics host and is out of scope here.
**Builds on:** `generateCode(ws)` (the executable script, unchanged), the
replay fixes of the CV design, sample weights and fitted-model provenance
(`setModel` checks `CV.Splits`, `PooledWeights` and `Fitted`), and
`patworks.internal.handoffFileHash` (streaming SHA-256 of a file, .NET, Java
or pure MATLAB).

## 1. Questions answered

1. Can someone else, on another computer, in a fresh session, make the same
   model from the same data and get the same numbers?
2. If not, *what* differs (a source row, an axis value, a split membership,
   the response, the script, a stored file) and what should they do?
3. Which parts of the workflow were current when it was exported, which were
   stale, and what was deliberately left out?

## 2. Bundle layout

`exportStudy` writes a new folder (it never writes into a folder that holds
anything):

| Path | Contents |
| --- | --- |
| `manifest.json` | the record (section 3); written last |
| `study.m` | a short header that loads `data/original.mat` when the data variable is not in the workspace (or stops with `patworks:app:StudyNeedsData` for referenced data), then `generateCode(ws)` unchanged |
| `data/original.mat` | the original `SpectralData` as one variable named `ws.DataName` (copy mode only) |
| `data/rows.csv` | one line per original row: `Row`, `XSHA256`, `YSHA256`, `Kept` (by the curation), `CalibrationRow` (its number among the calibration rows, 0 if none), `SampleID`, `Role` |
| `data/axis.csv` | `Index`, `Value` (`%.17g`, exact), `Kept` (by the cut ranges) |
| `study.mat` | the values of the *current* stages: `curation`, `splits`, `splitsScheme`, `recipe`, `selection`, `model`, `fitted`, `cv`, `cvOptions` (resolved), `explore`, `diagnostics`, `validation` |
| `tables/cv_predictions.csv` | every held-out appearance: `Appearance`, `Fold`, `CalibrationRow`, `SampleID`, `Truth`, `Predicted`, `Weight` |
| `tables/cv_folds.csv` | `Fold`, `Score` |
| `tables/diagnostics_<Field>.csv`, `tables/validation_<Field>.csv` | each table-valued field of an accepted, current Diagnostics or Validation result |

The CSV tables are for reading and auditing; exact values are in
`study.mat`. All paths in the manifest are relative to the bundle, so the
folder can be moved or copied as a whole.

## 3. Manifest

`manifest.json` (UTF-8, pretty-printed) holds:

* `Format` `"patworks-study"`, `FormatVersion` 1, `Complete` true.
* `Created` (UTC, ISO 8601), `MATLAB` (`Version`, `Release`, `Platform`),
  `PATworks` (`patworks.version`).
* `DataName`, `Task`, `Response`.
* `Data`: `Mode` (`"copy"` or `"reference"`), `File` (the copy, or empty),
  `Sources` (the original input files given with `Sources=`: location as
  given and resolved, bytes, SHA-256), `Provenance` (the `SpectralData`
  provenance struct, reduced to JSON-safe values), `Name`, `AxisName`,
  `AxisUnits`, `ResponseNames`, `ResponseUnits`, sizes, the axis range, and
  `Hashes` (section 4).
* `Curation`: the excluded scans (`SampleID`, `Occurrence`, `Reason`), the
  cut ranges, the number of rows and columns kept.
* `Stages`: one entry per stage of `WorkflowState.StageNames` with `Status`
  (`empty`, `done`, `stale`), `InScript` (`run`, `comments`, `none`) and
  `Exported` (whether its value is in `study.mat`) and a note.
* `Splits`: `Status`, the makeSplits options (scalars written out, vectors
  named), and `Folds`: for every fold, in order, `Train`, `Validation` and
  `Gap` as calibration-row numbers in the stored order.
* `Seeds`: the makeSplits `Seed` (if any) and the `crossValidate` `Seed`.
* `Recipe`, `Selection`, `Model`: constructor code of the unfitted objects.
* `CV`: `Score`, `FoldScores`, `Scoring`, `Aggregation`, `Seed`, the
  resolved `crossValidate` options (`SampleWeights` in calibration-row order,
  as restored by the replay fix), and `InScript` (false when the weights
  cannot be written and the script only comments the call).
* `Reference`: `Rows` (calibration rows, spread over the calibration set,
  `ReferenceRows=` of them, default 5), their `SampleIDs` and the
  `Predictions` of `ws.Fitted`.
* `Tolerance`: `Prediction` and `Score`, both relative 1e-8 of
  `max(1, |reference|)` (the same bound `setModel` uses to check a fitted
  model).
* `TestRowsSeen`, `Omitted` (what is deliberately not in the bundle, with
  reasons) and `Files` (path, bytes, SHA-256 and role of every other file).

## 4. Data fingerprints

Hashes are SHA-256 of canonical bytes, never of a MAT file (MAT headers hold
a time stamp, so two saves of one value differ):

* `X`: the spectra as doubles in row-major order; per row the same for that
  row (`data/rows.csv`).
* `Axis`: the axis values as doubles.
* `Y`: the responses as doubles in row-major order (per row in
  `data/rows.csv`); empty responses hash the empty message.
* `SampleID`, `Role`: the text joined by line feeds as UTF-8 (`<missing>`
  for a missing value; no `Role` column hashes the empty message).
* `Classes`: the class labels as text (classification only).

Bytes are those of MATLAB's native (little-endian) doubles; `-0` and `0`,
or two NaN payloads, are different data. The digest uses
`java.security.MessageDigest` when Java is available (as
`handoffFileHash` does) and otherwise writes the bytes to a temporary file
and hashes it with `patworks.internal.sha256File`; both give the same
digest.

## 5. Writing safely

1. Refuse a destination that is a file or a folder with anything in it:
   `patworks:app:StudyExists`. An empty folder is used.
2. Make everything that can fail first (the script, the fingerprints, the
   reference predictions).
3. Write into a temporary sibling folder (`tempname(parent)`), the manifest
   last, then rename it to the destination. A failure deletes the temporary
   folder and leaves the destination as it was
   (`patworks:app:StudyWrite`), so no half bundle claims to be complete.

The workflow state itself is a value and is not changed by an export.

## 6. Replay and verification

`replayStudy(folder)` (data from `data/original.mat`) or
`replayStudy(folder, Data=d)` (required for referenced data) runs, in
order, and stops at the first mismatch with a named error that says what
differs and how to recover. It never writes into the bundle, so a failed
replay leaves the study as it was.

| Step | Mismatch |
| --- | --- |
| read the manifest (format, completeness) | `StudyNotFound`, `StudyFormat` |
| data: copy or `Data=` | `StudyNeedsData` |
| recorded source files, when present at their location | warning `StudySourceChanged` (the content hashes decide) |
| number of rows, then spectra by row | `StudySourceRows` (names the rows and SampleIDs) |
| number of columns, axis values | `StudyAxis` (names the first index, both values) |
| SampleIDs and roles | `StudySamples` |
| responses (and class labels) | `StudyResponse` (names the rows) |
| `study.m` against its SHA-256 | `StudyScript` (also when it fails to run) |
| run the script; its `splits` against `Splits.Folds`, fold by fold, training, validation and gap rows in order | `StudySplits` (names the fold, row and both sets) |
| `predict(fitted, cal.rows(Reference.Rows))` and the stored `fitted` of `study.mat` against `Reference.Predictions` | `StudyPrediction` |
| `cv.Score` and `cv.FoldScores` against `CV.Score` and `CV.FoldScores` | `StudyScore` |
| every other file of `Files` against its SHA-256 | `StudyFileChanged` |

Stages that were stale are comments in the script and are not checked as if
current: the report says "skipped". The result holds the manifest, the
script's variables, the replayed reference predictions and a `Checks` table
(`Check`, `Status`, `Detail`).

Recovery, in every message: replay with the data the study was exported
from; if the data (or the design) was meant to change, open the workflow on
it and export a new study. A bundle edited after export should be restored
from its original copy.

## 7. What is deliberately not exported

* Figures and report outputs: the windows write their own reports
  (`writeReport`); they are views, not inputs to the model.
* `Restores` (window layout), stamps and revisions: bookkeeping of the
  session.
* An Explore map from UMAP or t-SNE (not written by `generateCode`).
* The value of a stale stage: it was made from other inputs; it is listed
  in `Stages` with `Exported=false`.
* In reference mode, the raw spectra and responses. Derived values remain
  (the fitted model's parameters, CV truth and predictions, the reference
  predictions, SampleIDs in `rows.csv`): a study whose responses or IDs are
  confidential must not be shared as it is.
* The Diagnostics and Validation tables are exported as CSV; their
  windows' **Copy as code** is not re-run on replay.

## 8. Tests

`tests/AppStudyExportTest.m`, no graphics, beer data, the public setters:
full export and replay (predictions, CV score, fitted model), relocation of
the folder, the four tamper trials (bundled source row, axis value, split
membership in the manifest, response) each with its own identifier and the
bundle unchanged afterwards, reference mode (no data copied, hashes only,
`StudyNeedsData`, a changed source file warns), a stale model (marked, not
replayed, no reference), refusal to overwrite, and a weighted CV whose
replayed score is recomputed in the test from the predictions and weights
(2.30857889437, NumPy, as in `AppWorkflowStateTest`).

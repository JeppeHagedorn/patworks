# PATworks GUI, Phase 3 design (draft)

> Historical design record (written before Phase 3 was built). Where it and
> the code or `docs/APPS.md` disagree, the code and `APPS.md` win; owner
> overrides and later decisions are listed in `PHASE3_STATUS.md`.


I read the spec, `docs/APPS.md`, the shared base on `main` (`057a2e8`), the windows on all five Phase 2 branches (all branched from `057a2e8` and none merged yet), the inspectors, and `+diagnostics`, `+outliers` and `+validation`.

## 0. Problems that will hurt the Workbench

These come before any new window.

1. **The same field name means different things across windows.**
   - `Model` is an unfitted Pipeline in Model and Classification, a fitted PCA in Explore, and a catalogue *name* option (`Model="PLS"`) in both constructors.
   - `Test` holds transformed spectra in Preprocessing but predictions in Model and Classification.
   - `Fitted` is the fitted recipe in Preprocessing but the fitted model in Model.
   - `Preprocessing` (the input recipe) and `Recipe` (the output recipe) sit side by side in VariableSelection's result.
2. **The CV defaults differ, and two of them leak.**
   - Model: `makeSplits(N, NumFolds=5)`, which is shuffled kfold.
   - VariableSelection: venetian 5, or group-by-SampleID when IDs repeat.
   - Classification: stratified, K = min(5, smallest class).
   - Model and Classification ignore replicate scans, so replicates of one specimen land on both sides of a fold. If CVScheme is skipped, selection stability and RMSECV come from different folds.
3. **Inconsistent result shapes and inputs.**
   - CVScheme's `result()` is a bare split struct; every other window returns a struct.
   - `Curation=` is accepted by Data and CVScheme (typed `patworks.Curation`) and by Explore (untyped, default `[]`). VariableSelection, Model, Classification and Preprocessing don't take it at all.
4. **A window can't be reopened as it was.**
   - CVScheme reopened on its own splits shows "supplied" and loses Method and NumFolds.
   - Model and Classification lose settings, grid and chosen value.
   - VariableSelection loses its runs.
5. **VariableSelection breaks the contract.** Its result is "isequal except a VIP model factory anonymous function". The Workbench equivalence and MAT round-trip will fail on it.
6. **VariableSelection's "ranges" decision appends `IndexSelector(Features=keep)`.** This is a column mask. If Curation later changes the cut ranges, the mask silently selects the wrong columns.
7. **Preprocessing `Recipe=` rejects non-catalogue steps** (`UnsupportedStep`). Reopening it with VariableSelection's recipe, which ends in a selector, fails. The state must keep the recipe and the selection separately.
8. **Explore's `Selection` is a list of SampleIDs.** It is ambiguous for replicate scans, which breaks the Phase 1A per-scan rule.
9. **Click handling is duplicated and inconsistent.** Model and Classification select on *press* (`ButtonDownFcn`, 5 % radius), so a pan that starts on a point selects it. ScatterView and SpectraView act on release (4 % / ≤3 px), as §2 decided.
10. **Generated-code fragments collide.** Preprocessing and Model both define `fitted`. Model and VariableSelection expect `recipe` and `splits` to exist. VariableSelection defines `selection`, not `recipe`.
11. **The spec is out of date.** The §2 catalogue lacks Explore and Classification.
12. **Five branches conflict on the same shared files:** `Contents.m`, `functionSignatures.json`, `minimal_calls.json`, `tools/appGalleryStates.m`, `APPS.md`, `CHANGELOG.md`, `doc/html`.

## 1. `patworks.app.Diagnostics`

**Scope: Explore versus Diagnostics.** Explore is *unsupervised and before modelling*: PCA, UMAP or t-SNE of the data, and the PCA T²/Q. Diagnostics is *one fitted supervised model*. It shows:
- that model's latent space (PLS or PCR LVs, labelled "PLS · 4 LV T²" so it is never confused with Explore's PCA);
- the y side;
- contributions in the model's input space, after the recipe;
- flagging with reasons.

It has no PCA, UMAP or t-SNE, and Explore gets no y residuals.

**Inputs:** `app = patworks.app.Diagnostics(fitted, data, Name=Value)`.
- `fitted` is the fitted Pipeline, i.e. `result().Fitted` of Model or Classification.
- `data` is the curated SpectralData with roles, or X, Y with `Test=`/`TestY=`.
- Options: `CV=` (crossValidate result, for CV residuals), `Response=`, `Confidence=0.95`, `Flags=` (resume), `Restore=`, `VariableName`, `Title`, `Position`, `Visible`.

**Views** (one `tiledlayout`; selection is linked across all of them):
1. **Influence map** (ScatterView). Axes are picked from the per-sample table. The default for latent regression is leverage against studentized residual (Williams plot), with limits shown as coral aids. "T² vs Q" of *this model* is the alternative.
2. **Residuals** (ScatterView). Fit, CV and test residuals against reference, row order or any Samples column (time, batch), with cohort markers.
3. **Sample drill-down** (SpectraView), with a toggle:
   - Q and T² contributions of the selected sample (`modelContributions`, computed once for all rows, so a click only indexes and stays ≤150 ms);
   - its preprocessed spectrum against the calibration mean;
   - its LV path (`latentDiagnostics`, Q and T² against the number of components).
4. **Sample table** (uitable), sortable "most atypical first" like Data. Arrow keys move the selection.

**Flagging.** `flag(app, rows, reason)` and `unflag(app, rows)`. The reason box is pre-filled with the statistics at that moment ("Q/Qlim 2.3; Cook's 0.41"), and the user edits it. Nothing is flagged automatically, and the limits are aids only. Flagging a test row records "seen in test" in the reason.

**Output.** `result()` returns:
- `Table`: per sample, with Row, SampleID, Occurrence, Cohort and the statistics;
- `Limits`;
- `Flags`: Row, SampleID, Occurrence, Cohort, Reason;
- `Curation`: a *proposal* built with `patworks.Curation().excludeRows(..., Reason=)`. It is never applied; the Workbench hands it to Data for the decision, so Data stays the only window that curates;
- `Restore`.

**Capability by model** comes from a new `Diagnostics` field in the catalogue entry:
- PLS: everything;
- PCR and MLR: leverage, Cook's, Q/T²;
- LS-SVM, k-NN and other non-latent models: residual views only. The other tiles say so plainly through `setPrompt`; nothing is hidden.
- Classification in Phase 3: PLS-DA (LV-space T²/Q, misclassified rows in the table). SIMCA per-class contributions are deferred until `modelContributions` takes one class model.

**Speed.** Cook's distance uses `Method="conditional"`. "refit" is an explicit, cancellable button.

**Numerics.** The window must not call `+diagnostics/+internal/outlierTriage`. Promote it to a public `patworks.diagnostics.sampleDiagnostics(model, data, ...)` that returns the table. The window and its generated code then make the same single call, so they are `isequal`.

## 2. `patworks.app.Validation`

**Inputs:** `app = patworks.app.Validation(fitted, data, Name=Value)`.
- `data` has roles; `Cohort="test"` or `"validation"` picks the rows.
- Options: `CV=`, `Baseline=` (another fitted model), `StudyColumns=` (map Samples columns to ReportID, Day, Analyst, …), `Units`, the limits of `assessMethodPerformance` (BiasLimit, ErrorLimit, …), `Restore=`.

**Views** (segmented):
- **Prediction.**
  - Predicted against reference per cohort (ScatterView with a y = x line) and residuals against reference.
  - A statistics table from `patworks.metrics.regressionStatistics`: rows are calibration fit, CV, test and validation; columns are N, RMSE(P), bias, SEP, R², slope, intercept, Syx.
  - For classification: confusion matrix plus `classificationReport`.
- **Compare.** `pairedModelComparison` against `Baseline`. Hold the current model for comparison, as CVScheme does.
- **Method performance.** The study table is assembled from test predictions, references and the mapped columns; this is plain table construction, written out in the code. Then `assessMethodPerformance`, its criteria editable in a SettingsForm, and its plot drawn into a tile.
  - Edits must meet the 300 ms budget. If `NumSimulations=200` misses it, simulation runs on Apply only.
  - This view supersedes `validation.methodPerformanceApp`, which also removes a GuiIndependenceTest exemption.

**Reports.** `writeReport(app, kind, folder)` with kinds "validation", "model", "comparison" and "methodPerformance". "model" is offered for PLS only, because `writeModelReport` is PLS-only and takes numeric X and Y; the button is disabled with a tooltip otherwise. Folders written are listed in `result().Reports`, and `generateCode` emits the calls with `outputRoot` defined at the top. Equivalence tests use a fresh temp folder.

**Output.** `result()` returns Statistics, Predictions (Row, SampleID, Cohort, Reference, Predicted, Residual), Comparison, Assessment, Reports and Restore.

**No choices are made here.** The window has no tuning controls and cannot exclude anything.

## 3. Workbench

**`patworks.app.WorkflowState`** is a value class with no graphics; it is usable and testable without a window. Properties:
- `Original` and `DataName`;
- `Curation`, with `Data` derived from it (Dependent: `Curation.apply(Original)`, never stored twice);
- `Splits` and `SplitsScheme`;
- `Recipe` (preprocessing only) and `Selection` (Kind "selector" or "ranges", Step, Ranges in axis units), kept separate because of §0.7;
- `Task` ("regression" or "classification");
- `Model` (unfitted), `Fitted`, `CV`;
- `Flags` and `Validation`;
- `Stages`: one record per stage with Window, Options, Restore, Code, Result, InputStamp, Status;
- `TestSeenAt`;
- `FormatVersion`.

**Methods** (each returns a new state):
- `accept(state, stage, result)` stores the result and marks downstream stages *stale* when their InputStamp no longer matches. A Curation change makes Splits, Selection, Model, Diagnostics and Validation stale; the unfitted Recipe stays valid unless it is axis-dependent.
- `generateCode(state)`, `save(state, file)` and `WorkflowState.load(file)` (a MAT file; no handles and no anonymous functions, which needs §0.5 fixed).

**Window `patworks.app.Workbench(data | Workflow=ws)`:**
- **Sidebar:** the stages in workflow order: Data → Explore → CV scheme → Preprocessing → Variable selection → Model / Classification → Diagnostics → Validation. Each shows its status (not started / done / stale in coral / skipped) and a one-line summary ("2 excluded · 1 cut", "PLS 4 LV · RMSECV 0.41"), with **Open** and **Clear**.
- **Plot area:** the assembled script, read-only. The Workbench has no plots of its own.
- **Launch:** opening a stage builds that window from the state (data, `Recipe=`, `Splits=`, `VariableName=`, `Restore=`) and adds a `Committed` listener (`own()`). The listener calls `transact("Accepted Model", accept(...))`, so hand-offs are undoable in the Workbench. It never uses the blocking `pick`.
- **One child window at a time,** placed over the Workbench. Several floating uifigures are painful on MATLAB Online on an iPad.
- **Closing** the Workbench closes the child (with a prompt if it has unsaved changes) and deletes the listeners.
- **Flags:** "Review flags in Data" opens Data with `Curation=` set to the current curation merged with the Diagnostics proposal.
- **Reproducibility:** `eval(generateCode(wb))` reproduces every result field of the state, `isequal`.
- **Honesty:** a model accepted after `TestSeenAt` puts a comment in the script and a note in Validation. Nothing is blocked.

**Script assembly.** The script is each stage's stored fragment, joined by glue lines that are plain assignments only. For example `fittedRecipe = fitted;` after Preprocessing, and `recipe = selection.Recipe;` before Model. Every window must take the data name through `VariableName` and use the fixed input names `recipe` and `splits`.

**The Workbench must NOT:**
- fit, transform, predict or score anything;
- open the next stage automatically;
- rerun stale stages (it shows them, and the user reopens them);
- choose defaults the windows don't show;
- offer any setting that no window has;
- curate anywhere but in Data.

**Uniform hand-off contract** (renames are allowed: the apps are still experimental):

| Constructor option | Meaning |
| --- | --- |
| `Curation=` | `patworks.Curation`, typed the same everywhere |
| `Recipe=` | unfitted preprocessing Pipeline |
| `Splits=` | makeSplits struct |
| `Restore=` | reopen the window exactly as it was |
| `Estimator=` | catalogue name; renamed from `Model=` |

| Result field | Meaning |
| --- | --- |
| `Data` | data worked on |
| `Recipe` | output recipe; drop VariableSelection's `Preprocessing` field |
| `Splits` | CVScheme returns `struct(Splits, Checks, Scheme, Restore)` |
| `Model` | unfitted full Pipeline (Explore's becomes `PCA`) |
| `Fitted` | fitted counterpart of the window's main output |
| `TestProcessed` / `TestPredicted` | replace the two meanings of `Test` |
| `Samples` | table of Row, SampleID, Occurrence; replaces Explore's `Selection` |
| `Restore` | in every result |

**Default splits:** one shared `+app/+internal/defaultSplits(cal, Task)`. It groups by SampleID when IDs repeat, stratifies for classes, and is otherwise venetian 5. The code it writes is an explicit `makeSplits` call.

## 4. Classic inspectors

- **PCAInspector:** supersede and deprecate. Explore covers scores, loadings, T²/Q and linked selection; Diagnostics covers contributions and LV paths. Deprecate in the docs now and add a `patworks:deprecated` warning in v1.x. `patworks.inspect` keeps returning the inspector until removal, because changing its return type silently would break code.
- **PLSInspector:** supersede and deprecate *after a parity checklist*: outlier triage, Cook's distance, inner relations and the validation statistics getters. Inner relations go into Diagnostics as an extra drill-down view; the statistics move to Validation and `patworks.metrics`. With 1491 lines and many public getters, deprecation needs a migration table in the docs.
- **PreprocessingInspector:** keep, as classic, unchanged. It reviews an already *fitted* pipeline of *any* steps without refitting. The app rejects non-catalogue steps, so it can't do this yet. Revisit if Preprocessing gains a read-only mode for fitted pipelines.
- **ScreeningInspector:** keep. It has no app counterpart (screenPLS). Add `recipeOf(ID)`, which returns the unfitted Pipeline for `Model(…, Recipe=)`, so its `createPLSInspector` path can retire along with PLSInspector.
- **validation.methodPerformanceApp:** supersede with Validation's method-performance view, and deprecate.

## 5. Shared-base refactors

1. **`EstimatorCatalogue`.** `ModelCatalogue` and `ClassifierCatalogue` have the same static helpers (lookup, defaults, build, constructorText, gridValues, gridText, literal). Merge them into one class with `entries(task)` and the superset descriptor: Fixed, Kind, View, Suggest, plus the new `Diagnostics` field.
2. **ScatterView everywhere.** Move Model's and Classification's predicted, residual and model plots onto it, which deletes their `clickAt`/`onPlotPress`. Add `setDiagonal` and a single click tolerance (release, ≤3 px movement, as SpectraView).
3. **`SampleSelection`.** Rows with SampleID and Occurrence keys, and one "S017 · row 17 · scan 2" text. Data, Explore, Model, Classification and Diagnostics each have their own copy today.
4. **`WindowInput`.** The bundled-data default, SpectralData or matrix input, the role split, `inputname`, and the code lines for loading and splitting. Every window reimplements these, and the Workbench needs them uniform.
5. **AppWindow.** Add the `Restore` plumbing: `restoreState` and a protected `restoreFields`.
6. **Non-GUI work:**
   - public `diagnostics.sampleDiagnostics`;
   - an axis-unit multi-range option `RangeSelector(Ranges=[a b; c d])` to replace VariableSelection's IndexSelector;
   - a clear error when `writeModelReport` gets a non-PLS model.
7. **Split `tools/appGalleryStates.m` into one file per window,** so the conflicts in §0.12 don't recur.

## 6. Build plan

**Step 0 (coordinator, sequential).** Merge Phase 2 in this order: cv, vs, model, explore, class. Explore also touches `plot.scores` and `outliers.scoreEllipse`; class touches SIMCA and `metrics`. Then split the gallery file and update GUI_SPEC §2.

**Step 3a (parallel, disjoint files):**
- **A, base:** `+app/+internal/*` (EstimatorCatalogue, ScatterView changes, SampleSelection, WindowInput, defaultSplits, the Restore support in AppWindow), plus all of `Model.m` and `Classification.m` (the ScatterView port and their renames), with their tests.
- **B, numerics:** `+diagnostics/sampleDiagnostics.m`, `+preprocessing/RangeSelector.m`, the `writeModelReport` guard, and fixtures pinning the numbers.
- **C, contract:** Data, Preprocessing, CVScheme, VariableSelection and Explore: renames, `Restore`, the VIP `isequal` fix, the switch to RangeSelector (which needs B, so it is the last commit), and adoption of `defaultSplits` and `SampleSelection` (which need A, so rebase on A).

**Step 3b (parallel, after 3a):**
- **D:** `Diagnostics.m`.
- **E:** `Validation.m` and the methodPerformanceApp deprecation.
- **F:** `WorkflowState.m` and `Workbench.m`. F can start WorkflowState and its tests against the brief's contract during 3a.

**Step 3c:** inspector deprecation docs and migration table, `.mltbx` packaging check, `ownerCheckApps` and the benchmark on the owner's iPad.

Shared registry files (`Contents.m`, `functionSignatures.json`, `minimal_calls.json`, `CHANGELOG.md`, `APPS.md`): each builder edits only its own entries, and the coordinator resolves conflicts at merge.

**Risks:**
- **Open time and MAT size.** Reopening Model or VariableSelection reruns CV unless `Restore` carries the curves and runs, which are kept only while the stamps match. CV results that keep FittedModels make the saved state large; strip them if `crossValidate` allows it (not verified).
- **iPad window management.** Hence one child window at a time.
- **Script equality across fragments.** Seeds are explicit, and the glue is the only coupling, so test the full `eval` for both regression and classification workflows.
- **Diagnostics budget.** On 500 × 2000, contributions for all rows are about 1e6 doubles, which is fine. Conditional Cook's must stay well under the 3 s open budget; measure it, don't assume it.
- **Branch drift.** 3a renames touch every window: merge 3a before any new Phase 2 fix lands.

### Critical Files for Implementation
- /home/user/patworks/+patworks/+app/+internal/AppWindow.m
- /home/user/patworks/docs/design/GUI_SPEC.md
- `origin/claude/gui-phase2-explore:+patworks/+app/+internal/ScatterView.m`
- `origin/claude/gui-phase2-model:+patworks/+app/+internal/ModelCatalogue.m` (merge with `origin/claude/gui-phase2-class:+patworks/+app/+internal/ClassifierCatalogue.m`)
- `origin/claude/gui-phase2-vs:+patworks/+app/VariableSelection.m` (VIP `isequal` problem, IndexSelector ranges, default splits)
- /home/user/patworks/+patworks/+diagnostics/+internal/outlierTriage.m (to promote to public)
- /home/user/patworks/+patworks/Curation.m (the Diagnostics flag proposal and the Workbench state)

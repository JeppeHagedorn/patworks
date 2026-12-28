# PATworks GUI specification

Status: **draft for owner approval** (2026-12-09). Scope: the interactive
layer of PATworks up to v1.0. Owner decisions are marked *(owner)*; everything
else is the coordinator's proposal and can be overruled.

## 1. Product shape

- **Small, single-purpose windows** *(owner)*. Each opens from the command
  line on plain inputs, does one job visually (drill into preprocessing, pick
  components, triage outliers, …) and hands back ordinary PATworks objects, so
  the user returns to scripting with a result rather than a session.
- **One optional wrapper, the Workbench** *(owner)*. It holds the shared
  workflow state (data and cohorts, recipe, model, validation settings),
  launches the single-purpose windows in workflow order and receives what they
  commit. It adds no numerics of its own and has no capability the windows
  lack.
- **Audience** *(owner)*: chemometricians, from code-first to code-light.
  Dense, fast, keyboard-friendly, honest numbers; no wizards or hand-holding.
  Teaching value comes from strong visuals and from "Copy as code".
- **GUIs are optional** *(owner)*. Every toolbox function runs without them and
  gives the same result (§4).

## 2. Window catalogue

Workflow order *(owner)*: **Data → Preprocessing → Variable selection →
Model**, with the CV-scheme viewer usable from any step that validates.

| Window | Job | Takes | Returns | Phase |
| --- | --- | --- | --- | --- |
| `patworks.app.Data` | First look at the spectra: quick raw / SNV / autoscaled view toggle, cut spectral regions and soft-exclude spectra by hand (never automatic), assign cohorts | `SpectralData` or `X` (+`y`, `Axis`) | curated `SpectralData` + `Curation` record (original kept) | 1 |
| `patworks.app.Preprocessing` | Build and inspect a preprocessing recipe | data (+ starting `Pipeline`) | unfitted `Pipeline` recipe, fitted pipeline, processed data | 1 (from `PreprocessingApp`) |
| `patworks.app.CVScheme` | Small viewer: folds as a sample × fold map, group/batch integrity, y and cohort spread per fold; compare schemes | `makeSplits` options or a splits struct, data | splits struct (`makeSplits` call as code) | 2 |
| `patworks.app.VariableSelection` | Choose selector(s) and settings, run them inside CV, show selection frequency and stability over the spectrum, propose excluded regions | data + recipe + splits | proposed ranges / mask, selector recipe step, stability result | 2 |
| `patworks.app.Model` | Choose model type and components with cross-validation; predicted vs actual | data + recipe (+ selection) + splits | unfitted and fitted `Pipeline` with estimator, CV result | 2 |
| `patworks.app.Explore` | Exploratory look at a data set: PCA scores with the T² ellipse, UMAP or t-SNE map, loadings, T² vs Q; select samples linked across views | `SpectralData` or `X` (+ recipe, `Curation`) | fitted PCA model, T²/Q limits, the map, selected samples | 2 |
| `patworks.app.Classification` | Choose a classifier (PLS-DA, SIMCA, SVM-DA, k-NN) and its tuning value by cross-validation; confusion matrix, per-class report, Coomans and score plots | data with a class column + recipe + splits | unfitted and fitted `Pipeline` with classifier, CV result, per-class reports | 2 |
| `patworks.app.Diagnostics` | Scores, loadings, T²/Q, influence; select and flag samples | fitted model + data | selection (table of rows and reasons) | 3 (successor of the PCA/PLS inspectors' window set) |
| `patworks.app.Validation` | Statistics per cohort (calibration fit, CV, test, validation), predicted vs reference, paired comparison with a baseline, method performance of a PATworks model (`validation.methodPerformanceApp` stays for study tables from any method), reports on request; fits nothing | fitted model + data with roles (+ CV, baseline, study columns) | statistics table, predictions, comparison, assessment, reports written | 3 |
| `patworks.app.Experiment` | Plan an experiment: factors, goal, runs, what the plan can show; enter results | a `FactorSchema` or a plan (+ results) | plan, run sheet and results | 1.3 |
| `patworks.app.ResponseSurface` | Models of the results, response surface, best setting and its check with new runs; which runs to make next and when to stop (1.4) | plan + results | models, goals, setting, prediction and check, suggested runs, extended plan and results | 1.3, 1.4 |
| `patworks.app.Workbench` | Wrapper: state, workflow navigation, launch windows, export the whole script | anything above | a `WorkflowState` value and a script | 3 |

### Response surface: page Next runs (1.4)

- **One sentence on top** says what to do now, over the whole life of the
  experiment. The words of an answer are those of `patworks.doe.suggestRuns`; the
  window only replaces the names of its options by those of the controls.
- **Nothing is computed before the user asks**: not when the window or the page
  opens, and not after runs were added. Only **Suggest runs** takes long; it can be
  stopped, and all other changes wait for it.
- **Two plots and a table.** One small curve per factor through the recommended
  setting with the range of a new run, all on one scale; the progress of the best
  result, which needs no model; the suggested runs, whose results and states are
  typed into the table. There is no second map: a map shows two factors and most
  suggested runs lie on another slice, while the curves show all runs in all
  factors.
- **Suggested runs keep their run IDs**, so a saved sheet stays valid. No other
  round can be added before they are added or dropped.
- **Decisions are in the state** (goals asked for, settings, results, the gain
  worth a run) and can be undone. The answer itself is kept beside the state and
  belongs to a saved session, because it takes long to compute.
- **The condition on the settings says what can be suggested, not what was made.**
  It is part of the question, so an answer from a session with another condition is
  out of date. Runs that were made are added whatever the condition is now.

### Data window details

- **View toggle** (raw / SNV / autoscaled, plus mean-centred) is a *display*
  transform for spotting oddities; it does not alter the data or the recipe.
  "Use as first recipe step" hands it to Preprocessing explicitly.
- **Nothing is automatic** *(owner)*. Every cut and every exclusion is a
  decision the chemometrician makes by brushing, clicking or typing; the
  window never applies a rule. It may *show* aids (a horizontal guide at a
  chosen absorbance, an atypicality ranking of spectra to sort by), but aids
  never select or remove anything.
- **Region cuts** are explicit axis ranges for the dataset (brushed on the
  plot or typed), the equivalent of `X = X(:,1:250)`. They never use y and
  carry unchanged into every later step.
- **Soft exclusion** of spectra (an air spectrum, a failed scan) is by
  click, brush or list selection, with an optional free-text reason.
- **The original data is never lost** *(owner)*. The window returns the
  curated `SpectralData` *and* a `Curation` record (excluded axis ranges,
  excluded `SampleID`s with reasons) that maps the untouched original to the
  curated data. The input variable is not modified; the Workbench keeps both;
  the generated code keeps the original and derives the curated set
  explicitly, for example:

  ```matlab
  % Data curation (decided in patworks.app.Data)
  excluded = ["S017" "S043"];            % S017: air spectrum; S043: failed scan
  calCurated = cal.rows(~ismember(cal.Samples.SampleID, excluded));
  calCurated = calCurated.window(400, 1880);   % keep 400-1880 nm (several cut ranges: a column mask)
  ```

  Re-opening the Data window on the original with the `Curation` restores
  every decision for review or reversal.

### Variable selection details

- Selectors from `patworks.featureSelection` (iPLS, VIP, CARS, MC-UVE, SPA,
  CovSel, …) with their main settings; several can run side by side.
- Selection runs **inside training splits** (`selectionStability`, nested
  CV); the window shows selection frequency per variable over the mean
  spectrum, the stable regions, and the CV error with and without the
  selection. It proposes excluded regions; the user accepts them into the
  recipe as a selector step (refitted per fold) or as fixed ranges (marked in
  the code as chosen from a selection run, with the leakage caveat).

Monitoring and multiway windows are out of scope. The two DoE windows are not
stages of the Workbench: they work on factors and results, not on spectra.
Existing classic-figure inspectors stay as they are and keep working; Phase 3
decides whether each is restyled or superseded (deprecated, never silently
removed).

Namespace: new windows live in `+patworks/+app` (shared code in
`+app/+internal`). `patworks.inspector.PreprocessingApp` is experimental and
unreleased, so it moves to `patworks.app.Preprocessing` with no alias.

### Decisions (Phase 1A)

- Exclusion is per scan *(owner)*: replicate scans share a `SampleID`, so a
  scan is recorded as `SampleID` (compared as text) and `Occurrence` (which
  scan with that ID, in row order of the original data). The window
  excludes exactly the rows picked; a whole specimen is all its scans
  selected.
- `patworks.Curation` is a value class in the root package (no GUI): it
  keeps ranges as closed intervals (`includeRange` trims to the
  neighbouring doubles) and writes code with `rows`/`select` only, or
  `window` when one stretch of the axis is kept, so the code's result is
  `isequal` to `apply`.
- Display views are fitted on the included calibration rows *(owner: training
  rows only, display included)* and kept columns, and drawn on the
  full axis with NaN in the cut columns, so the lines break at a cut under
  its shading; the window colours by cohort (`Role`), not by y.
- Excluded spectra are muted grey dashed lines drawn on top of the others
  (`AppTheme.Excluded`), for every window using `SpectraView`.
- A click acts on release, and only when the pointer moved at most 3 px, so
  a pan never selects. Shift+click and Shift+drag add to the selection
  (`SpectraEventData.Additive`); right-drag and **Brush to cut** brush a
  range.
- Assigning cohorts is not in Phase 1A.

## 3. Window contract (every window)

Behaviour, enforced by a shared base `patworks.app.internal.AppWindow`
(handle class) so that windows do not reimplement it:

1. **Constructor**: `w = patworks.app.X(inputs..., Name=Value)`; returns a
   handle at once. Common options: `Visible` (default `true`), `Title`.
   Inputs are validated in `arguments` blocks with the toolbox's error IDs
   (`patworks:app:<Reason>`).
2. **Scriptable**: every control calls a public method (as
   `patworks.app.Preprocessing` does). Tests and users can drive a window
   without clicking.
3. **Results**: a `result()` method returns value objects; a `Committed` event
   fires when the user presses the window's primary action ("Use recipe",
   "Use model", …) and carries the same objects. Closing never loses work
   silently: unsaved changes prompt, except with `Visible="off"`.
   Decision: the static `pick(...)` opens the window, waits, and returns
   the result only after the primary action; on close or cancel it returns
   `[]`, like MATLAB dialogs (`uigetfile`, `inputdlg`).
4. **Copy as code**: `generateCode()` returns a script using only public API;
   running it on the same inputs reproduces `result()` exactly (§4), every
   field except `Restore`. A button copies it to the clipboard.
3b. **Stable layout**: text in a tiled layout's tile decorations (title,
   subtitle) is set once. Titles and info lines that change with the state
   are drawn by `patworks.app.internal.TileHeader` (or ScatterView with
   `FixedHeader=true`): a tile title that changed while a hidden window was
   receiving its first size could leave the layout with a stale
   measurement (`tools/probeAppLayout`, `AppLayoutStabilityTest`).
4a. **Restore**: every window takes `Restore=`, the plain struct of
   `restorePoint()` (AppWindow: Window, FormatVersion, InputStamp, State,
   Fields), and reopens with the same decisions and view. A window's
   `restoreFields` adds view settings and computed results to it, and its
   `restoreState` takes them back; computed results only when the input
   stamp matches, so reopening with the same inputs computes nothing again
   (Model and Classification keep every CV run). `result()` carries it as
   `Restore` (Model and Classification now; the other windows with the
   Phase 3 contract renames).
5. **No numerics in the window**: fits, transforms, metrics and limits call the
   public API. A window may cache intermediate results (stage cache) but must
   call the same functions a script would.
6. **Transactional edits**: a change is evaluated on a candidate, committed
   and drawn only if it runs; a rejected change leaves state untouched and is
   reported in the status bar.
7. **Undo/redo** (`Ctrl+Z` / `Ctrl+Shift+Z`) over committed state, bounded
   history (50). Undoing back to the committed state clears the unsaved mark
   (• in the window title).
8. **Status bar** at the bottom: last action, errors, timing of the last
   update (compute / draw, ms).
9. **Keyboard**: arrow keys move selection in lists; `Delete` removes;
   `Ctrl+C` copies code when no text field has focus; `F1` toggles a help
   overlay (right of the plots, scrolling) that lists the shortcuts and mouse
   actions and has an "Open the guide" button for the window's guide page.
10. **Lifecycle**: `close(w)` / `delete(w)`; `isvalid` after close is false.
11. **Timings**: `w.Timings` table (action, compute ms, draw ms), as in the
    spike; used by benchmarks and the CI gallery.

## 4. Optional-GUI guarantee

Enforced by tests, not by promise:

- **Dependency test** (`GuiIndependenceTest`): no file outside `+app`,
  `+inspector` and `+plotting` refers to `patworks.app.`,
  `patworks.inspector.<Class>` windows, `uifigure`, `uicontrol` or `figure(`.
  Today non-GUI code depends on numerics that live in `+inspector`
  (`writeModelReport` builds a `PLSInspector`; `CooksDistance`,
  `plot.contributions`, `plot.innerRelation` call `inspector.*` functions).
  Phase 0 moves those numerics out (§6) so the test can pass.
- **Equivalence tests** for every window: drive it through its methods,
  `eval(generateCode())` on the same inputs, and compare with `isequal`
  (fitted objects and outputs). Where a stage cache refits step by step, the
  result must still be `isequal` to `Pipeline.fit` — if floating-point order
  differs, the window calls `Pipeline.fit` for the committed result and uses
  the cache only for the preview.
- **No state leaks**: windows never touch `groot`, the path or global
  variables; closing a window leaves no timers or listeners.

## 5. Look, feel and speed

### Visual system

`docs/VISUAL_STYLE.md` and `.claude/rules/plotting.md` apply unchanged (light
theme, Helvetica, `tab10`, cohort colours and markers, coral limits, a legend
naming the cohort on every axes). Additions for app chrome, implemented once
in `+app/+internal/AppTheme`:

- 8 px spacing grid; control row height 24 px; sidebar 320–360 px.
- Chrome text 12 px, section headers 11 px bold, status bar 11 px grey.
- Text sizes are in pixels, in the plots too. A control takes pixels, but
  axes, texts, legends, colour bars and labels of constant lines take points
  (1.33 px on Windows). Never give such a text a plain size: use
  `AppTheme.points(PIXELS)`, `AppTheme.styleAxes` for the axes and
  `AppTheme.styleLegend` for a legend; `AppTheme.plotInPixels` converts axes
  that drawing code of the figures has filled. The exception is `uiaxes` (the
  summary plots of the Workbench): the size of the axes itself is in pixels
  there, but its texts and legend are in points; `styleAxes` and
  `plotInPixels` look at the `FontUnits` of the axes. `AppPlotTextTest` checks
  every window, for text that is too large and too small.
- One accent colour for primary buttons and selection (`#4E79A7`); errors in
  coral (`#E15759`); no other chrome colours.
- Layout: sidebar (inputs and settings) left, plots right, status bar bottom.
  Plots never shrink below 480×300 px; the window opens at 1280×800, clamped to
  the screen.
- Stacked plots are the tiles of one `tiledlayout(N, 1)` (compact spacing and
  padding), which lines up their x axes; a shared colour bar is a `colorbar`
  in its east tile. A plot's title is its axes title (left, bold) and its
  view line the subtitle (muted); they change only when the drawn spectra
  change, which redraws anyway. Statistics and status live in `uilabel`s
  outside the axes. The floating axes toolbar is off (the window has Reset
  view and double-click).

### Speed budget (owner's display: MATLAB Online on an iPad, WebGL)

One frame costs about 110 ms there however little changes (a title change:
108 ms in the spike, 111 ms at Phase 0), so a budget below about 1.5 frames
cannot be met by any app code. Measured with `benchmarkPreprocessingApp`
(500 × 2000):

| | Spike | Phase 0 (ownerCheckApps) |
| --- | --- | --- |
| Edit last step, median / worst | 563 / 1559 ms | 277 / 283 ms |
| Edit first step, median | 445 ms | 277 ms |
| Select step, median | 152 ms | 122 ms |
| Open (first scenario / second) | 4.2 s | 5.8 s / 2.8 s |

Targets (the status bar shows an update in amber above its budget and in
coral above twice it, `AppWindow.EditBudgetMs`, `WorstFactor` and
`timingColor`):

| Action | Budget |
| --- | --- |
| Open window to first interactive frame | ≤ 3 s (Phase 1: staged start-up) |
| Edit a setting (compute + draw) | ≤ 300 ms median, ≤ 600 ms worst |
| Selection, hover, list navigation | ≤ 150 ms |

The headless CI gallery (software WebGL, hidden windows) gives relative
numbers only; `tools/ownerCheckApps` on the owner's display is the judge of
speed and of the layout (CI's hidden windows can keep relaying out where the
real display holds still).

Means — speed may never hide a spectrum *(owner)*: every spectrum stays
visible, so outliers and odd shapes show up.

- **Full line drawing** whenever the stack is within the vertex budget
  (spectra × points ≤ 2e5; e.g. beer, 60 × 576, is always drawn in full).
- **Above the budget, while editing**: a density image of *all* spectra
  (intensity vs. axis, log count, one `image` object, every spectrum
  contributes and an isolated spectrum stays visible as a faint track),
  overlaid with full lines for the most atypical spectra (top 20 by distance
  from the median, recomputed per stage), the selected and the excluded
  spectra. After 0.7 s idle (`IdleDelay`) the full line stack replaces the image; an
  "All lines" toggle keeps lines always on.
- Lines updated in place; per-spectrum data tips in line mode.
- Whether the density view is fast and faithful enough is measured, not
  assumed: the benchmark gains a scenario, and the owner judges a gallery
  comparison of lines vs density on the benchmark data.
- **Staged start-up**: controls and the spectra first; secondary panels after
  `drawnow limitrate`.
- **Stage cache** for recipes (edit step K refits K..end), from the spike.
- If these miss the budget on the owner's machine, the fallback is a
  `uihtml`/WebGL plot panel; not before.

## 6. Phases

**Phase 0 — foundations** (some parallel):

- 0a *Decouple numerics*: move `latentDiagnostics`, `modelContributions`,
  `plsInnerRelations`, `regressionInfluence` and the numeric part of
  `summarizeWorkflow` to a non-GUI namespace (`patworks.diagnostics`), keep
  the `inspector.*` names as thin wrappers, rewrite `writeModelReport` without
  `PLSInspector`, and route `PLSInspector`'s inline RMSE/R²/bias through
  `patworks.metrics`. Add `GuiIndependenceTest`. Numbers must not change
  (reference fixtures pin them).
- 0b *App gallery in CI*: `tools/renderAppGallery.m` opens every window in
  registered states (`tools/appGalleryStates.m`) with `Visible="off"`,
  saves `exportapp` PNGs (1280×800, and 1024×768 for the small-screen check)
  plus a timings CSV, and a new `app-gallery` job (Ubuntu, R2026b, every push,
  parallel to `validate`) uploads them as the `app-gallery` artifact. This is
  how reviewers see the GUIs without a screen.
- 0c *Shared base*: `AppWindow`, `AppTheme`, `SpectraView`, undo stack, status
  bar, help popover, with tests.

**Phase 1** — `patworks.app.Data` (§2) and `patworks.app.Preprocessing` on
the shared base (parallel builders). Preprocessing: the spectra view above, test/validation cohorts shown transformed with the calibration-fitted
recipe, undo, save/load recipe (`.mat` of the `Pipeline`), start from an
existing `Pipeline`, per-spectrum data tips in full view.

**Phase 2** — `CVScheme`, `VariableSelection`, `Model`, `Explore` and
`Classification` windows (parallel builders). Every window that needs splits
and is given none uses one shared default (`+app/+internal/defaultSplits`,
owner decision): venetian blinds with 5 splits; scans of one `SampleID` kept
in one fold when IDs repeat; stratified by class for classification.

**Phase 3** — `Diagnostics`, `Validation`, `Workbench`; decision on the
classic inspectors; `.mltbx` packaging check; benchmark on the owner's machine.

## 7. Process

Per batch: coordinator writes the brief → builder(s) on `claude/gui-*`
branches (separate worktrees, disjoint files) → CI green on the branch →
**UX reviewer** (fresh agent: gallery PNGs, timings, code, this spec) →
fixes → **approver** (fresh agent: design, simplicity, speed, docs, tests,
conventions) → coordinator fast-forwards `main` after a green run on the
merged commit. The owner runs the benchmark and a short hands-on checklist at
the end of each phase; CI cannot judge feel or real-GPU speed.

Every batch also updates `Contents.m`, `functionSignatures.json`,
`tests/fixtures/minimal_calls.json`, the guide (`docs/APPS.md`, new), the
`CHANGELOG.md` and regenerated `doc/html`.

## 8. Open points (coordinator decides unless the owner wants a say)

- Names (`patworks.app.*`, "Workbench").
- Whether `Diagnostics` replaces or wraps `PCAInspector`/`PLSInspector`.
- Recipe persistence beyond `.mat` (a readable text format) — not planned.

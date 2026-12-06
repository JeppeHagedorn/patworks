# Help and documentation: plan

Goal: every public function and class answers, in the first screen of
`help`, the three questions a user has — *what does it do, when do I use it,
how do I call it* — and every guide in `docs/` reads as a task ("how do I
choose a transfer method?"), not as an implementation record. Not longer:
clearer, with a runnable example and the result explained.

## Where we are (audit, December 2026)

- 305 public files (excluding `+internal`); median help length 12 lines.
- 266 have no example. 8 have no "See also".
- Options are mostly undocumented in the help: `plsPathSearch` has 15
  name-value options, its help names 3. Users learn options from the
  `arguments` block or the source.
- Result structs and tables are rarely described: users do not know what
  `result.Results`, `BestEstimator` or `Execution` hold without reading code.
- Prose is precise but dense: definitions and conventions first, the use case
  last or never. Jargon ("vectorized path evaluation", "neutral divisor") where
  a plain sentence would do.
- 59 guides in `docs/`, mostly one per feature as it was built, some
  overlapping (`OUTLIER_DIAGNOSTICS`, `INFLUENCE_EXPLORER`; `CROSS_VALIDATION`,
  `NESTED_CV`, `CV_PLOTS`, `FOLD_SELECTION`), several historical (`LEARN_PORT`,
  `DEMO_PLAN`, `RELEASE`).

## The help contract

Every public function or class help block follows this shape (the
`patworks.plot` functions are already close and are the model):

```matlab
%plsPathSearch - Choose preprocessing and the number of PLS components by cross-validation
%   RESULT = plsPathSearch(FACTORY, CANDIDATES, COMPONENTS, X, Y, Splits=S)
%   cross-validates every preprocessing candidate with 1..max(COMPONENTS)
%   latent variables and returns the best combination, refitted on all data.
%   Use it when you have fixed a few preprocessing recipes and want the
%   number of LVs; use gridSearch for other hyperparameters.
%
%   Inputs:
%       FACTORY     - @(candidate) Pipeline of preprocessing steps
%       CANDIDATES  - struct array, one element per recipe (passed to FACTORY)
%       COMPONENTS  - LV counts to try, e.g. 1:10
%       X, Y        - calibration spectra (rows = samples) and responses
%
%   Options:
%       Splits / FoldIDs / Groups - the CV design (makeSplits); one is required
%       Scoring         - "rmse" (default), "r2", ... ; Direction follows it
%       ScoreTolerance  - pick the fewest LVs whose score is within T of the best (absolute, score units)
%       ...             - (every option, one line, default in brackets)
%
%   Result:
%       BestEstimator      - fitted Pipeline({prefix, PLS}) ready for predict
%       BestNumComponents, BestScore, Results (one row per candidate x LV) ...
%
%   Example:
%       d = patworks.datasets.load("beer"); cal = d.role("calibration");
%       recipe = @(~) patworks.Pipeline({patworks.preprocessing.SNV()});
%       splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
%       result = patworks.modelSelection.plsPathSearch(recipe, struct('Name',"SNV"), ...
%           1:8, cal.X, cal.Y, Splits=splits);
%       patworks.plot.cvCurve(result, cal);
%
%   See also gridSearch, crossValidate, patworks.plot.cvCurve
```

Rules:

1. **H1 line** (after the name): what it does in plain words, ≤ 80 characters,
   no jargon. It is what `lookfor` and the Contents listing show.
2. **First paragraph**: the call and what it returns, then one sentence
   "Use it when …" (and when to use something else instead).
3. **Inputs / Options**: every name-value option, one line each, with the
   default and units. Group related options. Order: most used first.
4. **Result** (functions returning structs/tables) or **Properties** (fitted
   classes): the fields a user reads, one line each.
5. **Example**: short, runnable as is, on bundled data (`datasets.load`) or
   two lines of synthetic data; ends with a plot or a printed number. Prefer
   `SpectralData` and `patworks.plot` so examples show the intended workflow.
6. **Notes** only for what changes results or surprises users (leakage,
   population vs sample SD, units). One line each.
7. **See also**: 2–5 related public names.
8. Plain English, short sentences, consistent vocabulary (glossary below).
   Citations: one line, authors (year), journal; full reference in the guide.

Classes: the same shape on the `classdef` help, with the constructor options
under Options and fitted properties under Properties; method help stays one
or two lines.

### Glossary (one word per idea)

calibration / test / validation set; cross-validation (CV), fold, split;
latent variable (LV); preprocessing step, pipeline; response (not "target" /
"Y-block"); spectrum, variable (not "channel" / "feature" unless the context is
non-spectral); primary / secondary instrument (transfer); limit (T², Q),
not "threshold" when it is a statistical limit.

Exception: "feature" stays in the core vocabulary inherited from the
estimator API (`NumFeaturesIn`, `NumFeaturesOut`, `FeatureScores`,
`FeatureNames`); renaming it would touch every class (API audit 5.10).

## Executable examples (keep them true)

- `tools/helpExamples.m` extracts the Example block of every public file.
- `tests/HelpExamplesTest.m` runs each example headless (figures invisible,
  closed after), parameterised per file, tagged `HelpExamples`; examples that
  need an optional toolbox declare it on a line `% Requires: Statistics`
  and are skipped with `assumeTrue` when it is absent.
- `tests/HelpContractTest.m` checks the contract mechanically: H1 present and
  ≤ 80 characters, an Example, a See also, and every name-value option in the
  `arguments` block mentioned in the help (reads the file text; no MATLAB
  introspection needed). Starts as a report, becomes a gate per namespace as
  each namespace is converted.

## Guides (docs/)

Reorganise around tasks, ≤ 1 screen to the first runnable code, then depth.

| New guide | Replaces / merges |
| --- | --- |
| `GETTING_STARTED.md` — data, pipeline, plot in 10 minutes | parts of README, `WORKFLOW_METHODS` |
| `DATA.md` — SpectralData, datasets, import | `SPECTRAL_READERS`, design note sections |
| `PREPROCESSING.md` — choosing corrections | `CENTERING_SCALING`, `NORMALIZATION_REPORT`, `VSN`, `LOCAL_SPECTRAL_PREPROCESSING` |
| `VALIDATION.md` — CV designs, nested CV, test sets | `CROSS_VALIDATION`, `NESTED_CV`, `CV_PLOTS`, `FOLD_SELECTION`, `SEARCH_EXECUTION` |
| `MODEL_SELECTION.md` — LVs, preprocessing search, screening, tuning | `MODEL_SELECTION`, `MULTI_INTERVAL_SELECTION`, `SELECTION_EXPANSION`, `CARS`, `COVSEL` |
| `DIAGNOSTICS.md` — outliers, influence, contributions | `OUTLIER_DIAGNOSTICS`, `INFLUENCE_EXPLORER`, `INNER_RELATIONS(_MATH)` |
| `UNCERTAINTY.md` — bootstrap, intervals, method performance | `BOOTSTRAP`, `UNCERTAINTY_AND_FUSION`, `METHOD_PERFORMANCE`, `REGRESSION_STATISTICS` |
| `CALIBRATION_TRANSFER.md` — choosing a transfer method | `DOMAIN_INVARIANT_PLS`, `KERNEL_DRIFT` |
| `MONITORING.md` | `STABILITY_AND_MONITORING`, `REFERENCE_RUN`, `REFERENCE_ACQUISITION` |
| `PLOTTING.md` — the patworks.plot gallery and contract | `VISUAL_STYLE` (kept as the style spec) |
| `MODELS.md` — which model for which problem | `NATIVE_MODELS`, `DEEPER_MODELS`, `ROBUST_MODELS`, `NPLS`, `MLPCA`, `SPORT`, `MIXTURE_SELECTIVITY` |
| unchanged | `INSTALLATION`, `CI`, `PARALLEL_EXECUTION`, `PERFORMANCE`, `DOE`, `EXPLAINABILITY`, `TARGET_DETECTION` |
| move to `docs/history/` | `LEARN_PORT`, `DEMO_PLAN`, `RELEASE`, `METHODS_COVERAGE`, benchmarks |

Each guide: a "Which one do I use?" table first (method → when → call), a
worked example with figures from `patworks.plot`, then the details and
references. Links from every function's help "See also" to its guide where
one exists (`See also ... <a href="matlab:open(fullfile(...))">guide</a>` is
not portable; name the guide in a Notes line instead).

## Order of work

1. Write `HelpContractTest` and `helpExamples` (report mode) — baseline.
2. Convert namespaces most users touch first, in parallel batches (agents in
   worktrees, one namespace set each, after the current plot/demo work has
   merged to avoid conflicts):
   `SpectralData`, `Pipeline`, `datasets`, `preprocessing` → `regression`,
   `classification`, `decomposition` → `modelSelection`, `validation`,
   `metrics` → `outliers`, `inspector`, `adaptation`, `monitoring` → the rest.
   Each batch makes its namespaces pass the contract test (gate on).
3. Guides, in the order of the table, after the corresponding help batches.
4. Regenerate `Contents.m` descriptions from the new H1 lines (tool), update
   `functionSignatures.json` for the public API.
5. Retire `patworks.plotting.*Plot` classes from the user-facing docs (they
   remain for the inspectors) so there is one obvious plotting API.

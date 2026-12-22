# Architecture: how PATworks is built

This page is for contributors. It maps the code: the base-class contracts
every estimator and step follows, the internal patterns that numerical code
shares, the app layer, and where the tests live. It ends with the checklist
for adding a public method. The rule that matters most: **everything that
learns from data is a value object fitted on training rows only**, so that a
`Pipeline` can be refitted inside every cross-validation fold and give the
same numbers as a script.

[CONTRIBUTING.md](../CONTRIBUTING.md) has the conventions, the quality
gates and the commit workflow; [CI](CI.md) how the gates run on GitHub.
Design notes with more history are in
[docs/design](https://github.com/JeppeHagedorn/patworks/tree/main/docs/design)
(the app contract is `GUI_SPEC.md`).

## Which one do I use?

| You are adding | Start from | Read |
| --- | --- | --- |
| A preprocessing step or transformer | `patworks.Transformer` (implement `transformCore`, and `fitCore` if it learns) | [Estimators and steps](#estimators-and-steps) |
| A wavelength selector | `patworks.featureSelection.internal.Selector` | [Estimators and steps](#estimators-and-steps) |
| A regressor | `patworks.regression.internal.NativeRegressorBase` (or `LinearRegressor` for a linear model with coefficients) | [Estimators and steps](#estimators-and-steps) |
| A probabilistic classifier | `patworks.classification.internal.NativeClassifierBase` | [Estimators and steps](#estimators-and-steps) |
| A loop over folds, resamples or candidates | `parallelPlan` + `executeTasks`, seeded substreams | [Shared internal patterns](#shared-internal-patterns) |
| A plot | a `patworks.plot` function (the facade) over `patworks.plotting` classes | [Plotting](PLOTTING.md), [Visual style](VISUAL_STYLE.md) |
| A model to the app windows | one descriptor in `patworks.app.internal.EstimatorCatalogue` | [Apps](APPS.md#model) |
| An app window | `patworks.app.internal.AppWindow` | [The app layer](#the-app-layer) |
| Any public file | the checklist | [Adding a public method](#adding-a-public-method) |

## Layout

| Path | Holds |
| --- | --- |
| `+patworks/` (top level) | `SpectralData`, `Pipeline`, `Transformer`, `Curation`, `setup`, `version` |
| `+patworks/+preprocessing`, `+adaptation`, `+augmentation` | Transformers (steps) |
| `+patworks/+regression`, `+classification`, `+decomposition`, `+multiway` | Estimators and decompositions |
| `+patworks/+featureSelection`, `+modelSelection`, `+validation`, `+metrics` | Selectors, splits, cross-validation and searches, reports of runs, metrics |
| `+patworks/+outliers`, `+diagnostics`, `+monitoring`, `+explain` | Sample statistics and their limits, explanations, control charts |
| `+patworks/+plot`, `+plotting`, `+report` | One-call figures, the drawing classes behind them, report writers |
| `+patworks/+app`, `+inspector` | App windows and the older interactive inspectors |
| `+patworks/+internal`, `+<ns>/+internal` | Shared infrastructure and per-namespace helpers; not public API |
| `tests/` | `matlab.unittest` classes, `+testSupport` helpers, `fixtures/`, `python/` |
| `examples/` | Demos (`demo*.m`, `+demoSupport`) and Learn Live Scripts (`learn/`) |
| `docs/`, `doc/html/` | Guides (Markdown, the source) and the documentation-browser pages generated from them |
| `tools/`, `buildUtilities/` | CI, audits, generators and the packaging allowlist (never shipped) |

## Estimators and steps

**Value classes.** Every transformer, estimator, selector and `Pipeline` is
a MATLAB value class. `fit` returns a new, fitted object and leaves the
template as it was:

<!-- not run: shows the contract, not a session -->
```matlab
fitted = fit(template, Xcal, ycal);     % template is unchanged
Xt     = transform(fitted, Xnew);       % or predict(fitted, Xnew)
```

Nothing is mutated in place, so the same template can be fitted once per
fold, in parallel, without copies. Handle classes are used only where
identity matters: plots, inspectors and app windows.

**Transformer.** `patworks.Transformer` implements the public `fit`,
`transform` and `fitTransform` once: they accept a matrix or a
`SpectralData`, unwrap it (`patworks.internal.unwrapData`: matrix, responses
and a `Metadata` struct with `XAxis`, `XAxisUnits`, `SampleIDs`), check the
input (finite values unless `acceptsMissingX`; the width against
`NumFeaturesIn`, `patworks:estimator:FeatureMismatch`), set `IsFitted`,
`NumFeaturesIn` and `NumFeaturesOut`, and wrap a `SpectralData` output again
when the columns still follow its axis. A subclass implements only:

| Method | Required | Does |
| --- | --- | --- |
| `transformCore(obj, X)` | yes (abstract) | the transform of a validated matrix |
| `fitCore(obj, X)` | when the step learns | stores what it learned; the default learns nothing |
| `fitWithContextCore(obj, X, y, metadata)`, `transformWithContextCore` | when it needs y or the axis | the context-aware forms (selectors, axis-aware steps) |
| `transformMetadata(obj, M)`, `getFeatureNamesOut` | when columns change | update the axis and names (crops, selections) |
| `isRowWise` (hidden) | optional | `true` for a step that learns nothing and treats each spectrum alone, so `screenPLS` applies it once instead of once per fold |
| `acceptsMissingX` (hidden) | optional | `true` when `fit` takes NaN (imputers, EM fits) |

A minimal step, in its own class file:

<!-- not run: a class file, not a script -->
```matlab
classdef RowMax < patworks.Transformer
    %RowMax - Divide each spectrum by its largest value
    methods (Access = protected)
        function Y = transformCore(~, X)
            Y = X ./ max(X, [], 2);
        end
    end
    methods (Hidden)
        function tf = isRowWise(~)
            tf = true;
        end
    end
end
```

**Pipeline.** `patworks.Pipeline` is itself a `Transformer`. `fit` fits
each step on the output of the one before and passes `Metadata` along
(each step's `transformMetadata` updates it), so a `RangeSelector` after a
`SavGol` cuts the same nanometres in every fold. `predict` transforms
through the fitted steps and calls the final step's `predict`. With a
`SpectralData` and no y, the responses come from the data (its class labels
when the final step is a classifier).

**Estimators.** Models have `fit`, `predict` and usually `score` and
`diagnostics`. PLS and PCA derive from `Transformer` (their `transform`
gives scores). Linear regressors share `regression.internal.LinearRegressor`
(coefficients in original units, intercept, scaling); other regressors
share `regression.internal.NativeRegressorBase` (input handling,
`diagnostics`, `score` as R²; the subclass implements `fit` with
`beginFit` and `predict` with `predictorMatrix`); probabilistic classifiers
share `classification.internal.NativeClassifierBase` (the subclass
implements `fit` and `classProbabilities`; `predict`, `predictProba` and
`score` are shared). Selectors derive from `featureSelection.internal.Selector`
and expose `getSupport`.

**What the conformance suite probes.** `tests/ConformanceTest.m` finds every
concrete class with a public `fit` and checks value semantics, `SpectralData`
input, a wrong width, non-finite input, degenerate shapes, save/load,
determinism (two fits agree and leave `rng` alone), no figures left open and
output sizes consistent with `NumFeaturesOut`, `getFeatureNamesOut` and
`transformMetadata`. It calls `usesResponses`, `acceptsMissingX` and
`transformMetadata` where a class has them. A class that needs special
inputs gets a recipe in `tests/fixtures/conformance_recipes.json`
([CONTRIBUTING](../CONTRIBUTING.md#conformance-suite)).

## Shared internal patterns

These live in `+patworks/+internal` and appear in most numerical cores.
Use them rather than writing your own.

- **Errors.** `patworks:<area>:<Reason>`, one area per namespace, checked by
  `tools/auditErrorIds.py`. A user must never see an internal MATLAB error
  (`MATLAB:badsubscript`, ...): guard the input instead.
  `tests/+testSupport/isCleanError.m` is the list the tests use.
- **Random numbers.** Never change the caller's global stream. A function
  with a `Seed=` option draws from its own `RandStream`
  (`patworks.internal.mcStreams(seed, substream)` gives an `mrg32k3a`
  stream at a substream); a task k of a resampling loop uses substream k,
  so serial and parallel runs give the same numbers. Code that must use the
  global stream saves its state and restores it with `onCleanup`.
- **Parallel execution.** `plan = patworks.internal.parallelPlan(N,
  NJobs=..., WorkEstimate=...)` decides serial or parallel (an existing pool
  is reused; `NJobs=1` or `[]` is serial; a worker never nests a pool), and
  `patworks.internal.executeTasks(@(k) task(k), plan, order)` runs the
  tasks and returns them in input order. `serialExecutionScope(NJobs)` keeps
  an explicit serial request in force for callbacks deeper in the call
  (keep the returned cleanup object until the operation ends);
  `poolConstant` shares read-only data with process workers. The Parallel
  Computing Toolbox is optional: every path must run serially without it.
  [Parallel execution](PARALLEL_EXECUTION.md)
- **Batched PLS1 engines.** Repeated PLS1 fits on subsets of the same rows
  (resampling, CARS, MC-UVE, path searches) are computed together from fold
  Gram matrices (`regression.internal.FoldGram`, `fastPLS1Template`). They
  agree with the exact fits to round-off and fall back to the exact path
  when a model or option is not covered; `patworks.internal.fastPLS1("off")`
  switches them off for a comparison. [Performance](PERFORMANCE.md)
- **Inner loops.** No reflection (`isprop`, `isa`, option parsing) inside
  per-fold, per-LV or per-resample loops: resolve capabilities once.
  Guard normal-equation solves (`chol` flag or `rcond`) with a QR or SVD
  fallback. A speed-up must match the reference to 1e-13.
- **Options.** `arguments` blocks with name-value options; a renamed option
  keeps its old name through `patworks.internal.deprecatedOption` for one
  minor release.

## The app layer

The windows in `+patworks/+app` call only the public API, and the rest of
the toolbox never calls them (`tests/GuiIndependenceTest.m` checks both
directions: no `patworks.app` or UI calls outside the GUI namespaces, and
no figure created by any non-plot entry point).

**AppWindow.** Every window derives from
`patworks.app.internal.AppWindow` (a handle class), which implements the
window contract once: the sidebar, plots and status bar layout; the
keyboard shortcuts and help overlay; the primary button that fires the
`Committed` event; **Copy as code**; the blocking `pick`; and close. A
window keeps every user decision in one value, `State`, and implements:

| Method | Contract |
| --- | --- |
| `apply(W, candidate)` | compute what a candidate state needs (fits, transforms) and keep it; throw to reject it, leaving `W` unchanged |
| `draw(W)` | bring the graphics up to date with `W.State`, in place |
| `result(W)` | the value objects handed back (a struct with a `Restore` field) |
| `generateCode(W)` | a script of public calls whose result is `isequal` to `result(W)` (without `Restore`) |
| `restoreFields(W)`, `restoreState(W, R, reuse)` | what `Restore` adds and how it is taken back |

**transact and undo.** Every control calls a public method, which builds a
candidate state and calls `transact(W, action, candidate)`: `apply` runs
first, and only when it succeeds is the candidate committed, pushed on the
undo stack (50 steps) and drawn, with compute and draw times in `Timings`.
A rejected change is reported in coral and the state stays as it was.

**Restore.** `restorePoint(W)` is a plain struct (no handles) holding the
state, a fingerprint of the inputs and any computed results. Passed back as
`Restore=` on the same inputs, the window reopens as it was and reuses what
it computed; on other inputs only the decisions are taken back.

**generateCode contract.** For every window the tests evaluate
`generateCode(app)` on the same inputs and compare the variables it makes
with `result(app)` (`isequal`, or `isequaln` where NaN is expected), so the
window can never do something a script cannot.

**WorkflowState and Workbench.** `patworks.app.WorkflowState` is a value
class holding the decisions of a whole workflow: the original data and its
`Curation`, splits, recipe, selection, model, diagnostics and validation,
each stage with an input stamp. `accept` stores a window's result, refusing
one made on other inputs; `staleStages` lists stages whose inputs changed;
`generateCode` writes one script for every current stage. It fits nothing.
`patworks.app.Workbench` is the window over it: it opens each stage's
window on the current state, accepts its hand-off as an undoable step and
shows a Summary of every stage's stored outputs and the assembled script.
`WorkflowState.fromFile` (the Workbench's Import…) starts a workflow on a
file read by `patworks.io`, and the script then begins with that reader
call. [Apps](APPS.md#workflow-state)

**Helpers.** `+app/+internal` holds `SpectraView` and `ScatterView` (the
plots, with the line budget and density view), `SettingsForm` (option
editors), `EstimatorCatalogue` (one descriptor per model offered in the
Model and Classification windows), `AppTheme` and the shared calibration-row
and default-split rules.

## Tests and fixtures

| Where | What |
| --- | --- |
| `tests/<Name>Test.m` | One `matlab.unittest` class per area; `runtests("tests/<Name>Test.m")` |
| `tests/+testSupport/` | Shared helpers: conformance data and recipes, option-contract cases, `isCleanError`, the Markdown block runner, `seed` |
| `tests/fixtures/` | Numeric references (JSON, computed independently, mostly in Python), `conformance_recipes.json`, `minimal_calls.json` (inputs for `OptionContractTest`) and the scripts that made them |
| `tests/python/` | `pytest` tests of the Python tools (`python3 -m pytest tests/python -q`) |
| `tests/App*Test.m` | The windows, driven through their public methods with `Visible="off"` |
| Documentation tests | `GuideExamplesTest` (guide code blocks), `ConceptPagesTest`, `ReadmeExamplesTest`, `SkillExamplesTest`, `HelpContractTest` (help text and its examples), `MethodCatalogueTest`, `DocumentationBrowserTest`, `PackagingManifestTest` |
| `DemoSmokeTest` | Every registered demo runs headless |

`tools/ciValidate.m` runs all of it, with Code Analyzer and per-namespace
coverage floors; see [CI](CI.md).

## Adding a public method

A new public class or function (outside `+internal`) passes these gates,
in this order. Each line names the test that fails when it is missed.

1. **Base class and contract.** Derive from the base in
   [Which one do I use?](#which-one-do-i-use) and keep the value-class
   contract. Validate inputs in an `arguments` block with name-value
   options. Fit only on the rows passed to `fit`.
   *ConformanceTest* (classes with `fit`).
2. **Errors.** Identifiers `patworks:<namespace>:<Reason>`, then
   `python3 tools/auditErrorIds.py --check`. No internal MATLAB error may
   reach a user. *ConformanceTest*, *OptionContractTest*.
3. **Help text.** An H1 line (`%Name - what it does`), the usage, an
   `Options:` block naming **every** option, a `Notes:` block where needed,
   an `Example:` block that runs headless on bundled or generated data
   (`Visible="off"` for figures; `% Requires: Statistics` when it needs that
   toolbox), a `See also` line, and the paper in a `References:` block for a
   published method. *HelpContractTest* (gated namespaces).
4. **Tests.** A test class (or new cases in one) with a closed-form or
   independent reference (a fixture computed outside PATworks, its script
   next to it in `tests/fixtures/`), error-path tests for the identifiers,
   and a conformance recipe when the defaults cannot build or fit the class.
   Bug fixes need a test that fails without the fix.
5. **Package index.** A line in `+patworks/Contents.m`.
6. **Tab completion and option checks.** An entry in
   `functionSignatures.json` with the type of every option, and an entry in
   `tests/fixtures/minimal_calls.json` with the minimal positional inputs.
   *OptionContractTest* (`everyEntryWithOptionsHasAMinimalCall`).
7. **Method catalogue.** For `preprocessing`, `regression` and
   `modelSelection`, place the name in a group of
   `tools/methodCatalogue.json`. *MethodCatalogueTest*.
8. **Guide.** Mention the name, in context, in the relevant guide in
   `docs/` (and its "Which one do I use?" table when it is a choice), with a
   runnable example if it is new behaviour. *GuideExamplesTest*
   (`everyPublicNameAppearsInAGuide`, and the blocks run).
9. **Generated pages.** `python3 tools/buildDocs.py` regenerates
   `docs/methods/` and `doc/html/`; commit both.
   *DocumentationBrowserTest*, *MethodCatalogueTest*.
10. **Resources.** A data file, icon or JSON the code loads at run time is
    added to `buildUtilities/tbxManifest.m` (`namedResources`).
    *PackagingManifestTest*.
11. **Demos.** A new demo is registered in
    `examples/+demoSupport/registeredDemos.m`, listed in
    `examples/README.md`, takes `Visible` and `PauseBetweenSteps`, quotes
    its steps with `% @demo N` ... `% @end` and returns
    `demoSupport.result(...)`. *DemoSmokeTest*, `tests/python`.
12. **Changelog.** A line under the upcoming version in `CHANGELOG.md`
    (Added, Changed or Fixed), and the README capability table when it is a
    headline method.
13. **Run the gates.** `runtests` on the new tests, then the full CI run
    ([CONTRIBUTING](../CONTRIBUTING.md#quality-gates)).

## See also

- [CONTRIBUTING.md](../CONTRIBUTING.md): conventions, quality gates, commits.
- [CI](CI.md): profiles, coverage floors, the app gallery.
- [Concepts: pipelines](concepts/PIPELINES.md) and
  [leakage](concepts/LEAKAGE.md): the user-facing view of the same contract.
- [Glossary](GLOSSARY.md).

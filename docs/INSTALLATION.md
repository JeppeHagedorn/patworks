# Installing PATworks

PATworks 0.20.0 needs MATLAB R2026b and nothing else: every serial algorithm
runs in base MATLAB, and Parallel Computing Toolbox and Statistics and Machine
Learning Toolbox are optional. You can install the packaged toolbox (an
`.mltbx` archive) or work from a source checkout. The rule that matters most:
put only the toolbox root on the path (the installer and `patworks.setup` do
this); never add `+patworks` folders or use `addpath(genpath(...))`.

## Which one do I use?

| Route | Use it when | Do |
| --- | --- | --- |
| Packaged toolbox | You want to use PATworks | Open the `.mltbx` file in MATLAB and select **Install** |
| Source checkout | You want the latest source, the tests or to contribute | `cd` to the checkout root, then `patworks.setup` |

## Worked example

From a source checkout (after installing the archive, skip the first line):

```matlab
patworks.setup                                  % adds the repository root only
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4, Scale=false), d.role("calibration"));
patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
which patworks.Pipeline -all                    % which copy is active
```

The plot shows predicted against reference extract for the calibration and
test beers; if it appears, the toolbox and its bundled data are on the path.
`which ... -all` should list exactly one copy.

## Install a completed archive

1. Open the `.mltbx` file with MATLAB and select **Install**.
2. The add-on identifier remains `c34a7296-2a27-41f3-8e54-fa8f047b7224`,
   supporting MATLAB's normal add-on upgrade path.
3. Run `patworks.GettingStarted` or `demoWavelengthSelection`. The latter
   displays the PLS component selection plot and returns the external RMSEP.

MATLAB registers the add-on paths and restores them at startup. The installer
maps the toolbox root, `examples` and `examples/learn`. `docs`, `skills` and
`third_party` are included without their own path entries. Do not add
`+package` folders directly to the path.

When switching from a checkout, remove its old path entry and work from a
different Current Folder; MATLAB prioritizes the Current Folder over add-ons.
Check the active copy with `which patworks.Pipeline -all` and
`which beerPLSCalibration -all`. Reopen existing live documents after an upgrade.

## Use a source checkout

Add only the checkout root, then call `patworks.setup`. Add `examples` and
`examples/learn` when opening demonstrations or Learn sheets. Each Learn
sheet is one plain-text Live Script (`examples/learn/<name>.m`): it opens in
the Live Editor with formatted text and inline figures, and runs like any
script.

```matlab
patworks.setup
patworks.GettingStarted
```

With an older add-on installed, put both the checkout and its `examples`
folder first on the path to run the checkout's demos. From the checkout root:

<!-- not run: changes the path -->
```matlab
patworksRoot = pwd;
addpath(patworksRoot,fullfile(patworksRoot,'examples'),'-begin')
which demoInfluenceExplorer -all
```

The first resolved demo should be under the checkout. Staged defaults are included in the 0.16.1 installer.

The build runs its analysis, discovery, test and coverage gates before
packaging. Tests and developer tools are checkout-only resources.

## Read the guides in MATLAB

The guides in `docs/` are also MATLAB documentation pages. With PATworks on
the path (installed, or a checkout after `patworks.setup`), open the
documentation browser with `doc` and choose **Supplemental Software >
PATworks**. MATLAB Online does not display custom documentation; read the
guides on GitHub there.

The installed toolbox also brings a search index, so the documentation
browser's search box finds the guides. A checkout has no index (it is
generated when the toolbox is packaged); to build one for a checkout, run
`builddocsearchdb(fullfile(pwd, "doc", "html"))` from the repository root.
The index files are ignored by git.

## Dependencies and data

Serial native models, preprocessing and spectral readers use base MATLAB.
No PLS_Toolbox or DataSet installation is used by the new
distribution.

Parallel Computing Toolbox enables supported parallel work. `NJobs=1` or
`[]` selects serial execution; automatic mode falls back when resources are
unavailable. Explicit parallel requests require PCT when independent tasks
exist. Statistics and Machine Learning Toolbox enables selected MATLAB
SVM/tree, experimental-design and explanation interfaces. Ordinary use needs
neither Python nor network access.

The beer, tablets, corn, barley, straw, glucose, iris and Dorrit studies are
bundled; load them with `patworks.datasets.load` (as `SpectralData`) or
`patworks.datasets.loadStudy` (the original struct; the only route for the
three-way Dorrit tensor). The coffee and
fermentation CSV loaders retain table/matrix outputs. Authors and source
terms are in [the study notice](../third_party/PUBLIC_STUDIES_NOTICE.md).
No vendor DataSet classes or external engine source are packaged.

All Learn sheets run without external vendor installations; see
[Learn status](history/LEARN_PORT.md).

## Upgrading from 0.19

Release 0.19 renamed about 60 options and properties and kept the old names
as deprecated aliases. Release 0.20 removes those aliases, as announced: an
old option name is now rejected by MATLAB's argument check (unknown
name-value argument) and an old property name no longer exists. Replace the
names as listed; values and defaults are unchanged unless a row says
otherwise. In 0.19 an old option name warned `patworks:deprecated:<Old>`,
so code that ran without that warning uses no removed option. The old
property names (the rows marked "property") never warned: search your code
for them.

An old option name that is the leading part of its new name is a special
case: MATLAB R2026b accepted `Metadata` for `MetadataFields` in our tests,
with the same effect, and `XVal`/`YVal` (now `XValidation`/`YValidation`)
may behave the same way. Do not rely on it; write the full new name.

| Old name (removed in 0.20) | New name | Where |
| --- | --- | --- |
| `RandomState` | `Seed` | option and property of `PCA`, `RobustPCA`, `MCR`, `TSNE`, `UMAP`, `RobustPLS`, `VSN` and the augmenters (`AddNoise`, `BaselineShift`, `FractionalShift`, `GaussianBroadening`, `IndexShift`, `ScatterShift`, `SpectrumScale`); option of `bootstrapPLS`, `bootstrapPCA` |
| `TargetIndex` | `Response` | option of `permutationImportance`, `permutationShapley`, `partialDependence`, `accumulatedLocalEffects`, `mathworksExplain` and every `PLSInspector` method; option and property of `PredictionGateway`, `QQPlot`, `PredictedVsActualPlot`, `ResidualDistributionPlot`, `OutlierTriagePlot`, `YResidualsPlot` |
| `ResponseIndex` | `Response` | `plotResidualControlChart` |
| `YColumns` | `Response` | `limitOfDetection` |
| `XVal`, `YVal` | `XValidation`, `YValidation` | `PLSInspector`, `PCAInspector`, `PreprocessingInspector` |
| `XValScores`, `YValScores`, `ValColorBy`, `ValAnnotations`, `ValSampleIDs`, `ValOriginalRows` | `XValidationScores`, `YValidationScores`, `ValidationColorBy`, `ValidationAnnotations`, `ValidationSampleIDs`, `ValidationOriginalRows` | `InnerRelationsPlot` |
| `TestSpectra`, `TestResponses` | `XTest`, `YTest` | `limitOfDetection` |
| `ValidationResult` | `CrossValidation` | `validation.writeModelReport` |
| `CVResult` | `CrossValidation` | `summarizeWorkflow` |
| `Groups` (variable groups) | `VariableGroups` | option of `permutationImportance`, `permutationShapley`, `partialDependence`, `accumulatedLocalEffects`, `mathworksExplain`; option and property of `BlockScaler`. `Groups` for sample groups (cross-validation, resampling) is unchanged |
| `GroupNames` | `VariableGroupNames` | `permutationImportance`, `permutationShapley` |
| `Standardize` | `Scale` (default still `true`) | option and property of `SVMDA` |
| `Ridge` | `Regularization` | option and property of `SBC`, `ConsistencyRegressor`, `StreamingRX` |
| `Components` | `NumComponents` | option and property of `SPORT` |
| `Cutoff` | `Confidence` | option and property of `RobustPCA`, `RobustPLS` |
| `Iterations` | `MaxIterations` | option and property of `RecursivePLSSelector` |
| `Metadata` (constructor) | `MetadataFields` | option and property of `MetadataFunctionTransformer`; the `Metadata=struct()` of `fit` and `transform` is unchanged |
| `Copy` | none (it had no effect) | option and property of `PLS`, `PLSDA`: delete it from the call |
| `Penalty` | `Asymmetry` | option and property of `AsLS` |
| `Ratio` | `Tolerance` | option and property of `ArPLS` |
| `SolverType` | `Solver` | option and property of `AsLS`, `ArPLS`, `AirPLS`, `WhittakerFilter` |
| `MaxIterAfterWarmstart` | `MaxIterationsAfterWarmStart` | option and property of `AsLS`, `ArPLS`, `AirPLS` |
| `ReferenceSpectrum=` | `Reference=` | option of `PQN`; the stored `ReferenceSpectrum` property keeps its name |
| `Tolerance` | `ResidualTolerance` | option and property of `VSN` |
| `NumIterations`, `TrainFraction` | `NumResamples`, `SampleFraction` | `mccvOutlierMap` |
| `Repeats` | `NumRepeats` | `makeSplits` |
| `NumTries` | `NumStarts` | `doe.design` |
| `Alpha` | `Confidence` (= 1 − `Alpha`) | `ResponseSurfaceModel.predict`: `predict(runs, Alpha=0.1)` becomes `predict(runs, Confidence=0.9)` |
| `Metric` | `Scoring` | `permutationImportance` |
| `Bandwidth` | `KernelScale` | `kernelTwoSampleTest` |
| `Axes` | `Parent` | `plotMCCVOutliers`, `plotDesignSpace`, `explain.plotImportance` |
| `Figure` | `Parent` | `plotBootstrapCI` |
| `NumTargets` (property) | `NumResponses` | `PLS`, `PLSDA`, `PCR`, `MLR`, `HuberPLS`, `RobustPLS`, `NPLS`, `MLPCA`, `SPORT`, `MultiBlockRegressor`, `BiasCorrectedRegressor`, `SplitConformalRegressor`, `PredictionEnsemble`, `MatlabEstimator`, `RotatedPredictor` |
| `Iterations` (property) | `NumIterations` | `SparsePCA`, `TSNE`, `OSC`, `HuberPLS` |
| `StopReason` (property) | `TerminationReason` | `HuberPLS` |
| `ConvergenceStatus` (property) | `TerminationReason` | `MCR`, `SparsePCA`, `TSNE`, `UMAP` |
| `ComponentsFitted` (property) | `NumComponentsFitted` | `SIMCA`, `SPORT` |
| `QThreshold`, `T2Threshold` (properties) | `QLimit`, `T2Limit` | `BatchMonitor` |

Not affected:

- Fields of result structs. Results that gained a new field name in 0.19
  still carry the old field next to it (for example `Bandwidth` and
  `KernelScale` from `kernelTwoSampleTest`, `NumIterations` and
  `NumResamples` from `mccvOutlierMap`, `Alpha` and `Confidence` in the
  details of `ResponseSurfaceModel.predict`).
- The names deprecated in 0.20 (`XAxis` → `Axis`, `XAxisUnits` →
  `AxisUnits`, `XAxisLabel` → `AxisLabel`, `Wavelengths` → `Axis`,
  `QConfidence` → `Confidence`, `UMAP` `MaxEpochs` → `MaxIterations`,
  `ShowMetricsBox`/`AddStats`/`ShowStatistics` → `ShowMetrics`): they still
  work and warn `patworks:deprecated:<Old>` once per session.
- Error identifiers: see [`design/ERROR_IDS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/ERROR_IDS.md) for
  the 0.18 → 0.19 table.

## Which version is running?

```matlab
patworks.version                          % for example "0.20.0"
which('patworks.Pipeline', '-all')        % the copy MATLAB runs
```

Record `patworks.version` next to `version` (MATLAB) in saved results, so a
number can be traced to the toolbox that produced it.

## Earlier versions

The sealed 0.11.0 and earlier installers retain their original code and
scope. The 0.7.0 installer uses `chemotools.*`; the PATworks namespace began
with 0.8.0. Saved objects with earlier class identities require an explicit
migration or refitting; an add-on upgrade does not rename serialized classes.
See [release status](history/RELEASE.md).

For code ported from Python chemotools, `patworks.utils.allEstimators()`,
`allFunctions()` and `allDisplays()` list the PATworks classes, functions and
plot classes that have a chemotools counterpart.

Earlier installers are kept unchanged under `release/<version>/`, each with
its `VALIDATION.json`: the 0.16.1 Windows preview (staged demos and
hyperspectral preview), the [0.13.0 release](history/RELEASE.md#0130-windows-preview)
(component selection plot, more wavelength selectors, scoring with a
calibrated detector) and the 0.12.0 installer `PATworks_MATLAB_0.12.0.mltbx`,
named **PATworks (Preview)** (interactive Q/T² diagnostics, Cook's distance
and linked selections). Building an archive does not install or publish it.

Manage or uninstall a completed toolbox through **Home > Add-Ons > Manage
Add-Ons**. No permanent path or personal agent configuration is changed by
the source checkout itself.

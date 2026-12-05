# Learn in the MATLAB Live Editor

PATworks 0.18.0 includes **18 Live Editor sheets** and readable MATLAB source
companions for MATLAB R2026b. They use native `patworks.*` methods and bundled
credited public datasets. PLS_Toolbox, DataSet, Python and
network access are unnecessary for ordinary execution. Selected MATLAB SVM,
experimental-design and explanation routes use Statistics and Machine Learning
Toolbox; optional comparisons are identified in the individual lesson.

## Start

With the installed toolbox, open a lesson by name:

```matlab
open(which('beerPLSCalibration'))
open(which('beerInnerRelations'))
open(which('beerBootstrapUncertainty'))
open(which('beerPipelineScreening'))
```

From a checkout, first add its root, `examples` and `examples/learn` to the
MATLAB path. Keep the same-name readable companions under `source/` off the
execution path. Close and reopen an already-open live document after an
upgrade, then run its sections in order. Fitted models, intermediate arrays
and `learnResult` remain available for further exploration.

The enhanced **beer inner-relations** lesson links Q/T² component paths,
calibration Cook's distance and sample selection across both inner-relation
score conventions. Its reference percentiles use calibration only. PLS Cook
calculations distinguish a fixed fitted score basis from actual deleted-case
refitting; selected samples are highlighted without automatic removal. See
[the diagnostic definitions](../../docs/OUTLIER_DIAGNOSTICS.md).

## Fifteen applied studies

Begin with beer preprocessing and calibration. Corn, fluorescence
and experimental design can also be studied independently. The credited
public studies are bundled as numeric arrays; the design lesson uses
explicitly simulated responses.

| # | Live sheet | Main question |
| --- | --- | --- |
| 1 | [Choose and fit spectral preprocessing](beerPreprocessing.mlx) | Fit scatter references inside each fold; compare recipes fairly. |
| 2 | [Build and validate a beer PLS calibration](beerPLSCalibration.mlx) | Separate apparent, out-of-fold and held-out prediction error. |
| 3 | [Read the inner relations of PLS components](beerInnerRelations.mlx) | Interpret sequential response scores; link Q/T², Cook's distance and sample identity. |
| 4 | [Trace influential beer spectra to wavelengths](beerInfluenceDiagnostics.mlx) | Connect original sample identity, leverage and residual contributions. |
| 5 | [Validate the complete interval PLS search](beerIntervalSelection.mlx) | Repeat interval and component selection inside outer validation. |
| 6 | [Assess interval selection stability](beerSelectionStability.mlx) | Distinguish repeated selection frequency from statistical significance. |
| 7 | [Calibrate honest prediction intervals](beerPredictionIntervals.mlx) | Keep proper training, conformal calibration and test samples separate. |
| 8 | [Quantify bootstrap bands, resampling regimes and JaB+ intervals](beerBootstrapUncertainty.mlx) | Contrast pointwise BCa vs simultaneous `sup-t` bands, wild/moving-block resampling, and finite 95% `QueryX` Jackknife+-after-Bootstrap intervals. |
| 9 | [Screen preprocessing and variable-selection pipelines without leakage](beerPipelineScreening.mlx) | Screen combinatorial preprocessing and wavelength grids via fold-isolated prefixes, compare `SavGol -> Cut` vs `Cut -> Local SNV/VSN` order, read the `RMSECV/RMSEC` Pareto ratio cloud, and verify `reconstructScreenedPipeline` parity. |
| 10 | [Transfer a corn calibration between instruments](cornCalibrationTransfer.mlx) | Fit target-to-source maps using disjoint paired standards. |
| 11 | [Filter paired instrument differences with GLSW](cornGLSWFiltering.mlx) | Learn nuisance directions from standards and reuse the fitted filter. |
| 12 | [Fuse aligned corn instrument blocks](cornMultiblockFusion.mlx) | Preserve sample identity while fitting block scaling on training rows. |
| 13 | [Compare fluorescence tensor models](fluorescenceMultiwayModels.mlx) | Respect the sample mode and compare held-out tensor reconstruction. |
| 14 | [Monitor a fitted calibration across instrument cohorts](cornDeploymentMonitoring.mlx) | Reuse reference distributions without treating cohorts as a time series. |
| 15 | [Plan a response-surface experiment](experimentalDesignPlanning.mlx) | Use physical bounds, replicated runs and explicitly simulated responses. |

The studies are independently authored around native PATworks interfaces.
The curriculum catalog retains the upstream demonstration topics that
inspired them; identical vendor results are not assumed. Beer retains its
historical response-sorted calibration/test partition. Corn splits are
explicit illustrative row splits and instrument cohorts are not timestamps.
Fluorescence reconstruction does not establish chemical identification.
Read each lesson's scope before reusing a workflow.

All searches use `NJobs=1` in the teaching runs. Parallel options remain
available when adapting an appropriately sized workflow with PCT. Fitted
preprocessing stays inside calibration folds, and held-out data do not tune
the illustrated search.

The fifteen extended `.mlx` companions ship without saved execution output.
Executed copies, HTML exports and review figures stay local under
`artifacts/learn_extended/`. The original three walkthroughs below retain
their separately verified saved outputs. Dataset authors, exact identities
and source terms are retained in [the study notice](../../third_party/PUBLIC_STUDIES_NOTICE.md).

## Original three walkthroughs

These adapt the original upstream [Chemotools Learn use cases](https://chemotools.org/learn/index.html)
with native MATLAB models, bundled data and explicit training/validation
boundaries. Original authors and dataset credits remain recorded.

| Live walkthrough | Readable source | Workflow |
| --- | --- | --- |
| [Explore the datasets](exploreDatasets.mlx) | [exploreDatasets.m](source/exploreDatasets.m) | Tables/matrices, spectral axes, class counts and response alignment. |
| [Glucose monitoring with PLS](glucoseMonitoring.mlx) | [glucoseMonitoring.m](source/glucoseMonitoring.m) | Range/baseline/derivative preprocessing, component tuning, out-of-fold predictions and fitted online application. |
| [Classify coffee origins](coffeeClassification.mlx) | [coffeeClassification.m](source/coffeeClassification.m) | Stratified holdout, training PCA, SNV/derivatives, component selection and held-out classification. |

The glucose cut follows source coordinates 950 to 1500 with an exclusive
end; its derivative uses unit channel spacing. Online spectra have no
individual timestamps, so the trajectory illustration states its assumed
1.25-minute cadence and zero origin. HPLC retains its recorded times and
unmodified responses. Online prediction error needs independently justified
time alignment.

The coffee positional cut retains 1340 variables. Supplied coffee headers
are indices, not physical wavelengths. Exploratory PCA does not select
PLS-DA complexity, and the displayed softmax scores are uncalibrated. These
small studies illustrate workflows rather than deployment performance.

## Compatibility and rebuilding

The required minimum release is MATLAB R2026b. The `.m` companions are
ordinary readable scripts, and helpers are qualified functions in the
PATworks runtime so executing lesson cells does not depend on file-local
helper lookup.

Rebuild in a dedicated development MATLAB batch session:

```matlab
patworks.setup
addpath('tools')
originalReport = buildLearn;
extendedReport = buildExtendedLearn;
% Rebuild one changed extended sheet against an existing complete report:
oneReport = buildExtendedLearn(struct('Names',"beerPipelineScreening"));
```

The builders convert readable sources, execute live companions independently,
compare numerical metrics, verify figure/error outputs and preserve caller
path, random state and unrelated figures. The extended builder runs the
live document before its source companion. Its Live Editor conversion API
is a development dependency; ordinary lesson execution uses the distributed
files. Generated reports, executed copies and HTML galleries remain under
`artifacts/learn/` and `artifacts/learn_extended/`.

All 18 source/live pairs are verified on MATLAB R2026b with identical
source-versus-live metrics and clean zero-output distributed `.mlx` files.
Source tests and rebuilt-live checks are separate evidence; see
[release history](../../docs/RELEASE.md) and [bootstrap reference](../../docs/BOOTSTRAP.md).

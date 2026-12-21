# Model selection and validation

`patworks.modelSelection`: Folds, cross-validation, searches and screens, resampling and the choice of samples to assay.

Guides: [Choosing preprocessing, latent variables and wavelengths](../MODEL_SELECTION.md), [Validating a calibration: cross-validation, nested CV and test sets](../VALIDATION.md), [The best of many is optimistic](../concepts/OPTIMISM.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.modelSelection.<name>` shows the same.

## Folds and cross-validation

Split the rows and estimate prediction error honestly.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`makeSplits`](../../+patworks/+modelSelection/makeSplits.m) | function | Create cross-validation folds or a test split of the sample rows | `Method`, `NumFolds`, `Seed`, `Groups`, `Labels`, `NumRepeats`, `FoldIDs`, `BlockSize`, and 4 more |
| [`crossValidate`](../../+patworks/+modelSelection/crossValidate.m) | function | Cross-validate one model or pipeline on given folds | `Scoring`, `Aggregation`, `Groups`, `SampleWeights`, `Metadata`, `SampleMetadata`, `ReturnModels`, `ReturnIndices`, and 2 more |
| [`imputedCrossValidate`](../../+patworks/+modelSelection/imputedCrossValidate.m) | function | Cross-validate a model on data with missing values | `Imputer`, `Scoring`, `Aggregation`, `Groups`, `SampleWeights`, `Metadata`, `SampleMetadata`, `ReturnModels`, and 3 more |
| [`nestedValidate`](../../+patworks/+modelSelection/nestedValidate.m) | function | Validate a complete model search on outer folds (nested cross-validation) | `Splits`, `NumInnerFolds`, `InnerDesign`, `InnerSplitsFcn`, `Groups`, `Seed`, `Scoring`, `Aggregation`, and 4 more |
| [`selectSamples`](../../+patworks/+modelSelection/selectSamples.m) | function | Pick a representative subset of samples (Kennard-Stone or DUPLEX) | `Method`, `Groups`, `IncludedRows`, `Scale` |

## Choosing preprocessing and latent variables

Compare preprocessing recipes and numbers of components with every step refitted per fold.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`plsPathSearch`](../../+patworks/+modelSelection/plsPathSearch.m) | function | Choose preprocessing and the number of PLS components by cross-validation | `Scoring`, `ScoreTolerance`, `Direction`, `Aggregation`, `ModelOptions`, `Refit`, `ErrorAction`, `Groups`, and 5 more |
| [`plsdaPathSearch`](../../+patworks/+modelSelection/plsdaPathSearch.m) | function | Choose preprocessing and the number of PLS-DA components by cross-validation | `Scoring`, `ScoreTolerance`, `Direction`, `Aggregation`, `ModelOptions`, `Refit`, `ErrorAction`, `Groups`, and 5 more |
| [`screenPLS`](../../+patworks/+modelSelection/screenPLS.m) | function | Screen many preprocessing combinations for PLS and rank them | `Exclude`, `Labels`, `Choose`, `RMSECVTolerance`, `MaxRatio`, `TopK`, `Mode`, `MaxPipelines`, and 10 more |
| [`screenPLSDA`](../../+patworks/+modelSelection/screenPLSDA.m) | function | Screen many preprocessing combinations for PLS-DA and rank them | `Exclude`, `Labels`, `Choose`, `ErrorTolerance`, `MaxRatio`, `TopK`, `Mode`, `MaxPipelines`, and 10 more |
| [`screeningPlan`](../../+patworks/+modelSelection/screeningPlan.m) | function | List the pipelines a screen will evaluate, as a table you can edit | `Exclude`, `Labels`, `Metadata`, `Mode`, `MaxPipelines`, `NumPipelines`, `Seed` |
| [`stepGrid`](../../+patworks/+modelSelection/stepGrid.m) | function | Create one preprocessing step for every combination of settings | `Filter` |
| [`intervalSteps`](../../+patworks/+modelSelection/intervalSteps.m) | function | Create variable-window selector steps for screenPLS | `Width`, `Step`, `PhysicalIntervals`, `Metadata`, `MandatoryFeatures`, `ExcludedFeatures` |
| [`reconstructScreenedPipeline`](../../+patworks/+modelSelection/reconstructScreenedPipeline.m) | function | Rebuild the pipeline of any model in a screenPLS or screenPLSDA result |  |

## Tuning settings

Search the settings of any model or pipeline.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`gridSearch`](../../+patworks/+modelSelection/gridSearch.m) | function | Tune model settings by cross-validating every candidate | `Scoring`, `Direction`, `Aggregation`, `Refit`, `ErrorAction`, `AllowNonconvergedEM`, `Groups`, `SampleWeights`, and 4 more |
| [`randomSearch`](../../+patworks/+modelSelection/randomSearch.m) | function | Tune model settings on a random subset of the candidates | `NumCandidates`, `Seed`, `Scoring`, `Direction`, `Aggregation`, `Refit`, `ErrorAction`, `AllowNonconvergedEM`, and 5 more |
| [`parameterGrid`](../../+patworks/+modelSelection/parameterGrid.m) | function | List every combination of the given setting values |  |
| [`sampleParameters`](../../+patworks/+modelSelection/sampleParameters.m) | function | Draw random settings from ranges or lists of values | `NumCandidates`, `Seed` |

## Spectral windows

Find the window or windows that predict best.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`intervalPLSSearch`](../../+patworks/+modelSelection/intervalPLSSearch.m) | function | Find the best single spectral window for PLS (interval PLS) | `Width`, `Step`, `PhysicalIntervals`, `Components`, `MandatoryFeatures`, `ExcludedFeatures`, `PreprocessingFactory`, `PreprocessingCandidates`, and 12 more |
| [`multiIntervalPLSSearch`](../../+patworks/+modelSelection/multiIntervalPLSSearch.m) | function | Find the best combination of spectral windows for PLS | `Width`, `Step`, `PhysicalIntervals`, `Strategy`, `MinIntervals`, `MaxIntervals`, `MaxCandidates`, `StopOnNoImprovement`, and 21 more |

## Resampling and significance

Confidence intervals, permutation tests and the stability of a selection.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`bootstrapPLS`](../../+patworks/+modelSelection/bootstrapPLS.m) | function | Bootstrap confidence intervals for PLS coefficients, VIP and loadings | `NumBootstraps`, `Confidence`, `Method`, `Resample`, `Groups`, `BlockLength`, `QueryX`, `QueryMetadata`, and 11 more |
| [`bootstrapPCA`](../../+patworks/+modelSelection/bootstrapPCA.m) | function | Bootstrap confidence intervals for PCA loadings and scores | `NumBootstraps`, `Confidence`, `Method`, `Resample`, `Groups`, `BlockLength`, `Quantities`, `ExtraComponents`, and 10 more |
| [`permutationTest`](../../+patworks/+modelSelection/permutationTest.m) | function | Test whether a model beats chance by shuffling the responses | `Direction`, `NumPermutations`, `Seed`, `ExchangeabilityBlocks`, `Groups`, `Permutations`, `ReturnPermutations`, `NJobs` |
| [`plsCVWorkflow`](../../+patworks/+modelSelection/plsCVWorkflow.m) | function | Cross-validated PLS workflow that permutationTest can run fast | `NumComponents`, `Splits`, `FoldIDs`, `Scale`, `Scoring`, `Aggregation` |
| [`selectionStability`](../../+patworks/+modelSelection/selectionStability.m) | function | Measure how stable a variable selection is across subsamples | `NumResamples`, `SampleFraction`, `Resamples`, `Groups`, `Threshold`, `BandGroups`, `Seed`, `ErrorAction`, and 4 more |
| [`plsSelectionWorkflow`](../../+patworks/+modelSelection/plsSelectionWorkflow.m) | function | PLS variable selector that selectionStability runs fast | `Method`, `NumComponents`, `Scale`, `Threshold`, `TopK` |

## Choosing samples to assay

Decide which samples to send for reference analysis next.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`nextReferenceSample`](../../+patworks/+modelSelection/nextReferenceSample.m) | function | Choose the next sample to send for reference analysis | `Method`, `CalibrationGroups`, `PoolGroups` |
| [`selectAssayBatch`](../../+patworks/+modelSelection/selectAssayBatch.m) | function | Choose a batch of distinct specimens to send for reference analysis | `BatchSize`, `Noise` |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.

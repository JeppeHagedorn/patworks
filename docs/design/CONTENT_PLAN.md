# New demos and Learn lessons (plan)

Content built on the features added in the plot/data rework: `SpectralData`,
the `patworks.plot` API (including `tuning`, `candidates`, `cvSchemes`,
`permutation`, `stability`, `embedding`, `shapley`, `effects`, `landscape`,
precomputed predictions in `predicted`), and the advanced first-order transfer
methods (TOP, DOP, CCA, double-window PDS, PDS with background correction).

Each item names its question, data, the calls it showcases and what the reader
should take away. Learn lessons follow `examples/tabletsChemometricWalkthrough.m`
and `examples/learn/README.md`; demos follow the `demoSupport` step pattern and
are registered in `examples/+demoSupport/registeredDemos.m`.

## Learn lessons

| # | Lesson | Question | Data | Showcases | Depends on |
| --- | --- | --- | --- | --- | --- |
| 1 | `tabletsCalibrationTransfer` | Which transfer method should move a tablet assay model from instrument 1 to 2, and how many standards does it need? | tablets (40 standards, 460 test tablets per instrument) | DS, PDS, double-window PDS, PDS + background, SST, CCA, TOP, EPO; `plot.transfer`, `plot.predicted` with `Predictions=`, RMSEP vs number of standards | transfer methods |
| 2 | `cornTransferWithoutStandards` | What can be done when no sample was measured on both instruments? | corn m5 → mp5 | DOP (reference values only), di-PLS (unlabelled target spectra), GLSW for contrast; honest comparison with a standards-based PDS ceiling | transfer methods |
| 3 | `coffeeSVMTuning` | Does a tuned SVM beat PLS-DA, and is the tuning itself trustworthy? | coffee (iris as a sanity check) | `gridSearch` over C × kernel scale, `plot.tuning` heatmap (log axes), nested CV, `plot.confusion`, `plot.classScores`, `plot.permutation` | plots D |
| 4 | `beerExplainingPredictions` | Do Shapley values, ALE, VIP and the regression vector tell the same story about a calibration? | beer (and tablets for a scatter-dominated case) | `plot.shapley` summary and single-sample views, `plot.effects`, `plot.importance`, `plot.coefficients`; where explanations disagree and why | plots E |
| 5 | `exploringWithEmbeddings` | What do UMAP and t-SNE show that PCA does not, and what must not be read from them? | corn (three instruments), coffee, iris | `plot.embedding` vs `plot.scores`, perplexity / neighbour sweeps, neighbourhood purity, distances between clusters are not meaningful | plots E |
| 6 | `glucoseValidationDesign` | How much does the cross-validation design change the error you report? | glucose (37 batches in 5 sets) | `plot.cvSchemes` (random, venetian, contiguous, leave-one-set-out, whole batches), RMSECV per design, `plot.candidates`, `plot.permutation` for significance, `plot.predicted` with out-of-fold predictions | plots D |
| 7 | `beerSelectionUnderUncertainty` | Is the selected region real, or an artefact of this calibration set? | beer | `plot.stability` (selection frequency), `plot.bootstrap` bands, `plot.permutation`, nested validation of the whole procedure | plots D |

## Demos

| Demo | Steps | Showcases | Depends on |
| --- | --- | --- | --- |
| `demoTransferMethods` | simulate a shifted/broadened second instrument → compare all transfer methods on held-out pairs → RMSEP vs standards | every transfer class, `plot.transfer`, `plot.predicted` | transfer methods |
| `demoModelTuning` | tune SVM-DA (C × kernel scale) and PLS preprocessing on synthetic classes → read the landscape → nested estimate | `plot.tuning`, `plot.candidates`, `plot.confusion` | plots D |
| `demoExplainAndEmbed` | fit PLS on synthetic spectra with a known active band → Shapley/ALE recover the band → embedding of classes | `plot.shapley`, `plot.effects`, `plot.embedding` | plots E |

## Order

1. Merge the transfer methods and plot groups D and E; CI green.
2. Lessons 1–2 and `demoTransferMethods` (one agent).
3. Lessons 3, 6, 7 and `demoModelTuning` (one agent).
4. Lessons 4–5 and `demoExplainAndEmbed` (one agent).
5. README, curriculum catalog, manifest, registered demos, CHANGELOG.

## Wave 2 (after pipeline visualisation, reports, IOT/PACLS)

| # | Item | Question | Data | Showcases |
| --- | --- | --- | --- | --- |
| 8 | Learn `tabletsFromModelToReport` | How do I document a calibration so someone else can review it? | tablets | `summary(model)`, `plot.pipeline`, `plot.searchPath`, `report.calibration` (HTML), reading each report section and its checks |
| 9 | Learn `blendCompositionWithoutCalibration` | How far do pure-component spectra get you, and when do you need calibration samples? | simulated blends (stated plainly), built from Gaussian-band pure spectra with pathlength variation and an unmodelled excipient | `CLS(Algorithm="iot")` direct and `EstimateScale`, indirect IOT, `PACLS` (supplied shape, residual shapes, known C), PLS with 5/10/20 calibration blends; RMSEP vs number of calibration samples |
| 10 | Learn `cornRobustCalibration` | What do a few bad references or spectra do to PLS, and do robust models help? | corn with planted outliers (stated) | `outlierMap`, `distances` (Cook's), `RobustPLS`, `HuberPLS` vs `PLS`, `predicted` comparisons, honest cost of robustness on clean data |
| D4 | `demoPipelineAnatomy` | — | synthetic | `summary`, `plot.pipeline` with thumbnails and selectors, `plot.searchPath` on a small screen |
| D5 | `demoCalibrationReport` | — | synthetic | `report.Report` builder and `report.calibration` written to tempdir |
| D6 | `demoCalibrationFree` | — | synthetic blends | IOT with/without `EstimateScale`, PACLS with an interferent |

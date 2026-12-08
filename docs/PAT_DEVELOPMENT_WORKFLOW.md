# Develop and validate a PAT calibration

PATworks has the pieces to take a spectral calibration from a first fit to an independent evaluation. The analyst supplies the reportable unit, reference assay, representative lots, and criteria for use. Start with a fixed recipe for a quick answer. Use the development route when model settings will be chosen from data or the result will support a process decision. The rule that matters most: choose everything that is tuned (preprocessing, latent variables, wavelengths) on development data only, and judge the final recipe on lots that played no part in those choices.

## Which one do I use?

| Route | Use it when | Start with |
| --- | --- | --- |
| Quick fit | A fixed recipe, a first answer on a supplied test set | The example below |
| Development workflow | Settings are chosen from data, or the result supports a process decision | `demoPATDevelopment`, then [Validation](VALIDATION.md) and [Model selection](MODEL_SELECTION.md) |
| Handoff | Someone else must trust, reproduce and use the result | [Validation reports](VALIDATION_REPORTS.md), the evidence table below |

## Fit one model quickly

Run this from a MATLAB session where the toolbox is on the path. A source checkout needs its root on the path. The installer exposes the root and its examples.

```matlab
beer = patworks.datasets.loadStudy("beer");
template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=3,Scale=false)});
fitted = template.fit(beer.X,beer.y);
prediction = fitted.predict(beer.XTest);
rmsep = patworks.metrics.rmse(beer.yTest,prediction)
```

Use one row per specimen or declared measurement and one column per predictor. Supply a numeric reference with the same row order. Retain the returned fitted value. This example scores a fixed recipe against the study's supplied test set in degrees Plato. For your own spectral data, put a strict `patworks.io.FeatureSchema` first in the pipeline and pass the actual ordered axis and units to both fit and predict. Coordinate interpolation, when justified, is an explicit step before fitting on a common grid. [Feature schema](../+patworks/+io/FeatureSchema.m) · [Spectral import](DATA.md)

## Follow the development workflow

For a visual walkthrough, run `demoPipelineTuning` with the examples on the MATLAB path. Read the grouped CV error for each preprocessing and PLS component count, then look at the held-out spectra before and after the selected preprocessing (`patworks.plot.preprocessing`). The prediction plot (`patworks.plot.predicted`) shows the holdout RMSEP, SEP, bias, slope and Syx in simulated response units. A negative bias means the predictions were lower than the references on average.

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
addpath('examples') % Source checkout. The installer adds this path.
r = demoPATDevelopment;
```

The demo reveals the intended result and limits, the lot split, the search, the assessment on later lots, the wavelength check, and the handoff in that order. The demo pauses interactively and narrates in batch. The data are simulated so the analyst can inspect a known selectivity failure after the assessment is revealed. No figures or external data are required. [Runnable example](../examples/demoPATDevelopment.m)

| Decision | PATworks route | Evidence to keep |
| --- | --- | --- |
| What must be measured and under what conditions? | Use the DoE tools when experimental factors can be varied. Declare the reportable unit, reference procedure, range, nuisance conditions, and allowable error before model selection. | Study design and specimen, scan, lot and reference IDs. [DoE](DOE.md) |
| Can the spectra and references be joined and used? | Use a supported reader or pass an existing numeric matrix. Join source records by physical identity. Use `FeatureSchema` to check axis and units and `normalizationReport` to see how a fitted normalizer used each scan. | Input file identities and hashes, exclusions, scan aggregation, axis and units, and the pre-fit data checks. [Normalization audit](PREPROCESSING.md#inspect-normalization-scan-by-scan) |
| Which model or preprocessing is justified? | Start with a fixed centering-only PLS or an appropriate known-mixture CLS comparator. Use the same development partitions for all candidates. `plsPathSearch` compares PLS components and preprocessing. `gridSearch` handles other compatible estimators. | Candidate definitions, their errors on the same development observations, the reason for the choice, and relevant spectral diagnostics. [Model selection](MODEL_SELECTION.md) |
| How does it perform on the next physical unit? | Use whole-lot forward splits when future lots are the target. Reserve external lots to evaluate the selected pipeline. If comparing complete tuning procedures without such a holdout, use `nestedValidate` with an explicit inner design. | Exact train, validation, gap, and external identities. Retain bias, prediction error and coverage by lot and level in reportable units. [Validation](VALIDATION.md) · [Nested validation](VALIDATION.md#estimate-the-error-of-a-tuned-model-nested-cv) |
| Is the procedure suitable for the decision? | Use `assessMethodPerformance` for a planned precision, agreement or routine-check study. Use detection operating points for threshold or no-call decisions. | Predefined limits, observed performance, independent-unit counts, reportable range, exclusions and the action for failed criteria. [Method performance](UNCERTAINTY.md#assess-an-analytical-procedure) · [Detection](DETECTION_PERFORMANCE.md) |
| Can someone reproduce and monitor the result? | Save the fitted pipeline and metadata. Export the completed validation with `writeValidationReport` and keep the external predictions separately. Use `replayReferenceRun` or a calibrated monitor when the use case calls for it. | Exact source or installer identity, MATLAB release, inputs, settings, seeds, splits, model and a stored reference prediction. [Evidence export](VALIDATION_REPORTS.md) · [Run replay](MONITORING.md#replay-a-run-and-trace-a-prediction) |

For a future-lot assessment, select and fit the pipeline before examining the external results. A failed or out-of-scope lot can motivate the next experiment. Evaluate any revised recipe against newly reserved evidence. For a model-building procedure assessed by nested validation, refit the deployment recipe separately on the allowed development data and record its lineage.

## Give the recipient three different kinds of evidence

| Question from the recipient | What to show |
| --- | --- |
| Can I trust this implementation? | Identify the exact package and MATLAB release. Show what was tested, including a known numerical answer and a deliberately invalid input with an understandable rejection. Keep the pass, fail and skip counts, known limitations and the release checksum. |
| Can I reproduce this answer? | Keep versioned input identities, the candidate settings and partitions, the fitted model and at least one known prediction. Reload the model in a fresh session and reproduce both the reported prediction and a rejected input. |
| Can I use this result for my samples? | State the measurement and decision, where it was tested, what was held back, the allowed error, the result compared with that limit, and the action if a sample falls outside the tested conditions. Include the per-specimen evidence so the summary can be checked. |

Label tuning error, external prediction error, and reference-method performance by how each was measured. For a routine handoff, use a first page that answers these questions in the user's units, with detailed splits and predictions linked behind it. Test coverage and a release checksum support software confidence. Independent evidence from representative material supports the proposed application.

The result from the staged example can be saved and checked in a fresh MATLAB session. The example includes the raw prediction inputs and the expected outputs to make that check concrete.

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
fitted = r.Fitted;
metadata = r.Metadata;
holdoutRows = r.Specimens.Role == "Future holdout";
testSpectra = r.Spectra(holdoutRows,:);
expected = r.Predictions.Prediction;
save("exampleModel.mat","fitted","metadata","testSpectra","expected")
```

<!-- not run: runs a demo, which DemoSmokeTest covers -->
```matlab
saved = load("exampleModel.mat");
observed = saved.fitted.predict(saved.testSpectra,Metadata=saved.metadata);
assert(max(abs(observed-saved.expected)) < 1e-12)
```

For a project handoff, include your assay references and acceptance limits, the exact package or source identity, and an example of a rejected input.
## Find the relevant help

Use `which('patworks.Pipeline','-all')` to locate the copy MATLAB will run. Use MATLAB `help` on that copy for inputs, outputs and defaults, and the workflow guides for assumptions and examples. The [PATworks agent skill](../skills/patworks-matlab/SKILL.md) routes quick fits, validation, evidence exports and specialist methods. Open it from the checkout or installed toolbox. The executable agent recipes are in the skill's `scripts` folder.

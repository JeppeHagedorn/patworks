# Choose the next calibration specimen to assay

`patworks.modelSelection.nextReferenceSample` recommends one specimen from an unassayed candidate pool. The default **improved greedy sampling** (iGS) uses the current model and measured references to identify gaps in calibration coverage. Use `modelSelection.selectSamples` with Kennard–Stone or DUPLEX to design an initial set when the first reference results are still pending. [Wu, Lin and Huang](https://arxiv.org/abs/1808.04245)

For candidate `i` and each assayed specimen `j`, compute the Euclidean predictor distance between them and the absolute difference between the candidate prediction and measured reference `j`. Multiply the two distances for that same pair. The candidate's score is its smallest product over all assayed specimens. Assay the candidate with the largest score. `Method="gsx"` uses predictor distance alone and `"gsy"` uses response distance alone. The result table shows the reference that limits each score and both component distances.

```matlab
% XCal and XPool are in the same training-fitted predictor or score space.
model = fit(patworks.regression.PLS(NumComponents=2),XCal,yCal);
yPoolPredicted = predict(model,XPool);
[rows,query] = patworks.modelSelection.nextReferenceSample( ...
    XCal,yCal,XPool,yPoolPredicted,CalibrationGroups=calSpecimen,PoolGroups=poolSpecimen);
disp(query.Ranking(1:min(5,height(query.Ranking)),:))
disp(query.SelectedID)
```

Run the reference assay for `query.SelectedID`, add its scans and measured value to calibration, remove `rows` from the pool, and refit before making the next query. `rows` indexes the supplied candidate pool. Specimen IDs can be text or matching numeric types. With IDs, the algorithm averages predictor rows and model predictions by specimen, requires one measured reference value per calibration specimen, and rejects specimens shared by both populations. With no IDs, each row is one unit. Ties select the earliest candidate in pool order.

Use an independent evaluation set to compare acquisition plans at a fixed assay budget. In a retrospective replay, reveal past reference values one query at a time. Compare iGS, predictor-only sampling and seeded random selection using the same initial calibration and test specimens. Examine error across the intended operating range as well as overall RMSEP. Predictions far outside a trained model's domain can give unreliable response distances. The acquisition score describes coverage and has no interpretation as a prediction interval.

Run `demoReferenceAcquisition` from `examples` to replay this comparison on the public beer spectra. The demo uses eight common starting panels, fixed three-component PLS models and the same 20 external beers throughout. At a budget of 20 total reference assays, median holdout RMSE in R2026b was 1.3813 °Plato for iGS, 1.4991 for GSx and 1.5008 for random sampling. The per-panel curves reveal differences that the medians conceal. All repeats reuse the same external beers. [Runnable example](../examples/demoReferenceAcquisition.m)

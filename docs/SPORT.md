# Combining preprocessing views with SPORT

`patworks.regression.SPORT` fits several ordered versions of the same spectra to one numeric response. For example, a raw spectrum can preserve useful intensity information, while standard normal variate (SNV) can emphasize band shape. SPORT fits PLS to the first view. Each later view contributes signal from the part of its spectrum left after projecting out previous training scores. This is sequential preprocessing through orthogonalization (SPORT), using sequential and orthogonalized PLS (SO-PLS). [Roger, Biancolillo and Marini (2020)](https://doi.org/10.1016/j.chemolab.2020.103975) · [Authors’ manuscript](https://iris.uniroma1.it/retrieve/5f4db52d-cb30-4c46-b1de-ce487313bf12/Roger_postprint_Sequential%20_2020.pdf)

## Predict and inspect the contributions

```matlab
d = patworks.datasets.loadStudy("beer");
views = {[],patworks.preprocessing.SNV()};
meta = struct('XAxis',d.XAxis,'XAxisUnits',"nm");
model = patworks.regression.SPORT(views,Components=[2 2]);
f = model.fit(d.X,d.y,Metadata=meta);
[prediction,contribution] = f.predict(d.XTest,Metadata=meta);
rmsep = patworks.metrics.rmse(d.yTest,prediction);
```

Each view is an unfitted transformer, an unfitted preprocessing pipeline, or `[]` for raw spectra. All views start from the same original rows. Use deterministic transformations that preserve each specimen and operate independently at prediction. Each nonzero-count view is centered in its own feature units. The native PLS fit within each block uses no additional autoscaling. Add a scaler to a view when appropriate.

The model learns the regression from earlier scores to a later block on calibration rows. When a new spectrum arrives, its earlier scores and the fitted regression determine its residual block. Its prediction equals `f.YMean + sum(contribution,2)`. Each column of `contribution` is in response units. The assignment of shared information to views depends on their order. `ComponentsFitted` records stable components retained in each view. An explicit zero skips the view. A completely redundant view or an exhausted response contributes zero.

## Choose complexity within calibration

Include the single-view alternatives in the same search. The following candidates all use four requested components. Positive counts can also vary across candidates. When repeated scans share a specimen or batch, give `makeSplits` the corresponding calibration group IDs via `Groups`.

```matlab
candidates = struct('Counts',{[4 0],[0 4],[2 2]});
build = @(p) patworks.regression.SPORT(views,Components=p.Counts);
splits = patworks.modelSelection.makeSplits(size(d.X,1),Method="venetian",NumFolds=5);
search = patworks.modelSelection.gridSearch(build,candidates,d.X,d.y, ...
    Splits=splits,Scoring="rmse",Metadata=meta,Refit=true,NJobs=1);
externalPrediction = search.BestEstimator.predict(d.XTest,Metadata=meta);
```

Choose view order and component counts on calibration folds. Use an outer grouped split or an untouched test set to evaluate the complete selection workflow. Different allocations of four components can produce different models even if the views come from the same instrument.

## Public beer comparison

`demoBeerSPORT(Visible="off")` compares three fixed models on the supplied 40 calibration and 20 test specimens. All models received four components before test evaluation. [Beer study and data credits](../third_party/PUBLIC_STUDIES_NOTICE.md)

| Calibration | Test RMSEP (% Plato) |
| --- | ---: |
| Raw full-spectrum PLS, four components | 0.65507 |
| SNV full-spectrum PLS, four components | 0.79217 |
| SPORT, two raw then two SNV components | 0.67302 |

Raw PLS gave the smallest error on these test beers. The demo returns a table with each observed value, all three predictions and both SPORT contributions so the paired differences can be examined by specimen. [Runnable beer example](../examples/demoBeerSPORT.m)

# Plot gallery

Every `patworks.plot` function with the example from its help text, which runs on the bundled datasets. Paste an example into MATLAB to draw the figure; the [Plotting](../PLOTTING.md) guide says which plot answers which question.

Pictures are shown for 41 of the 42 plots; the others appear here once `tools/renderPlotGallery.m` has rendered them.

## biplot

Plot sample scores and variable loadings of two components together. [Source](../../+patworks/+plot/biplot.m).

![biplot](../figures/gallery/biplot.png)

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.decomposition.PCA(NumComponents=2), d);
h = patworks.plot.biplot(model, d, ColorBy="Class");
h.Info.ExplainedVariance
```

## blandAltman

Bland-Altman plot of agreement between prediction and reference. [Source](../../+patworks/+plot/blandAltman.m).

![blandAltman](../figures/gallery/blandAltman.png)

```matlab
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
patworks.plot.blandAltman(model, d.role("test"));
```

## bootstrap

Plot bootstrap confidence bands along the spectral axis. [Source](../../+patworks/+plot/bootstrap.m).

![bootstrap](../figures/gallery/bootstrap.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
result = patworks.modelSelection.bootstrapPLS(4, cal.X, cal.Y, ...
    NumBootstraps=200, Metadata=cal.metadata());
patworks.plot.bootstrap(result, cal, Quantity="coefficients");
```

## candidates

Plot the CV curve of every preprocessing candidate. [Source](../../+patworks/+plot/candidates.m).

![candidates](../figures/gallery/candidates.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
windows = struct('Window', {7, 11, 15, 21});
factory = @(c) patworks.Pipeline({patworks.preprocessing.SavGol( ...
    Window=c.Window, PolyOrder=2, Derivative=1)});
s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
search = patworks.modelSelection.plsPathSearch(factory, windows, 1:8, ...
    cal.X, cal.Y, Splits=s);
patworks.plot.candidates(search, cal);
```

## classScores

Plot each sample's distance to two classes (Coomans plot). [Source](../../+patworks/+plot/classScores.m).

![classScores](../figures/gallery/classScores.png)

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.classification.SIMCA(NumComponents=2), d);
patworks.plot.classScores(model, d, Classes=["versicolor" "virginica"]);
```

## coefficients

Plot the regression vector along the spectral axis. [Source](../../+patworks/+plot/coefficients.m).

![coefficients](../figures/gallery/coefficients.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), cal);
patworks.plot.coefficients(model, cal);
```

## comparison

Plot a paired comparison of two models' prediction errors. [Source](../../+patworks/+plot/comparison.m).

![comparison](../figures/gallery/comparison.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
folds = mod((0:cal.NumSamples-1).', 5) + 1;
a = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=3), ...
    cal.X, cal.Y, FoldIDs=folds);
b = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=5), ...
    cal.X, cal.Y, FoldIDs=folds);
r = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV","5 LV"]);
patworks.plot.comparison(r, Units="%");
```

## confusion

Plot the confusion matrix of a classifier. [Source](../../+patworks/+plot/confusion.m).

![confusion](../figures/gallery/confusion.png)

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.classification.PLSDA(NumComponents=3), d);
patworks.plot.confusion(model, d);
```

## contributions

Plot one sample's Q or T² contribution along the spectral axis. [Source](../../+patworks/+plot/contributions.m).

![contributions](../figures/gallery/contributions.png)

```matlab
d = patworks.datasets.load("tablets");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
test = d.role("test").where("Instrument", 2);
m = patworks.plot.outlierMap(model, test, Calibration=d.role("calibration"));
[~, worst] = max(m.Data.Q);
patworks.plot.contributions(model, test, Row=worst, ...
    Calibration=d.role("calibration"));
```

## correlation

Plot the correlation of each variable with a response. [Source](../../+patworks/+plot/correlation.m).

![correlation](../figures/gallery/correlation.png)

```matlab
d = patworks.datasets.load("tablets");
patworks.plot.correlation(d.role("calibration"), Exclude=[1720 1898]);
```

## correlationLoadings

Plot each variable's correlation with two component scores. [Source](../../+patworks/+plot/correlationLoadings.m).

![correlationLoadings](../figures/gallery/correlationLoadings.png)

```matlab
d = patworks.datasets.load("iris");
model = fit(patworks.decomposition.PCA(NumComponents=2), d);
h = patworks.plot.correlationLoadings(model, d);
h.Data(:, ["Label" "ExplainedFraction"])
```

## cvCurve

Plot RMSECV (and RMSEC) against the number of components. [Source](../../+patworks/+plot/cvCurve.m).

![cvCurve](../figures/gallery/cvCurve.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=10);
search = patworks.modelSelection.plsPathSearch( ...
    @(~) patworks.preprocessing.SNV(), struct('Name', "SNV"), 1:12, ...
    cal.X, cal.Y, Splits=s);
patworks.plot.cvCurve(search, cal);
```

## cvSchemes

Compare cross-validation designs side by side. [Source](../../+patworks/+plot/cvSchemes.m).

![cvSchemes](../figures/gallery/cvSchemes.png)

```matlab
d = patworks.datasets.load("glucose");
patworks.plot.cvSchemes(d, ["venetian" "contiguous" "random" "group"], ...
    GroupBy="Batch", NumFolds=4);
```

## designSpace

Plot DoE design points, optionally over a response surface. [Source](../../+patworks/+plot/designSpace.m).

![designSpace](../figures/gallery/designSpace.png)

```matlab
schema = patworks.doe.FactorSchema(["Temperature","pH"], ...
    Bounds=[20 80; 4 8], Units=["degC",""]);
plan = patworks.doe.design(schema, Family="full-factorial", CenterPoints=3);
y = 50 + 5*plan.CodedRuns.Temperature - 3*plan.CodedRuns.pH;
surface = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, y);
patworks.plot.designSpace(plan, surface, ResponseName="Yield", ResponseUnits="%");
```

## distances

Plot Hotelling T², Q residual or Cook's distance per sample. [Source](../../+patworks/+plot/distances.m).

![distances](../figures/gallery/distances.png)

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = fit(patworks.regression.PLS(NumComponents=4), cal);
patworks.plot.distances(model, d, Statistic="q", ColorBy="role");
patworks.plot.distances(model, cal, Statistic="cooks");
```

## effects

Plot partial dependence and accumulated local effect curves. [Source](../../+patworks/+plot/effects.m).

![effects](../figures/gallery/effects.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
model = fit(patworks.regression.PLS(NumComponents=4), cal);
pdp = patworks.explain.partialDependence(model, cal.X(1:20,:), Feature=12);
ale = patworks.explain.accumulatedLocalEffects(model, cal.X(1:20,:), Feature=12);
patworks.plot.effects({pdp, ale}, cal.rows(1:20));
```

## embedding

Plot a two-dimensional UMAP or t-SNE map of the samples. [Source](../../+patworks/+plot/embedding.m).

![embedding](../figures/gallery/embedding.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.UMAP(NumNeighbors=10)}), cal);
patworks.plot.embedding(model, cal, ColorBy="API");
patworks.plot.embedding(model, d.role("test"), ShowReference=true);
```

## importance

Plot VIP scores or selectivity ratios along the spectral axis. [Source](../../+patworks/+plot/importance.m).

![importance](../figures/gallery/importance.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), cal);
patworks.plot.importance(model, cal);
patworks.plot.importance(model, cal, Method="sr");
```

## innerRelation

Plot X scores against Y scores for one PLS component. [Source](../../+patworks/+plot/innerRelation.m).

![innerRelation](../figures/gallery/innerRelation.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
model = fit(patworks.regression.PLS(NumComponents=5), cal);
patworks.plot.innerRelation(model, cal, Component=2);
```

## intervals

Plot prediction intervals against reference values. [Source](../../+patworks/+plot/intervals.m).

![intervals](../figures/gallery/intervals.png)

```matlab
d = patworks.datasets.load("beer");
conformal = patworks.regression.SplitConformalRegressor( ...
    patworks.regression.PLS(NumComponents=4), Coverage=0.9);
cal = d.role("calibration");
conformal = conformal.fit(cal.X, cal.Y);
patworks.plot.intervals(conformal, d.role("test"));
```

## landscape

Plot a two-dimensional landscape or image map. [Source](../../+patworks/+plot/landscape.m).

![landscape](../figures/gallery/landscape.png)

```matlab
s = patworks.datasets.loadStudy("dorrit");
patworks.plot.landscape(s, Sample=1, Contours=8);
residual = squeeze(s.Tensor(1,:,:)) - squeeze(mean(s.Tensor, 1));
patworks.plot.landscape(residual, XAxis=s.Axes{3}, YAxis=s.Axes{2}, ...
    XLabel="Excitation (nm)", YLabel="Emission (nm)", Diverging=true);
```

## loadings

Plot component loadings (or weights) along the spectral axis. [Source](../../+patworks/+plot/loadings.m).

![loadings](../figures/gallery/loadings.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=4)}), cal);
patworks.plot.loadings(model, cal, Components=1:2);
```

## loadingsHeatmap

Plot loadings of many components as a variables-by-components map. [Source](../../+patworks/+plot/loadingsHeatmap.m).

![loadingsHeatmap](../figures/gallery/loadingsHeatmap.png)

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=6)}), cal);
patworks.plot.loadingsHeatmap(model, cal, Normalize="component");
```

## multiwayLoadings

Plot the loadings of one mode of a PARAFAC or Tucker model. [Source](../../+patworks/+plot/multiwayLoadings.m).

![multiwayLoadings](../figures/gallery/multiwayLoadings.png)

```matlab
s = patworks.datasets.loadStudy("dorrit");
model = patworks.multiway.PARAFAC(NumComponents=4, ...
    SampleMode=s.SampleMode).fit(s.Tensor);
modes = setdiff(1:3, s.SampleMode);
patworks.plot.multiwayLoadings(model, Mode=modes(1), ...
    Axis=s.Axes{modes(1)}, AxisLabel="Wavelength (nm)");
```

## outlierMap

Plot score distance (Hotelling T²) against orthogonal distance (Q). [Source](../../+patworks/+plot/outlierMap.m).

![outlierMap](../figures/gallery/outlierMap.png)

```matlab
d = patworks.datasets.load("tablets");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
patworks.plot.outlierMap(model, d.role(["calibration","test"]), ColorBy="role");
```

## permutation

Plot a response-permutation null distribution. [Source](../../+patworks/+plot/permutation.m).

![permutation](../figures/gallery/permutation.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
folds = mod((0:cal.NumSamples-1).', 5) + 1;
workflow = @(X, y) getfield(patworks.modelSelection.crossValidate( ...
    patworks.regression.PLS(NumComponents=3), X, y, FoldIDs=folds, ...
    Scoring="rmse"), 'Score');
result = patworks.modelSelection.permutationTest(workflow, cal.X, cal.Y, ...
    Direction="minimize", NumPermutations=99);
patworks.plot.permutation(result, StatisticLabel="RMSECV (% Plato)");
```

## pipeline

Draw how a fitted model was built, step by step. [Source](../../+patworks/+plot/pipeline.m).

![pipeline](../figures/gallery/pipeline.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, ...
    PolyOrder=2, Derivative=1), patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=4)}), cal);
h = patworks.plot.pipeline(model, cal, ColorBy="response");
h.Data(:, ["Stage", "Name", "WidthIn", "WidthOut"])
```

## predicted

Plot predicted against reference values. [Source](../../+patworks/+plot/predicted.m).

![predicted](../figures/gallery/predicted.png)

```matlab
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
```

## preprocessing

Plot the spectra before and after each preprocessing step. [Source](../../+patworks/+plot/preprocessing.m).

![preprocessing](../figures/gallery/preprocessing.png)

```matlab
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
pipe = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, PolyOrder=2, ...
    Derivative=1), patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=5)}), cal);
patworks.plot.preprocessing(pipe, cal, ColorBy="API");
patworks.plot.preprocessing(pipe, cal, Steps=2);   % after SNV only
```

## regions

Plot the selected wavelength regions over the mean spectrum. [Source](../../+patworks/+plot/regions.m).

![regions](../figures/gallery/regions.png)

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
result = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, ...
    Width=20, Components=1:5, FoldIDs=mod((0:39).', 5) + 1, ...
    Metadata=cal.metadata());
patworks.plot.regions(result, cal);
```

## residuals

Plot prediction residuals against prediction, reference, order or time. [Source](../../+patworks/+plot/residuals.m).

![residuals](../figures/gallery/residuals.png)

```matlab
d = patworks.datasets.load("tablets");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
patworks.plot.residuals(model, d.role("test"), Versus="reference", ...
    ColorBy="Instrument", Limits=true);
```

## scores

Plot sample scores on two latent components. [Source](../../+patworks/+plot/scores.m).

![scores](../figures/gallery/scores.png)

```matlab
d = patworks.datasets.load("tablets"); cal = d.role("calibration");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=4)}), cal);
patworks.plot.scores(model, cal, ColorBy="API");
```

## scree

Plot explained variance per component with its cumulative sum. [Source](../../+patworks/+plot/scree.m).

![scree](../figures/gallery/scree.png)

```matlab
d = patworks.datasets.load("tablets");
model = fit(patworks.regression.PLS(NumComponents=8), d.role("calibration"));
patworks.plot.scree(model);
```

## screening

Plot a screen's cloud: cross-validated error against the overfit ratio. [Source](../../+patworks/+plot/screening.m).

![screening](../figures/gallery/screening.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
stages = {{[], patworks.preprocessing.SNV()}, ...
    {[], patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)}};
result = patworks.modelSelection.screenPLS(stages, 1:6, cal.X, cal.Y);
patworks.plot.screening(result, ColorBy="components", Units=cal.ResponseUnits(1));
```

## searchPath

Draw how a model-selection search arrived at its recipe. [Source](../../+patworks/+plot/searchPath.m).

![searchPath](../figures/gallery/searchPath.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
windows = struct('Window', {7, 11, 15});
factory = @(c) patworks.Pipeline({patworks.preprocessing.SavGol( ...
    Window=c.Window, PolyOrder=2, Derivative=1)});
s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
search = patworks.modelSelection.plsPathSearch(factory, windows, 1:6, ...
    cal.X, cal.Y, Splits=s);
h = patworks.plot.searchPath(search, Units=cal.ResponseUnits(1));
h.Data(h.Data.OnChosenPath, :)
```

## shapley

Plot Shapley attributions or permutation importance of a model. [Source](../../+patworks/+plot/shapley.m).

![shapley](../figures/gallery/shapley.png)

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration"); test = d.role("test");
model = fit(patworks.regression.PLS(NumComponents=4), cal);
edges = round(linspace(0, cal.NumVariables, 21));   % 20 windows
groups = arrayfun(@(k) edges(k)+1:edges(k+1), 1:20, UniformOutput=false);
R = patworks.explain.permutationShapley(model, test.X(1:4,:), ...
    cal.X(1:12,:), VariableGroups=groups, NumPermutations=16);
patworks.plot.shapley(R, test.rows(1:4));
patworks.plot.shapley(R, test.rows(1:4), View="sample", Sample=2);
```

## spectra

Plot spectra against their axis. [Source](../../+patworks/+plot/spectra.m).

![spectra](../figures/gallery/spectra.png)

```matlab
d = patworks.datasets.load("tablets");
patworks.plot.spectra(d.role("calibration"), ColorBy="API", Exclude=[1720 1898]);
```

## splits

Plot which samples are in which cross-validation split. [Source](../../+patworks/+plot/splits.m).

![splits](../figures/gallery/splits.png)

```matlab
d = patworks.datasets.load("glucose");
[~, ~, batch] = unique(d.Samples.Batch);
s = patworks.modelSelection.makeSplits(d.NumSamples, Method="group", ...
    Groups=batch, NumFolds=5);
patworks.plot.splits(s, d, GroupBy="Batch");
```

## stability

Plot how often each variable is selected across resamples. [Source](../../+patworks/+plot/stability.m).

![stability](../figures/gallery/stability.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
covariance = @(X, y) abs((X - mean(X)).' * (y - mean(y)));
selector = @(X, y, ~) covariance(X, y) >= max(covariance(X, y)) / 2;
result = patworks.modelSelection.selectionStability(selector, cal.X, cal.Y, ...
    NumResamples=30, Metadata=cal.metadata());
patworks.plot.stability(result, cal);
```

## trajectory

Plot predictions over time or sample order, per batch. [Source](../../+patworks/+plot/trajectory.m).

```matlab
d = patworks.datasets.load("glucose");
model = fit(patworks.regression.PLS(NumComponents=6), d.where("Batch", [1 2 3]));
patworks.plot.trajectory(model, d.where("Batch", [4 5]), GroupBy="Batch");
```

## transfer

Plot how transfer standards differ between two instruments. [Source](../../+patworks/+plot/transfer.m).

![transfer](../figures/gallery/transfer.png)

```matlab
d = patworks.datasets.load("tablets");
standards = d.role("transfer");
patworks.plot.transfer(standards.where("Instrument", 1), ...
    standards.where("Instrument", 2), Names=["instrument 1" "instrument 2"]);
```

## tuning

Plot the cross-validated score over the tuned hyperparameters. [Source](../../+patworks/+plot/tuning.m).

![tuning](../figures/gallery/tuning.png)

```matlab
d = patworks.datasets.load("beer"); cal = d.role("calibration");
grid = struct('KernelScale', [0.3 1 3 10 30], 'BoxConstraint', [0.1 1 10 100]);
factory = @(p) patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.classification.SVMDA(Kernel="rbf", KernelScale=p.KernelScale, ...
    BoxConstraint=p.BoxConstraint)});
labels = string(cal.Y > median(cal.Y));
s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
result = patworks.modelSelection.gridSearch(factory, ...
    patworks.modelSelection.parameterGrid(grid), cal.X, labels, ...
    Splits=s, Scoring="balancedAccuracy");
patworks.plot.tuning(result);
```

---

Generated from the help text by `tools/methodCatalogue.py`; the pictures by `tools/renderPlotGallery.m`. Edit the help examples, not this page.

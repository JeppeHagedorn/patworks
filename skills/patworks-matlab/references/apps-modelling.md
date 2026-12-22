# Apps: splits, variables, models, classes, exploring

Six more `patworks.app` windows, used like Data and Preprocessing
([apps](apps.md)); every result also has `Restore` (pass `Restore=` to
reopen a window as it was).

| Window | Use it to | `result(app)` holds |
| --- | --- | --- |
| `patworks.app.CVScheme(d)` | choose splits; see groups in training and test | `Splits` (a `makeSplits` struct), `Checks`, `Scheme` |
| `patworks.app.VariableSelection(cal)` | run a selector (VIP, iPLS, CARS, MC-UVE) inside every fold | `Runs`, `Regions`, `Decision`, `Selection`, `Recipe` |
| `patworks.app.Model(d)` | regressor (PLS, PCR, LS-SVM, k-NN) and tuning value by CV | `Model` (unfitted), `Fitted`, `CV`, `Curve`, `TestPredicted` |
| `patworks.app.Explore(d)` | PCA, rotated or sparse PCA, UMAP or t-SNE, T² vs Q; select samples | `PCA`, `Fitted`, `T2`, `Q`, `Map`, `Samples` |
| `patworks.app.Classification(d)` | classifier (PLS-DA, SIMCA, SVM-DA, k-NN) by CV | `Model`, `Fitted`, `CV`, `Curve`, `Report`, `TestPredicted` |
| `patworks.app.Compare(d)` | rank preprocessing recipes × regressors on the same splits | `Recipe`, `Model`, `Fitted`, `CV`, `Leaderboard` |

All fit on calibration rows only. Without `Splits=` every window uses
venetian blinds, 5 splits, replicate scans (repeated SampleIDs) kept
together, and for Classification every class in every split.

## Hand-off: Splits= and Recipe=

CVScheme's `Splits` go into `Splits=`, the `Recipe` of Preprocessing or
VariableSelection into `Recipe=` (unfitted, refitted in every fold). Use
the same splits in every window so errors compare.

```matlab
d = patworks.datasets.load("beer");   % 40 calibration, 20 test
cal = d.role("calibration");
app = patworks.app.CVScheme(d, Visible="off");   % default design
scheme = result(app);
splits = scheme.Splits;
close(app)

app = patworks.app.VariableSelection(cal, Splits=splits, Visible="off");
run(app);   % VIP inside every fold
acceptAsSelector(app);   % a recipe step, refitted per fold
v = result(app);
close(app)

app = patworks.app.Model(d, Recipe=v.Recipe, Splits=splits, Visible="off");
setGrid(app, 1, 6);   % 1 to 6 latent variables
runCrossValidation(app);
useSuggestion(app, "lowest");   % or "vanDerVoet", or setValue(app, 4)
m = result(app);
modelCode = generateCode(app);
close(app)

recipe = v.Recipe;   % the code reads recipe and splits
eval(modelCode);   % model, fitted, cv
isequal(fitted, m.Fitted)   % true
```

The curve marks aids; nothing is chosen until you apply one. Model and
Compare show RPD as SD/RMSE.

## Compare: name the candidates

`Recipes=` takes unfitted preprocessing Pipelines (`[]` for none; default
five recipes), `Estimators=` the models: `"PLS"` (default), `"PCR"`,
`"LSSVM"`, `"KNN"`. Every recipe meets every model.

```matlab
snv = patworks.Pipeline({patworks.preprocessing.SNV()});
app = patworks.app.Compare(d, Recipes={[], snv}, Estimators=["PLS" "PCR"], ...
    Splits=splits, Visible="off");
runCrossValidation(app);   % ranks: app.Leaderboard has RMSECV and RPDCV
selectRow(app, 1);   % the best; before this Recipe, Model, Fitted, CV are []
best = result(app);
close(app)
pr = patworks.app.Predict(best.Fitted, d.role("test"), Calibration=cal, Visible="off");
flags = result(pr).Flags;
close(pr)
```

At the screen, `best = patworks.app.Compare.pick(d)` waits for **Use
candidate**.

## Explore and Classification

```matlab
app = patworks.app.Explore(d, Visible="off");
selectSamples(app, [5 41]);
e = result(app);   % e.Samples: Row, SampleID, Occurrence
close(app)
app = patworks.app.Classification(patworks.datasets.load("iris"), Visible="off");
runCrossValidation(app);   % PLS-DA; 1 - balanced accuracy
useSuggestion(app, "lowest");
c = result(app);   % c.Report.PerClass: sensitivity, specificity
close(app)
```

SIMCA may give a sample several classes or none. `acceptAsRanges` (variable
selection) picks regions with every calibration sample: a CV on them is
optimistic.

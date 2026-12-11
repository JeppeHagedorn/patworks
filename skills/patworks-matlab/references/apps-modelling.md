# Apps: splits, variables, models, classes, exploring

Five more `patworks.app` windows (experimental), used like Data and
Preprocessing ([apps](apps.md)): `pick` waits for **Use** and returns
`result(app)` (`[]` when closed), `Visible="off"` and the methods run them
without a screen, and `generateCode(app)` writes plain-API lines that
reproduce `result(app)` exactly (`isequal`; every result also has a
`Restore` field: pass it as `Restore=` to reopen the window as it was).

| Window | Use it to | `result(app)` holds |
| --- | --- | --- |
| `patworks.app.CVScheme(d)` | choose splits; see groups or replicates in training and test | `Splits` (the `makeSplits` struct), `Checks`, `Scheme` (its `makeSplits` options) |
| `patworks.app.VariableSelection(cal)` | run a selector (VIP, iPLS, CARS, MC-UVE) inside every fold | `Runs`, `Regions`, `Decision`, `Selection` (`Kind`, `Step`, `Ranges`), `Recipe` |
| `patworks.app.Model(d)` | regressor (PLS, PCR, LS-SVM, k-NN) and tuning value by CV | `Model` (unfitted), `Fitted`, `CV`, `Curve`, `TestPredicted` |
| `patworks.app.Explore(d)` | PCA scores, UMAP or t-SNE, T² vs Q; select samples | `PCA` (unfitted), `Fitted`, `T2`, `Q`, `Map`, `Samples` (Row, SampleID, Occurrence) |
| `patworks.app.Classification(d)` | classifier (PLS-DA, SIMCA, SVM-DA, k-NN) by CV | `Model`, `Fitted`, `CV`, `Curve`, `Report`, `TestPredicted`, `TestReport` |

All fit on calibration rows only; test rows are predicted or projected.

## Default folds

Without `Splits=` every window (CVScheme without `Method=`) uses venetian
blinds, 5 splits; `Groups=` the SampleIDs when they repeat (replicate
scans stay together); for Classification `Labels=` the classes. Fewer
splits only for fewer than 5 specimens or a smaller class. The code shows
the `makeSplits` call.

## Hand-off: Splits= and Recipe=

CVScheme's result goes into `Splits=`; the `Recipe` of Preprocessing or
VariableSelection into `Recipe=` (unfitted, refitted in every fold). Use
the same splits in every window so errors compare.

```matlab
d = patworks.datasets.load("beer");   % 40 calibration, 20 test
cal = d.role("calibration");
app = patworks.app.CVScheme(d, Visible="off");   % default design
s = result(app);
splits = s.Splits;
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
fprintf("RMSECV %.3f\n", m.CV.Score);
```

The code reads `recipe` and `splits` and defines `model`, `fitted`, `cv`:

```matlab
recipe = v.Recipe;
eval(modelCode);
isequal(fitted, m.Fitted)   % true
```

Nothing is chosen for you: the curve marks aids, **Use** applies one.

## Explore and Classification

```matlab
app = patworks.app.Explore(d, Visible="off");
selectSamples(app, [5 41]);
e = result(app);   % e.Samples: their rows, SampleIDs and scan numbers
close(app)

iris = patworks.datasets.load("iris");
app = patworks.app.Classification(iris, Visible="off");   % PLS-DA
runCrossValidation(app);   % 1 - balanced accuracy
useSuggestion(app, "lowest");
c = result(app);
disp(c.Report.PerClass(:, ["Class" "Sensitivity" "Specificity"]))
close(app)
```

SIMCA may accept a sample into several classes or none: read its
per-class report.

## Validation

`patworks.app.Validation(m.Fitted, d, CV=m.CV)` fits nothing: statistics
per cohort, `Baseline=` comparison, method performance (study tables
from other methods: `methodPerformanceApp`), reports on request (`writeReport`).

## A whole workflow: Workbench

`wb = patworks.app.Workbench(d)` lists the stages (Data to Model /
Classification) with their status and opens each window on the current
state with `open(wb, "recipe")` (several at once, one per stage). A commit
in a window is stored in `wb.Workflow` (a `patworks.app.WorkflowState`;
`undo(wb)` takes it back); a stage whose inputs changed while its window was
open is stale, never rerun. `generateCode(wb)` is the whole script.

## Mistakes to avoid

- Accept as ranges (`acceptAsRanges`) picks regions with every
  calibration sample: a CV of a model on them is optimistic.
- Deleting samples selected in Explore: exclude them in Data, with a reason.

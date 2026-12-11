# Apps: windows for looking and deciding by hand

The `patworks.app` windows (experimental) let a person choose by eye and
hand back ordinary PATworks objects. Unattended scripts use the plain
calls of the other modules.

| Window | Use it to | `result(app)` holds |
| --- | --- | --- |
| `patworks.app.Data(data)` | look at raw spectra, cut axis ranges, exclude scans with a reason | `Data` (curated), `Curation` (what was left out, why), `SuggestedFirstStep` |
| `patworks.app.Preprocessing(data)` | build a recipe on live spectra | `Recipe` (unfitted `Pipeline`), `Fitted`, `Processed`, `TestProcessed` |

Preprocessing fits each step on calibration rows only. Splits, models,
classifiers: [apps-modelling](apps-modelling.md); a whole workflow,
Diagnostics, Validation: [apps-workflow](apps-workflow.md).

`patworks.app.Data.pick(data)` opens the window and waits (never in an
unattended script): it returns `result(app)` on **Use**, `[]` when
closed. Every control is also a method, so `Visible="off"` runs a session
to script or replay it (`undo(app)`, `redo(app)`; a rejected setting
changes nothing):

```matlab
data = patworks.datasets.load("beer");   % 40 calibration, 20 test
app = patworks.app.Data(data, Visible="off");
cutRange(app, 1880, 2250);   % remove 1880-2250 nm
selectSpectra(app, 3);
excludeSelected(app, "failed scan");   % the reason is recorded
setView(app, "snv");   % display only
useViewAsFirstStep(app, true);   % suggest SNV as step 1
r = result(app);
dataCode = generateCode(app);
close(app)

curated = r.Data;   % roles kept; the input stays app.Original
app = patworks.app.Preprocessing(curated, ...
    Recipe=patworks.Pipeline({r.SuggestedFirstStep}), Visible="off");
addStep(app, "SavGol", 1);   % before SNV
setOption(app, 1, "Window", 21);
s = result(app);
recipeCode = generateCode(app);
close(app)
```

## The window's code gives the same result

`generateCode(app)` (**Copy as code**) returns plain-API lines that
reproduce `result(app)` exactly; keep them in the script:

```matlab
eval(dataCode);   % dataCurated
isequal(dataCurated, r.Data)   % true
eval(recipeCode);   % recipe, fitted, pre, testPre
isequal(fitted, s.Fitted)   % true
```

Excluded SampleIDs and reasons are comments in the code: hand them over.
The unfitted recipe goes into the model pipeline
([model-selection](model-selection.md)):

```matlab
template = patworks.Pipeline([s.Recipe.Steps, {patworks.regression.PLS(NumComponents=4)}]);
```

## Mistakes to avoid

- Choosing a recipe by how tidy the spectra look: compare CV error.
- Passing `s.Fitted` to cross-validation or `Recipe=`: pass `s.Recipe`.
- Deleting unusual samples: exclude them in Data with a reason.

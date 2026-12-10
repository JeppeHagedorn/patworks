# Apps: windows for looking and deciding by hand

The `patworks.app` windows let a person look at spectra and make choices by
eye, then hand back ordinary PATworks objects for the script to carry on
with. They are experimental. A script never needs them: write the plain
calls from the other modules for anything that runs unattended.

## Which window

| Window | Use it to | `result(app)` holds |
| --- | --- | --- |
| `patworks.app.Data(data)` | look at raw spectra, cut axis ranges, exclude scans with a reason | `Data` (curated), `Curation` (what was left out and why), `Original`, `SuggestedFirstStep` |
| `patworks.app.Preprocessing(data)` | build a preprocessing recipe on live spectra | `Recipe` (unfitted `Pipeline`), `Fitted`, `Processed`, `Test` |

Open Data first, then Preprocessing on the curated data. Preprocessing fits
each step on the calibration rows only and draws test rows transformed by
that fit.

## Hand-off: pick, result, Use

A person at the screen calls `pick`: it opens the window, waits, and returns
`result(app)` when **Use data** or **Use recipe** is pressed, or `[]` when the
window is closed.

<!-- not run: waits for a person -->
```matlab
data = patworks.datasets.load("beer");
r = patworks.app.Data.pick(data);           % press Use data
if ~isempty(r)
    s = patworks.app.Preprocessing.pick(r.Data);   % press Use recipe
end
```

Every control is also a method, so the same session runs without a screen
(`Visible="off"`, no `pick`). This is how to script, test or replay it:

```matlab
data = patworks.datasets.load("beer");                    % 40 calibration, 20 test
app = patworks.app.Data(data, Visible="off");
cutRange(app, 1880, 2250);                                % remove 1880-2250 nm
selectSpectra(app, 3);
excludeSelected(app, "failed scan");                      % a reason is recorded
setView(app, "snv");                                      % display only
useViewAsFirstStep(app, true);                            % suggest SNV as step 1
r = result(app);
dataCode = generateCode(app);
close(app)

curated = r.Data;                                         % roles kept
app = patworks.app.Preprocessing(curated, ...
    Recipe=patworks.Pipeline({r.SuggestedFirstStep}), Visible="off");
addStep(app, "SavGol", 1);                                % before SNV
setOption(app, 1, "Window", 21);
s = result(app);
recipeCode = generateCode(app);
close(app)
fprintf("%d of %d spectra kept; recipe has %d steps\n", ...
    curated.NumSamples, data.NumSamples, numel(s.Recipe.Steps));
```

`undo(app)` and `redo(app)` step back and forth. A setting that a step
rejects raises that step's error and leaves the recipe as it was.

## The window's code gives the same result

`generateCode(app)` (the **Copy as code** button) returns script lines that
reproduce `result(app)` exactly (`isequal`), with the plain API only. Paste
them into the script instead of keeping a window session:

```matlab
eval(dataCode);                       % dataCurated: the same as r.Data
isequal(dataCurated, r.Data)          % true
eval(recipeCode);                     % recipe, fitted, pre and testPre
isequal(fitted, s.Fitted)             % true
```

The excluded SampleIDs and their reasons appear as comments in the code;
nothing is deleted from `r.Original`. In a hand-over, keep the generated
lines (or `r.Curation`) so a reader sees what was left out.

## Carry on in the script

The recipe is unfitted, so it goes into the model pipeline and is
cross-validated like any other ([model-selection](model-selection.md)):

```matlab
cal = curated.role("calibration");
template = patworks.Pipeline([s.Recipe.Steps, ...
    {patworks.regression.PLS(NumComponents=4)}]);
cv = patworks.modelSelection.crossValidate(template, cal, ...
    Splits=patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1));
fprintf("RMSECV %.3f\n", cv.Score);
```

## Mistakes to avoid

- `pick` in a script that runs unattended: it waits for ever. Use the
  methods with `Visible="off"`, or better the plain calls.
- Choosing a recipe by how tidy the spectra look. Compare recipes by
  cross-validated error.
- Passing `s.Fitted` to cross-validation: pass the unfitted `s.Recipe`
  steps. `Recipe=` takes an unfitted `Pipeline` only.
- Deleting unusual samples without a reason: exclude them in Data with one,
  and report them.

# Model selection: latent variables and preprocessing

Use this module to choose the number of PLS latent variables (LVs), to
choose between a few preprocessing recipes, or to screen many. Every choice
is made by cross-validation on the calibration set only; the test set is
used once, after the choice. Functions are in `patworks.modelSelection`.

## Choose the number of latent variables

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");
test = data.role("test");
units = cal.ResponseUnits(1);

maxComponents = 10;
splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);

% The factory returns the PREPROCESSING only; the search adds PLS itself.
preprocessing = @(~) patworks.Pipeline({patworks.preprocessing.SNV()});
search = patworks.modelSelection.plsPathSearch(preprocessing, struct('Name', "SNV"), ...
    1:maxComponents, cal, Splits=splits);

numComponents = search.BestNumComponents;      % LVs with the lowest RMSECV
rmsecv        = search.BestScore;              % RMSECV at that number
model         = search.BestEstimator;          % SNV + PLS, refitted on all calibration samples
curve         = search.Results(:, ["NumComponents" "PooledScore"]);   % RMSECV per number of LVs

curvePlot = patworks.plot.cvCurve(search, cal);    % RMSECV and RMSEC against the number of LVs
curvePlot.save("cv-curve.png");

rmsep = patworks.metrics.rmse(test.Y, predict(model, test));      % the test set, once
fprintf("%d LVs: RMSECV %.3f, RMSEP %.3f %s\n", numComponents, rmsecv, rmsep, units);
```

How to read the curve: RMSECV falls while LVs add signal, then flattens or
rises; RMSEC keeps falling. Prefer the start of the plateau over the exact
minimum. `ScoreTolerance=0.02` does that for you: it picks the fewest LVs
whose RMSECV is within 0.02 (in response units, not a fraction) of the best.
If `search.AtUpperComponentLimit` is true, the choice sits at the largest
number tried: increase `maxComponents`.

Use `@(~) []` as the factory for no preprocessing.
`search.BestCV.OutOfFoldPredictions` holds the cross-validated predictions
of the chosen model.

## Compare a few preprocessing recipes

One struct element per recipe; the factory turns an element into unfitted
preprocessing. Each recipe gets its own best number of LVs.

```matlab
recipes = struct( ...
    'Name',  {"SNV", "MSC", "1st derivative"}, ...
    'Steps', {{patworks.preprocessing.SNV()}, ...
              {patworks.preprocessing.MSC()}, ...
              {patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)}});
comparison = patworks.modelSelection.plsPathSearch(@(r) patworks.Pipeline(r.Steps), ...
    recipes, 1:maxComponents, cal, Splits=splits);

chosenRecipe = recipes(comparison.BestPreprocessingIndex).Name;
fprintf("Chosen: %s with %d LVs, RMSECV %.3f %s\n", chosenRecipe, ...
    comparison.BestNumComponents, comparison.BestScore, units);
patworks.plot.candidates(comparison, cal, Labels=[recipes.Name]);   % one RMSECV curve per recipe
```

Compare a handful of recipes you have a reason for. The lowest RMSECV among
many candidates is partly luck, so it is a selection score, not the error to
report: report RMSEP from the test set (or nested CV, see
[validation](validation.md)).

## Screen many combinations

`screenPLS` crosses stages of options with a range of LVs. `[]` in a stage
means "skip this stage".

```matlab
stages = struct();
stages.Derivative = {[], patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)};
stages.Scatter    = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
screen = patworks.modelSelection.screenPLS(stages, 1:8, cal, Splits=splits);

disp(screen.Summary)                              % what was screened and chosen
best = screen.Models(screen.Models.ModelID == screen.BestModelID, ...
    ["Derivative" "Scatter" "NumComponents" "RMSEC" "RMSECV"]);
screenedModel = screen.BestEstimator;             % fitted on all calibration samples
patworks.plot.screening(screen, ColorBy="Scatter");
```

`screen.Models` has one row per pipeline and number of LVs. The chosen model
has a low RMSECV **and** a small RMSECV/RMSEC ratio, with the fewest LVs
among those.

## Other settings

`patworks.modelSelection.gridSearch` tunes any setting of any model; read
its help. For PLS latent variables use `plsPathSearch`, which is much faster.

## Mistakes to avoid

- Putting `patworks.regression.PLS` inside the factory of `plsPathSearch`:
  the factory is preprocessing only.
- Choosing LVs by the minimum RMSEC (it always falls) or by RMSEP.
- Reporting `search.BestScore` as the prediction error of the final model.
- Group or batch structure: build `splits` with `Method="group"`
  ([validation](validation.md)) and pass the same `splits` here.

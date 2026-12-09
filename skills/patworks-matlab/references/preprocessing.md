# Preprocessing: correct spectra without leaking information
<!-- table names: patworks.preprocessing -->

Preprocessing removes variation unrelated to the analyte. A correction that
looks tidy can also remove signal, so recipes are compared by
cross-validated error, not by eye. Steps live in `patworks.preprocessing`.

## The steps that cover most tasks

| Problem | Step | Learns from data? |
| --- | --- | --- |
| Scatter, path length | `SNV()` | no |
| Scatter, relative to the mean calibration spectrum | `MSC()` | yes |
| Scatter plus curved baseline | `EMSC(Order=2)` | yes |
| Noise | `SavGol(Window=11, PolyOrder=2)` | no |
| Offset or sloping baseline, overlapping bands | `SavGol(Window=15, PolyOrder=2, Derivative=1)` | no |
| Curved baseline under peaks (Raman) | `AsLS(Lambda=1e5, Asymmetry=0.01)` | no |
| An uninformative range | `RangeSelector(Start=400, End=1328)` (axis units) | no |
| Column means | `MeanCenter()` | yes |
| Variables in different units | `StandardScaler()` | yes |

`Window` is odd and larger than `PolyOrder`. PLS and PCA centre the data
themselves, so `MeanCenter` before them is optional. Do not autoscale
spectra without a reason. Usual order: range, smoothing or derivative,
scatter correction. Try `SNV()` alone first.

## Look at what a recipe does

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration").window(400, 1328);   % above 1330 nm water absorbs nearly all light
test = data.role("test").window(400, 1328);

recipe = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
    patworks.preprocessing.SNV()});
[calOut, fittedRecipe] = fitTransform(recipe, cal);   % transformed data first, fitted recipe second
testOut = transform(fittedRecipe, test);              % the SAME fitted recipe on other samples

patworks.plot.spectra(cal, ColorBy="y", Title="Raw");
patworks.plot.spectra(calOut, ColorBy="y", Title="After derivative and SNV", YLabel="Preprocessed signal");
```

A single step works the same way:
`[out, fitted] = fitTransform(patworks.preprocessing.SNV(), cal)`.
Transforming data yourself is for looking only. For a model, put the steps
and the model in one pipeline.

## Compare recipes by cross-validation

Give each **unfitted** recipe plus model to cross-validation on the
calibration set, with the same folds for all.

```matlab
recipes = struct( ...
    'Name',  {"SNV", "MSC", "1st derivative + SNV"}, ...
    'Steps', {{patworks.preprocessing.SNV()}, ...
              {patworks.preprocessing.MSC()}, ...
              {patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ...
               patworks.preprocessing.SNV()}});

splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, Seed=1);
comparison = table('Size', [numel(recipes) 2], 'VariableTypes', ["string" "double"], ...
    'VariableNames', ["Recipe" "RMSECV"]);
for k = 1:numel(recipes)
    template = patworks.Pipeline([recipes(k).Steps, {patworks.regression.PLS(NumComponents=4)}]);
    cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits);
    comparison.Recipe(k) = recipes(k).Name;
    comparison.RMSECV(k) = cv.Score;
end
disp(comparison)
```

Differences smaller than the fold-to-fold noise are not real: prefer the
simplest recipe among those that are close, and confirm it once on the test
set. To choose the number of latent variables per recipe at the same time,
see [model-selection](model-selection.md).

## Mistakes to avoid

- **Preprocessing all samples, then cross-validating.** Steps marked "yes"
  then learn from the samples they are tested on and RMSECV is too low.
- `fitTransform` on the test set. Fit on calibration, `transform` the test.
- `fitTransform` with one output when you need the fitted step later.
- Column numbers in `RangeSelector`: with a `SpectralData`, `Start` and
  `End` are axis values. `d.window(low, high)` does the same up front.
- Choosing the recipe by its test-set error.

More steps exist (`ArPLS`, `SNIPBaseline`, `WhittakerFilter`, `PQN`,
`HampelFilter`, ...): read `help patworks.preprocessing.<Name>` first.

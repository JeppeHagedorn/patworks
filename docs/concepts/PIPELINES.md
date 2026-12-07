# Steps, fitted steps and pipelines

**The idea.** Every preprocessing step, variable selector and model in
PATworks is a *template* until you fit it. `fit` never changes the template:
it returns a new object that holds what was learned from the data (a mean
spectrum, a reference spectrum, loadings, coefficients). Because the template
stays unfitted, the same template can be fitted again on other rows, and that
is exactly what cross-validation does. A `Pipeline` is a template made of
templates. Hand the *unfitted* pipeline to `crossValidate`, a search or a
screen, and every training fold fits its own copy of every step.

## See it

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=3)});
fitted = fit(template, cal);        % a new, fitted Pipeline
template.IsFitted                   % false: fitting did not touch the template
fitted.Steps{2}.Mean(1:3)           % what MeanCenter learned: the calibration mean
predicted = predict(fitted, test);  % each fitted step is applied to new rows in turn

splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, Scoring="rmse");
cv.Score                            % every fold fitted its own SNV, mean and PLS
```

Three lines carry the idea. `fit` returns the fitted pipeline instead of
changing `template`; the fitted `MeanCenter` stores the mean of the
calibration spectra and subtracts *that* mean from the test spectra; and
`crossValidate` gets the template, never `fitted`, so the test rows of a fold
never contribute to the mean that is subtracted from them.

## What goes wrong otherwise

- **Fitting on all rows, then cross-validating.** If you centre (or scale,
  or correct scatter against a reference spectrum) with all samples and
  cross-validate the model afterwards, every held-out sample has already
  shaped the preprocessing that is applied to it. For a mean the effect is
  small; for anything that *selects* (variables, windows, components) it can
  be large. See [Leakage](LEAKAGE.md).
- **Keeping a fitted object around as if it were a template.** Fit `fitted`
  again on other rows and you get a correctly refitted object, but code that
  meant to reuse the original calibration statistics will not. Name fitted
  objects for what they are (`fitted`, `model`), and pass templates to
  anything that loops over folds.

## Two kinds of step

| Kind | Output for a spectrum depends on | Examples | Consequence |
| --- | --- | --- | --- |
| Row-wise | that spectrum only | `SNV`, `SavGol`, derivatives, `RangeSelector` | Fitting learns nothing. `screenPLS` computes it once and reuses it in every fold |
| Learns from the training rows | the other spectra too | `MeanCenter`, `StandardScaler`, `MSC`, `EMSC`, `VSN`, every selector, `OSC` | Must be refitted inside every training fold: a `Pipeline` does that |

A step written outside PATworks can declare itself row-wise by overriding the
hidden method `isRowWise` of `patworks.Transformer`; screens then hoist it out
of the fold loop as well.

<details>
<summary>What <code>fit</code> stores for a few steps</summary>

For training spectra x₁ … xₙ (one row each):

- `SNV`: nothing. Each spectrum is centred and scaled by its own mean and
  standard deviation: x̃ = (x − mean(x)) / std(x).
- `MeanCenter`: the column means μⱼ = (1/n) Σᵢ xᵢⱼ; a new spectrum becomes
  x − μ.
- `MSC`: a reference spectrum r (the training mean by default). Each spectrum
  is regressed on it, x ≈ a + b·r, and corrected to (x − a)/b. The reference
  is learned, so MSC belongs inside the folds.
- `PLS`: the means used for centring, the weights, loadings and regression
  coefficients.

</details>

## In PATworks

- `patworks.Pipeline({step1, step2, ..., model})`; `fit`, `predict`,
  `transform`, and `[Xt, fitted] = fitTransform(step, X)` for one step.
- `IsFitted` on every template; `fitted.Steps{k}` to look inside.
- `crossValidate`, `gridSearch`, `plsPathSearch`, `screenPLS`, `screenPLSDA`
  and `nestedValidate` all take templates and refit per fold.
- `reconstructScreenedPipeline` turns a screened row back into an ordinary
  template.

## Further reading

- [Preprocessing](../PREPROCESSING.md) and [Validation](../VALIDATION.md) guides.
- Buitinck L. et al. (2013). API design for machine learning software:
  experiences from the scikit-learn project. *ECML PKDD Workshop: Languages
  for Data Mining and Machine Learning*, 108–122. The estimator/transformer
  design that PATworks follows, here with MATLAB value classes.

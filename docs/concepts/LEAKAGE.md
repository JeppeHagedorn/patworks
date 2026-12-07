# Leakage: when the held-out rows help to build the model

**The idea.** A validation error is honest only if the rows it is computed on
had no say in building the model, *including every decision made before the
model was fitted*. Leakage is any route by which they did: a mean, a scaling,
a reference spectrum, a variable selection, a window or a number of
components chosen with all samples and then "validated" on some of the same
samples. Small statistics leak a little. Selections leak a lot, because a
selection is a search, and a search on enough variables finds a pattern in
anything, including noise.

## See it

Forty samples, 500 variables of pure noise, and a response that has nothing
to do with them. No model can predict it: the best honest RMSE is the
standard deviation of `y` itself (predict the mean).

```matlab
stream = RandStream("mt19937ar", Seed=7);
X = randn(stream, 40, 500);          % 40 samples, 500 variables of noise
y = randn(stream, 40, 1);            % a response that X cannot predict
splits = patworks.modelSelection.makeSplits(40, NumFolds=5, Seed=7);
model = patworks.regression.PLS(NumComponents=2);
selector = patworks.featureSelection.FoldPLSSelector(TopK=10);

% Leaky: choose the 10 most important variables with all 40 samples,
% then cross-validate a model on those 10.
chosen = fit(selector, X, y);
leaky = patworks.modelSelection.crossValidate(model, X(:, chosen.SupportMask), y, ...
    Splits=splits, Scoring="rmse", Aggregation="pooled");

% Honest: the selector is a step of the pipeline, refitted in every training fold.
pipe = patworks.Pipeline({selector, model});
honest = patworks.modelSelection.crossValidate(pipe, X, y, ...
    Splits=splits, Scoring="rmse", Aggregation="pooled");

fprintf("Predict the mean: %.2f\nLeaky RMSECV:     %.2f\nHonest RMSECV:    %.2f\n", ...
    std(y), leaky.Score, honest.Score);
```

The leaky RMSECV comes out clearly *below* the standard deviation of `y`, so
the model looks as if it predicts something. The honest RMSECV is at or above
it, as it must be for noise. The only difference between the two is *where*
the ten variables were chosen. (A test runs this page on every change and
checks both statements; in simulations with other random draws the leaky
estimate was below the SD every time, typically by about 30 %.)

## What goes wrong otherwise

- **Variable and window selection on all data** (VIP, SR, iPLS, CARS,
  correlation filters), then cross-validation of the reduced model. This is
  the example above, and a common, serious mistake: the error it hides grows
  with the number of variables searched.
- **Preprocessing fitted on all data**: a mean or reference spectrum, MSC,
  VSN, autoscaling, OSC/OPLS filters. Usually milder, sometimes not (OSC
  learns directions from `y`).
- **Replicates split across folds**: three scans of one tablet in different
  folds let the model recognise the tablet, not predict it. Keep groups
  together (`makeSplits(..., Method="group", Groups=g)`).
- **Time and drift**: random folds on a process that drifts let the model
  interpolate between neighbours in time that it would never have in use.
  Use blocked or time-ordered folds.
- **Re-using the test set**: every time the test set changes a decision, it
  becomes part of training. Look at it once, at the end.

## How to avoid it

Put everything that learns from data into the `Pipeline` you cross-validate:
preprocessing, selectors (`FoldPLSSelector`, `IntervalPLSSelector`, CARS,
...), and the model. Searches (`gridSearch`, `plsPathSearch`, `screenPLS`)
refit the whole pipeline in every fold. Choices that the search makes *between*
pipelines are a selection too: their cost is the subject of
[Optimism](OPTIMISM.md).

<details>
<summary>Why noise looks predictive</summary>

With n samples, the correlation between y and one unrelated variable is
roughly normal with standard deviation 1/√n. The largest of p such
correlations is about √(2·ln p / n): for n = 40 and p = 500 that is about
0.56, an R² of 0.3 from a single variable that means nothing. Select the ten
best and fit a model on them, and the fit is good on these 40 samples *and*
on any subset of them, because the selection already saw every one.
Cross-validating after the selection only checks the last step of a
procedure whose first step was fitted on the test rows.

</details>

## In PATworks

- `patworks.Pipeline`, `crossValidate`, and the `featureSelection` selectors
  as pipeline steps.
- The selectors that reuse a model fitted on all data (`VIPSelector`,
  `SRSelector`) are for exploration; inside validation use
  `FoldPLSSelector`, which fits its own model on the rows it is given.
- `makeSplits` with `Groups` (replicates, batches) and the time-aware
  methods ([Validation](../VALIDATION.md)).
- The tablets walkthrough (section 7) shows the gap on real NIR data for
  interval PLS, VIP and SR.

## Further reading

- Ambroise C., McLachlan G. J. (2002). Selection bias in gene extraction on
  the basis of microarray gene-expression data. *PNAS* 99, 6562–6566.
- Hastie T., Tibshirani R., Friedman J. (2009). *The Elements of Statistical
  Learning*, 2nd ed., section 7.10.2, "The wrong and right way to do
  cross-validation".
- Kaufman S., Rosset S., Perlich C., Stitelman O. (2012). Leakage in data
  mining: formulation, detection, and avoidance. *ACM Transactions on
  Knowledge Discovery from Data* 6(4), 15.
- Esbensen K. H., Geladi P. (2010). Principles of proper validation: use and
  abuse of re-sampling for validation. *Journal of Chemometrics* 24, 168–187.

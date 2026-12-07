# The best of many is optimistic

**The idea.** A cross-validated error is an estimate, with noise. Compare
many candidates on the same folds (preprocessing recipes, numbers of LVs,
windows, a whole screen) and the one with the lowest error is partly the
best model and partly the one whose noise happened to point downwards. Its
RMSECV is therefore a *selection score*: it was used to make the choice, and
it is biased low. The more candidates, the larger the bias. It is not
leakage in the usual sense (each candidate was validated correctly), but the
*choice* was made on the same folds that score it.

## See it

The same noise as in [Leakage](LEAKAGE.md), smaller, and a modest screen of
14 pipelines with 1 to 6 LVs. Each candidate is cross-validated correctly;
only the choice among them is made on the same folds.

```matlab
stream = RandStream("mt19937ar", Seed=11);
X = randn(stream, 40, 80);           % noise again: nothing to predict
y = randn(stream, 40, 1);
stages = struct();
stages.Smoothing = [{[]}, patworks.modelSelection.stepGrid(@patworks.preprocessing.SavGol, ...
    Window=[5 9 15], PolyOrder=2, Derivative=0:1)];
stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
splits = patworks.modelSelection.makeSplits(40, NumFolds=5, Seed=11);
options = {"Choose", "lowest-rmsecv", "MaxRatio", 100};   % take the lowest RMSECV

screen = patworks.modelSelection.screenPLS(stages, 1:6, X, y, options{:}, Splits=splits);

% The honest number: run the whole screen again inside every outer training set.
search = @(Xt, yt, inner, ~) patworks.modelSelection.screenPLS(stages, 1:6, Xt, yt, ...
    options{:}, Splits=inner, NJobs=1);
nested = patworks.modelSelection.nestedValidate(search, X, y, Splits=splits, NumInnerFolds=4);

fprintf("Predict the mean:              %.2f\n", std(y));
fprintf("Lowest RMSECV of %d models:    %.2f\n", screen.NumModels, screen.BestScore);
fprintf("Nested CV of the whole screen: %.2f\n", nested.Score);
```

The lowest RMSECV of the screen is lower than the nested estimate of the same
procedure. The difference is the optimism of choosing: what you would have
reported for the screen's winner, minus what the procedure actually achieves
on samples it did not choose with. In simulations with other random draws
the nested estimate was higher every time, typically by about a fifth of the
standard deviation of `y`. With real signal the gap is smaller in relative
terms but has the same sign, and it grows with the size of the screen.

## What to do about it

1. **Prefer the simplest model that is about as good.** The one-standard-error
   rule takes the fewest LVs (or the simplest recipe) whose error is within
   one standard error of the lowest. `screenPLS` ranks this way by default
   (`Choose="fewest-components"` within `RMSECVTolerance`, which can be
   `"1se"`); `plsPathSearch` does it with `ScoreTolerance`. It does not
   remove the bias, but it stops spending it on complexity.
2. **Check the overfit ratio.** RMSECV / RMSEC near 1 means the model fits
   the calibration about as well as it predicts new rows; a large ratio is a
   model that memorised. `screenPLS` puts that limit in its sweet spot
   (`MaxRatio`).
3. **Report an honest number.** Either an independent test set that played no
   part in any choice, or `nestedValidate` around the whole search. Report
   the selection score as what it is.
4. **Screen what you would actually consider.** A thousand recipes you would
   never deploy add optimism and no information. `screeningPlan` with
   `Exclude` keeps the screen to plausible combinations.

<details>
<summary>How large is the bias?</summary>

Suppose K candidates are equally good and their CV errors scatter around the
same value with standard error σ. The lowest of K independent estimates is
about σ·√(2·ln K) below that value: about 2σ for K = 10 and 3σ for K = 100.
Real candidates share folds and samples, so their errors are correlated and
the bias is smaller, but it does not go away, and it is largest exactly when
the candidates are similar, which is the usual case in a preprocessing
screen. The standard error σ of an RMSECV from n samples is roughly
RMSECV / √(2n) for normal residuals: about 0.1 × RMSECV for 50 samples.

</details>

## In PATworks

- `screenPLS` and `screenPLSDA`: `Choose`, `RMSECVTolerance` or
  `ErrorTolerance` (both accept `"1se"`), `MaxRatio`; `plsPathSearch`:
  `ScoreTolerance`.
- `nestedValidate` for the honest estimate of a whole search; `Searches`
  shows what each outer fold chose, which is also a check of how stable the
  choice is.
- `patworks.plot.screening` (the cloud of RMSECV against the overfit ratio)
  and `patworks.plot.searchPath` (how the top-ranked model was reached).

## Further reading

- [Model selection](../MODEL_SELECTION.md) and [Validation](../VALIDATION.md)
  guides.
- Varma S., Simon R. (2006). Bias in error estimation when using
  cross-validation for model selection. *BMC Bioinformatics* 7, 91.
- Cawley G. C., Talbot N. L. C. (2010). On over-fitting in model selection and
  subsequent selection bias in performance evaluation. *Journal of Machine
  Learning Research* 11, 2079–2107.
- Breiman L., Friedman J. H., Olshen R. A., Stone C. J. (1984).
  *Classification and Regression Trees*. Wadsworth. The one-standard-error
  rule.

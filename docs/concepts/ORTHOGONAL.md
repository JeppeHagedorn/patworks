# Orthogonal filters reorganise, they do not add

**The idea.** OSC, OPLS and their relatives remove the part of the spectra
that is uncorrelated with ("orthogonal to") the response, so that the model
afterwards needs fewer latent variables and its first LV is the predictive
one. That makes scores and loadings easier to interpret. It does not, by
itself, make predictions better. For one response, an OPLS filter with K
orthogonal components followed by PLS with one LV gives *the same predictions*
as plain PLS with K + 1 LVs, for the calibration samples and for new ones. The
variation was not thrown away from the model; it was moved from the model's
later LVs into the filter.

## See it

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");

plsModel = fit(patworks.regression.PLS(NumComponents=3), cal);
oplsModel = fit(patworks.Pipeline({patworks.preprocessing.OPLSFilter(NumComponents=2), ...
    patworks.regression.PLS(NumComponents=1)}), cal);

difference = max(abs(predict(oplsModel, test) - predict(plsModel, test)));
fprintf("Largest difference in test predictions: %.1e (response SD %.2f)\n", difference, std(test.Y));
fprintf("Spectral variance removed by the filter: %.0f %%\n", ...
    100 * oplsModel.Steps{1}.RemovedVarianceRatio);
```

The test predictions agree to rounding error. The filter removed part of
the spectral variance (the share printed above), and the remaining one-LV
model has a single, interpretable predictive direction, but the two models
are the same predictor. Choosing the number of orthogonal components is therefore the
same decision as choosing the number of LVs, and it needs the same
cross-validation.

## What goes wrong otherwise

- **Filtering on all data, then cross-validating.** The filter learns its
  directions *from the response*. Fitted on all samples, it has seen the
  held-out responses, and the cross-validated error is optimistic, sometimes
  badly so with few samples. Put the filter in the `Pipeline`, so each fold
  learns its own ([Leakage](LEAKAGE.md)).
- **Expecting a better RMSEP.** For one response, OPLS cannot beat PLS with
  the right number of LVs; a lower error after filtering usually means the
  number of LVs or the validation differed. Other filters (OSC variants,
  DirectOrthogonalization) are not exactly equivalent, but none adds
  information that PLS could not use.
- **Over-reading the filtered spectra.** "Orthogonal to y" means
  uncorrelated with y *in the calibration set*. A source of variation that
  happens to correlate with the response there is kept, and one that is
  orthogonal by chance is removed.

## When a filter does add something

Filters that learn from variation *you measured on purpose* are different.
`EPO` and `GLSW` are fitted on spectra recorded specifically to show a
nuisance: the same samples at several temperatures, on two instruments, or by
different operators. They remove the directions of that variation, which the
calibration set alone may not contain. That can make a model insensitive to a
known nuisance, which no number of LVs fitted on the calibration set can
guarantee. The transfer methods in `patworks.adaptation` work in the same
spirit.

<details>
<summary>Why OPLS and PLS give the same predictions</summary>

For one response, each orthogonal weight is perpendicular to Xᵀy, so the
orthogonal scores are exactly uncorrelated with y in the calibration set.
Together with the one predictive score they span the same space as the first
K + 1 PLS scores (Ergon 2005; Kemsley and Tapp 2009). Least squares of y on
that space gives the same fit whichever basis describes it, and the scores
uncorrelated with y contribute nothing to it, so the regression vector is
unchanged. The filter applies the same projection to new spectra, which is
why test predictions agree as well as fitted values.

</details>

## In PATworks

- `patworks.preprocessing.OPLSFilter`, `OSC`, `DirectOrthogonalization`: fit
  them inside a `Pipeline`; `RemovedVarianceRatio` reports what they took.
- `patworks.preprocessing.EPO` and `GLSW` for measured nuisance variation;
  see the `cornGLSWFiltering` Learn lesson.
- [Calibration transfer](../CALIBRATION_TRANSFER.md) for moving a model
  between instruments.

## Further reading

- [Preprocessing](../PREPROCESSING.md) guide.
- Trygg J., Wold S. (2002). Orthogonal projections to latent structures
  (O-PLS). *Journal of Chemometrics* 16, 119–128.
- Ergon R. (2005). PLS post-processing by similarity transformation (PLS+ST):
  a simple alternative to OPLS. *Journal of Chemometrics* 19, 1–4.
- Kemsley E. K., Tapp H. S. (2009). OPLS filtered data can be obtained
  directly from non-orthogonalized PLS1. *Journal of Chemometrics* 23,
  263–264.
- Martens H., Høy M., Wise B. M., Bro R., Brockhoff P. B. (2003). Pre-whitening
  of data by covariance-weighted pre-processing. *Journal of Chemometrics*
  17, 153–165.

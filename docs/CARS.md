# Competitive adaptive reweighted sampling for wavelength selection

`patworks.featureSelection.CARSSelector` fits a wavelength selection path for one numerical response. It is intended for spectra where a small set of wavelengths may carry much of the predictive information. Fit it inside a regression pipeline so each validation fold learns a new mask from its own training data. The implementation follows the sample, rank, truncate and reweight steps described by Li and colleagues. [Original paper](https://doi.org/10.1016/j.aca.2009.06.046)

## What one iteration does

1. Draw training units without replacement. The default draws 80%, rounded to the nearest unit, and requires at least two. Set `GroupField="Specimen"` and pass `SampleMetadata=struct('Specimen',ids)` to cross-validation to draw every scan from each selected specimen together. Set `Groups=ids` or define grouped splits as well to keep specimens intact across validation folds.
2. Fit a mean-centered PLS1 model to the surviving wavelengths and sampled rows. Rank variable wavelengths by absolute regression coefficient in the units seen by the selector. `NumComponents` sets the maximum supporting-model rank. A shrinking support can reduce that rank. Scale or preprocess in a preceding fitted pipeline step if the measurement units require it.
3. For an initial width of `p` and a schedule of `N` iterations, keep at most `round(p*(2/p)^((k-1)/(N-1)))` positive-weight wavelengths in round `k`. Equal coefficients retain input order at the cutoff.
4. Draw `p` wavelengths **with replacement** from this shortlist, with probability proportional to absolute slope. A wavelength survives once if it receives one or more draws. Each round starts with the survivors of the previous round. The realized model can therefore retain fewer than the scheduled count, including a single final wavelength.

`StopIteration=K` returns the mask after round `K`. The same seed, data and total schedule give the same first `K` rounds. The paper selects the subset with the lowest cross-validated error along a path. PATworks exposes the stopping iteration as a pipeline hyperparameter so `gridSearch` or the inner loop of `nestedValidate` can learn that choice on calibration rows. For an uncertainty assessment, repeat the complete selection across independent training specimens and summarize wavelength or band stability.

`Path` records the exponential target, number eligible after truncation, distinct survivors, actual PLS rank, and original input indices at each round. `ReturnSamples=true` also stores the indices of sampled rows relative to the fit input. `getSupport` and `transformMetadata` return the selected columns and their physical coordinates. The default `StopIteration=1` is one weighted draw. Include full-spectrum PLS as a separate baseline. Choose the final PLS rank in a range the selected support can fit.

## Reproduce the beer study comparison

The gallery example compares two mean-centered models on the same 40 training beers, four calibration folds and candidate PLS component counts of 1, 2, 4 and 6. CARS also considers stops 1, 4 and 8 in a 20-round schedule. Both searches finish and refit before scoring the supplied 20-beer holdout. The response is original extract in degrees Plato. [Runnable example](../examples/demoCARSSelection.m) · [Bundled study credits](../third_party/BEER_PUBLIC_README.html.txt)

```matlab
addpath("examples")
r = demoCARSSelection();
disp(r.Comparison)
disp(r.Path)
```

| Model | Wavelengths | Components | Mean fold RMSE (°Plato) | Holdout RMSE (°Plato) |
| --- | ---: | ---: | ---: | ---: |
| Full spectrum | 926 | 6 | 1.1658 | 0.7231 |
| CARS, stop 8 | 97 | 6 | 0.7843 | 0.6679 |

R2026b verification also checks a synthetic calibration with a response planted in channel 4 of 12. Channel 4 survives the complete schedule, leaving at most two wavelengths. [Numerical and fold-isolation tests](../tests/CARSSelectorTest.m)

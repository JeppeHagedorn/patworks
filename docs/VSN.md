# Native variable sorting for normalization

`patworks.preprocessing.VSN` learns Variable Sorting for Normalization (VSN)
weights in base MATLAB, without PLS_Toolbox, Statistics, Optimization or
Python. `demoVSN` shows the class on generated data.

```matlab
step = patworks.preprocessing.VSN( ...
    NumParameters=2,Tolerance=.02,RandomState=2300,NJobs=1);
[Xprocessed,fitted] = step.fitTransform(Xcal);
XnewProcessed = fitted.transform(Xnew);
weights = fitted.Weights;
```

Matrices have spectra in rows and spectral variables in columns. Retain the
fitted value and fit it inside every training fold. No responses or future
spectra select normalization weights. Its polynomial baseline uses variable
position, so an irregular physical axis should be explicitly resampled first
when a polynomial in physical wavelength is the intended model.

## Method

The implementation follows
[Rabatel, Marini, Walczak and Roger (2020), *VSN: Variable sorting for
normalization*, Journal of Chemometrics 34(2):e3164](https://doi.org/10.1002/cem.3164).
The idea is that multiplicative (scatter) effects and smooth baselines act on
every variable, while chemical variation affects only some of them. Two
spectra that differ only by such effects lie, variable by variable, on a
model with few parameters; the variables that fit it are the ones to
normalize on.

1. Draw `NumCouples` random ordered couples `(i,j)` of distinct calibration
   spectra.
2. For each couple, model the target spectrum as
   `x_i ≈ a*x_j + c_0 + c_1*t + ... + c_(K-2)*t^(K-2)`, with
   `t = linspace(-1,1,p)` the variable position and `K = NumParameters`.
3. Repeat `NumIterations` minimal fits: choose `K` distinct variables at
   random, solve the `K`-by-`K` system on them, and count the variables whose
   absolute residual is at most `Tolerance`. Trials whose system is
   numerically singular (`rcond <= 1e-12`) are skipped and counted. The first
   trial with the largest count defines the couple's inlier set (a
   RANSAC-like consensus).
4. A variable's inlier probability is how often it is in those sets, over
   the couples that had at least one full-rank trial. Couples without one do
   not contribute. The weights are the squared probabilities.

| NumParameters | Estimated effects |
| --- | --- |
| 1 | Multiplicative only |
| 2 | Multiplicative and constant baseline |
| 3 | Multiplicative and linear baseline |
| 4 | Multiplicative and quadratic baseline |
| 5 | Multiplicative and cubic baseline |

Higher explicit counts are permitted when enough variables exist (at least
`max(2,NumParameters)`). With `K` variables and `K` parameters every fit
interpolates exactly, so realistic spectra need many more variables than
effect parameters.

## Settings

`Tolerance` is positive and absolute in the spectrum's units.
`NumIterations` is the number of minimal fits per couple and `NumCouples` the
number of couples. Both accept `[]` or `"auto"` for:

- `NumIterations = max(1,round(100*log10(numberOfVariables)))`;
- `NumCouples = max(1,round(200*log10(numberOfSpectra)))`.

The default `NumParameters=2` and `Tolerance="auto"` search seven tolerances,
`std(Xcal(:))*10.^(-4:2)`. `NumParameters="auto"` also considers
`1:min(5,numberOfVariables)`. Candidates are ordered by `NumParameters` and
then by tolerance. The candidate with the largest sample standard deviation
of **unsquared** inlier probabilities is selected; ties keep the first
candidate. Candidates without a usable consensus score `-Inf`. This is an
unsupervised weight-contrast heuristic: it does not establish predictive
relevance or replace preprocessing selection within validation. `"prompt"`
and other interactive modes are unsupported.

Randomness comes from one `mrg32k3a` stream seeded with `RandomState`.
Substream 1 draws the couples, and substream `c+1` draws the variable subsets
of couple `c`. All setting candidates share these couples and streams. The
global random stream is never used or changed.

## Fixed correction

Prediction uses only the calibration weights `w` and a cached weighted
least-squares projection onto the polynomial basis (`K-1` terms). For each
spectrum `x`:

1. remove its weighted least-squares fit on `[1, t, ..., t^(K-2)]`
   (nothing is removed when `K = 1`), giving `z`;
2. divide `z` by `std(z.*w)`, the **sample** standard deviation of the
   weighted residual over all variables.

With unit weights and `K = 2` this is SNV with the sample standard
deviation; PATworks `SNV` uses the population spread and therefore differs
by its degrees-of-freedom factor. Each row is first divided by its largest
absolute value to avoid overflow; `diagnostics(X)` and
`normalizationReport` report this amplitude and the scaled spread, whose
product is the divisor. New spectra and their cohort never change the
weights. `ZeroScale="error"` rejects rows whose corrected spread is zero or
unresolved (`patworks:scatter:VSNZeroScale`); `ZeroScale="zero"` maps them to
zeros. Calibration errors: `VSNTooFewSamples`, `VSNTooFewVariables`,
`VSNNoConsensus` (no couple produced a usable consensus),
`VSNBaselineSupport` (the weights cannot support the polynomial baseline)
and `VSNMemoryLimit`, all under `patworks:scatter:`.

`Weights`, `InlierProbability`, `PairIndices`, `NumParametersFitted`,
`ToleranceFitted`, `Result` and `Execution` expose the fitted state. `Result`
records the selected settings, couple and iteration counts, valid couples,
valid and rejected trials, per-couple consensus sizes and substreams, and
the candidate grid (`Result.grid_search`). Ordinary MATLAB save/load retains
the fitted value.

## Execution and performance

`NJobs="auto"` sends independent setting candidates, or the couples of a
single candidate, to the bounded PATworks scheduler when Parallel Computing
Toolbox is available and the workload is large enough; small automatic fits
stay serial and open no pool. `NJobs=1` or `[]` runs serially in base
MATLAB; other explicit requests need PCT. Calls from parallel workers stay
serial, and parallel candidates evaluate their couples serially. Serial and
parallel fits with the same `RandomState` give identical weights.

`BatchSize=64` is the number of minimal fits whose residuals are evaluated
together. `MaxMemoryMB=128` bounds the planned training workspace (couple
plan, per-couple results, candidate records and concurrent residual blocks)
before anything is allocated. Prediction stores only the weights and two
`p`-by-`(K-1)` baseline factors.

# Spectral repeatability and reproducibility: design note

Status: first increment (December 2026). Owner priority 1 of the
implementation handover. This note records the architecture and the
scientific assumptions before the code, and where the implementation
deliberately departs from the handover's proposals.

## The question it answers

An analyst has replicate spectra of common materials under controlled
conditions and asks: *if the reported result is too variable, should I
collect more scans, prepare (or sample) more portions, or investigate the
instrument, day or laboratory?* The answer needs four things in one result:

1. which sources of variation the design can separate (design audit);
2. how large each source is at every wavelength (spectral components);
3. what the sources mean for the **reported result** of a fixed model
   (projected precision), because the model weights and combines
   wavelengths;
4. how precision changes with scans and preparations per result, where it
   stops improving, and what that costs (planning).

## Public surface

```
rr  = patworks.validation.assessSpectralPrecision(X, study, Name=Value)
fig = patworks.validation.plotSpectralPrecision(rr, Name=Value)
```

`X` is an n-by-p matrix or a `SpectralData`; `study` has one row per scan.
Name: `assessSpectralPrecision`, not the handover's `spectralMSA`. "MSA"
carries the automotive gauge R&R vocabulary (%tolerance, number of distinct
categories) that this function does not compute, and the sibling for scalar
results is `assessMethodPerformance`. The study vocabulary (`Preparation`,
`Day`, `Analyst`, `Instrument`, `Lab`, `Condition`, `ScanID`, `ColumnMap`,
`ScansPerResult`, `Scope`, `NumSimulations`, `Seed`, `Confidence`) is the
scalar function's, so a user moves between them without relearning.

## Estimator: reuse, do not re-derive

The scalar method-of-moments estimator in
`+validation/+internal/precisionStudy.m` is reused unchanged in principle:
for two scans i, j of the same material and condition,

    E[(x_i - x_j)^2]/2 = s2_scan + sum of s2_f over factors whose IDs differ.

Pairs are grouped by the exact set of factors they share; each group's mean
half squared difference is equated with the sum, and the components are the
pair-count-weighted least-squares solution. Implementation:

* `contrastDesign` (moved verbatim out of `precisionStudy` into its own
  internal file; the scalar path calls the same code, so its numbers do not
  change) builds the moment equations from the identities only. It never
  forms a scan-by-scan distance matrix: grouping by each subset of shared
  factors plus a Moebius inversion gives exact-pattern pair sums in
  O(2^f n) work.
* `pairMoments` (new) evaluates the right-hand sides for **all columns at
  once**: one sparse group-sum product per sharing mask, so p wavelengths
  cost one n-by-p pass per mask, not p separate calls.
* `fitComponents` (new) solves for every column. It returns two estimates,
  kept in separate fields as the handover asks:
  * **signed** (unconstrained weighted least squares; for a balanced nested
    design these are the classical ANOVA estimates, which can be negative);
  * **constrained** (nonnegative least squares, as the scalar function
    reports). For a full-rank design, columns whose signed solution is
    already nonnegative are the NNLS solution; only the others call
    `lsqnonneg`. Rank-deficient (aliased) designs call `lsqnonneg` per
    column, exactly like the scalar path.
  Estimability of every component and scope is decided from the design
  alone (row space of the moment matrix), so it is the same at every
  wavelength.

The estimator is a method of moments, not a mixed-model likelihood fit; the
documentation says so.

## From spectra to the reported result

The handover lists bᵀΣb for a linear predictor and warns that the diagonal
loses cross-wavelength information. Rather than estimating a dense p-by-p
covariance matrix per source (memory p²·sources, and PSD repairs), the
function applies the **fixed fitted model to every scan** and estimates the
components of the predictions with the same estimator. Because the signed
estimator is a quadratic form in the data, for a linear model it equals
bᵀΣ̂_f b exactly, with Σ̂_f the matrix-valued moment estimate; this is
tested against an independent NumPy reference. For a nonlinear pipeline
(SNV, derivatives with normalisation) it is the precision of predictions of
single scans, which is what is issued when predictions are averaged. If the
procedure averages spectra before a nonlinear pipeline, the 1/m projection
is an approximation and the result says so.

`Model` accepts a fitted PATworks model or `Pipeline` (anything with
`predict`) or a p-by-q coefficient matrix. Models are never refitted.

## Scopes and planning

For a reported result that averages m scans on each of k preparations made
under the same within-laboratory conditions,

| Scope | Variance of one reported result |
| --- | --- |
| scan | s2_scan / m (k = 1; repeat acquisitions of one preparation) |
| repeatability | s2_prep / k + s2_scan / (k m) |
| intermediate | repeatability + supported s2_day + s2_analyst + s2_instrument |
| reproducibility | intermediate + s2_lab |

`ScansPerResult` (vector m) and `PreparationsPerResult` (vector k) define a
planning grid. Increasing m reduces only the scan term; the floor as
m → ∞ is s2_prep/k (+ the higher-scope terms). With `Cost=[cp cs]`
(preparation and scan cost, e.g. minutes), the cost of one result is
k(cp + m cs) and the cost-optimal scans per preparation for a fixed
variance target is the classical two-stage sampling result
m* = sqrt((s2_scan / s2_prep)(cp / cs)) (Cochran 1977, ch. 10). With
`TargetSD`, the result names the cheapest grid design that meets it, the
first m at k = 1 that meets it, or states that the target lies below the
attainable floor. No acceptance limit is invented.

## Assumptions made explicit

* Additive, independent random effects with constant variance within a
  condition across materials. Scatter and path-length effects are
  multiplicative, so their variance grows with absorbance; materials of
  very different absorbance violate this mildly. Per-material estimates
  are a follow-up.
* Rescans are exchangeable and independent. The **averaging check** tests
  this where the data allow it: within each preparation, means of
  consecutive blocks of m scans (in `AcquisitionOrder`, else row order)
  should vary by s2_scan/m. Drift or serially correlated rescans make the
  observed value larger than the projection; the ratio is reported.
* Condition labels do not define the physics. In a moving-powder
  presentation each scan views new material, so the "scan" term contains
  sampling variance; in a static presentation rescans see the same
  aliquot. The contrast between conditions is therefore reported per
  source, signed, on the materials measured in both conditions only, and
  the documentation warns against attributing it to sampling without a
  matched design.
* Material identity is required (`Material`). Equal nominal concentrations
  are not assumed to be the same material.

## Integrity rules

* A numeric `X` aligns with `study` by row; a `SpectralData` with a study
  table that has `ScanID` is joined on `SampleID` (one-to-one, otherwise
  `patworks:validation:ScanAlignment`). Without `study`, a `SpectralData`'s
  own `Samples` table is the study.
* Rows with non-finite spectra, missing material or factor IDs, or a
  non-empty `ExclusionReason` are excluded and listed with their original
  row and reason. Counts are reported per condition.
* The caller's random stream is not touched (private `mt19937ar` stream,
  draws ordered exactly as in `precisionStudy`, so the response intervals
  equal `assessMethodPerformance` on the same predictions).

## Out of scope for this increment (follow-ups)

* Bootstrap intervals for every wavelength (intervals are computed for the
  model response, where the decision is made).
* Missing channels within a scan, interactions (material × day),
  heteroscedastic per-material components, REML.
* Matrix-valued (p-by-p) components and dominant directions of repeat
  variation.
* Integration into the Validation app and report writers.

## Departures from the handover, with reasons

| Handover | Here | Why |
| --- | --- | --- |
| `spectralMSA` | `assessSpectralPrecision` | Name matches the scalar sibling; avoids gauge R&R connotations |
| Dense covariance per source as a later option | Project scans through the model | Exact for linear models, no p² memory, works for nonlinear pipelines |
| Planning in scans only | Scans **and** preparations per result, with cost | "More scans or more preparations?" is the actual decision; the floor s2_prep is per preparation count |
| Correlated-rescan case as a test only | Averaging check in every result | The independence assumption behind 1/m can be checked from the data the analyst already has |

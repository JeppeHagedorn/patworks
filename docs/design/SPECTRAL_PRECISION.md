# Spectral repeatability and reproducibility: design note

Status: first increment (December 2026); second increment below. Owner priority 1 of the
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
  very different absorbance violate this, and the pooled estimate is then
  a pair-weighted average that describes no material well. `ByMaterial`
  (second increment) estimates every material separately and reports
  how far apart they are.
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
* Labels of nested factors must be unique: within one material a
  Preparation ID under more than one Day or Lab, or in the whole study a Day
  ID under more than one Lab, raises `patworks:validation:NestedIdentity`
  (reused labels merge distinct effects and corrupt every component); use
  compound IDs such as "Day1-P1". A Preparation ID used in several materials
  means a separate preparation in each. Analyst and Instrument
  are not checked: one preparation scanned on two instruments is a
  legitimate crossed design. Condition is not checked either: conditions
  are estimated separately, so the same cup scanned static and moving is
  harmless. The scalar `assessMethodPerformance` warns with the same
  identifier, so its results do not change.
* Planning quantities that need the scan term alone (floor, scan share,
  required and cost-optimal scans) are NaN when it is not estimable
  (one scan per preparation aliases scan and preparation); the Decision
  then asks for rescans.
* Rows with non-finite spectra, missing material or factor IDs, or a
  non-empty `ExclusionReason` are excluded and listed with their original
  row and reason. Counts are reported per condition.
* The caller's random stream is not touched (private `mt19937ar` stream,
  draws ordered exactly as in `precisionStudy`, so the response intervals
  equal `assessMethodPerformance` on the same predictions).

## Second increment: per-material estimates, spectral intervals, report

Status: December 2026. Written before the code, like the first part.

### `ByMaterial=true`

Pooling is the right default (most pairs, one answer), but it hides the
case the assumption above warns about: a multiplicative effect (scatter,
path length, packing density) has an SD proportional to the signal, so a
material at twice the absorbance has four times the variance at the
affected channels. The pooled moment estimate is then a pair-weighted
average of the materials' components, and a precision claim made from it
can be too optimistic for the strongest material.

* **Estimator.** For every condition and every material in it,
  `estimateCondition` runs unchanged on that material's scans (the
  material subset is a valid study with one level). Nothing new is
  derived, so a per-material estimate equals the pooled estimate of a
  study that contains only that material. The same options apply,
  including the response bootstrap and the spectral intervals (cost:
  one more estimate per material).
* **Output.** `R.ByMaterial.Components` and `R.ByMaterial.Precision` are
  the spectral tables with a `Material` column after `Condition`;
  `R.ByMaterial.Response.Components` and `.Precision` the same for the
  predicted responses. The pooled tables are not touched (tested:
  `ByMaterial=true` leaves every pooled table identical).
* **Homogeneity summary** (`R.ByMaterial.Homogeneity`, per condition,
  quantity and source): the materials with an estimable component, the
  largest and smallest material variance (for spectra the channel-mean
  variance; also the median over channels of the per-channel
  largest/smallest ratio), and their ratio. For a response, `Check`
  compares the bootstrap SD intervals of the largest and smallest
  material: `"different"` when the largest material's lower limit exceeds
  the smallest material's upper limit, `"consistent"` otherwise, `"not
  tested"` without intervals (`NumSimulations=0`, a zero component, fewer
  than two materials). Non-overlap of two percentile intervals is a
  conservative screen, not a formal test of equal variances (Cochran's C
  or Bartlett's test assume a balanced one-way layout that a general
  pair-contrast design is not). No acceptance ratio is invented.
* **Closed form for the tests.** Two materials, each the balanced nested
  2×2×2×2 layout with shared day and laboratory IDs: material 1 has
  components 2, 7, 28, 112, material 2 is 50 + 3·(material 1 − 50), so
  9 × (2, 7, 28, 112) = 18, 63, 252, 1008. Pairs are only formed within a
  material and both have the same pair counts per pattern, so the pooled
  equations are the averages of the per-material equations; the layout is
  exactly determined, so the pooled components are the averages 10, 35,
  140, 560. Every homogeneity ratio is 9.

### Per-wavelength bootstrap intervals (`SpectralIntervals=true`)

The first increment computed intervals only for the predicted responses.
For method development the SD spectrum of a source with an interval is
useful (is the preparation term at 1940 nm really larger than at
1450 nm?), so it is now an option, off by default for speed.

* **Draw scheme.** The response bootstrap already re-seeds the private
  stream for every response column, so all columns share the same
  standard normal draws (common random numbers): per draw b, n scan
  errors, then one effect per ID of each factor in canonical order. The
  spectral bootstrap generates exactly these standard normals once per
  condition (memory (n + Σ groups)·B) and scales them per channel by the
  square roots of that channel's own fitted nonnegative variances. Draw b
  of channel c is therefore a deterministic function of (Seed, b, c's
  variances) only, and:
  * a channel equal to a predicted response gets the response's
    intervals (same seed, same draws, same scaling; equal up to the
    rounding of the batched matrix products);
  * the result does not depend on how channels are grouped into blocks
    (only the batching of the linear algebra changes; tested with two
    block sizes to round-off);
  * the global stream is untouched (private `mt19937ar` stream).
* **Cross-channel dependence.** Each channel is simulated with its own
  variances, and the common draws make the simulated channels perfectly
  rank-correlated, which is not the true correlation of the sources
  across wavelengths. That is irrelevant for per-channel (pointwise)
  percentile intervals, which use only each channel's marginal bootstrap
  distribution; the intervals are not simultaneous bands, and they must
  not be combined across channels. The projected response keeps the
  covariance because it is estimated from the predictions themselves.
* **Vectorisation and memory.** Draws for all channels at once,
  n × p × B doubles, are too large (n = 200, p = 3000, B = 200 is 960 MB
  before the estimator's temporaries). Channels are processed in blocks:
  for a block of c channels the draws are an n × (c·B) matrix that
  `pairMoments` and `fitComponents` handle in one call each. The block
  size is the largest c whose working arrays, estimated as
  8·B·c·(6n + 2·masks + 4·(f+1) + 2·scope rows) bytes, stay below
  `MaxMemoryMB` (default 256), and at least one channel.
  `fitComponents` calls `lsqnonneg` only for draws whose signed solution
  is negative (all draws for an aliased design), so aliased designs are
  much slower.
* **Output.** `Components` gains `Lower`/`Upper` (1-by-p SD spectra per
  source) and `Precision` gains `Lower`/`Upper` per scope row. They are
  present in every result and NaN unless `SpectralIntervals=true` and
  `NumSimulations` ≥ 2, so the table layout does not depend on options.
  Masks are those of the response intervals: NaN where a component or
  scope is not estimable or its point estimate is not positive.

### `writeSpectralPrecisionReport(R, FOLDER)`

Mirrors `writeMethodPerformanceReport`: the folder is written through
`writeReportFolder` (staged in a temporary sibling, published by one move,
never over a non-empty folder: `patworks:validation:OutputExists`),
`index.html` styled by `reportStyle`, `settings.json`, `assessment.mat`,
one PNG of `plotSpectralPrecision` per condition (`IncludePlots`), and CSV
tables. Spectral tables have p-wide variables, so the CSVs hold the
summaries (channel means, RMS SD) and one long table of the SD spectra
(`Condition, Source, Axis, SD, Lower, Upper`), which any spreadsheet can
plot.

## Out of scope (follow-ups)

* Missing channels within a scan, interactions (material × day),
  REML.
* Matrix-valued (p-by-p) components and dominant directions of repeat
  variation.
* Simultaneous (sup-t) bands for the SD spectra.
* Integration into the Validation app.

## Departures from the handover, with reasons

| Handover | Here | Why |
| --- | --- | --- |
| `spectralMSA` | `assessSpectralPrecision` | Name matches the scalar sibling; avoids gauge R&R connotations |
| Dense covariance per source as a later option | Project scans through the model | Exact for linear models, no p² memory, works for nonlinear pipelines |
| Planning in scans only | Scans **and** preparations per result, with cost | "More scans or more preparations?" is the actual decision; the floor s2_prep is per preparation count |
| Correlated-rescan case as a test only | Averaging check in every result | The independence assumption behind 1/m can be checked from the data the analyst already has |

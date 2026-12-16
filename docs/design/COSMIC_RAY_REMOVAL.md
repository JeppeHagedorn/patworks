# Design: Raman cosmic-ray removal across acquisitions

Status: implemented as `patworks.preprocessing.removeCosmicRays` and
`patworks.preprocessing.estimateDetectorNoise` (unreleased).
Owner request: preserve the two-spectrum use case, reproduce the owner's
upper-bound-spectrum (UBS) calculation as a reference, and evaluate a method
for three or more acquisitions of the same stable material. Follow-up owner
decisions (December 2026): `SigNu` is the detector read-noise variance in
counts^2; exported intensities are counts (ADU), not necessarily
photoelectrons, so every method takes a detector `Gain`; the read-noise term
is estimated from repeated dark acquisitions (section 8).

## 1. Problem and scope

A cosmic ray adds a large, positive, one- to few-pixel excursion to one
acquisition. When the same stable material is measured more than once, the
other acquisitions show what that channel should have been. The comparison is
**across acquisitions at the same physical channel**, not along the axis of
one spectrum (that is `HampelFilter`, kept as the single-spectrum fallback).
A narrow genuine band looks isolated within each spectrum but is present in
every repeat, so it is not a spike.

In scope:

- Two acquisitions ("pair"): detect positive localized excursions of one
  acquisition against the other, replace them from the unaffected donor, and
  flag what cannot be resolved.
- Three or more acquisitions ("replicates"): per-channel agreement with the
  other acquisitions, each row corrected separately.
- The owner's UBS rule ("ubs"), reproduced deterministically as a historical
  reference, with its limitations documented and tested.
- Reporting: the original matrix, masks, donors, scales, thresholds, original
  and replacement values, review reasons, and a detection-only mode.

Out of scope (deliberately):

- Single-spectrum despiking (use `HampelFilter`, chosen explicitly).
- Coaddition. The legacy wrapper paired consecutive rows and coadded them;
  here averaging is a separate, explicit step. The function reports a median
  aggregate per group only as a separate output.
- Automatic grouping. Acquisition groups are always explicit. The function
  never pairs rows across groups, so material, batch and train/test
  boundaries are the caller's grouping.
- Axis alignment and interpolation. All rows share one axis; shifted spectra
  must be registered first (`adaptation.SpectralRegistration`).
- Diagnosis of the cause of a discrepancy (photochemistry, fouling, motion).
  The function names the observation (broad event, global mismatch, flagged
  or saturated donor) and keeps the data.
- Online latency. The second acquisition must exist before the first can be
  corrected; an online application has to wait for it.

## 2. Why a function and not a `Transformer`

A preprocessing step is fitted on training rows and then applied to any new
spectrum on its own (`transform`). Cosmic-ray removal learns nothing that
transfers to other spectra, and it cannot treat a spectrum on its own: each
decision needs the other acquisitions of the same group. As a step it would
need groups at `transform`, which the `Transformer` contract does not carry,
and it would invite silent pairing of unrelated rows in a pipeline. It is
therefore a function of the spectra and their explicit group IDs, run once
before any modelling:

```text
[Z, info] = patworks.preprocessing.removeCosmicRays(X, Groups, Name=Value)
```

`X` is an n-by-p matrix or a `SpectralData` (its axis is kept, and `Groups`
may name a column of its `Samples` table). Leakage is not a concern: nothing
is fitted across groups, and each group's result depends only on that group.

## 3. Noise model and assumptions

Intensities are **dark- and offset-corrected detector counts** (ADU) on a
shared axis. For an expected level L (counts), the variance of one
acquisition is

    var(L) = max(Gain * max(L, 0) + ReadVariance, Gain^2)

- `Gain`: counts per photoelectron (the EMVA 1288 system gain K). Shot noise
  in electrons is Poisson, so in counts its variance is Gain * L.
  Default 1 (counts are photoelectrons).
- `ReadVariance`: the signal-independent variance in counts^2 (read noise,
  plus dark-current shot noise and quantization at the acquisition's
  exposure; section 8). Default 0. It can be given as `ReadVariance`, as
  `ReadNoise` (its square root, the read-noise SD in counts; kept for
  compatibility) or as `SigNu` (the name in the owner's UBS rule); at most
  one of the three per call (`patworks:preprocessing:CosmicRayNoiseConflict`
  otherwise). The same term is used by every method.
- `NoiseModel`: the struct returned by `estimateDetectorNoise` sets `Gain`
  (when it was estimated, i.e. not NaN) and `ReadVariance` in one option.
  Giving `NoiseModel` together with an option it sets is an error
  (`CosmicRayNoiseConflict`); an option it does not set (`Gain` after a
  darks-only estimate) may be given.
- The floor `Gain^2` (one electron) keeps the variance positive at and below
  zero, so negative dark-corrected values are allowed.

Assumptions: acquisitions in a group are of the same stable material, on the
same axis, related by a global gain and offset (laser power, exposure,
background level); noise is independent between acquisitions; cosmic rays are
positive, sparse, and at most a few channels wide. When intensities are not
counts (normalized or processed spectra) the model does not hold; then set
`Gain` and `ReadVariance` so the reported noise ratio (section 4.2) is near 1.

The comparison uses the noise of **both** acquisitions, evaluated at the
lower of the two levels (`min(A, cB + o)`). The lower level is the estimate
of the true signal under the null hypothesis, so a spike does not inflate its
own noise estimate (the same idea as `min(A, cB)` in the UBS rule).

## 4. Methods

### 4.1 `Method="auto"` (default)

Groups of two use `"pair"`, groups of three or more use `"replicates"`. A
group of one is kept unchanged with disposition `incomplete`.

### 4.2 `Method="pair"` (recommended for two acquisitions)

Rows of a group are ordered by `ScanIDs`: with the default IDs by row
number, with numeric IDs by numeric value and with text or categorical IDs
in text order ("10" before "9"; use numbers or zero-padded text when the
acquisition order matters). The first row of a pair is A. A row permutation
that carries its IDs gives identical numbers.

1. **Scale.** A robust line `A = c B + o` (`Offset=true`; `o = 0` otherwise)
   by iteratively reweighted least squares with Tukey bisquare weights
   (tuning constant 4.685) on residuals studentized by the noise model,
   starting from the median ratio. It is fitted in both directions,
   `(c1, o1)` for A on B and `(c2, o2)` for B on A, and combined as
   `c = sqrt(c1/c2)`, `o = (o1 - c o2)/2`. Swapping the rows gives
   `(1/c, -o/c)`: the result is symmetric. A singular 2-by-2 system
   (constant donor; `rcond <= 1e-12`) falls back to a fit through zero.
   Saturated channels are left out.
2. **Score.** `z = (A - cB - o) / sqrt(var(L) + c^2 var((L - o)/c))` with
   `L = min(A, cB + o)`. Large positive z is an excursion of A, large
   negative z one of B (`z_B = -z` exactly).
3. **Global compatibility.** The noise ratio `s` (1.4826 x the MAD of z over
   unsaturated channels) and the fraction of channels with `|z| > Threshold`
   are checked. If `s > MaxNoiseRatio` (3) or the fraction exceeds
   `MaxFlagFraction` (0.05), the pair is a global mismatch: nothing is
   replaced and every event goes to review. This is what stops a gain,
   background or composition change from triggering broad replacement.
4. **Events.** For each row, channels with `z > Threshold` (5) are cores;
   an event is a connected run of `z > Threshold/2` containing a core. Its
   repair region is the run dilated by `Width` (1) channels, clipped at the
   spectrum ends.
5. **Decision.** An event wider than `MaxEventWidth` (5 channels) is a
   `BroadEvent`: a positive feature present in one acquisition only (a
   transient band, a changing sample) and possibly real, so it is reviewed
   and kept. An event whose repair region overlaps an event of the donor
   (`DonorFlagged`) or a saturated donor channel (`DonorSaturated`) is
   reviewed. Otherwise the region is replaced by the donor mapped onto the
   target's scale (`cB + o` for A, `(A - o)/c` for B).

### 4.3 `Method="replicates"` (three or more)

1. The reference is the per-channel median of the group's original rows.
   Each row gets a robust line against it (as above), and is mapped to the
   reference scale, `u_k = (x_k - o_k)/c_k`.
2. Each row is compared with the **median of the other rows** (its peers),
   not with a median that includes itself. Its score uses the row's own noise
   and the noise of the peer median at the lower level: the mean peer
   variance times 1 (one peer), 1/2 (two) or pi/(2m) (m >= 3, the large-sample
   variance of a median). This is the noise floor; no rule relies on a MAD
   across three values, which can be zero or unstable.
3. Global compatibility is checked per row (noise ratio, fraction of
   `z > Threshold`); a mismatched row is reviewed and never used as a donor.
4. Events and decisions are as for pairs. The replacement for a channel is
   the median of the peers that are clean there (no event, no dilation, not
   saturated, not mismatched), mapped to the row's scale; with no clean peer
   the event is reviewed (`NoCleanDonor`). With three rows, a hit shared by
   two of them is still found: each of the two is compared with a peer median
   that contains one clean value, and both are repaired from the clean row.
5. Every row is corrected separately; unaffected values stay exactly as
   measured. `info.Aggregate` (the median of each group's original rows) is a
   reported summary and never replaces a row.

### 4.4 `Method="ubs"` (historical reference, two acquisitions)

The owner's `cosmicRayRemovalUBS(S1, S2, signu)` (J. Hagedorn, 17 October
2023), as transcribed in the implementation handover. For each direction,
target A and donor B, both **original** rows:

    f(c) = sum((A - cB).^2) + P * [npos < 0.45 p or npos > 0.55 p],  0 <= c <= 1

`npos` counts strictly positive residuals; `P` is the squared residual norm
of `lsqnonneg(A', B')` (constant in c). The legacy code minimised f with
`simulannealbnd` from c = 1. PATworks instead evaluates every point where the
minimum can lie: the bounds, the clipped quadratic minimum `A.B / B.B`, every
breakpoint `A_i/B_i` in [0, 1], and both sides of each breakpoint at a
distance of 1e-9 (the infimum on an open side of a jump is not attained).
Channels with a zero donor have no breakpoint. Ties go to the largest c.
No Global Optimization Toolbox is needed and the result is deterministic.

Then, as in the original with the detector gain added:

    m = min(A, cB);  upper = cB + 3.5 * sqrt(Gain * m + SigNu);  flag = A > upper;
    A(flag) = cB(flag)

`SigNu` is the read-noise variance in counts^2 (the same term as
`ReadVariance`, section 3). In counts, the Poisson variance of a level m is
Gain * m, so `Gain` extends the rule to detectors whose counts are not
photoelectrons. With the default `Gain = 1` the bound is the original one
bit for bit (`1 * m` is exact in floating point), and the original fixture
is unchanged. `Width`, `Threshold`, `Offset`, the compatibility checks and
the donor checks do not apply. A negative `Gain * m + SigNu` is an error
(`patworks:preprocessing:CosmicRayNegativeVariance`) instead of the complex
square root the original would compute.

Limitations, kept on purpose and covered by tests:

- **SigNu is the read-noise variance.** Decided by the owner (December
  2026): SigNu is the detector read-noise **variance** in counts^2
  (sigma_read^2, e.g. 25 for a 5-count read noise), added to the shot-noise
  variance `Gain * m` of dark-corrected counts. It can be measured with
  `estimateDetectorNoise` (section 8). Evaluation uses simulated Raman
  spectra only; behaviour on real instrument data is unverified.
- **A clean gain change flags every channel.** Because c <= 1, a target
  brighter than its donor cannot be matched. With A = 10500, B = 10000 and
  SigNu = 25 the largest upper bound is 10000 + 3.5 sqrt(10025) = 10350.44,
  so all 50 channels of A are flagged and replaced (`Method="pair"` flags
  none).
- **The donor's noise is ignored.** The bound uses the target's noise only,
  so on Poisson data the effective threshold is about 3.5/sqrt(2) = 2.5
  combined SDs; clean channels are flagged (in the fixture pair, 18 and 5
  of 500 besides the injected spikes, with SigNu = 25).
- Donor spikes are not checked; replacement from a flagged donor is possible.

## 5. Outputs

`Z` is the corrected matrix (or `SpectralData`). `info` holds:

| Field | Content |
| --- | --- |
| `Original`, `Corrected` | n-by-p, the input and the output |
| `Flagged` | channels judged a cosmic ray (repair regions) |
| `Replaced` | `Flagged`, or none with `DetectOnly=true` |
| `Review` | channels of events kept for review |
| `ReplacementValue` | the donor value for flagged channels, NaN elsewhere |
| `Donor`, `DonorCount` | first donor row and number of donor rows (0 elsewhere) |
| `Limit` | the intensity above which a channel is a positive excursion |
| `Score` | standardized excess z (NaN for `"ubs"` and incomplete groups) |
| `Scale`, `Offset` | n-by-1: donor-to-target map (pair, ubs) or reference-to-row map (replicates) |
| `Scans` | per row: ID, group, method, scale, noise ratio, counts, disposition, reason |
| `Events` | per event: row, channels, width, peak, action, reason, donors |
| `Changes` | per flagged channel: original and replacement value, donor, replaced |
| `Thresholds` | the options that set the limits |
| `Aggregate`, `AggregateGroups` | per-group median of the original rows |

Replacing a channel from another acquisition makes the two rows dependent
there. Repeatability computed on corrected data can look better than the
measurement is; compare raw and corrected results (keep `info.Original`).

## 6. Known limitations

- A hit present in both acquisitions of a pair at the same channel cannot be
  told from a genuine band; it is not detected (test
  `sharedHitInAPairIsNotDetected`). Three acquisitions resolve a hit shared by
  two.
- A one-acquisition band narrower than about `MaxEventWidth` channels (at the
  half-threshold level) looks like a multi-pixel spike and is replaced.
- Strong clipping in the donor is only recognized when `SaturationLevel` is
  set; otherwise a clipped donor can "repair" a real apex.
- Axis shifts between acquisitions produce derivative-shaped residuals at
  steep bands; register the spectra first.

## 7. Evidence

`tests/CosmicRayRemovalTest.m` with `tests/fixtures/cosmic_ray_reference.json`
(`make_cosmic_ray_fixture.py`: Poisson draws of a synthetic Raman spectrum and
an independent NumPy search of the UBS objective, confirmed on a dense grid).
Comparison with `HampelFilter`: on clean data its default window replaces the
apex of the narrow band (3616 counts to 1759) and 18 other clean channels;
`removeCosmicRays` leaves the pair unchanged. Not yet done: expert-reviewed
instrument replicates and downstream prediction changes.

## 8. Detector noise model

### 8.1 Model

A spectrometer exports counts (ADU), not photoelectrons. With system gain
`Gain` (counts per photoelectron, EMVA 1288 K) and a dark-corrected
expected level L (counts), one acquisition has

    var(counts) = Gain * L + ReadVariance

`Gain * L` is the Poisson shot noise of the L/Gain photoelectrons, scaled to
counts. `ReadVariance` (counts^2) is everything that does not depend on the
photo signal: read-out noise, the shot noise of the dark current at the
acquisition's exposure time and temperature, and ADC quantization (1/12
count^2 for unit steps). All three are present in the spectra the noise
model is applied to, so they belong in one term, and repeated dark
acquisitions at the same exposure and temperature measure exactly that
sum. `estimateDetectorNoise` estimates both parameters, and its result is
passed to `removeCosmicRays` with `NoiseModel=`.

Assumptions (stated in the result's `Assumptions`): a linear detector below
`SaturationLevel`; Poisson photo and dark statistics; noise independent
between acquisitions and channels; for the photon-transfer fit a stable
sample, constant source power and no axis drift between the acquisitions of
a group.

### 8.2 `Method="darks"`: read variance from repeated darks

Input: k >= 2 dark acquisitions D (k-by-p), same exposure and temperature as
the samples, no dark subtraction.

1. Per channel, the unbiased variance across repeats,
   `s2_j = var(D(:, j))` with nu = k - 1 degrees of freedom (for k = 2 the
   half squared difference `(D1 - D2)^2 / 2`). The fixed-pattern offset of
   each channel cancels; only differences of repeats enter.
2. A robust start: under Gaussian noise `nu * s2_j / sigma^2` is chi-square
   with nu degrees of freedom, so `median(s2) / (m_nu / nu)` estimates
   sigma^2, where m_nu = `2 * gammaincinv(0.5, nu/2)` is the median of
   chi-square(nu). The consistency constant `nu / m_nu` is 2.1981 (nu = 1),
   1.4427 (2), 1.2680 (3), 1.1490 (5), 1.1031 (7). This start is robust to
   cosmic rays in up to half of the channels.
3. Cosmic rays: a value is a hit when it exceeds the median of the other
   repeats of its channel by more than `Threshold` (5) standard deviations,
   `sqrt(sigma0^2 * (1 + f))`, where f is the variance of a median of the
   other k - 1 values relative to one value (1, 1/2, pi/(2(k-1)); the last
   is the large-sample value, slightly above the exact small-sample one for
   normal data, so the test is a little conservative). Only positive
   excursions are flagged (cosmic rays add charge). A channel with a hit in
   any repeat, or a saturated value, is excluded.
4. `ReadVariance` is the mean of `s2_j` over the remaining N channels:
   unbiased for the average per-channel variance even when dark current
   differs between channels (hot pixels), which the median is not.
   `MedianReadVariance` (the robust start on the used channels) is reported
   next to it; a large difference indicates hot pixels or residual hits.
   Degrees of freedom: nu * N. Standard error: the empirical
   `std(s2_used) / sqrt(N)`; the nominal Gaussian value
   `ReadVariance * sqrt(2 / (nu N))` is reported as well, and their squared
   ratio (`Dispersion`, about 1 for homogeneous Gaussian channels; above 1
   with hot pixels or non-Gaussian noise) describes the per-channel spread.
5. `MeanDark` is the per-channel mean of the repeats without the flagged
   values, for subtraction from the sample spectra.

What it measures: read noise **plus** dark-current shot noise and
quantization at that exposure. That is the quantity the noise model needs
if the darks match the sample acquisitions; darks at another exposure or
temperature give a biased term.

### 8.3 `Method="photonTransfer"`: gain and read variance from replicates

Input: m >= 2 acquisitions of a stable material per group (k-by-p, groups
by `Groups`, e.g. several exposure times or materials to widen the range of
levels), dark-subtracted (or with `Dark=` the dark spectrum to subtract).
This is the photon-transfer method (Janesick 2007): the variance of the
signal is linear in its mean, with slope Gain and intercept ReadVariance.

1. Per group and channel, the mean level L_j and the unbiased variance v_j
   across the group's acquisitions (nu_j = m - 1; for m = 2 the half squared
   difference of the pair). Channels with any value at or above
   `SaturationLevel` (in X as given, before `Dark` is subtracted) are left
   out.
2. Model `E[v_j] = R + G L_j`. Under Gaussian noise
   `var(v_j) = 2 mu_j^2 / nu_j`: the variance of a variance estimate grows
   with its mean, so ordinary least squares would be dominated by the
   brightest channels. The fit is the gamma generalized linear model with
   identity link, solved by iteratively reweighted least squares with
   weights `nu_j / (2 mu_j^2)` at the current fitted mu_j (Fisher scoring;
   deterministic; levels scaled by their largest absolute value for
   conditioning; QR solve).
3. Start: the usable points sorted by level (stable sort) are cut into B =
   min(20, max(2, floor(N/10))) contiguous bins; each bin contributes its
   median level and the median of `v_j nu_j / m_nu` (median-unbiased per
   point); an unweighted line through the bin points is the start. Robust to
   cosmic rays in fewer than half of each bin's points.
4. Cosmic rays and other outliers: in every iteration a point is excluded
   when its upper chi-square tail probability
   `P(chi2_nu >= nu v_j / mu_j)` is below alpha = P(Z > Threshold)
   (2.87e-7 for the default 5). A Tukey bisquare on standardized residuals
   is not used: for nu = 1 to 3 the residuals of a variance are strongly
   skewed, so a symmetric M-estimator downweights the legitimate upper tail
   and biases G and R low. Excluding only a far tail removes hits (a cosmic
   ray raises v_j by its squared height) and leaves a truncation bias of
   order alpha times the tail mean (below 1e-5 relative). Iteration stops
   when the excluded set is unchanged and the coefficients change by at most
   1e-12 relative (at most 200 iterations; `Fit.Converged`).
5. Standard errors: `phi * inv(A' W A)` with the Pearson dispersion
   `phi = sum(w r^2) / (N_used - parameters)` (1 for Gaussian noise; a
   value well above 1 means more scatter than the model allows). Approximate
   (asymptotic, weights at the estimate).
6. Fixed read variance: `ReadVariance=` (e.g. from darks) fixes R; then only
   G is fitted (`v_j - R = G L_j`). R's standard error is 0 and
   `ReadVarianceFixed` is true.
7. Curvature check: the same fit with a quadratic term `Q L_j^2`. Source
   flicker, laser power drift between acquisitions or a changing sample
   multiply the whole spectrum, which adds a variance proportional to L^2.
   `Curvature.ZScore = Q / SE(Q)`; above 3 (one-sided, about 0.13 % false
   alarms under the linear model) the result carries a `Curvature`
   warning: G is then biased high. It is a warning field, not an error.
   Its power is limited: over the usual range of levels the linear term
   absorbs much of an L^2 term. In exploratory runs of the simulation
   (section 8.5, two laser powers), 1 % flicker raised the fitted gain from
   2.5 to 2.69-3.14 while z was -0.5, 1.3 and 4.6 in three draws; with the
   fixture's three powers, 2 % gave z = 2.0 (gain 2.72) and 5 % z = 7.8.
8. Scale check (added because of that): flicker multiplies a whole
   acquisition, so each acquisition's deviation from its group mean is
   proportional to the level. Per acquisition i of a group with m rows,
   over the used channels, `a_i = sum((L_j/mu_j)(x_ij - L_j)) / S` with
   `S = sum(L_j^2/mu_j)`. Under the linear model the weighted sums
   `b_i = sum((L_j/mu_j) x_ij) / S` are independent with variance 1/S, and
   `a_i = b_i - mean(b)`, so `S * sum_i a_i^2` is chi-square with m - 1
   degrees of freedom; the groups add. A p-value below 1e-3 gives a
   `ScaleVariation` warning; `ScaleCheck.Scales` are the relative scales.
   In the exploratory runs (two powers) the statistic had mean 6.18 and
   variance 13.8 over 40 null draws (df 6: expected 6 and 12) and detected
   0.2-0.5 % flicker (p below 1e-4 in five of six draws); with 2 % flicker
   on the fixture design p was 1.6e-82 where z was 2.0.
   Other warnings: `GainNotPositive`, `GainUncertain` (relative SE above
   0.1: levels span too little range), `ReadVarianceNegative` (fix it from
   darks), `ManyExcluded` (more than 5 % of the unsaturated points
   excluded), `NotConverged`.

### 8.4 Output and use

A struct with `Method`, `Gain` (NaN for darks), `GainSE`, `ReadVariance`,
`ReadVarianceSE`, `ReadNoise` (the square root), `ReadVarianceFixed`,
`DegreesOfFreedom`, `MeanDark` (darks), `Flagged` (darks: hits per value),
`Channels` (one row per group and channel: level, variance estimate,
degrees of freedom, fitted variance, used, reason), `Spread` (darks),
`Fit`, `Curvature` and `ScaleCheck` (photon transfer), `Assumptions` and
`Warnings`.

    nd = estimateDetectorNoise(darks);                         % read variance
    np = estimateDetectorNoise(X - nd.MeanDark, Method="photonTransfer", ...
        Groups=g, ReadVariance=nd.ReadVariance);               % gain
    [Z, info] = removeCosmicRays(X - nd.MeanDark, groups, NoiseModel=np);

### 8.5 Evidence

`tests/DetectorNoiseTest.m` with `tests/fixtures/detector_noise_reference.json`
(`make_detector_noise_fixture.py`, NumPy only): simulated darks (Gaussian
read noise, Poisson dark current, fixed-pattern offsets, quantization,
cosmic rays) and simulated Raman replicates in counts with known Gain and
read variance (three laser powers, four acquisitions each), with and
without 5 % source flicker. The script implements both estimators
independently and states the expected sampling standard errors; the tests
check the MATLAB estimates against the NumPy ones and against the true
values within four standard errors. Pinned results (truth Gain 2.5,
ReadVariance 41.083): darks 41.990 (sampling SD 0.94, 794 of 800 channels,
the six hit channels excluded); photon transfer Gain 2.506 +- 0.052,
ReadVariance 39.3 +- 6.4 (the three hit points excluded); with
ReadVariance fixed from darks Gain 2.495 +- 0.044; with flicker Gain 3.81,
curvature z 7.8, scale chi-square 1836 on 9 degrees of freedom.
Not yet done: instrument darks and replicates.

## References

- Zhang D, Jallad KN, Ben-Amotz D (2001). Stripping of cosmic spike spectral
  artifacts using a new upper-bound spectrum algorithm. *Appl. Spectrosc.*
  55(11):1523. <https://doi.org/10.1366/0003702011953757>
- Janesick JR (2007). *Photon Transfer: DN -> lambda*. SPIE Press,
  Bellingham. doi:10.1117/3.725073 (photon-transfer curve: variance against
  mean signal, slope 1/K and read-noise floor).
- McCullagh P, Nelder JA (1989). *Generalized Linear Models*, 2nd ed.
  Chapman & Hall (gamma family, Fisher scoring, Pearson dispersion).
- EMVA Standard 1288 (release 4.0, 2021). Standard for characterization of
  image sensors and cameras (system gain K, dark noise).

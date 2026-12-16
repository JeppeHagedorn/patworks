# Design: Raman cosmic-ray removal across acquisitions

Status: implemented as `patworks.preprocessing.removeCosmicRays` (unreleased).
Owner request: preserve the two-spectrum use case, reproduce the owner's
upper-bound-spectrum (UBS) calculation as a reference, and evaluate a method
for three or more acquisitions of the same stable material.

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

Intensities are **dark- and offset-corrected detector counts** on a shared
axis. For an expected level L (counts), the variance of one acquisition is

    var(L) = max(Gain * max(L, 0) + ReadNoise^2, Gain^2)

- `Gain`: counts per photoelectron (the EMVA 1288 system gain K). Shot noise
  in electrons is Poisson, so in counts its variance is Gain * L.
  Default 1 (counts are photoelectrons).
- `ReadNoise`: read-out noise SD in counts. Default 0.
- The floor `Gain^2` (one electron) keeps the variance positive at and below
  zero, so negative dark-corrected values are allowed.

Assumptions: acquisitions in a group are of the same stable material, on the
same axis, related by a global gain and offset (laser power, exposure,
background level); noise is independent between acquisitions; cosmic rays are
positive, sparse, and at most a few channels wide. When intensities are not
counts (normalized or processed spectra) the model does not hold; then set
`Gain` and `ReadNoise` so the reported noise ratio (section 4.4) is near 1.

The comparison uses the noise of **both** acquisitions, evaluated at the
lower of the two levels (`min(A, cB + o)`). The lower level is the estimate
of the true signal under the null hypothesis, so a spike does not inflate its
own noise estimate (the same idea as `min(A, cB)` in the UBS rule).

## 4. Methods

### 4.1 `Method="auto"` (default)

Groups of two use `"pair"`, groups of three or more use `"replicates"`. A
group of one is kept unchanged with disposition `incomplete`.

### 4.2 `Method="pair"` (recommended for two acquisitions)

Rows of a group are ordered by `ScanIDs` (default the row numbers), so a
row permutation that carries its IDs gives identical numbers.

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

Then, unchanged from the original:

    m = min(A, cB);  upper = cB + 3.5 * sqrt(m + SigNu);  flag = A > upper;
    A(flag) = cB(flag)

`Width`, `Threshold`, `Gain`, `ReadNoise`, `Offset`, the compatibility
checks and the donor checks do not apply. A negative `m + SigNu` is an error
(`patworks:preprocessing:CosmicRayNegativeVariance`) instead of the complex
square root the original would compute.

Limitations, kept on purpose and covered by tests:

- **Units of SigNu are unconfirmed.** The owner calls it a sigma, the legacy
  wrapper a read-noise factor. It is added to `m`, a count (a variance under
  Poisson statistics), so it acts as a variance; an SD would need squaring.
  The owner could not recall the original meaning (December 2026) and no
  instrument replicates are available, so the reading adopted here is the
  only physically consistent one: SigNu is the read-noise **variance** in
  counts^2 (sigma_read^2, e.g. 25 for a 5-count read noise), on
  dark-corrected spectra in counts with unit detector gain. Evaluation uses
  simulated Raman spectra only; behaviour on real instrument data is
  unverified.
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

## References

- Zhang D, Jallad KN, Ben-Amotz D (2001). Stripping of cosmic spike spectral
  artifacts using a new upper-bound spectrum algorithm. *Appl. Spectrosc.*
  55(11):1523. <https://doi.org/10.1366/0003702011953757>
- EMVA Standard 1288 (release 4.0, 2021). Standard for characterization of
  image sensors and cameras (system gain K, dark noise).

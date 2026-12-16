# Design note: a basic discrete linear Kalman filter

Status: implemented as `patworks.monitoring.kalmanFilter` (written before the
code; kept as the record of the decisions). Scope follows the handover section
"A basic linear Kalman filter": a bounded numerical tool with supplied model
matrices. A process-specific model or a hybrid soft sensor needs its own
evidence and is not part of this work.

## Model and conventions

For steps `k = 1..T` with a fixed sampling interval:

    x(k) = F x(k-1) + w(k),   w(k) ~ N(0, Q)
    z(k) = H x(k)   + v(k),   v(k) ~ N(0, R)

with `w` and `v` independent of each other, of the past and of the initial
state. `F` (n-by-n), `H` (m-by-n), `Q` (n-by-n) and `R` (m-by-m) are constant.

**First step.** `x0` and `P0` are the posterior mean and covariance *before
the first observation* (at step 0). Step 1 therefore predicts first and then
corrects with `Z(1,:)`. There is only this one convention (no option for a
filter that corrects before it predicts), so a restart is unambiguous: the
posterior after the last row of one call is the step-0 posterior of the
next.

**Per step.**

    prior:      xp = F x,           Pp = F P F' + Q        (symmetrised)
    observed:   o  = channels of Z(k,:) that are not NaN
    innovation: e  = z(o) - H(o,:) xp
                S  = H(o,:) Pp H(o,:)' + R(o,o)            (symmetrised)
    gain:       K  = Pp H(o,:)' S^-1   (Cholesky solve, no inverse)
    posterior:  x  = xp + K e
                P  = (I - K H(o,:)) Pp (I - K H(o,:))' + K R(o,o) K'   (Joseph form, symmetrised)

A row with every channel missing skips the correction (`x = xp`, `P = Pp`,
`Updated = false`). A partially missing row updates with the observed
channels only, by selecting the rows of `H` and the rows and columns of `R`.
For Gaussian noise this is the exact conditional update on the observed
subset; it also means correlated noise between an observed and a missing
channel is ignored, which is correct because the missing value carries no
information.

**Joseph form** (Bucy & Joseph 1968) keeps the posterior covariance
symmetric positive semidefinite for any gain, so round-off in `K` does not
produce a negative variance. Every covariance is symmetrised with
`(A + A')/2`, which is bitwise symmetric.

## Interface: a function and a state struct, not a value class

    result = patworks.monitoring.kalmanFilter(Z, F, H, Q, R, x0, P0, Tolerance=1e-10)

The filter learns nothing from data; it is a deterministic recursion of
supplied matrices. A plain function (like `movingBlockSD` and `variogram` in
the same namespace) keeps the call explicit, and passing the running state
in and out keeps restart a pure function of its inputs. A value class would
add a `fit`-like contract with nothing to fit, and a handle class with an
internal state would invite hidden mutation.

**Checkpoint and restart.** `result.FinalState` is a struct with `State`
(n-by-1) and `Covariance` (n-by-n), the posterior after the last row. Calling
again with `x0 = result.FinalState.State` and `P0 = result.FinalState.Covariance`
continues the recursion. The next call performs exactly the same floating
point operations as the batch run would (the final covariance is already
bitwise symmetric, so symmetrising it again leaves it unchanged), so a split
run equals one batch run exactly, not only within a tolerance.

**Outputs.** Samples in rows: `PriorState` and `State` are T-by-n,
`Innovation` T-by-m (NaN for missing channels), `Updated` T-by-1. Matrices per
step are stacked in the third dimension: `PriorCovariance` and `Covariance`
n-by-n-by-T, `InnovationCovariance` m-by-m-by-T (NaN rows and columns for
missing channels), `Gain` n-by-m-by-T (zero columns for missing channels, the
weight they actually received). An empty `Z` (0-by-m) returns empty outputs
and `FinalState` equal to the initial state.

## Validation and errors

| Check | Identifier |
| --- | --- |
| Shapes: `F` square n-by-n with n = `numel(x0)`, `H` m-by-n, `Q` and `P0` n-by-n, `R` m-by-m, `size(Z,2) = m` | `patworks:monitoring:KalmanDimensions` |
| `Q`, `R`, `P0` symmetric and positive semidefinite within `Tolerance` (relative to the largest entry or eigenvalue) | `patworks:monitoring:KalmanCovariance` |
| `Z` contains `Inf` (NaN means missing) | `patworks:monitoring:KalmanObservations` |
| Innovation covariance of the observed channels not positive definite (Cholesky fails) or singular to working precision (`rcond < eps`) | `patworks:monitoring:KalmanSingularInnovation` |
| A prior covariance overflows to a non-finite value | `patworks:monitoring:KalmanNonFinite` |

Real, finite numeric matrices are enforced in the `arguments` block.

## Assumptions and limits (documented in the help)

- Fixed sampling interval: one row of `Z` per step of `F`. Irregular timing
  is not supported; resample to a fixed grid or wait for a time-aware model.
- Constant `F`, `H`, `Q`, `R`; no control input.
- An observation belongs to the step of its row. Delayed assays must be
  placed on the row of the time they represent, which requires a smoother or
  a re-run from a checkpoint, both outside this function.
- Out of scope: smoothing, parameter (Q, R) estimation, steady-state gains,
  extended or unscented filters, soft-sensor claims.

## Verification

- Hand calculation from the handover (scalar `F = H = 1`, `Q = 1`, `R = 2`).
- Constant-velocity model with two observed channels against an independent
  plain-NumPy implementation (`tests/fixtures/make_kalman_fixture.py`, using
  the standard `(I - KH)P` update and explicit `inv`, so the formulas differ
  from the code under test but agree in exact arithmetic).
- Partially missing rows against the same NumPy reference, no future-data
  dependence (bitwise), checkpoint/restart equals batch (bitwise), a long run
  stays symmetric positive semidefinite, and every error identifier.

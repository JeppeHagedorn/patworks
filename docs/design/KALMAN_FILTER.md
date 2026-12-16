# Design note: a basic discrete linear Kalman filter

Status: implemented as `patworks.monitoring.kalmanFilter` (written before the
code; kept as the record of the decisions). Irregular sampling (section
"Irregular sampling" below) was added later, again designed here first, with
`patworks.monitoring.kalmanModel` for the common continuous-time models. Scope follows the handover section
"A basic linear Kalman filter": a bounded numerical tool with supplied model
matrices. A process-specific model or a hybrid soft sensor needs its own
evidence and is not part of this work.

## Model and conventions

For steps `k = 1..T` with a fixed sampling interval:

    x(k) = F x(k-1) + w(k),   w(k) ~ N(0, Q)
    z(k) = H x(k)   + v(k),   v(k) ~ N(0, R)

with `w` and `v` independent of each other, of the past and of the initial
state. `F` (n-by-n), `H` (m-by-n), `Q` (n-by-n) and `R` (m-by-m) are constant
(for irregular intervals `F` and `Q` become functions of the interval; see
"Irregular sampling").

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

- Without `Times`: fixed sampling interval, one row of `Z` per step of `F`.
  With `Times`: irregular intervals through `F(dt)` and `Q(dt)` (below).
- Constant `H` and `R`; no control input.
- An observation belongs to the step of its row (and, with `Times`, to the
  time of its row). Delayed or out-of-sequence assays are out of scope: a
  measurement must be placed at the time it represents, not the time it
  became available, which for a late assay requires a re-run from an
  earlier checkpoint (or a smoother), both outside this function.
- Out of scope: smoothing, parameter (Q, R) estimation, steady-state gains,
  extended or unscented filters, soft-sensor claims.

## Irregular sampling

The handover asks for time-aware model matrices for irregular intervals, or
a rejection of unsupported timing. Both are provided.

**Interface.** Two name-value options and function handles for `F` and `Q`:

    r = kalmanFilter(Z, F, H, Q, R, x0, P0, Times=t, InitialTime=t0)

- `Times`: one time per row of `Z` (a vector of T values): numbers in
  seconds, `duration` or `datetime`. Strictly increasing and finite.
- `InitialTime`: the time of `x0` and `P0`, on the clock of `Times` (number,
  duration, or datetime with or without a time zone like `Times`). Required
  with `Times`, and only allowed with it.
- `F` and `Q` may each be a numeric matrix (as before) or a function handle
  of the interval, `F = @(dt) ...`, `Q = @(dt) ...`. Step k evaluates each
  handle once with `dt(k) = t(k) - t(k-1)` in seconds (a double scalar),
  `dt(1) = t(1) - InitialTime`. `H` and `R` stay constant matrices (an
  observation model does not depend on the interval).

The two go together: a handle needs `Times` (there is no interval without
them), and `Times` needs at least one handle (constant matrices would apply
the same step to every interval, the silent error the handover warns
about). Both mismatches are errors (`KalmanTimes`). With constant matrices
and no `Times` the code path and every number are exactly as before.

Both options have no default (`isfield` tells whether they were given), so
an explicit empty `Times` for an empty `Z` is distinguishable from "not
given".

**Intervals.** `dt = diff([t0; t])` on the given clock (numbers in double;
a duration or datetime difference converted with `seconds`). So `dt(k)` is
`t(k) - t(k-1)` itself, not a difference of elapsed times, and a split run
computes the same intervals as one run. A datetime difference is in
absolute time (time zones and daylight saving change handled by MATLAB).

**Handle outputs** are checked every step: numeric or logical, real, finite
and n-by-n (`KalmanModel`, naming the step and `dt`); `Q(dt)` then goes
through the same symmetry and positive-semidefinite check and
symmetrisation as a constant `Q` (`KalmanCovariance`). A constant `Q` is
checked once, as before.

**Restart.** With `Times`, `FinalState` also has `Time`: the last time
(`InitialTime` when `Z` is empty), on the clock of `Times`. Passing
`InitialTime=FinalState.Time` with the remaining rows and times repeats the
batch arithmetic exactly (the first interval of the continuation is the
same subtraction), so a split run equals one run bitwise. Without `Times`
`FinalState` keeps its two fields.

**Common models: `patworks.monitoring.kalmanModel`.** Deriving `Q(dt)` from
a continuous-time model is where users go wrong, so a small public function
returns the handles of the two standard models:

    [F, Q] = patworks.monitoring.kalmanModel("randomWalk", q)
        F(dt) = 1,               Q(dt) = q*dt
    [F, Q] = patworks.monitoring.kalmanModel("constantVelocity", q)
        F(dt) = [1 dt; 0 1],     Q(dt) = q*[dt^3/3 dt^2/2; dt^2/2 dt]

`q` is the spectral density of the continuous white noise: the variance
the level gains per second (random walk), or of the white acceleration
(constant velocity, the "continuous white noise acceleration" model of
Bar-Shalom, Li and Kirubarajan 2001, section 6.2.2). Both are the exact
discretisation `Q(dt) = integral_0^dt F(s) G q G' F(s)' ds`, so they compose:
`Q(a+b) = F(b) Q(a) F(b)' + Q(b)`, and a step over a gap equals the steps
over its pieces.

Why a separate function returning `[F, Q]` rather than a model option of
`kalmanFilter` (for example `Model="randomWalk"`): the filter keeps one
model interface (matrices or handles), the helper's output can be inspected
and plotted before use, `H`, `R`, `x0` and `P0` stay explicit (their size
follows from the model the user picked), and any other model is the same
two handles written by hand. A name and one intensity are the only inputs,
so the function needs no options.

**Errors (new).**

| Check | Identifier |
| --- | --- |
| `Times` not a numeric, duration or datetime vector with one value per row of `Z`, a non-finite time, `InitialTime` on another clock, a handle without `Times`, `Times` with constant `F` and `Q` | `patworks:monitoring:KalmanTimes` |
| `Times` not strictly increasing, or `Times(1)` not after `InitialTime` | `patworks:monitoring:KalmanTimeOrder` |
| `InitialTime` missing with `Times`, given without `Times`, or not a single value | `patworks:monitoring:KalmanInitialTime` |
| `F` or `Q` neither a numeric matrix nor a function handle; a handle returning a non-numeric, complex, non-finite or wrongly sized value | `patworks:monitoring:KalmanModel` |
| `Q(dt)` not symmetric positive semidefinite within `Tolerance` | `patworks:monitoring:KalmanCovariance` |

A numeric `F` or `Q` is still checked with `mustBeReal` and `mustBeFinite`
(the same identifiers as the former `arguments` validation).

## Verification

- Hand calculation from the handover (scalar `F = H = 1`, `Q = 1`, `R = 2`).
- Constant-velocity model with two observed channels against an independent
  plain-NumPy implementation (`tests/fixtures/make_kalman_fixture.py`, using
  the standard `(I - KH)P` update and explicit `inv`, so the formulas differ
  from the code under test but agree in exact arithmetic).
- Partially missing rows against the same NumPy reference, no future-data
  dependence (bitwise), checkpoint/restart equals batch (bitwise), a long run
  stays symmetric positive semidefinite, and every error identifier.
- Irregular sampling: a random-walk and a constant-velocity model on
  irregular times (dyadic seconds, so numbers, durations and datetimes are
  exact) against a step-by-step NumPy recursion that builds `F(dt)` and
  `Q(dt)` itself (`tests/fixtures/make_kalman_irregular_fixture.py`, pinned
  to 1e-12 relative); equally spaced `Times` with handles equal the
  constant-matrix run bitwise; the constant-velocity `Q(dt)` against its
  closed form and the composition rule; duration and datetime `Times` equal
  numeric seconds; restart with `FinalState.Time` equals one run bitwise;
  and every new error identifier.

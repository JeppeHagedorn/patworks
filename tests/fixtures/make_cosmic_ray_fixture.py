"""Reference data for CosmicRayRemovalTest (cosmic_ray_reference.json).

Two parts, both written to the JSON so the MATLAB test reads the same
numbers:

1. Synthetic Raman acquisitions (counts). A clean mean spectrum on 500
   channels: a slow background plus Lorentzian bands, one of them narrow
   (FWHM 2.5 channels at channel 420). Acquisitions are Poisson draws of
   gain * mean (Gain = 1 count per electron, no read noise), with a fixed
   seed. Spikes are injected by the MATLAB test itself, so the clean draws
   are stored. Also stored: a transient band (only ever added to one
   acquisition), a broad feature (a global mismatch) and a pair clipped at
   4200 counts (saturation).

2. An independent search for the owner's UBS scale (the method
   Method="ubs" of patworks.preprocessing.removeCosmicRays reproduces). For
   target A and donor B (both original spectra, p channels) the objective is

       f(c) = sum((A - c B)^2) + P * [npos(c) < 0.45 p  or  npos(c) > 0.55 p]

   on 0 <= c <= 1, where npos(c) counts strictly positive residuals and P is
   the squared residual norm of lsqnonneg(A', B'): the nonnegative x
   minimising ||A' x - B'||, P = ||B - x A||^2. f is a quadratic plus a
   penalty that is constant between the breakpoints A_i / B_i, so the
   minimum is at the bounds, the clipped quadratic minimum, a breakpoint, or
   just beside a breakpoint (the open side of a jump). The candidates are
   these points, the sides at a distance of 1e-9; ties go to the largest c
   (the legacy optimiser started at c = 1). Here npos is counted from the
   sorted breakpoints, not from the residual vector the MATLAB code uses,
   and a dense grid confirms that no grid point is better.

   Then m = min(A, c B), upper = c B + 3.5 sqrt(m + SigNu), flag = A > upper
   and the corrected target takes c B on the flagged channels. Both
   directions start from the original spectra.

Needs numpy. Run from the repository root:
    python3 tests/fixtures/make_cosmic_ray_fixture.py
"""
import json
from pathlib import Path

import numpy as np

P = 500
CHANNEL = np.arange(1, P + 1, dtype=float)
SIDE = 1e-9


def lorentzian(centre, fwhm, height):
    return height / (1.0 + (2.0 * (CHANNEL - centre) / fwhm) ** 2)


def clean_mean():
    background = 800.0 + 400.0 * np.exp(-((CHANNEL - 250.0) / 300.0) ** 2)
    return (background + lorentzian(80, 8, 3000) + lorentzian(160, 12, 1500)
            + lorentzian(300, 6, 4000) + lorentzian(420, 2.5, 2500))


def draws(seed, gains, mean):
    rng = np.random.default_rng(seed)
    return np.vstack([rng.poisson(g * mean) for g in gains]).astype(float)


def spiky_pair(pair):
    """The spikes CosmicRayRemovalTest injects (1-based channels in comments)."""
    A, B = pair[0].copy(), pair[1].copy()
    A[119] += 4000                      # channel 120
    A[339:342] += [1500, 6000, 900]     # channels 340-342
    B[199] += 3000                      # channel 200
    B[0] += 3000                        # channel 1 (edge)
    B[499] += 2500                      # channel 500 (edge)
    return A, B


def nonnegative_residual_norm(A, B):
    """Squared residual norm of lsqnonneg(A', B') for one column."""
    aa = float(np.dot(A, A))
    x = max(0.0, float(np.dot(A, B)) / aa) if aa > 0 else 0.0
    residual = B - x * A
    return float(np.dot(residual, residual))


def positive_count(A, B, c):
    """Number of strictly positive A_i - c B_i, from the breakpoints."""
    zero = B == 0
    count = int(np.sum(zero & (A > 0)))
    t_pos = np.sort(A[B > 0] / B[B > 0])
    t_neg = np.sort(A[B < 0] / B[B < 0])
    # B_i > 0: positive iff c < t_i; B_i < 0: positive iff c > t_i.
    count += t_pos.size - int(np.searchsorted(t_pos, c, side="right"))
    count += int(np.searchsorted(t_neg, c, side="left"))
    return count


def objective(A, B, c, penalty):
    p = A.size
    quadratic = float(np.dot(A, A)) - 2.0 * c * float(np.dot(A, B)) + c * c * float(np.dot(B, B))
    n = positive_count(A, B, c)
    return quadratic + (penalty if (n < 0.45 * p or n > 0.55 * p) else 0.0)


def ubs_scale(A, B):
    penalty = nonnegative_residual_norm(A, B)
    candidates = {0.0, 1.0}
    bb = float(np.dot(B, B))
    if bb > 0:
        candidates.add(min(max(float(np.dot(A, B)) / bb, 0.0), 1.0))
    nonzero = B != 0
    breaks = A[nonzero] / B[nonzero]
    for t in breaks[(breaks >= 0) & (breaks <= 1)]:
        t = float(t)
        candidates.update({t, min(max(t - SIDE, 0.0), 1.0), min(max(t + SIDE, 0.0), 1.0)})
    ordered = sorted(candidates, reverse=True)
    values = [objective(A, B, c, penalty) for c in ordered]
    best = int(np.argmin(values))
    # Dense grid: nothing on it may beat the candidate (up to round-off).
    grid = np.linspace(0.0, 1.0, 20001)
    grid_best = min(objective(A, B, float(c), penalty) for c in grid)
    assert values[best] <= grid_best + 1e-9 * max(1.0, abs(grid_best)), (values[best], grid_best)
    return ordered[best], values[best], penalty


def ubs_direction(A, B, signu):
    c, value, penalty = ubs_scale(A, B)
    cb = c * B
    argument = np.minimum(A, cb) + signu
    assert np.all(argument >= 0)
    upper = cb + 3.5 * np.sqrt(argument)
    flag = A > upper
    corrected = np.where(flag, cb, A)
    return c, value, penalty, upper, flag, corrected


def ubs_case(name, A, B, signu, note):
    cA, fA, pA, upperA, flagA, corA = ubs_direction(A, B, signu)
    cB, fB, pB, upperB, flagB, corB = ubs_direction(B, A, signu)
    return {
        "name": name, "note": note, "A": A.tolist(), "B": B.tolist(), "SigNu": signu,
        "ScaleA": cA, "ScaleB": cB, "ObjectiveA": fA, "ObjectiveB": fB,
        "PenaltyA": pA, "PenaltyB": pB,
        "LimitA": upperA.tolist(), "LimitB": upperB.tolist(),
        "FlagA": flagA.astype(int).tolist(), "FlagB": flagB.astype(int).tolist(),
        "CorrectedA": corA.tolist(), "CorrectedB": corB.tolist(),
    }


def main():
    mean = clean_mean()
    pair = draws(20261216, [1.0, 0.97], mean)
    replicates = draws(20261217, [1.0, 0.97, 1.02], mean)
    clipped = np.minimum(draws(99, [1.0, 0.8], mean), 4200.0)
    transient = np.round(lorentzian(250, 7, 600))
    broad = np.round(600.0 * np.exp(-((CHANNEL - 350.0) / 60.0) ** 2))

    A, B = spiky_pair(pair)
    ramp = 0.1 * np.arange(1, 11, dtype=float)
    penalty_t = np.array([0.1, 0.2, 0.3, 0.35, 0.4, 0.45, 0.5, 0.9, 0.95, 1.0])
    cases = [
        ubs_case("raman_spikes", A, B, 25.0,
                 "Fixture pair with the test's injected spikes; SigNu = 25."),
        ubs_case("gain_counterexample", np.full(50, 10500.0), np.full(50, 10000.0), 25.0,
                 "Handover counterexample: a clean 5 % gain change flags every channel of the brighter target."),
        ubs_case("penalty_jump", 10.0 * penalty_t, np.full(10, 10.0), 0.0,
                 "The unpenalised quadratic minimum (0.515) has 3 positive residuals; the best c is just below the breakpoint 0.45."),
        ubs_case("zero_donor_channels", 100.0 + 10.0 * ramp, np.where(ramp > 0.5, 100.0, 0.0), 4.0,
                 "Half of the donor is zero: no breakpoint there; those residuals stay positive for every c."),
    ]
    reference = {
        "_comment": "Generated by tests/fixtures/make_cosmic_ray_fixture.py (NumPy). Counts; channels 1..500.",
        "Mean": mean.tolist(),
        "PairGains": [1.0, 0.97],
        "Pair": pair.tolist(),
        "ReplicateGains": [1.0, 0.97, 1.02],
        "Replicates": replicates.tolist(),
        "ClipLevel": 4200.0,
        "ClipGains": [1.0, 0.8],
        "Clipped": clipped.tolist(),
        "Transient": transient.tolist(),
        "Broad": broad.tolist(),
        "UBS": cases,
    }
    path = Path(__file__).with_name("cosmic_ray_reference.json")
    path.write_text(json.dumps(reference, indent=0) + "\n", encoding="utf-8")
    for case in cases:
        print(case["name"], case["ScaleA"], case["ScaleB"], sum(case["FlagA"]), sum(case["FlagB"]))


if __name__ == "__main__":
    main()

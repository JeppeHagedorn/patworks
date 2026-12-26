"""Reference data for DetectorNoiseTest (detector_noise_reference.json).

Simulates a Raman detector that exports counts (ADU), and estimates its noise
with an independent NumPy implementation of the two methods of
patworks.preprocessing.estimateDetectorNoise (design:
docs/design/COSMIC_RAY_REMOVAL.md, section 8). Python 3 and NumPy only.

Detector (one channel = one pixel column, P channels):
    counts = round(BIAS + fixed_pattern_j + GAIN * Poisson(electrons) + N(0, READ_SD^2))
with GAIN = 2.5 counts per photoelectron, READ_SD = 4 counts, a dark current
of DARK_E = 4 electrons per acquisition and fixed-pattern offsets N(0, 20^2)
per channel. Rounding to integers adds the quantization variance 1/12. The
signal-independent variance of one acquisition is therefore

    READ_VARIANCE = GAIN^2 * DARK_E + READ_SD^2 + 1/12 = 41.0833... counts^2.

1. Darks: K_DARK = 6 repeated dark acquisitions with four cosmic-ray hits
   injected. Estimator: per-channel unbiased variance s2_j across repeats
   (nu = K - 1), robust start median(s2) * nu / m_nu with m_nu the chi-square
   median, a value is a hit when it exceeds the median of the other repeats
   of its channel by Threshold * sqrt(sigma0^2 (1 + f)), f the variance of a
   median of K - 1 values relative to one (1, 1/2, pi/(2(K-1))). ReadVariance
   is the mean of s2 over channels without hits. Expected sampling SD of the
   estimate: sqrt(sum_j var(s2_j)) / N, var(s2_j) = v^2 (2/nu + kappa/K),
   kappa = GAIN^4 DARK_E / v^2 the excess kurtosis of the Poisson part.

2. Photon transfer: a Raman spectrum (electrons) at three laser powers (1,
   0.25 and 0.02; the lowest puts levels near the read-noise floor so the
   intercept is determined), four acquisitions each, the dark of the same detector, cosmic rays
   in two acquisitions. Stored raw (integers) with the true mean dark
   (BIAS + fixed pattern + GAIN * DARK_E) that the test subtracts. Per group
   and channel: mean level L and unbiased variance v (nu = 3). Fit
   E[v] = R + G L (gamma GLM, identity link) by IRLS with weights
   nu / (2 mu^2), points excluded when the chi-square upper tail
   P(chi2_nu >= nu v / mu) < alpha = P(Z > 5); start from the medians of
   level bins. Expected SEs: the Fisher information at the true parameters,
   sum nu x x' / (2 mu^2) over the used points. Also: the fit with R fixed at
   the darks estimate, and the quadratic (curvature) fit.

   Scale check: per acquisition the weighted relative scale a_i of its
   deviation from the group mean (weights L/mu over the used channels);
   S * sum a_i^2 is chi-square(m - 1) per group under the linear model.

3. Flicker: as 2, but every acquisition's photo signal is multiplied by
   (1 + e), e ~ N(0, 0.05^2) per acquisition (source flicker). The variance
   then grows with L^2: the curvature z-score must exceed 3 and the scale
   check p-value must be tiny. (The curvature test has little power for
   smaller flicker: the linear term absorbs much of the L^2 term and the
   gain is biased high; with 2 % flicker it gave z = 2.0 while the scale
   check gave p = 1.6e-82.)

4. Level noise: the levels are group means and carry noise, which biases R
   high and G low when few acquisitions are averaged. For a level with
   variance mu/m and covariance k3/m with the variance estimate (k3 the third
   cumulant of one acquisition) the first-order bias of the estimating
   equation sum w (v - mu) d = 0, d = [1; L], is
       inv(sum w d d') sum (w/m) (k3 - G mu) (d' - 2 G/mu d).
   With k3 = G^2 L (Poisson photoelectrons, all other noise symmetric) it is
   an upper bound; Poisson dark electrons add G^3 DARK_E to k3 and shrink the
   bias by the factor 1 - share, share = G^2 DARK_E / R. Two studies with
   three acquisitions at powers 1, 0.3 and 0.02 of one broad band, gain 2.5,
   read SD 4, not rounded to integers (stored to 0.01 counts, the mean dark
   subtracted): "NoDark" (2000 channels, no dark current, R = 16) and "Dark"
   (400 channels, 4 dark electrons, R = 41). The truth is Monte Carlo: the
   mean error of the fit over 1000 and 4000 simulated studies of each design.

5. Few acquisitions: the detector of 1 and 2 (integer counts, 800 channels,
   no fixed pattern, the mean dark 510 subtracted) with two acquisitions per
   group. The unweighted start line then often has a negative intercept. In
   the released fit of 1.2.0 (rule "clamp") the variance at low levels was
   clamped to a tiny value, and a point with zero variance there took over
   the fit: gain 0, or no fit. Now (a) points with a fitted variance that is
   not positive are left out of the iteration (rule "exclude"), and (b) when
   that fit fails and the start intercept is negative, the fit restarts once
   from the line through the origin (rule "restart"). "Collapse" is the first
   simulated study where the 1.2.0 fit returns gain 0 as converged and (a)
   fits; "Restart" the first where (a) alone fails and (b) fits.

Run from the repository root (about one minute, most of it Monte Carlo):
    python3 tests/fixtures/make_detector_noise_fixture.py
"""
import json
import math
from pathlib import Path

import numpy as np

P = 800
GAIN = 2.5
READ_SD = 4.0
DARK_E = 4.0
BIAS = 500.0
K_DARK = 6
THRESHOLD = 5.0
CHANNEL = np.arange(1, P + 1, dtype=float)
READ_VARIANCE = GAIN ** 2 * DARK_E + READ_SD ** 2 + 1.0 / 12.0


# ---------------------------------------------------------------------------
# Special functions (no SciPy): regularized upper incomplete gamma for
# a = nu/2, nu a positive integer, and the chi-square median.
# ---------------------------------------------------------------------------

def gamma_upper(a, x):
    """Q(a, x) = Gamma(a, x) / Gamma(a) for a in {1/2, 1, 3/2, ...}, x >= 0."""
    if x <= 0:
        return 1.0
    n = int(round(a))
    if abs(a - n) < 1e-12:
        total, term = 0.0, 1.0
        for i in range(n):
            total += term
            term *= x / (i + 1)
        return math.exp(-x) * total
    q = math.erfc(math.sqrt(x))
    b = 0.5
    while b < a - 1e-12:
        q += math.exp(b * math.log(x) - x - math.lgamma(b + 1.0))
        b += 1.0
    return q


def gamma_upper_points(nu, x):
    """gamma_upper(nu/2, x) for vectors of points; closed form for nu = 2."""
    if np.all(nu == 2.0):
        return np.exp(-np.maximum(x, 0.0))
    return np.array([gamma_upper(a, b) for a, b in zip(nu / 2.0, x)])


def chi2_median(nu):
    lo, hi = 0.0, 10.0 * nu + 10.0
    for _ in range(200):
        mid = 0.5 * (lo + hi)
        if gamma_upper(nu / 2.0, mid / 2.0) > 0.5:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


def median_factor(m):
    if m <= 1:
        return 1.0
    if m == 2:
        return 0.5
    return math.pi / (2.0 * m)


# ---------------------------------------------------------------------------
# Estimators (independent of the MATLAB code)
# ---------------------------------------------------------------------------

def darks_estimate(D, threshold=THRESHOLD):
    k, p = D.shape
    nu = k - 1
    s2 = D.var(axis=0, ddof=1)
    constant = nu / chi2_median(nu)
    sigma0 = constant * float(np.median(s2))
    sd = math.sqrt(sigma0 * (1.0 + median_factor(k - 1)))
    hits = np.zeros_like(D, dtype=bool)
    for i in range(k):
        others = np.delete(D, i, axis=0)
        excess = D[i] - np.median(others, axis=0)
        if sd > 0:
            hits[i] = excess > threshold * sd
    used = ~hits.any(axis=0)
    n = int(used.sum())
    rv = float(s2[used].mean())
    se = float(s2[used].std(ddof=1) / math.sqrt(n))
    nominal = rv * math.sqrt(2.0 / (nu * n))
    keep = ~hits
    mean_dark = (D * keep).sum(axis=0) / keep.sum(axis=0)
    return {
        "ReadVariance": rv, "ReadVarianceSE": se, "NominalSE": nominal,
        "MedianReadVariance": constant * float(np.median(s2[used])),
        "ConsistencyConstant": constant, "StartVariance": sigma0,
        "DegreesOfFreedom": nu * n, "NumUsed": n,
        "Dispersion": float(s2[used].var(ddof=1) / (2.0 * rv ** 2 / nu)),
        "Used": used, "Hits": hits, "ChannelVariance": s2, "MeanDark": mean_dark,
    }


def group_points(Y, groups):
    levels, variances, dofs = [], [], []
    for g in sorted(set(groups)):
        rows = [i for i, h in enumerate(groups) if h == g]
        G = Y[rows]
        levels.append(G.mean(axis=0))
        variances.append(G.var(axis=0, ddof=1))
        dofs.append(np.full(Y.shape[1], len(rows) - 1.0))
    return np.concatenate(levels), np.concatenate(variances), np.concatenate(dofs)


class FitFailure(Exception):
    """Too few points or levels remain (patworks:preprocessing:DetectorNoiseLevels)."""


def transfer_fit(L, v, nu, usable, degree, fixed_r, threshold=THRESHOLD, rule="restart"):
    """IRLS fit of E[v] = R + G L (+ Q L^2); R fixed when fixed_r is not None.

    rule: "clamp" (the fit of 1.2.0), "exclude" (points with a fitted variance
    that is not positive are left out of the iteration) or "restart" (exclude,
    and one restart through the origin after a start with negative intercept).
    """
    alpha = 0.5 * math.erfc(threshold / math.sqrt(2.0))
    s = float(np.max(np.abs(L[usable])))
    t = L / s
    columns = [] if fixed_r is not None else [np.ones_like(t)]
    columns += [t ** d for d in range(1, degree + 1)]
    X = np.column_stack(columns)
    offset = 0.0 if fixed_r is None else fixed_r
    y = v - offset
    median_of = {n: chi2_median(int(n)) for n in np.unique(nu)}
    medians = np.array([median_of[n] for n in nu])
    u = v * nu / medians
    # Start: medians of contiguous level bins, unweighted line.
    index = np.flatnonzero(usable)
    order = index[np.argsort(L[index], kind="stable")]
    n = order.size
    bins = min(20, max(2, n // 10))
    lb, ub = [], []
    for b in range(bins):
        chunk = order[(b * n) // bins:((b + 1) * n) // bins]
        lb.append(float(np.median(L[chunk])))
        ub.append(float(np.median(u[chunk])))
    tb = np.array(lb) / s
    start_cols = [] if fixed_r is not None else [np.ones_like(tb)]
    start_cols.append(tb)
    beta_lin = np.linalg.lstsq(np.column_stack(start_cols), np.array(ub) - offset, rcond=None)[0]
    beta = np.concatenate([beta_lin, np.zeros(X.shape[1] - beta_lin.size)])
    tiny = max(1e-9 * float(np.median(u[usable])), np.finfo(float).tiny)
    restarted = False
    try:
        beta, include, iteration, converged = reweighted(
            X, y, v, nu, usable, offset, beta, tiny, alpha, rule != "clamp")
    except FitFailure:
        if rule != "restart" or fixed_r is not None or beta_lin[0] >= 0:
            raise
        restarted = True
        beta = np.zeros(X.shape[1])
        beta[1] = float(tb @ np.array(ub)) / float(tb @ tb)
        beta, include, iteration, converged = reweighted(
            X, y, v, nu, usable, offset, beta, tiny, alpha, True)
    mu = np.maximum(X @ beta + offset, tiny)
    w = nu / (2.0 * mu ** 2)
    A = np.sqrt(w[include])[:, None] * X[include]
    r = y[include] - X[include] @ beta
    dof = int(include.sum()) - X.shape[1]
    phi = float(np.sum(w[include] * r ** 2) / dof)
    cov = phi * np.linalg.inv(A.T @ A)
    se = np.sqrt(np.diag(cov))
    powers = ([0] if fixed_r is None else []) + list(range(1, degree + 1))
    natural = beta / np.array([s ** d for d in powers])
    natural_se = se / np.array([s ** d for d in powers])
    return {"beta": natural, "se": natural_se, "include": include, "mu": mu,
            "phi": phi, "iterations": iteration, "converged": converged, "powers": powers,
            "restarted": restarted}


def reweighted(X, y, v, nu, usable, offset, beta, tiny, alpha, exclude):
    """The iteration of transfer_fit from the start beta; FitFailure when it cannot go on."""
    include = None
    converged = False
    for iteration in range(1, 201):
        fitted = X @ beta + offset
        mu = np.maximum(fitted, tiny)
        tail = gamma_upper_points(nu, nu * v / (2.0 * mu))
        new_include = usable & (tail >= alpha)
        if exclude:
            new_include &= fitted > tiny
        w = nu / (2.0 * mu ** 2)
        sw = np.sqrt(w[new_include])
        A = sw[:, None] * X[new_include]
        if new_include.sum() <= X.shape[1] or np.linalg.cond(A.T @ A, 1) > 1e12:
            raise FitFailure
        beta_new = np.linalg.lstsq(A, sw * y[new_include], rcond=None)[0]
        done = (include is not None and np.array_equal(include, new_include)
                and np.max(np.abs(beta_new - beta)) <= 1e-12 * max(1.0, np.max(np.abs(beta))))
        include = new_include
        beta = beta_new
        if done:
            converged = True
            break
    return beta, include, iteration, converged


def level_noise_bound(L, nu, fit, fixed_r=None):
    """First-order bias of the linear fit from the noise of the levels, k3 = G^2 L.

    In natural units, by the general expansion (docstring, item 4).
    """
    gain = fit["beta"][-1]
    intercept = fit["beta"][0] if fixed_r is None else fixed_r
    inc = fit["include"]
    level, dof = L[inc], nu[inc]
    mu = intercept + gain * level
    w = dof / (2.0 * mu ** 2)
    k3 = gain ** 2 * np.maximum(level, 0.0)
    if fixed_r is None:
        d = np.vstack([np.ones_like(level), level])
        slope = np.vstack([np.zeros_like(level), np.ones_like(level)])
    else:
        d = level[None, :]
        slope = np.ones_like(d)
    score = (w / (dof + 1.0)) * (k3 - gain * mu) * (slope - 2.0 * gain / mu * d)
    return np.linalg.solve((w * d) @ d.T, score.sum(axis=1))


def transfer_estimate(Y, groups, fixed_r=None):
    L, v, nu = group_points(Y, groups)
    usable = np.ones_like(L, dtype=bool)
    lin = transfer_fit(L, v, nu, usable, 1, fixed_r)
    quad = transfer_fit(L, v, nu, usable, 2, fixed_r)
    if fixed_r is None:
        r, g = lin["beta"]
        r_se, g_se = lin["se"]
    else:
        r, r_se = fixed_r, 0.0
        g, g_se = lin["beta"][0], lin["se"][0]
    q, q_se = quad["beta"][-1], quad["se"][-1]
    bound = level_noise_bound(L, nu, lin, fixed_r)
    t_stat, t_dof, t_p, scales = scale_check(Y, groups, lin["include"], lin["mu"])
    return {"ScaleStatistic": t_stat, "ScaleDegreesOfFreedom": t_dof, "ScalePValue": t_p,
            "Scales": scales.tolist(),"Gain": float(g), "GainSE": float(g_se), "ReadVariance": float(r),
            "ReadVarianceSE": float(r_se), "Dispersion": lin["phi"],
            "NumUsed": int(lin["include"].sum()), "Used": lin["include"],
            "Iterations": lin["iterations"], "Converged": lin["converged"],
            "Quadratic": float(q), "QuadraticSE": float(q_se),
            "CurvatureZ": float(q / q_se), "Levels": L, "Variances": v, "Fitted": lin["mu"],
            "LevelNoiseBiasBound": bound.tolist(), "Restarted": lin["restarted"]}


def scale_check(Y, groups, used, mu):
    """Per-acquisition relative scale against its group mean; chi-square test.

    For group g with m rows and used channels j: a_i = sum_j (L_j/mu_j)
    (x_ij - L_j) / S, S = sum_j L_j^2 / mu_j. Under the linear noise model
    S * sum_i a_i^2 is chi-square with m - 1 degrees of freedom (the a_i are
    deviations of m independent weighted sums with variance 1/S from their
    mean); the statistics of the groups add.
    """
    p = Y.shape[1]
    total, dof = 0.0, 0
    scales = np.full(Y.shape[0], np.nan)
    for gi, g in enumerate(sorted(set(groups))):
        rows = [i for i, h in enumerate(groups) if h == g]
        include = used[gi * p:(gi + 1) * p]
        G = Y[rows][:, include]
        L = G.mean(axis=0)
        mug = mu[gi * p:(gi + 1) * p][include]
        S = float(np.sum(L ** 2 / mug))
        a = ((G - L) @ (L / mug)) / S
        scales[rows] = a
        total += S * float(np.sum(a ** 2))
        dof += len(rows) - 1
    return total, dof, gamma_upper(dof / 2.0, total / 2.0), scales


def fisher_se(L, nu, include, gain, r, fixed):
    mu = gain * L + r
    w = nu / (2.0 * mu ** 2)
    if fixed:
        info = np.array([[np.sum(w[include] * L[include] ** 2)]])
    else:
        X = np.column_stack([np.ones_like(L), L])[include]
        info = (w[include][:, None] * X).T @ X
    return np.sqrt(np.diag(np.linalg.inv(info)))


# ---------------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------------

def lorentzian(centre, fwhm, height):
    return height / (1.0 + (2.0 * (CHANNEL - centre) / fwhm) ** 2)


def raman_electrons():
    background = 400.0 + 1200.0 * np.exp(-((CHANNEL - 300.0) / 350.0) ** 2)
    return (background + lorentzian(120, 10, 6000) + lorentzian(260, 14, 3000)
            + lorentzian(420, 6, 9000) + lorentzian(610, 20, 2000) + lorentzian(700, 4, 4500))


def acquire(rng, electrons, pattern):
    return np.round(BIAS + pattern + GAIN * rng.poisson(electrons + DARK_E)
                    + rng.normal(0.0, READ_SD, electrons.shape))


def band_electrons(p):
    """One broad band on a background of 100 electrons, 8000 at its centre."""
    channel = np.arange(1, p + 1, dtype=float)
    return 100.0 + 8000.0 / (1.0 + ((channel - p / 2.0) / (5.0 * p / 400.0)) ** 2)


def level_noise_study(rng, p, dark_e):
    """Three acquisitions at each of three powers, the mean dark subtracted."""
    powers = np.repeat([1.0, 0.3, 0.02], 3)
    electrons = powers[:, None] * band_electrons(p)
    counts = (GAIN * (rng.poisson(electrons + dark_e) - dark_e)
              + rng.normal(0.0, READ_SD, electrons.shape))
    return np.round(counts, 2), [1, 1, 1, 2, 2, 2, 3, 3, 3]


def level_noise_block(p, dark_e, seed, mc_seed, studies):
    """One study with its estimate and the mean error of the fit over many studies."""
    truth = np.array([GAIN ** 2 * dark_e + READ_SD ** 2, GAIN])
    share = GAIN ** 2 * dark_e / truth[0]
    Y, groups = level_noise_study(np.random.default_rng(seed), p, dark_e)
    n = transfer_estimate(Y, groups)
    rng = np.random.default_rng(mc_seed)
    errors = np.empty((studies, 2))
    for i in range(studies):
        L, v, nu = group_points(*level_noise_study(rng, p, dark_e))
        fit = transfer_fit(L, v, nu, np.ones_like(L, dtype=bool), 1, None)
        assert fit["converged"]
        errors[i] = fit["beta"] - truth
    mean = errors.mean(axis=0)
    mean_se = errors.std(axis=0, ddof=1) / math.sqrt(studies)
    bound = np.array(n["LevelNoiseBiasBound"])
    se = np.array([n["ReadVarianceSE"], n["GainSE"]])
    ratio = (1.0 - share) * bound / mean
    print("level noise, %d channels, %g dark electrons: R %.3f +- %.3f, G %.4f +- %.4f, bound %s,"
          " mean error %s +- %s (%d studies), (1 - share) bound / mean error %s"
          % (p, dark_e, n["ReadVariance"], se[0], n["Gain"], se[1], bound, mean, mean_se,
             studies, ratio))
    # The test allows 30 % (DetectorNoiseTest).
    assert np.all(np.abs(ratio - 1.0) <= 0.25), ratio
    assert abs(bound[0]) > 1.2 * se[0], (bound, se)
    return {"Counts": Y.tolist(), "Groups": groups, "Gain": n["Gain"], "GainSE": n["GainSE"],
            "ReadVariance": n["ReadVariance"], "ReadVarianceSE": n["ReadVarianceSE"],
            "LevelNoiseBiasBound": bound.tolist(), "TrueReadVariance": float(truth[0]),
            "DarkShotShare": share,
            "MonteCarlo": {"Studies": studies, "MeanError": mean.tolist(),
                           "MeanErrorSE": mean_se.tolist()}}


def few_acquisition_blocks(seed):
    """The first studies that defeat the 1.2.0 fit and rule (a) alone (docstring, item 5)."""
    rng = np.random.default_rng(seed)
    powers = np.repeat([1.0, 0.25, 0.02], 2)
    groups = [1, 1, 2, 2, 3, 3]
    electrons = powers[:, None] * raman_electrons()
    found = {}

    def attempt(points, degree, rule):
        try:
            return transfer_fit(*points, np.ones(points[0].size, dtype=bool), degree, None, rule=rule)
        except FitFailure:
            return None

    for study in range(1, 5001):
        Y = acquire(rng, electrons, 0.0) - (BIAS + GAIN * DARK_E)
        points = group_points(Y, groups)
        if attempt(points, 1, "exclude") is None:
            kind = "Restart"
        else:
            released = attempt(points, 1, "clamp")
            if released is None or not released["converged"] or abs(released["beta"][1]) > 1e-6:
                continue
            kind = "Collapse"
        if kind in found:
            continue
        # Both fits must succeed under the rules in use.
        if attempt(points, 1, "restart") is None or attempt(points, 2, "restart") is None:
            continue
        n = transfer_estimate(Y, groups)
        assert n["Converged"] and n["Restarted"] == (kind == "Restart")
        assert n["NumUsed"] > 0.95 * n["Used"].size, (kind, n["NumUsed"])
        assert abs(n["ReadVariance"] - READ_VARIANCE) < 3.5 * n["ReadVarianceSE"], (kind, n)
        assert abs(n["Gain"] - GAIN) < 3.5 * n["GainSE"], (kind, n)
        print("few acquisitions, %s (study %d): R %.3f +- %.3f, G %.4f +- %.4f, used %d of %d,"
              " curvature z %.2f, bound %s"
              % (kind, study, n["ReadVariance"], n["ReadVarianceSE"], n["Gain"], n["GainSE"],
                 n["NumUsed"], n["Used"].size, n["CurvatureZ"], n["LevelNoiseBiasBound"]))
        found[kind] = {"Counts": Y.astype(int).tolist(), "Groups": groups} | {
            k: n[k] for k in ["Gain", "GainSE", "ReadVariance", "ReadVarianceSE", "NumUsed",
                              "CurvatureZ", "LevelNoiseBiasBound"]}
        if len(found) == 2:
            return found
    raise AssertionError("no such study in 5000 (%s)" % list(found))


def main():
    rng = np.random.default_rng(20261216)
    pattern = rng.normal(0.0, 20.0, P)
    true_dark = BIAS + pattern + GAIN * DARK_E

    # 1. Darks with cosmic rays.
    darks = np.vstack([acquire(rng, np.zeros(P), pattern) for _ in range(K_DARK)])
    hits = [(2, [100], [1500.0]), (4, [300, 301, 302], [400.0, 2500.0, 300.0]),
            (5, [650], [120.0]), (1, [799], [60.0])]   # (1-based row, channels, heights)
    for row, channels, heights in hits:
        for c, h in zip(channels, heights):
            darks[row - 1, c - 1] += h
    nd = darks_estimate(darks)
    nu = K_DARK - 1
    v = READ_VARIANCE
    kappa = GAIN ** 4 * DARK_E / v ** 2
    dark_sd = math.sqrt(nd["NumUsed"] * v ** 2 * (2.0 / nu + kappa / K_DARK)) / nd["NumUsed"]
    assert abs(nd["ReadVariance"] - READ_VARIANCE) < 4 * dark_sd, (nd["ReadVariance"], dark_sd)
    flagged_channels = sorted({c for _, cs, _ in hits for c in cs})
    assert sorted((np.flatnonzero(~nd["Used"]) + 1).tolist()) == flagged_channels

    # 2. Photon transfer at two laser powers, cosmic rays in two acquisitions.
    e = raman_electrons()
    powers = [1.0, 0.25, 0.02]
    groups = [1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3]
    raw = np.vstack([acquire(rng, powers[g - 1] * e, pattern) for g in groups])
    raw[1, 149] += 3000.0                 # group 1, acquisition 2, channel 150
    raw[6, 499:501] += [2000.0, 800.0]    # group 2, acquisition 3, channels 500-501
    Y = raw - true_dark
    nt = transfer_estimate(Y, groups)
    nf = transfer_estimate(Y, groups, fixed_r=nd["ReadVariance"])
    L_true = np.concatenate([GAIN * p_ * e for p_ in powers])
    dofs = np.full(L_true.size, 3.0)  # four acquisitions per group
    se_free = fisher_se(L_true, dofs, nt["Used"], GAIN, READ_VARIANCE, False)
    se_fixed = fisher_se(L_true, dofs, nf["Used"], GAIN, nd["ReadVariance"], True)
    assert abs(nt["Gain"] - GAIN) < 4 * se_free[1], (nt["Gain"], se_free)
    assert abs(nt["ReadVariance"] - READ_VARIANCE) < 4 * se_free[0], (nt["ReadVariance"], se_free)
    assert abs(nf["Gain"] - GAIN) < 4 * se_fixed[0], (nf["Gain"], se_fixed)
    assert nt["CurvatureZ"] < 3.0, nt["CurvatureZ"]
    excluded = np.flatnonzero(~nt["Used"]) + 1   # 1-based point index
    assert excluded.tolist() == [150, P + 500, P + 501], excluded

    # 3. Flicker: multiplicative noise per acquisition.
    flicker_e = rng.normal(0.0, 0.05, len(groups))
    flicker_raw = np.vstack([acquire(rng, powers[g - 1] * (1.0 + f) * e, pattern)
                             for g, f in zip(groups, flicker_e)])
    nfl = transfer_estimate(flicker_raw - true_dark, groups)
    assert nfl["CurvatureZ"] > 3.0, nfl["CurvatureZ"]
    assert nfl["ScalePValue"] < 1e-6, nfl["ScalePValue"]
    assert nt["ScalePValue"] > 1e-3, nt["ScalePValue"]

    def transfer_json(n):
        return {k: n[k] for k in ["Gain", "GainSE", "ReadVariance", "ReadVarianceSE", "Dispersion",
                                   "NumUsed", "Iterations", "Quadratic", "QuadraticSE", "CurvatureZ",
                                   "ScaleStatistic", "ScaleDegreesOfFreedom", "ScalePValue", "Scales"]} | {
            "Used": n["Used"].astype(int).tolist(), "Fitted": n["Fitted"].tolist()}

    reference = {
        "_comment": "Generated by tests/fixtures/make_detector_noise_fixture.py (NumPy). Counts (ADU); channels 1..800.",
        "Truth": {"Gain": GAIN, "ReadSD": READ_SD, "DarkElectrons": DARK_E, "Bias": BIAS,
                  "ReadVariance": READ_VARIANCE, "Threshold": THRESHOLD,
                  "DarkEstimateSD": dark_sd,
                  "TransferGainSD": float(se_free[1]), "TransferReadVarianceSD": float(se_free[0]),
                  "FixedGainSD": float(se_fixed[0]),
                  "Flicker": flicker_e.tolist(), "LaserPowers": powers},
        "Darks": darks.tolist(),
        "DarkHits": [{"Row": r, "Channels": cs} for r, cs, _ in hits],
        "DarkEstimate": {k: nd[k] for k in ["ReadVariance", "ReadVarianceSE", "NominalSE",
                                            "MedianReadVariance", "ConsistencyConstant",
                                            "StartVariance", "DegreesOfFreedom", "NumUsed",
                                            "Dispersion"]} | {
            "Used": nd["Used"].astype(int).tolist(),
            "Hits": nd["Hits"].astype(int).tolist(),
            "ChannelVariance": nd["ChannelVariance"].tolist(),
            "MeanDark": nd["MeanDark"].tolist()},
        "TrueDark": true_dark.tolist(),
        "Groups": groups,
        "Raw": raw.tolist(),
        "Transfer": transfer_json(nt),
        "TransferFixed": transfer_json(nf) | {"FixedReadVariance": nd["ReadVariance"]},
        "FlickerRaw": flicker_raw.tolist(),
        "Flicker": transfer_json(nfl),
        "LevelNoise": {
            "TransferBound": nt["LevelNoiseBiasBound"],
            "TransferFixedBound": nf["LevelNoiseBiasBound"],
            "NoDark": level_noise_block(2000, 0.0, 20261227, 1, 1000),
            "Dark": level_noise_block(400, DARK_E, 20261228, 2, 4000)},
        "FewAcquisitions": few_acquisition_blocks(20261229),
    }
    path = Path(__file__).with_name("detector_noise_reference.json")
    path.write_text(json.dumps(reference, indent=0) + "\n", encoding="utf-8")
    print("darks: RV %.4f (truth %.4f, sampling SD %.4f), median %.4f, used %d, dispersion %.3f"
          % (nd["ReadVariance"], READ_VARIANCE, dark_sd, nd["MedianReadVariance"], nd["NumUsed"],
             nd["Dispersion"]))
    for name, n, se in [("transfer", nt, se_free), ("fixed", nf, se_fixed), ("flicker", nfl, None)]:
        print("%s: G %.5f +- %.5f, R %.4f +- %.4f, phi %.3f, curvature z %.2f, scale chi2 %.2f (p %.3g),"
              " used %d, iter %d, sd %s"
              % (name, n["Gain"], n["GainSE"], n["ReadVariance"], n["ReadVarianceSE"],
                 n["Dispersion"], n["CurvatureZ"], n["ScaleStatistic"], n["ScalePValue"],
                 n["NumUsed"], n["Iterations"], se))


if __name__ == "__main__":
    main()

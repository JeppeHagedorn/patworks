"""Independent reference for patworks.adaptation.LoadingSpaceStandardization.

Prints the numbers quoted as "NumPy port" in
tests/LoadingSpaceStandardizationTest.m, which that test uses as margins:

    replicatesAreAveragedAndNearbyTemperaturesFormLevels
        largest error 0.135 before and 1.8e-4 after the correction
    correctionRemovesTheTemperatureBiasOfAPLSModel
        RMSEP 0.0125 before the correction
    pipelineStepIsFittedInsideEveryFold
        RMSECV 0.0134 without the correction

and the round-off level of the cases the test compares with closed forms.

The port follows Chen, Morris and Martin (2005), Anal. Chem. 77, 1376-1384,
as restated by Chen and Martin (2007), J. Chemom. 21, 198-207, eqs 5-8:
uncentred SVD of the designed spectra averaged over the temperature levels,
loadings per level P(t_k)' = pinv(T) X(t_k), a polynomial in the scaled
temperature for every loading element, and x + x pinv(P(t)') (P(t_ref) -
P(t))' for a spectrum x measured at t. PLS1 is a deflation NIPALS. Neither
shares code with +patworks/+adaptation or +patworks/+regression. The
synthetic spectra are the model of the test file (modelSpectra, modelScores,
designedSet).

Run from anywhere (numpy only, no files written):

    python3 -B tools/reference_loading_space_standardization.py
"""

from __future__ import annotations

import numpy as np


# ---------------------------------------------------------------- algorithm
def design_cells(D, ids, temperatures, tolerance=0.0):
    """N-by-p-by-K cell means of the designed rows (samples by sorted label,
    levels ascending). Temperatures closer than TOLERANCE to their neighbour
    form one level, placed at their mean."""
    order = np.argsort(temperatures, kind="stable")
    new_level = np.concatenate([[True], np.diff(temperatures[order]) > tolerance])
    level = np.empty(len(temperatures), int)
    level[order] = np.cumsum(new_level) - 1
    K = level.max() + 1
    levels = np.array([temperatures[level == k].mean() for k in range(K)])
    _, sample = np.unique(ids, return_inverse=True)
    N = sample.max() + 1
    cells = np.zeros((N, D.shape[1], K))
    counts = np.zeros((N, K))
    for row in range(D.shape[0]):
        cells[sample[row], :, level[row]] += D[row]
        counts[sample[row], level[row]] += 1
    if (counts == 0).any():
        raise ValueError("incomplete design")
    return cells / counts[:, None, :], levels


def lss_fit(cells, levels, num_components, order):
    """Loading polynomials: p-by-A-by-(order+1), ascending powers of the
    scaled temperature z = (t - center) / half."""
    N, p, K = cells.shape
    U, s, _ = np.linalg.svd(cells.mean(axis=2), full_matrices=False)
    if num_components > int((s > max(N, p) * np.finfo(float).eps * s[0]).sum()):
        raise ValueError("too many components")
    U = U[:, :num_components]
    center = (levels[0] + levels[-1]) / 2
    half = (levels[-1] - levels[0]) / 2
    basis = ((levels - center) / half)[:, None] ** np.arange(order + 1)[None, :]
    at_levels = np.zeros((K, num_components, p))
    for k in range(K):
        at_levels[k] = (U.T @ cells[:, :, k]) / s[:num_components, None]
    fitted = np.linalg.pinv(basis) @ at_levels.reshape(K, num_components * p)
    return fitted.reshape(order + 1, num_components, p).transpose(2, 1, 0), center, half


def lss_loadings(coefficients, z):
    P = coefficients[:, :, -1].copy()
    for d in range(coefficients.shape[2] - 2, -1, -1):
        P = P * z + coefficients[:, :, d]
    return P


def lss_apply(X, temperature, coefficients, center, half, reference):
    out = X.copy()
    at_reference = lss_loadings(coefficients, (reference - center) / half)
    for t in np.unique(temperature):
        rows = temperature == t
        at_t = lss_loadings(coefficients, (t - center) / half)
        out[rows] = X[rows] + (X[rows] @ np.linalg.pinv(at_t).T) @ (at_reference - at_t).T
    return out


def pls1(X, y, num_components):
    """Deflation NIPALS; returns the regression vector and the intercept."""
    x_mean, y_mean = X.mean(axis=0), y.mean()
    E, f = X - x_mean, y - y_mean
    W, P, q = [], [], []
    for _ in range(num_components):
        w = E.T @ f
        w /= np.linalg.norm(w)
        t = E @ w
        p = E.T @ t / (t @ t)
        q_a = f @ t / (t @ t)
        E, f = E - np.outer(t, p), f - q_a * t
        W.append(w), P.append(p), q.append(q_a)
    W, P = np.array(W).T, np.array(P).T
    b = W @ np.linalg.solve(P.T @ W, np.array(q))
    return b, y_mean - x_mean @ b


def rmse(a, b):
    return float(np.sqrt(np.mean((a - b) ** 2)))


# -------------------------------------------- synthetic data of the test file
def model_spectra(S, temperature, with_mean):
    w = np.linspace(0, 1, 60)

    def g(c, s):
        return np.exp(-((w - c) / s) ** 2)

    P0 = np.stack([g(0.25, 0.10), g(0.55, 0.14), g(0.80, 0.08)])
    P1 = 0.15 * np.stack([g(0.30, 0.08) - g(0.20, 0.08), g(0.62, 0.10) - g(0.48, 0.10),
                          g(0.84, 0.06) - g(0.76, 0.06)])
    P2 = 0.05 * np.stack([g(0.25, 0.20), -g(0.55, 0.25), g(0.80, 0.15)])
    u = ((np.asarray(temperature, float) - 40) / 20)[:, None]
    X = S @ P0 + (u * S) @ P1 + (u ** 2 * S) @ P2
    if with_mean:
        X = X + (0.3 + 0.1 * w) + u * (0.04 * np.cos(3 * w)) + u ** 2 * (0.01 * w ** 2)
    return X


def model_scores(count, phase):
    i = np.arange(1, count + 1)[:, None]
    a = np.arange(1, 4)[None, :]
    return 0.6 + 0.35 * np.sin(1.3 * i * a + 0.7 * a + phase)


def designed_set(sample_count, levels, with_mean, phase):
    levels = np.asarray(levels, float)
    ids = np.repeat(np.arange(1, sample_count + 1), len(levels))
    temperature = np.tile(levels, sample_count)
    S = model_scores(sample_count, phase)
    return model_spectra(S[ids - 1], temperature, with_mean), ids, temperature


# ------------------------------------------------------- cases of the test
def jittered_levels():
    """replicatesAreAveragedAndNearbyTemperaturesFormLevels (second half)."""
    _, ids, temperature = designed_set(6, [20, 30, 45, 60], True, 1.1)
    jitter = 0.05 * np.sin(3.1 * np.arange(len(ids)))
    measured = model_spectra(model_scores(6, 1.1)[ids - 1], temperature + jitter, True)
    cells, levels = design_cells(measured, ids, temperature + jitter, tolerance=0.2)
    coefficients, center, half = lss_fit(cells, levels, 4, 2)
    scores = model_scores(12, 0.4)
    new_temperature = 20 + 40 * (0.5 + 0.5 * np.cos(1.7 * np.arange(1, 13)))
    X = model_spectra(scores, new_temperature, True)
    expected = model_spectra(scores, np.full(12, 40.0), True)
    corrected = lss_apply(X, new_temperature, coefficients, center, half, 40.0)
    return dict(levels=levels, before=float(np.abs(X - expected).max()),
                after=float(np.abs(corrected - expected).max()))


def pls_bias():
    """correctionRemovesTheTemperatureBiasOfAPLSModel."""
    D, ids, temperature = designed_set(6, [20, 30, 45, 60], False, 1.1)
    coefficients, center, half = lss_fit(*design_cells(D, ids, temperature), 3, 2)
    calibration = model_scores(15, 0)
    b, b0 = pls1(model_spectra(calibration, np.full(15, 30.0), False), calibration[:, 0], 3)
    scores = model_scores(12, 0.4)
    new_temperature = 20 + 40 * (0.5 + 0.5 * np.cos(1.7 * np.arange(1, 13)))
    X = model_spectra(scores, new_temperature, False)
    corrected = lss_apply(X, new_temperature, coefficients, center, half, 30.0)
    return dict(before=rmse(X @ b + b0, scores[:, 0]), after=rmse(corrected @ b + b0, scores[:, 0]))


def pipeline_cv():
    """pipelineStepIsFittedInsideEveryFold. The designed set is external, so
    every fold fits the same standardization; PLS is fitted per fold."""
    D, ids, temperature = designed_set(6, [20, 30, 45, 60], False, 1.1)
    cells, levels = design_cells(D, ids, temperature)
    coefficients, center, half = lss_fit(cells, levels, 3, 2)
    reference = float(np.median(levels))
    S = model_scores(24, 0)
    calibration_temperature = 20 + 40 * (0.5 + 0.5 * np.sin(2.1 * np.arange(1, 25)))
    X = model_spectra(S, calibration_temperature, False)
    y = S[:, 0]
    standardized = lss_apply(X, calibration_temperature, coefficients, center, half, reference)
    folds = np.tile(np.arange(4), 6)
    raw, corrected = np.zeros(24), np.zeros(24)
    for fold in range(4):
        test = folds == fold
        b, b0 = pls1(X[~test], y[~test], 3)
        raw[test] = X[test] @ b + b0
        b, b0 = pls1(standardized[~test], y[~test], 3)
        corrected[test] = standardized[test] @ b + b0
    b, b0 = pls1(standardized, y, 3)
    scores = model_scores(12, 0.4)
    new_temperature = 20 + 40 * (0.5 + 0.5 * np.cos(1.7 * np.arange(1, 13)))
    new = lss_apply(model_spectra(scores, new_temperature, False), new_temperature,
                    coefficients, center, half, reference)
    return dict(reference=reference, raw=rmse(raw, y), corrected=rmse(corrected, y),
                prediction=float(np.abs(new @ b + b0 - scores[:, 0]).max()))


def closed_forms():
    """Largest deviation from the closed forms of
    modelSpectraAreMappedToTheReferenceTemperature (both parameter values)
    and oneComponentMatchesTheClosedForm."""
    out = {}
    temperature = np.array([20, 23.7, 28.1, 33.3, 40, 41.9, 47.2, 52.5, 55.5, 59, 60.0])
    for with_mean in (False, True):
        D, ids, levels = designed_set(8, [20, 30, 40, 50, 60], with_mean, 0)
        coefficients, center, half = lss_fit(*design_cells(D, ids, levels), 3 + with_mean, 2)
        S = model_scores(11, 0.4)
        measured = model_spectra(S, temperature, with_mean)
        expected = model_spectra(S, np.full(11, 35.0), with_mean)
        actual = lss_apply(measured, temperature, coefficients, center, half, 35.0)
        out["mapped, mean " + str(with_mean).lower()] = (
            float(np.abs(measured - expected).max()), float(np.abs(actual - expected).max()))
    w = np.linspace(0, 1, 30)
    a = np.exp(-((w - 0.4) / 0.2) ** 2)
    b = 0.01 * (w - 0.5)
    ids = np.repeat(np.arange(3), 4)
    temperature = np.tile([10.0, 20, 30, 40], 3)
    design = np.array([0.5, 1.0, 1.7])[ids][:, None] * (a + temperature[:, None] * b)
    coefficients, center, half = lss_fit(*design_cells(design, ids, temperature), 1, 1)
    x = (0.3 + np.cos(5 * w))[None, :]
    at_test, at_reference = a + 33 * b, a + 25 * b
    expected = x + (x @ at_test) / (at_test @ at_test) * (at_reference - at_test)
    actual = lss_apply(x, np.array([33.0]), coefficients, center, half, 25.0)
    out["one component"] = (float(np.abs(expected - x).max()), float(np.abs(actual - expected).max()))
    return out


def main():
    print("Reference numbers for tests/LoadingSpaceStandardizationTest.m")
    jitter = jittered_levels()
    print("\nreplicatesAreAveragedAndNearbyTemperaturesFormLevels")
    print("  levels (LevelTolerance 0.2):", np.array2string(jitter["levels"], precision=4))
    print(f"  largest error before {jitter['before']:.4g}, after {jitter['after']:.3g}"
          "   (test: > 0.1 and < 2e-3)")
    bias = pls_bias()
    print("\ncorrectionRemovesTheTemperatureBiasOfAPLSModel")
    print(f"  RMSEP before {bias['before']:.4g}, after {bias['after']:.2g}"
          "   (test: > 0.005 and < 1e-6)")
    cv = pipeline_cv()
    print("\npipelineStepIsFittedInsideEveryFold")
    print(f"  RMSECV without the correction {cv['raw']:.4g}, with it {cv['corrected']:.2g}"
          f" (reference {cv['reference']:g})   (test: > 0.005 and < 1e-6)")
    print(f"  largest prediction error for 12 new samples {cv['prediction']:.2g}   (test: AbsTol 1e-6)")
    print("\nclosed forms: size of the temperature effect, error of the port")
    for name, (effect, error) in closed_forms().items():
        print(f"  {name}: {effect:.3g}, {error:.1e}")


if __name__ == "__main__":
    main()

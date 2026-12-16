"""Independent reference for patworks.validation.challengeModel.

Reproduces the numbers pinned in tests/ModelChallengeTest.m, method
silentShiftFailureMatchesIndependentPort: a 3-LV PLS1 model fitted on
spectra whose band position varied during calibration (and was confounded
with the response), challenged with a +-1 channel axis shift. The shift
moves every prediction by about 0.19 while Hotelling T2 and Q stay well
inside their 95 % limits: a failure the diagnostics cannot see.

The port shares no code with +patworks: PLS1 is a deflation NIPALS on the
mean-centred channels 4..28 (the IndexSelector of the test pipeline), T2
sums squared scores over their calibration variances (N-1 divisor), Q is
the squared X residual after the loadings, the Q limit is Jackson &
Mudholkar (1979) on the eigenvalues of the centred calibration residuals,
and the T2 limit A(N^2-1)/(N(N-A)) F^-1(0.95; A, N-A) (Tracy, Young & Mason
1992) uses an F quantile found by bisection on a numerically integrated
density (only used as a margin, 1e-6 relative accuracy).

An integer shift on an integer axis is an exact channel shift, so the
challenged spectra are x(:, j-1) (shift +1) or x(:, j+1) (shift -1); the
lost edge channel lies outside the channels the model uses.

Run from anywhere (numpy only, no files written):

    python3 -B tools/reference_model_challenge.py
"""

from __future__ import annotations

from math import lgamma
from statistics import NormalDist

import numpy as np

AXIS = np.arange(1.0, 32.0)                  # channels 1..31
KEEP = slice(3, 28)                          # channels 4..28 (1-based)
CONCENTRATIONS = [0.6, 0.8, 1.0, 1.2, 1.4]
POSITIONS = [-2.0, -1.5, -1.0, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0]
TEST_POSITIONS = [-0.5, 0.0, 0.5]
SHIFTS = [-1, 1]
NUM_COMPONENTS = 3
CONFIDENCE = 0.95


def band(c, d):
    """Gaussian band of height c centred at channel 16 + d, SD 4 channels."""
    return c * np.exp(-(AXIS - 16.0 - d) ** 2 / (2 * 4.0 ** 2))


def calibration():
    rows, y = [], []
    i = 0
    for c in CONCENTRATIONS:
        for d in POSITIONS:
            i += 1
            rows.append(band(c, d) + 0.002 * np.sin(7 * i + 3 * AXIS))
            y.append(c + 0.2 * d)
    return np.array(rows), np.array(y)


def test_spectra():
    return np.array([band(1.0, d) for d in TEST_POSITIONS])


def nipals_pls1(X, y, A):
    xm, ym = X.mean(0), y.mean()
    E, f = X - xm, y - ym
    W, P, T, q = [], [], [], []
    for _ in range(A):
        w = E.T @ f
        w /= np.linalg.norm(w)
        t = E @ w
        p = E.T @ t / (t @ t)
        c = f @ t / (t @ t)
        E = E - np.outer(t, p)
        f = f - c * t
        W.append(w); P.append(p); T.append(t); q.append(c)
    W, P, T, q = np.array(W).T, np.array(P).T, np.array(T).T, np.array(q)
    R = W @ np.linalg.inv(P.T @ W)
    return xm, ym, R, P, T, q


def shifted(X, k):
    """Exact shift by k channels; the lost edge keeps its value (unused)."""
    out = X.copy()
    if k > 0:
        out[:, k:] = X[:, :-k]
    elif k < 0:
        out[:, :k] = X[:, -k:]
    return out


def f_quantile(p, d1, d2):
    """Bisection on the CDF of F(d1, d2), integrated with the trapezoid rule."""
    log_beta = lgamma(0.5 * d1) + lgamma(0.5 * d2) - lgamma(0.5 * (d1 + d2))

    def cdf(x):
        grid = np.linspace(0.0, x, 200001)[1:]
        logpdf = (0.5 * d1 * np.log(d1 / d2) + (0.5 * d1 - 1) * np.log(grid)
                  - 0.5 * (d1 + d2) * np.log1p(d1 * grid / d2) - log_beta)
        pdf = np.concatenate([[0.0], np.exp(logpdf)])   # d1 > 2: the density is 0 at 0
        step = x / 200000
        return step * (pdf.sum() - 0.5 * (pdf[0] + pdf[-1]))

    lo, hi = 0.0, 50.0
    for _ in range(60):
        mid = 0.5 * (lo + hi)
        if cdf(mid) < p:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


def pinned():
    X, y = calibration()
    Xk = X[:, KEEP]
    xm, ym, R, P, T, q = nipals_pls1(Xk, y, NUM_COMPONENTS)
    variances = T.var(0, ddof=1)
    residual = (Xk - xm) - T @ P.T
    centred = residual - residual.mean(0)
    eig = np.linalg.svd(centred, compute_uv=False) ** 2 / (len(y) - 1)
    eig = eig[eig > 1e-12 * Xk.var(0, ddof=1).sum()]
    t1, t2, t3 = eig.sum(), (eig ** 2).sum(), (eig ** 3).sum()
    z = NormalDist().inv_cdf(CONFIDENCE)
    h0 = 1 - 2 * t1 * t3 / (3 * t2 ** 2)
    q_limit = t1 * (1 + z * h0 * np.sqrt(2 * t2) / t1 + t2 * h0 * (h0 - 1) / t1 ** 2) ** (1 / h0)
    n, A = len(y), NUM_COMPONENTS
    t2_limit = f_quantile(CONFIDENCE, A, n - A) * A * (n ** 2 - 1) / (n * (n - A))

    def stats(Z):
        scores = (Z[:, KEEP] - xm) @ R
        prediction = ym + scores @ q
        t2v = (scores ** 2 / variances).sum(1)
        qv = (((Z[:, KEEP] - xm) - scores @ P.T) ** 2).sum(1)
        return prediction, t2v, qv

    Xt = test_spectra()
    p0, t20, q0 = stats(Xt)
    change, t2s, qs = [], [], []
    for k in SHIFTS:
        pk, t2k, qk = stats(shifted(Xt, k))
        change.append(pk - p0); t2s.append(t2k); qs.append(qk)
    return {
        "Original": p0,
        "Change": np.array(change).T,         # samples by shifts (-1, +1)
        "T2": np.array(t2s).T,
        "Q": np.array(qs).T,
        "NominalT2": t20,
        "NominalQ": q0,
        "QLimit": q_limit,
        "T2Limit": t2_limit,
    }


if __name__ == "__main__":
    np.set_printoptions(precision=12)
    for name, value in pinned().items():
        print(name, repr(value))

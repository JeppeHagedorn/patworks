"""Reference numbers for patworks.diagnostics.sampleDiagnostics (SampleDiagnosticsTest).

An independent NumPy NIPALS PLS1 (mean-centred, two LVs) on deterministic
synthetic spectra: 14 calibration rows and 4 projected test rows. For one
response NIPALS, IKPLS and SIMPLS span the same score space, and every value
pinned here (T2, Q, leverage, studentized residual, Cook's distance) is
invariant to the sign and scale of the scores.

The same data also pin two more models, each computed in closed form here:

- "PCR": principal component regression (SVD of the centred calibration
  spectra, least squares on A=2 scores). T2 and Q are those of the PCA part,
  leverage, studentized residual and Cook's distance those of the
  regression on [1 T].
- "PLSDA": PLS2 on the 0/1 indicators of three classes (Barker & Rayens
  2003), with NIPALS weights from the dominant singular vector of E'F (the
  converged NIPALS inner loop, identical to IKPLS). T2, Q, leverage, the
  fitted indicator of class Response and its residual, and the nearest-
  centroid class.

Definitions (all models):

- T2 = sum_a t_a^2 / var(t_a), score variances on an N-1 divisor.
  T2CalibrationLimit = (N-1)^2/N * Beta^-1(0.95; A/2, (N-A-1)/2) and
  T2PredictionLimit = A(N^2-1)/(N(N-A)) * F^-1(0.95; A, N-A) (Tracy, Young &
  Mason 1992), from scipy.stats.
- Leverage: 1/N + (t - tbar) inv(Tc'Tc) (t - tbar)' with Tc the centred
  calibration scores, for calibration and new rows alike (not capped).
- Studentized residual: s^2 = SSE/(N-A-1); calibration rows e/(s sqrt(1-h)),
  new rows e/(s sqrt(1+h)).
- Cook's distance: calibration rows e^2 h / ((A+1) s^2 (1-h)^2) (Cook 1977);
  new rows have none (null, read as NaN).
- QCritical: Jackson & Mudholkar (1979) at 0.95, with theta_k = trace(S^k)
  of the covariance S of the centred calibration X residuals (the sum of
  the k-th powers of all its eigenvalues; the zero eigenvalues of the
  rank-deficient S add nothing, so no eigenvalue threshold is needed).

"T2Agreement" pins the PLS T2 limits at Confidence 0.8 and which rows exceed
the limit of their cohort (calibration rows the calibration limit, test rows
the new-row limit): the flags every PATworks T2 tool must reproduce for this
model (HotellingT2, sampleDiagnostics, OutlierTriagePlot, the inspectors).

Needs numpy and scipy. Run from the repository root:
    python3 tests/fixtures/make_sample_diagnostics_fixture.py
"""
import json
from pathlib import Path

import numpy as np
from scipy import stats

N_CAL, N_TEST, A = 14, 4, 2
CONFIDENCE = 0.95


def data():
    axis = 1000.0 + 50.0 * np.arange(10)
    band1 = np.exp(-((axis - 1150.0) / 80.0) ** 2)
    band2 = np.exp(-((axis - 1350.0) / 100.0) ** 2)
    i = np.arange(1, N_CAL + N_TEST + 1, dtype=float)[:, None]
    j = np.arange(1, axis.size + 1, dtype=float)[None, :]
    c1 = 0.5 + 0.1 * i + 0.05 * np.sin(1.3 * i)
    c2 = 0.8 + 0.3 * np.cos(0.7 * i)
    noise = 0.01 * np.sin(2.1 * i + 0.9 * j) + 0.006 * np.cos(1.7 * i * j)
    X = c1 * band1 + c2 * band2 + noise
    y = (3.0 * c1 + 0.02 * np.sin(3.3 * i)).ravel()
    return axis, X, y


def nipals(X, Y, ncomp):
    """NIPALS PLS; for several responses w is the dominant left singular vector of E'F."""
    xm, ym = X.mean(0), Y.mean(0)
    E, F = X - xm, Y - ym
    W, P, T, Q = [], [], [], []
    for _ in range(ncomp):
        w = np.linalg.svd(E.T @ F, full_matrices=False)[0][:, 0]
        t = E @ w
        tt = t @ t
        p = E.T @ t / tt
        q = F.T @ t / tt
        E = E - np.outer(t, p)
        F = F - np.outer(t, q)
        W.append(w); P.append(p); T.append(t); Q.append(q)
    W, P, T, Q = (np.column_stack(v) for v in (W, P, T, Q))
    R = W @ np.linalg.inv(P.T @ W)
    return xm, ym, R, P, T, Q


LABELS = ["c", "a", "b"]  # row i (1-based) has LABELS[i % 3]
PLSDA_RESPONSE = 2  # diagnose the indicator of the second class, "b"


def jackson_mudholkar(residual, confidence=CONFIDENCE):
    centred = residual - residual.mean(0)
    S = centred.T @ centred / (residual.shape[0] - 1)
    S2 = S @ S
    t1, t2, t3 = np.trace(S), np.trace(S2), np.trace(S2 @ S)
    z = stats.norm.ppf(confidence)
    h0 = 1 - 2 * t1 * t3 / (3 * t2 ** 2)
    base = 1 + z * h0 * np.sqrt(2 * t2) / t1 + t2 * h0 * (h0 - 1) / t1 ** 2
    assert base > 0
    return float(t1 * base ** (1 / h0))


def t2_limits(n, a, confidence=CONFIDENCE):
    calibration = (n - 1) ** 2 / n * stats.beta.ppf(confidence, a / 2, (n - a - 1) / 2)
    prediction = a * (n ** 2 - 1) / (n * (n - a)) * stats.f.ppf(confidence, a, n - a)
    return float(calibration), float(prediction)


def leverage(T, t):
    """1/N + (t - tbar) inv(Tc'Tc) (t - tbar)' against the calibration scores T."""
    centre = T.mean(0)
    Tc = T - centre
    d = t - centre
    return 1.0 / T.shape[0] + np.einsum("ij,jk,ik->i", d, np.linalg.inv(Tc.T @ Tc), d)


def nan_list(values):
    return [None if not np.isfinite(v) else float(v) for v in values]


def regression_case(Tc, Tt, t2c, t2t, qc, qt, predc, predt, yc, yt, resc, comment):
    n = Tc.shape[0]
    hc = leverage(Tc, Tc)
    ht = leverage(Tc, Tt)
    rc = yc - predc
    rt = yt - predt
    p_eff = A + 1
    s2 = (rc ** 2).sum() / (n - p_eff)
    studc = rc / np.sqrt(s2 * (1 - hc))
    studt = rt / np.sqrt(s2 * (1 + ht))
    cookc = rc ** 2 / (p_eff * s2) * hc / (1 - hc) ** 2
    cal, pred = t2_limits(n, A)
    return {
        "_comment": comment,
        "NumComponents": A,
        "Predicted": np.concatenate([predc, predt]).tolist(),
        "Leverage": np.concatenate([hc, ht]).tolist(),
        "StudentizedResidual": np.concatenate([studc, studt]).tolist(),
        "T2": np.concatenate([t2c, t2t]).tolist(),
        "Q": np.concatenate([qc, qt]).tolist(),
        "CooksDistance": nan_list(np.concatenate([cookc, np.full(len(yt), np.nan)])),
        "T2CalibrationLimit": cal,
        "T2PredictionLimit": pred,
        "QCritical": jackson_mudholkar(resc),
    }


def pls_case(Xc, yc, Xt, yt):
    xm, ym, R, P, T, q = nipals(Xc, yc[:, None], A)
    variances = T.var(axis=0, ddof=1)

    def project(Xnew):
        t = (Xnew - xm) @ R
        res = (Xnew - xm) - t @ P.T
        return t, (t ** 2 / variances).sum(1), (res ** 2).sum(1), ym[0] + t @ q[0], res

    tc, t2c, qc, predc, resc = project(Xc)
    tt, t2t, qt, predt, _ = project(Xt)
    return regression_case(tc, tt, t2c, t2t, qc, qt, predc, predt, yc, yt, resc,
                           "PLS1, A=2: NIPALS.")


def pcr_case(Xc, yc, Xt, yt):
    n = Xc.shape[0]
    xm, ym = Xc.mean(0), yc.mean()
    _, S, Vt = np.linalg.svd(Xc - xm, full_matrices=False)
    P = Vt[:A].T
    T = (Xc - xm) @ P
    lam = S[:A] ** 2 / (n - 1)
    b = np.linalg.solve(T.T @ T, T.T @ (yc - ym))

    def project(Xnew):
        t = (Xnew - xm) @ P
        res = (Xnew - xm) - t @ P.T
        return t, (t ** 2 / lam).sum(1), (res ** 2).sum(1), ym + t @ b, res

    tc, t2c, qc, predc, resc = project(Xc)
    tt, t2t, qt, predt, _ = project(Xt)
    return regression_case(tc, tt, t2c, t2t, qc, qt, predc, predt, yc, yt, resc,
                           "PCR, A=2: SVD of the centred calibration spectra, least squares on the scores.")


def plsda_case(Xc, Xt, labels_c, labels_t):
    n = Xc.shape[0]
    classes = sorted(set(labels_c))
    Yc = np.array([[1.0 if lab == c else 0.0 for c in classes] for lab in labels_c])
    xm, ym, R, P, T, Q = nipals(Xc, Yc, A)
    variances = T.var(axis=0, ddof=1)
    centroids = np.array([T[[lab == c for lab in labels_c]].mean(0) for c in classes])
    k = PLSDA_RESPONSE - 1

    def project(Xnew, labels):
        t = (Xnew - xm) @ R
        res = (Xnew - xm) - t @ P.T
        fitted = ym + t @ Q.T
        ref = np.array([1.0 if lab == classes[k] else 0.0 for lab in labels])
        dist = ((t[:, None, :] - centroids[None, :, :]) ** 2).sum(-1)
        predicted_class = [classes[j] for j in dist.argmin(1)]
        return t, (t ** 2 / variances).sum(1), (res ** 2).sum(1), fitted[:, k], ref, predicted_class, res

    tc, t2c, qc, fc, refc, pcc, resc = project(Xc, labels_c)
    tt, t2t, qt, ft, reft, pct, _ = project(Xt, labels_t)
    cal, pred = t2_limits(n, A)
    return {
        "_comment": "PLS-DA, A=2: NIPALS PLS2 on the indicators of three classes; Response is the class index.",
        "NumComponents": A,
        "Labels": list(labels_c) + list(labels_t),
        "Classes": classes,
        "Response": PLSDA_RESPONSE,
        "Reference": np.concatenate([refc, reft]).tolist(),
        "Predicted": np.concatenate([fc, ft]).tolist(),
        "Leverage": np.concatenate([leverage(tc, tc), leverage(tc, tt)]).tolist(),
        "T2": np.concatenate([t2c, t2t]).tolist(),
        "Q": np.concatenate([qc, qt]).tolist(),
        "PredictedClass": pcc + pct,
        "T2CalibrationLimit": cal,
        "T2PredictionLimit": pred,
        "QCritical": jackson_mudholkar(resc),
    }


def main():
    axis, X, y = data()
    Xc, yc = X[:N_CAL], y[:N_CAL]
    Xt, yt = X[N_CAL:], y[N_CAL:]
    out = {
        "_comment": "Generated by tests/fixtures/make_sample_diagnostics_fixture.py (NumPy NIPALS PLS1, 2 LVs).",
        "Axis": axis.tolist(),
        "X": X.tolist(),
        "y": y.tolist(),
        "NumCalibration": N_CAL,
    }
    pls = pls_case(Xc, yc, Xt, yt)
    del pls["_comment"]
    out.update(pls)
    agreement_confidence = 0.8
    cal, pred = t2_limits(N_CAL, A, agreement_confidence)
    t2 = np.array(pls["T2"])
    outside = np.concatenate([t2[:N_CAL] > cal, t2[N_CAL:] > pred])
    out["T2Agreement"] = {
        "_comment": "PLS T2 limits at Confidence 0.8 and the rows above the limit of their cohort.",
        "Confidence": agreement_confidence,
        "T2CalibrationLimit": cal,
        "T2PredictionLimit": pred,
        "Outside": [bool(v) for v in outside],
    }
    labels = [LABELS[i % 3] for i in range(1, N_CAL + N_TEST + 1)]
    out["PCR"] = pcr_case(Xc, yc, Xt, yt)
    out["PLSDA"] = plsda_case(Xc, Xt, labels[:N_CAL], labels[N_CAL:])
    path = Path(__file__).with_name("sample_diagnostics_reference.json")
    path.write_text(json.dumps(out, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

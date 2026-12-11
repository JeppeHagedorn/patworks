"""Reference numbers for patworks.diagnostics.sampleDiagnostics (SampleDiagnosticsTest).

An independent NumPy NIPALS PLS1 (mean-centred, two LVs) on deterministic
synthetic spectra: 14 calibration rows and 4 projected test rows. For one
response NIPALS, IKPLS and SIMPLS span the same score space, and every value
pinned here (T2, Q, leverage, studentized residual, Cook's distance) is
invariant to the sign and scale of the scores.

The same data also pin two more models, each computed in closed form here:

- "PCR": principal component regression (SVD of the centred calibration
  spectra, least squares on A=2 scores). T2 and Q are those of the PCA part
  (score variances with an N-1 divisor, as a PCA), leverage, studentized
  residual and Cook's distance those of the regression on [1 T].
- "PLSDA": PLS2 on the 0/1 indicators of three classes (Barker & Rayens
  2003), with NIPALS weights from the dominant singular vector of E'F (the
  converged NIPALS inner loop, identical to IKPLS). T2, Q, leverage, the
  fitted indicator of class Response and its residual, and the nearest-
  centroid class.

QCritical is the Jackson & Mudholkar (1979) limit at 0.95 from the
eigenvalues of the centred calibration residuals.

Run from the repository root: python3 tests/fixtures/make_sample_diagnostics_fixture.py
"""
import json
from pathlib import Path
from statistics import NormalDist

import numpy as np

N_CAL, N_TEST, A = 14, 4, 2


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


def nipals(X, y, ncomp):
    xm, ym = X.mean(0), y.mean()
    E, f = X - xm, y - ym
    W, P, T, q = [], [], [], []
    for _ in range(ncomp):
        w = E.T @ f
        w /= np.linalg.norm(w)
        t = E @ w
        tt = t @ t
        p = E.T @ t / tt
        qa = f @ t / tt
        E = E - np.outer(t, p)
        f = f - t * qa
        W.append(w); P.append(p); T.append(t); q.append(qa)
    W, P, T, q = (np.column_stack(W), np.column_stack(P), np.column_stack(T), np.array(q))
    R = W @ np.linalg.inv(P.T @ W)
    return xm, ym, R, P, T, q


LABELS = ["c", "a", "b"]  # row i (1-based) has LABELS[i % 3]
PLSDA_RESPONSE = 2  # diagnose the indicator of the second class, "b"


def jackson_mudholkar(residual, Xin, confidence=0.95):
    centred = residual - residual.mean(0)
    eig = np.linalg.svd(centred, compute_uv=False) ** 2 / (residual.shape[0] - 1)
    eig = eig[eig > 1e-12 * Xin.var(0, ddof=1).sum()]
    t1, t2, t3 = eig.sum(), (eig ** 2).sum(), (eig ** 3).sum()
    z = NormalDist().inv_cdf(confidence)
    h0 = 1 - 2 * t1 * t3 / (3 * t2 ** 2)
    base = 1 + z * h0 * np.sqrt(2 * t2) / t1 + t2 * h0 * (h0 - 1) / t1 ** 2
    assert base > 0
    return float(t1 * base ** (1 / h0))


def hat_new(T, t):
    return np.einsum("ij,jk,ik->i", t, np.linalg.inv(T.T @ T), t)


def pcr_case(Xc, yc, Xt, yt):
    n = Xc.shape[0]
    xm, ym = Xc.mean(0), yc.mean()
    U, S, Vt = np.linalg.svd(Xc - xm, full_matrices=False)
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
    hc = 1.0 / n + hat_new(T, tc)
    rc = yc - predc
    p_eff = A + 1
    mse = (rc ** 2).sum() / (n - p_eff)
    studc = rc / np.sqrt(mse * (1 - hc))
    cookc = rc ** 2 / (p_eff * mse) * hc / (1 - hc) ** 2
    h_new = 1.0 / n + hat_new(T, tt)
    ht = np.minimum(0.95, h_new)
    rt = yt - predt
    studt = rt / np.sqrt(mse * (1 + h_new))
    cookt = rt ** 2 / (p_eff * mse) * ht / (1 - ht) ** 2
    return {
        "_comment": "PCR, A=2: SVD of the centred calibration spectra, least squares on the scores.",
        "NumComponents": A,
        "Predicted": np.concatenate([predc, predt]).tolist(),
        "Leverage": np.concatenate([hc, ht]).tolist(),
        "StudentizedResidual": np.concatenate([studc, studt]).tolist(),
        "T2": np.concatenate([t2c, t2t]).tolist(),
        "Q": np.concatenate([qc, qt]).tolist(),
        "CooksDistance": np.concatenate([cookc, cookt]).tolist(),
        "QCritical": jackson_mudholkar(resc, Xc),
    }


def plsda_case(Xc, Xt, labels_c, labels_t):
    n = Xc.shape[0]
    classes = sorted(set(labels_c))
    Yc = np.array([[1.0 if lab == c else 0.0 for c in classes] for lab in labels_c])
    xm, ym = Xc.mean(0), Yc.mean(0)
    E, F = Xc - xm, Yc - ym
    W, P, T, Q = [], [], [], []
    for _ in range(A):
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
    variances = T.var(axis=0)  # N divisor, as for PLS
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
    tt_, t2t, qt, ft, reft, pct, _ = project(Xt, labels_t)
    hc = 1.0 / n + hat_new(T, tc)
    lev_per_t2 = np.linalg.lstsq(t2c[:, None], hc - 1.0 / n, rcond=None)[0][0]
    ht = np.minimum(0.95, 1.0 / n + t2t * lev_per_t2)
    return {
        "_comment": "PLS-DA, A=2: NIPALS PLS2 on the indicators of three classes; Response is the class index.",
        "NumComponents": A,
        "Labels": list(labels_c) + list(labels_t),
        "Classes": classes,
        "Response": PLSDA_RESPONSE,
        "Reference": np.concatenate([refc, reft]).tolist(),
        "Predicted": np.concatenate([fc, ft]).tolist(),
        "Leverage": np.concatenate([hc, ht]).tolist(),
        "T2": np.concatenate([t2c, t2t]).tolist(),
        "Q": np.concatenate([qc, qt]).tolist(),
        "PredictedClass": pcc + pct,
        "QCritical": jackson_mudholkar(resc, Xc),
    }


def main():
    axis, X, y = data()
    Xc, yc = X[:N_CAL], y[:N_CAL]
    Xt, yt = X[N_CAL:], y[N_CAL:]
    xm, ym, R, P, T, q = nipals(Xc, yc, A)
    n = N_CAL
    variances = T.var(axis=0)  # N divisor, as HotellingT2 for PLS

    def project(Xnew):
        scores = (Xnew - xm) @ R
        residual = (Xnew - xm) - scores @ P.T
        return scores, (scores ** 2 / variances).sum(1), (residual ** 2).sum(1), ym + scores @ q

    _, t2c, qc, predc = project(Xc)
    _, t2t, qt, predt = project(Xt)
    rc = yc - predc
    hc = 1.0 / n + np.einsum("ij,jk,ik->i", T, np.linalg.inv(T.T @ T), T)
    p_eff = A + 1
    mse = (rc ** 2).sum() / (n - p_eff)
    studc = rc / np.sqrt(mse * (1 - hc))
    cookc = rc ** 2 / (p_eff * mse) * hc / (1 - hc) ** 2
    # Projected rows: leverage 1/N + T2 * (calibration leverage per unit T2).
    lev_per_t2 = np.linalg.lstsq(t2c[:, None], hc - 1.0 / n, rcond=None)[0][0]
    h_new = 1.0 / n + t2t * lev_per_t2  # = 1/N + t inv(Tcal'Tcal) t'
    ht = np.minimum(0.95, h_new)
    rt = yt - predt
    studt = rt / np.sqrt(mse * (1 + h_new))  # uncapped: finite for any new row
    cookt = rt ** 2 / (p_eff * mse) * ht / (1 - ht) ** 2

    out = {
        "_comment": "Generated by tests/fixtures/make_sample_diagnostics_fixture.py (NumPy NIPALS PLS1, 2 LVs).",
        "Axis": axis.tolist(),
        "X": X.tolist(),
        "y": y.tolist(),
        "NumCalibration": N_CAL,
        "NumComponents": A,
        "Predicted": np.concatenate([predc, predt]).tolist(),
        "Leverage": np.concatenate([hc, ht]).tolist(),
        "StudentizedResidual": np.concatenate([studc, studt]).tolist(),
        "T2": np.concatenate([t2c, t2t]).tolist(),
        "Q": np.concatenate([qc, qt]).tolist(),
        "CooksDistance": np.concatenate([cookc, cookt]).tolist(),
    }
    labels = [LABELS[i % 3] for i in range(1, N_CAL + N_TEST + 1)]
    out["PCR"] = pcr_case(Xc, yc, Xt, yt)
    out["PLSDA"] = plsda_case(Xc, Xt, labels[:N_CAL], labels[N_CAL:])
    path = Path(__file__).with_name("sample_diagnostics_reference.json")
    path.write_text(json.dumps(out, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

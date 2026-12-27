"""Reference values for the split-plot and blocked analysis (tests/fixtures/doe_mixed_reference.json).

Independent Python implementation of REML (Patterson and Thompson 1971), generalised least squares and the
Kenward-Roger (1997) covariance and degrees of freedom. Inside this script: the derivatives are checked by finite
differences, and the estimates against published values:
  stroup   Stroup (1989) split plot, SAS/STAT 9.3 User's Guide, MIXED, Example 58.1 (components 62.3958, 15.3819,
           9.3611; F 4.07, 19.39, 4.02 with 6, 9, 9 denominator degrees of freedom).
  sixty    Gilmour, Goos and Grossmann (2025), arXiv 2504.16531, Section 4.2 and Tables 2 and 3 (components
           3.1085, 6.3957; standard errors with and without the Kenward-Roger correction).
  nested   same paper, Section 4.3 and Tables 4 and 5 (two random factors; components 0.799, 0.296, 1.159).
           The published Kenward-Roger standard errors of this table are NOT reproduced: their correction is
           about twice the one here, which agrees with the finite differences.
The data of "sixty" and "nested" are from arXiv 2504.16531, licence CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/); the 24 values of "stroup" are as printed in the SAS guide.
Every other case is made up here.
Needs numpy and scipy. Run from the repository root:
    python3 tests/fixtures/make_doe_mixed_fixture.py
"""
import json
from pathlib import Path

import numpy as np
from scipy import optimize

STROUP = """
1,1,1,56 1,1,2,41 1,2,1,50 1,2,2,36 1,3,1,39 1,3,2,35 2,1,1,30 2,1,2,25 2,2,1,36 2,2,2,28 2,3,1,33 2,3,2,30
3,1,1,32 3,1,2,24 3,2,1,31 3,2,2,27 3,3,1,15 3,3,2,19 4,1,1,30 4,1,2,25 4,2,1,35 4,2,2,30 4,3,1,17 4,3,2,18"""
SIXTY = """
1,-1,-1,-1,-1,29.46 1,-1,-1,1,-1,31.5 1,-1,-1,-1,1,23.41 1,-1,-1,1,1,19.12 1,-1,-1,0,0,24.38
2,1,-1,-1,-1,53.32 2,1,-1,1,-1,50.18 2,1,-1,-1,1,55.08 2,1,-1,1,1,47.97 2,1,-1,0,0,49.08 3,-1,1,-1,-1,37.1
3,-1,1,1,-1,41.39 3,-1,1,-1,1,43.22 3,-1,1,1,1,38.18 3,-1,1,0,0,38.85 4,1,1,-1,-1,39.1 4,1,1,1,-1,44.05
4,1,1,-1,1,58.19 4,1,1,1,1,51.32 4,1,1,0,0,47.68 5,-1,0,-1,0,37.74 5,-1,0,1,0,32.18 5,-1,0,0,-1,37.27
5,-1,0,0,1,34.25 5,-1,0,0,0,36.18 6,1,0,-1,0,49.91 6,1,0,1,0,50.84 6,1,0,0,-1,49.24 6,1,0,0,1,54.78
6,1,0,0,0,50.45 7,0,-1,-1,0,40.63 7,0,-1,1,0,46.87 7,0,-1,0,-1,47.88 7,0,-1,0,1,42.95 7,0,-1,0,0,47.16
8,0,1,-1,0,48.59 8,0,1,1,0,49.21 8,0,1,0,-1,48.14 8,0,1,0,1,53.42 8,0,1,0,0,49.59 9,0,0,-1,-1,48.61
9,0,0,1,-1,51.91 9,0,0,-1,1,55.17 9,0,0,1,1,50.13 9,0,0,0,0,49.47 10,0,0,-1,0,49.08 10,0,0,1,0,48.77
10,0,0,0,-1,51.0 10,0,0,0,1,49.52 10,0,0,0,0,49.72 11,0,0,-1,-1,41.26 11,0,0,1,-1,43.83 11,0,0,-1,1,57.94
11,0,0,1,1,42.02 11,0,0,0,0,40.65 12,0,0,-1,0,49.43 12,0,0,1,0,46.0 12,0,0,0,-1,54.96 12,0,0,0,1,55.1
12,0,0,0,0,44.45"""
NESTED = """
1,1,0,0,-1,1,50.77 1,1,0,0,0,0,49.08 1,1,0,0,0,0,50.21 1,2,0,0,0,0,47.28 1,2,0,0,1,-1,48.64 1,2,0,0,0,0,49.18
2,3,1,-1,1,1,48.68 2,3,1,-1,-1,-1,51.67 2,3,1,-1,0,0,50.76 2,4,1,0,-1,0,52.02 2,4,1,0,1,-1,52.36
2,4,1,0,0,1,54.37 3,5,-1,-1,0,1,22.13 3,5,-1,-1,1,-1,37.65 3,5,-1,-1,-1,0,28.17 3,6,-1,0,-1,-1,37.88
3,6,-1,0,1,1,35.33 3,6,-1,0,0,0,37.38 4,7,0,-1,0,-1,48.69 4,7,0,-1,-1,1,44.92 4,7,0,-1,1,0,44.14
4,8,0,1,-1,-1,46.72 4,8,0,1,1,0,50.06 4,8,0,1,0,1,54.69 5,9,1,0,1,0,49.46 5,9,1,0,0,-1,47.67
5,9,1,0,-1,1,55.59 5,10,1,1,0,-1,43.34 5,10,1,1,-1,0,48.88 5,10,1,1,1,1,51.32 6,11,-1,1,0,0,43.68
6,11,-1,1,-1,1,44.96 6,11,-1,1,1,-1,44.26 6,12,-1,0,1,1,38.21 6,12,-1,0,-1,-1,38.72 6,12,-1,0,0,0,39.02"""


def indicator(labels):
    labels = np.asarray(labels)
    _, first, inv = np.unique(labels, return_index=True, return_inverse=True)
    order = np.argsort(np.argsort(first))
    return np.eye(len(first))[order[inv]]


def reml_objective(eta, X, y, ZZ):
    """-2 log restricted likelihood, sigma2 profiled out (constant dropped)."""
    n, p = X.shape
    H = np.eye(n) + sum(e * G for e, G in zip(eta, ZZ))
    L = np.linalg.cholesky(H)
    Xs, ys = np.linalg.solve(L, X), np.linalg.solve(L, y)
    Q, R = np.linalg.qr(Xs)
    r = ys - Q @ (Q.T @ ys)
    rss = float(r @ r)
    f = 2 * np.log(np.diag(L)).sum() + 2 * np.log(np.abs(np.diag(R))).sum() + (n - p) * np.log(rss)
    return f, rss / (n - p)


def scores(theta, X, y, G):
    """REML score vector pieces: F_ij = tr(P Gi P Gj), u_i = y'P Gi P y."""
    V = sum(t * g for t, g in zip(theta, G))
    Vi = np.linalg.inv(V)
    ViX = Vi @ X
    Phi = np.linalg.inv(X.T @ ViX)
    P = Vi - ViX @ Phi @ ViX.T
    Py = P @ y
    PG = [P @ g for g in G]
    F = np.array([[np.sum(a * b.T) for b in PG] for a in PG])
    u = np.array([Py @ g @ Py for g in G])
    return F, u


def fit(X, y, groups, polish=True):
    """groups: list of label vectors (random factors, outermost first).
    Returns dict; theta = [sigma2_1.., sigma2_e]."""
    n, p = X.shape
    Z = [indicator(g) for g in groups]
    ZZ = [z @ z.T for z in Z]
    K = len(Z)
    # degrees of freedom available for each component (sequential ranks)
    A = X
    df = []
    r0 = np.linalg.matrix_rank(A)
    for z in Z:
        A = np.hstack([A, z])
        r1 = np.linalg.matrix_rank(A)
        df.append(r1 - r0)
        r0 = r1
    df.append(n - r0)
    if min(df) < 1:
        raise ValueError("patworks:doe:VarianceComponents")
    tgrid = np.linspace(0, 1, 42)[:-1]           # t = eta/(1+eta)
    best = (reml_objective(np.zeros(K), X, y, ZZ)[0], np.zeros(K))

    def consider(eta):
        nonlocal best
        f = reml_objective(eta, X, y, ZZ)[0]
        if f < best[0] - 1e-10 * max(1, abs(best[0])):
            best = (f, np.array(eta, float))
    t2e = lambda t: t / (1 - t)
    for k in range(K):                            # one component, the others zero
        def one(t, k=k):
            e = np.zeros(K); e[k] = t2e(t); return reml_objective(e, X, y, ZZ)[0]
        v = [one(t) for t in tgrid]
        i = int(np.argmin(v))
        lo, hi = tgrid[max(i - 1, 0)], (tgrid[i + 1] if i + 1 < len(tgrid) else 1 - 1e-9)
        o = optimize.minimize_scalar(one, bounds=(lo, hi), method="bounded", options=dict(xatol=1e-10))
        e = np.zeros(K); e[k] = t2e(o.x); consider(e)
    if K == 2:
        g = np.linspace(0.04, 0.96, 12)
        vals = [(reml_objective([t2e(a), t2e(b)], X, y, ZZ)[0], a, b) for a in g for b in g]
        _, a, b = min(vals)
        fun = lambda s: reml_objective(np.exp(np.clip(s, -20, 20)), X, y, ZZ)[0]
        o = optimize.minimize(fun, np.log([t2e(a), t2e(b)]), method="Nelder-Mead",
                              options=dict(xatol=1e-10, fatol=1e-12, maxiter=2000))
        consider(np.exp(np.clip(o.x, -20, 20)))
    eta = best[1]
    s2 = reml_objective(eta, X, y, ZZ)[1]
    theta = np.append(eta * s2, s2)
    G = ZZ + [np.eye(n)]
    active = np.append(eta > 1e-10, True)
    if polish:                                    # Fisher scoring on the active set
        Ga = [g for g, a in zip(G, active) if a]
        t = theta[active]
        for it in range(100):
            F, u = scores(t, X, y, Ga)
            new = np.linalg.solve(F, u)
            if np.any(new <= 0):
                break
            done = np.max(np.abs(new - t) / t) < 1e-13
            t = new
            if done:
                break
        cand = np.zeros(K + 1); cand[active] = t
        f = reml_objective(cand[:-1] / cand[-1], X, y, ZZ)[0]
        if f <= best[0] + 1e-9 * max(1, abs(best[0])):
            theta = cand
    theta[~active] = 0.0
    return dict(theta=theta, df=df, boundary=~active[:-1], **gls(X, y, G, theta))


def gls(X, y, G, theta):
    V = sum(t * g for t, g in zip(theta, G))
    L = np.linalg.cholesky(V)
    Xs, ys = np.linalg.solve(L, X), np.linalg.solve(L, y)
    Q, R = np.linalg.qr(Xs)
    beta = np.linalg.solve(R, Q.T @ ys)
    Ri = np.linalg.solve(R, np.eye(X.shape[1]))
    Phi = Ri @ Ri.T
    # M_i = L\G_i/L'; P_i = -Xs'M_i Xs; Q_ij = Xs'M_i M_j Xs
    M = [np.linalg.solve(L, np.linalg.solve(L, g).T) for g in G]
    MX = [m @ Xs for m in M]
    Pi = [-Xs.T @ mx for mx in MX]
    r = len(G)
    Pr = np.eye(len(y)) - Q @ Q.T                 # projector in whitened space
    PM = [Pr @ m for m in M]
    I = np.array([[0.5 * np.sum(PM[i] * PM[j].T) for j in range(r)] for i in range(r)])
    W = np.linalg.inv(I)
    Lam = np.zeros_like(Phi)
    for i in range(r):
        for j in range(r):
            Lam += W[i, j] * (MX[i].T @ MX[j] - Pi[i] @ Phi @ Pi[j])
    PhiA = Phi + 2 * Phi @ Lam @ Phi
    PhiA = (PhiA + PhiA.T) / 2
    grad = [-Phi @ P @ Phi for P in Pi]           # d(Phi)/d(theta_i) = Phi (X'V^-1 G_i V^-1 X) Phi
    return dict(beta=beta, Phi=Phi, PhiA=PhiA, W=W, grad=grad, I=I)


def contrast(res, C, prediction=False):
    """SE and df of each row of C (mean), or of a new run in a new unit."""
    C = np.atleast_2d(C)
    v = np.einsum("ij,jk,ik->i", C, res["Phi"], C)
    va = np.einsum("ij,jk,ik->i", C, res["PhiA"], C)
    g = np.stack([np.einsum("ij,jk,ik->i", C, D, C) for D in res["grad"]], 1)
    if prediction:
        tot = res["theta"].sum(); v = v + tot; va = va + tot; g = g + 1.0
    df = 2 * v ** 2 / np.einsum("ij,jk,ik->i", g, res["W"], g)
    return np.sqrt(va), df, v



def kr_f(res, L):
    l = len(L); V = L@res["PhiA"]@L.T; b = L@res["beta"]; F = b@np.linalg.solve(V, b)/l
    Th = L.T@np.linalg.solve(L@res["Phi"]@L.T, L); D = [Th@g for g in res["grad"]]; W = res["W"]; r = len(D)   # Theta*dPhi_i = Theta*(Phi*(-P_i)*Phi)
    A1 = sum(W[i, j]*np.trace(D[i])*np.trace(D[j]) for i in range(r) for j in range(r)); A2 = sum(W[i, j]*np.trace(D[i]@D[j]) for i in range(r) for j in range(r))
    nu = 2*l/A2                                                 # the exact df in balanced data; Satterthwaite's for one contrast
    if l == 1 or nu < 3: return F, nu, 1.                       # few df: the printed scale matches a mean that does not exist at 2 df or fewer
    B = (A1+6*A2)/(2*l); g = ((l+1)*A1-(l+4)*A2)/((l+2)*A2); den = 3*l+2*(1-g); c1, c2, c3 = g/den, (l-g)/den, (l+2-g)/den
    e, t = 1-A2/l, 1-c3*B; m = 4+(l+2)*t/((e/(1-c2*B))**2*(1+c1*B)-t)    # = 4+(l+2)/(l*rho-1) of the paper; t = 0 at 4 df
    if m < 3: return F, nu, 1.
    lam = m*e/(m-2); return lam*F, m, lam

FEW = dict(sizes=[3, 3, 2, 2, 4, 2], levels=[0, 1, 2, 2, 0, 2],
           s=[-1, -1, -1, 0, 0, 0, 0, 1, 1, -1, 1, 1, 1, 0, 0, 1],
           y=[7.03, 5.76, 6.72, 13.3, 14.39, 14.6, 14.57, 15.7, 14.22, 12.94, 7.35, 9.51, 10.75, 10.14, 13.92, 13.49])


def quadratic(P):
    k = P.shape[1]
    return np.column_stack([np.ones(len(P))] + [P[:, i] for i in range(k)]
                           + [P[:, i] * P[:, j] for i in range(k) for j in range(i + 1, k)] + [P[:, i] ** 2 for i in range(k)])


def check_derivatives(X, y, groups, res):
    """Kenward-Roger covariance from second differences of (X'inv(V)X)^-1, V linear in the components."""
    G = [indicator(g) @ indicator(g).T for g in groups] + [np.eye(len(y))]
    phi = lambda t: np.linalg.inv(X.T @ np.linalg.solve(sum(a * g for a, g in zip(t, G)), X))
    th, step, D = res["theta"], 1e-3 * np.maximum(res["theta"], 0.05), 0
    for i in range(len(th)):
        for j in range(len(th)):
            a, b = np.zeros(len(th)), np.zeros(len(th))
            a[i], b[j] = step[i], step[j]
            D = D + res["W"][i, j] * (phi(th + a + b) - phi(th + a - b) - phi(th - a + b) + phi(th - a - b)) / (4 * step[i] * step[j])
    assert np.abs(res["Phi"] - D - res["PhiA"]).max() < 2e-5 * np.abs(res["PhiA"]).max()


def case(name, X, y, groups, runs=None, blocks=None, points=None, tests=(), model="quadratic"):
    """groups: random factors, outermost first. blocks: labels of fixed blocks (sum-to-zero contrasts added)."""
    q, A = X.shape[1], X
    if blocks is not None:
        Z = indicator(blocks)
        A = np.hstack([X, Z[:, :-1] - Z[:, -1:]])
    res = fit(A, y, groups)
    check_derivatives(A, y, groups, res)
    se, df, _ = contrast(res, np.eye(A.shape[1])[:q])
    out = dict(Name=name, Model=model, Runs=None if runs is None else np.asarray(runs).tolist(), X=X.tolist(), Y=y.tolist(),
               Groups=[np.asarray(g).astype(int).tolist() for g in groups], FixedBlocks=[] if blocks is None else np.asarray(blocks).astype(int).tolist(),
               Components=res["theta"].tolist(), ComponentDF=[int(d) for d in res["df"]], AtZero=[bool(b) for b in res["boundary"]],
               Coefficients=res["beta"][:q].tolist(), StandardErrorGLS=np.sqrt(np.diag(res["Phi"]))[:q].tolist(),
               StandardError=se.tolist(), DF=df.tolist())
    if points is not None:
        C = np.hstack([quadratic(points), np.zeros((len(points), A.shape[1] - q))])
        m, dm, _ = contrast(res, C)
        p, dp, _ = contrast(res, C, prediction=True)
        out["Points"] = dict(Runs=points.tolist(), Prediction=(C @ res["beta"]).tolist(), MeanSE=m.tolist(), MeanDF=dm.tolist(),
                             NewRunSE=p.tolist(), NewRunDF=dp.tolist())
    out["Tests"] = []
    for rows in tests:
        F, ddf, scale = kr_f(res, np.eye(A.shape[1])[list(rows)])
        out["Tests"].append(dict(Rows=[r + 1 for r in rows], F=float(F), DFNum=len(rows), DFDen=float(ddf), Scale=float(scale)))
    print(name, "components", np.round(res["theta"], 5), "df", np.round(df, 2)[:4], [round(t["F"], 4) for t in out["Tests"]])
    return out


if __name__ == "__main__":
    cases = []
    s = np.array([[float(x) for x in t.split(",")] for t in STROUP.split()])
    A = np.array([[1, 0], [0, 1], [-1, -1]])[s[:, 1].astype(int) - 1]
    B = np.where(s[:, 2] == 1, 1.0, -1.0)[:, None]
    c = case("stroup", np.hstack([np.ones((24, 1)), A, B, A * B]), s[:, 3], [s[:, 0], 10 * s[:, 0] + s[:, 1]],
             tests=[(1, 2), (3,), (4, 5)], model="custom")
    assert np.allclose(c["Components"], [62.3958, 15.3819, 9.3611], atol=6e-5)
    assert [round(t["F"], 2) for t in c["Tests"]] == [4.07, 19.39, 4.02]
    assert np.allclose([t["DFDen"] for t in c["Tests"]], [6, 9, 9])
    cases.append(c)
    t = np.array([[float(x) for x in r.split(",")] for r in SIXTY.split()])
    pts = np.array([[0, 0, 0, 0], [1, 1, 1, 1], [-1, 0.5, 0, 0.25]], float)
    c = case("sixty", quadratic(t[:, 1:5]), t[:, 5], [t[:, 0]], t[:, 1:5], points=pts, tests=[(1, 11), (3, 13)])
    assert np.allclose(c["Components"], [3.1085, 6.3957], atol=6e-5)
    published = [.8551, .8551, .4215, .4215, 1.0473, .5655, .5655, .5655, .5655, .5162, 1.2867, 1.2867, .7245, .7245]
    assert np.allclose(c["StandardError"][1:], published, atol=6e-5)
    cases.append(c)
    t = np.array([[float(x) for x in r.split(",")] for r in NESTED.split()])
    c = case("nested", quadratic(t[:, 2:6]), t[:, 6], [t[:, 0], t[:, 1]], t[:, 2:6], points=pts)
    assert np.allclose(c["Components"], [.799, .296, 1.159], atol=2e-3)
    cases.append(c)
    # own unbalanced data; responses are rounded so that the file holds them exactly
    rng = np.random.default_rng(20)
    sizes = [4, 3, 3, 2, 4, 3, 4, 2, 3, 3]
    plot = np.repeat(np.arange(1, 11), sizes)
    w = np.array([-1, 0, 1, -1, 1, 0, 1, -1, 0, 1.0])[plot - 1]
    s1 = np.concatenate([np.linspace(-1, 1, m) for m in sizes]).round(2)
    P = np.column_stack([w, s1])
    X = quadratic(P)
    mean = X @ np.array([10, 2, 1, 0.5, -1, 0.8])
    pts = np.array([[0, 0], [1, -1], [0.3, 0.7]])
    y = (mean + rng.normal(0, 1.0, 10)[plot - 1] + rng.normal(0, 0.8, len(plot))).round(3)
    cases.append(case("unbalanced", X, y, [plot], P, points=pts, tests=[(1, 4), (2, 3, 5)]))
    block = np.where(plot <= 5, 1, 2)
    cases.append(case("unbalanced, fixed blocks", X, (y + 1.5 * (block == 2)).round(3), [plot], P, blocks=block, points=pts))
    for seed in range(100):
        rng = np.random.default_rng(seed)
        y = (mean + rng.normal(0, 0.8, len(plot))).round(3)
        if fit(X, y, [plot])["boundary"][0]:
            break
    c = case("zero whole-plot variance", X, y, [plot], P, points=pts, tests=[(1, 4)])
    assert c["Components"][0] == 0
    cases.append(c)
    # 3-level whole-plot category in 5 plots of 4, balanced: the exact F test has 2 and 2 df, where the printed Kenward-Roger F is 0/0
    lev, plot = np.array([0, 1, 2, 0, 1]), np.repeat(np.arange(1, 6), 4)
    X = np.column_stack([np.ones(20), lev[plot - 1] == 1, lev[plot - 1] == 2, np.tile([-1, 1, -1, 1], 5)]).astype(float)
    y = (X @ np.array([10, 3, 5, 1]) + np.random.default_rng(3).normal(0, 1.5, 5)[plot - 1] + np.random.default_rng(4).normal(0, 1, 20)).round(2)
    c = case("two plot degrees of freedom", X, y, [plot], tests=[(1, 2)], model="custom")
    mean = y.reshape(5, 4).mean(1); level = np.array([mean[lev == j].mean() for j in range(3)]); between = ((mean - level[lev]) ** 2).sum()
    exact = (((mean - mean.mean()) ** 2).sum() - between) / between
    assert c["Components"][0] > 0 and abs(c["Tests"][0]["F"] / exact - 1) < 1e-8 and abs(c["Tests"][0]["DFDen"] - 2) < 1e-9 and c["Tests"][0]["Scale"] == 1
    cases.append(c)
    # unbalanced, where the printed scale is below 0.03 and the printed df differs: below 3 df the test uses 2l/A2 and scale 1
    sizes, lev = FEW["sizes"], np.array(FEW["levels"]); plot = np.repeat(np.arange(1, len(sizes) + 1), sizes); s1 = np.array(FEW["s"], float)
    X = np.column_stack([np.ones(len(plot)), lev[plot - 1] == 1, lev[plot - 1] == 2, s1]).astype(float)
    c = case("unbalanced, few plots", X, np.array(FEW["y"]), [plot], tests=[(1, 2), (3,)], model="custom")
    assert c["Tests"][0]["Scale"] == 1 and c["Tests"][0]["DFDen"] < 3
    cases.append(c)
    # balanced, 5 blocks of 4 plots of 2, one component estimated as zero: closed form from pooled mean squares
    plot = np.repeat(np.arange(20), 2); block = plot // 4; a, s = np.where(plot % 2, 1.0, -1.0), np.tile([-1.0, 1.0], 20); X = np.column_stack([np.ones(40), a, s, a * s])
    for name, shares, zero in (("two components, zero whole-plot variance", (1.5, 0.0), 1), ("two components, zero block variance", (0.0, 1.5), 0)):
        for seed in range(1000):
            rng = np.random.default_rng(seed)
            y = (X @ np.array([10, 1, 2, 0.5]) + shares[0] * rng.normal(size=5)[block] + shares[1] * rng.normal(size=20)[plot] + rng.normal(size=40)).round(2)
            if list(fit(X, y, [block, plot])["boundary"]) == [zero == 0, zero == 1]:
                break
        c = case(name, X, y, [block, plot], np.column_stack([a, s]), model="interactions")
        pm, bm = y.reshape(20, 2).mean(1), y.reshape(5, 8).mean(1); b = np.linalg.lstsq(X, y, rcond=None)[0]
        ssb = 8 * ((bm - y.mean()) ** 2).sum(); ssw = 2 * ((pm - np.repeat(bm, 4) - b[1] * a[::2]) ** 2).sum(); sse = ((y - X @ b) ** 2).sum() - ssb - ssw
        if zero == 1:
            run = (ssw + sse) / 32; want = [(ssb / 4 - run) / 8, 0, run]; strata = [ssb / 4, run, run, run]
        else:
            top = (ssb + ssw) / 18; run = sse / 18; want = [0, (top - run) / 2, run]; strata = [top, top, run, run]
        assert np.allclose(c["Components"], want, atol=1e-10) and np.allclose(c["StandardError"], np.sqrt(np.array(strata) / 40), rtol=1e-10)
        assert np.allclose(c["DF"], [4, 14, 18, 18], rtol=1e-9)
        cases.append(c)
    path = Path(__file__).with_name("doe_mixed_reference.json")
    path.write_text(json.dumps(dict(generator="make_doe_mixed_fixture.py", cases=cases), separators=(",", ":")) + "\n")
    print(path, path.stat().st_size, "bytes")

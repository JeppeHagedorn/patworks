"""Reference values for blocked and split-plot analysis tables (tests/fixtures/doe_blocked_analysis_reference.json).

Fixed blocks: every number comes from statsmodels (ordinary least squares with block columns, anova_lm on nested
fits, OLSInfluence). The projections that the toolbox uses are coded separately below (`table`) and compared.
Pure error is the residual of the model "one mean per setting + block effects": Gilmour, S.G. and Trinca, L.A. (2000),
Commun. Stat. Theory Methods 29, 2157-2180; Goos, P. and Gilmour, S.G. (2017), J. Qual. Technol. 49, 320-336.
  "pastry dough"  28 runs in 7 days, data of Gilmour and Ringrose (1999) as printed in Table 1 of Goos and Gilmour
                  (2017). Their Table 2 has, with random days, the variance components of the quadratic model and of the
                  model with one mean per setting; both are reproduced here. Its F tests come from SAS, which takes
                  the observed information matrix where Kenward and Roger (1997) and this toolbox take the expected
                  one; with the observed matrix the formulas of make_doe_mixed_fixture.py give all its numbers.
  "stroup terms"  F tests of the terms of the Stroup split plot in a treatment-coded model, against the values
                  printed in the SAS/STAT 9.3 User's Guide, MIXED, Example 58.1 (4.07, 19.39, 4.02 with 6, 9, 9 df).
  Power           noncentrality as a difference of residual sums of squares of the true mean in nested statsmodels
                  fits that all hold the block columns, power from scipy.stats.ncf.
The two other data sets are made up. Needs numpy, scipy, pandas, statsmodels (0.15.0 used) and
make_doe_mixed_fixture.py next to this file. Run from the repository root:
    python3 tests/fixtures/make_doe_blocked_analysis_fixture.py
"""
import json
from pathlib import Path

import numpy as np
import pandas as pd
import statsmodels.api as sm
import statsmodels.formula.api as smf
from scipy import stats

import make_doe_mixed_fixture as mixed

# block, setting, feed rate, moisture, screw speed (coded), y1 ... y5 (expansion indices and colour)
PASTRY = """
1,1,-1,-1,-1,15,6.14,77.89,0.2,11.46  1,15,0,0,0,13,4.97,77.31,0.12,11.93  1,15,0,0,0,11.7,5.41,77.91,0.13,11.63
1,8,1,1,1,14.8,4.83,78.1,0.09,11.32  2,4,-1,1,1,11.2,4.25,76.93,0.26,12.17  2,15,0,0,0,12.2,3.86,77.51,0.16,11.85
2,15,0,0,0,11.6,4.34,77.38,0.05,11.64  2,5,1,-1,-1,14.1,4.93,77.96,0.02,11.28  3,2,-1,-1,1,15.9,6.26,78.68,-0.05,10.76
3,3,-1,1,-1,10.8,3.92,77.74,-0.02,14.41  3,5,1,-1,-1,15.6,4.92,76.9,0.11,12.27  3,8,1,1,1,15.8,5.48,77.24,-0.04,12.13
4,9,-1,0,0,11.2,4.36,76.99,0.31,13.33  4,13,0,0,-1,12.7,4.12,76.72,-0.15,14.19  4,12,0,1,0,11.4,4.24,76.34,-0.05,13.84
4,6,1,-1,1,18.6,6.11,78.07,0.2,10.55  5,3,-1,1,-1,10.1,4.35,76.79,0.24,14.22  5,11,0,-1,0,13,5.02,76.75,0.07,12.35
5,14,0,0,1,11.1,4.32,77.64,0.1,12.54  5,10,1,0,0,11.7,4.18,76.7,0.1,13.5  6,1,-1,-1,-1,14.6,5.85,77,-0.08,12.92
6,4,-1,1,1,12.8,4.89,76.73,0,13.91  6,6,1,-1,1,17.6,6.67,78.38,0.14,11.66  6,7,1,1,-1,15.4,4.8,77.19,-0.04,14.48
7,2,-1,-1,1,15,6.38,77.74,-0.02,12.2  7,15,0,0,0,10.7,4.21,76.97,0,14.94  7,15,0,0,0,9.6,4.29,76.97,0.02,14.61
7,7,1,1,-1,10.9,4.3,77.19,0.08,14.78"""
# Goos and Gilmour (2017), Table 2: df, F, p of lack of fit; variances between days and between runs, pure error and
# quadratic model
PASTRY_PUBLISHED = [[10.00, .74, .6087, .9438, .7413, .8922, .7452], [9.94, .72, .6234, .0590, .1305, .0645, .1262],
                    [9.09, .51, .7626, .1178, .1258, .1408, .1003], [7.03, 4.63, .0345, .0124, .0033, .0012, .0107],
                    [8.18, 1.71, .2360, .9782, .0721, .9703, .0970]]


def proj(S, Z):
    Q = np.linalg.qr(S)[0]
    Z = Z - Q @ (Q.T @ Z)
    return Z - Q @ (Q.T @ Z)


def basis(S, Z):
    return np.linalg.qr(proj(S, Z))[0]


def table(X, Xe, groups, y, block, settings, kind):
    """The planned computation: W joins every projection; the first group of columns is the intercept."""
    n = len(y); Z = (np.asarray(block)[:, None] == np.unique(block)[None]).astype(float); W = Z[:, 1:] - Z[:, :1]
    ss = lambda S, A: float(((basis(S, A).T @ y) ** 2).sum()); one = Xe[:, groups[0]]; full = np.hstack([Xe, W]); b = W.shape[1]
    sse = float(proj(full, y[:, None]).T[0] @ y); dfe = n - np.linalg.matrix_rank(full); out = dict(SSE=sse, DFE=dfe, Blocks=ss(one, W), Terms=[], F=[])
    for k, g in enumerate(groups[1:], 1):
        other = [j for h, c in enumerate(groups) if (h < k if kind == "sequential" else h != k) for j in c]
        s = ss(np.hstack([Xe[:, other], W]), Xe[:, g]); out["Terms"].append(s); out["F"].append(s / len(g) / (sse / dfe))
    out["Model"] = ss(np.hstack([one, W]), Xe[:, sorted(set(range(Xe.shape[1])) - set(groups[0]))])
    G = (np.asarray(settings)[:, None] == np.unique(settings)[None]).astype(float); GW = np.hstack([G, W]); r = np.linalg.matrix_rank(GW)
    U, sv, _ = np.linalg.svd(GW, full_matrices=False); U = U[:, :r]; out["PureError"] = float(((y - U @ (U.T @ y)) ** 2).sum()); out["DFPure"] = int(n - r); out["DFLack"] = int(dfe - out["DFPure"])
    A = np.hstack([W, X]); Q, R = np.linalg.qr(A); e = y - Q @ (Q.T @ y); h = (Q ** 2).sum(1); out["PRESS"] = float(((e / (1 - h)) ** 2).sum())
    R22 = R[b:, b:]; out["SE"] = (np.sqrt((np.linalg.inv(R22) ** 2).sum(1) * sse / dfe)).tolist()
    out["R2"] = 1 - sse / (sse + out["Model"]); out["AdjustedR2"] = 1 - (sse / dfe) / ((sse + out["Model"]) / (dfe + X.shape[1] - 1)); out["PredictedR2"] = 1 - out["PRESS"] / (sse + out["Model"])
    return out


def reference(d, terms, formula):
    """statsmodels only. d has columns y, block and the factors."""
    m = smf.ols("y ~ C(block, Sum) + " + formula, d).fit(); m0 = smf.ols("y ~ C(block, Sum)", d).fit(); sat = smf.ols("y ~ C(block) + C(cell)", d).fit()
    partial = sm.stats.anova_lm(m, typ=3); lack = sm.stats.anova_lm(m, sat)
    chain = [m0] + [smf.ols("y ~ C(block, Sum) + " + " + ".join(terms[:k + 1]), d).fit() for k in range(len(terms))]; seq = -np.diff([c.ssr for c in chain])   # nested fits: patsy reorders the terms of anova_lm(typ=1)
    f = lambda t, c: [float(t.loc[k, c]) for k in terms]
    pr = float((m.get_influence().resid_press ** 2).sum()); total = m0.ssr; model = m0.ssr - m.ssr
    return dict(SSE=m.ssr, DFE=int(m.df_resid), BlockSS=m0.ess, BlocksDF=int(m0.df_model), Model=model, ModelDF=int(m.df_model - m0.df_model), Total=m0.centered_tss,
                Partial=dict(SumSq=f(partial, "sum_sq"), DF=f(partial, "df"), F=f(partial, "F"), P=f(partial, "PR(>F)")), Sequential=dict(SumSq=seq.tolist(), F=(seq / partial.loc[terms, "df"].to_numpy(float) / m.mse_resid).tolist()),
                PureError=sat.ssr, DFPure=int(sat.df_resid), LackOfFitF=float(lack["F"].iloc[1]), LackOfFitP=float(lack["Pr(>F)"].iloc[1]),
                PRESS=pr, R2=1 - m.ssr / total, AdjustedR2=1 - m.mse_resid / (total / m0.df_resid), PredictedR2=1 - pr / total)


def close(a, b, tol=1e-9):
    a, b = np.asarray(a, float), np.asarray(b, float); assert np.all(np.abs(a - b) <= tol * np.maximum(np.abs(b), 1)), (a, b)


def compare(ref, X, Xe, groups, d):
    for kind in ("partial", "sequential"):
        t = table(X, Xe, groups, d.y.to_numpy(), d.block.to_numpy(), d.cell.to_numpy(), kind)
        close(t["Terms"], ref[kind.capitalize()]["SumSq"]); close(t["F"], ref[kind.capitalize()]["F"], 1e-8)
    close(t["Blocks"], ref["BlockSS"])
    for k in ("SSE", "DFE", "Model", "PureError", "DFPure", "PRESS", "R2", "AdjustedR2", "PredictedR2"):
        close(t[k], ref[k])
    close((t["SSE"] - t["PureError"]) / t["DFLack"] / (t["PureError"] / t["DFPure"]), ref["LackOfFitF"], 1e-8)
    close(t["Blocks"] + t["Model"] + t["SSE"], ref["Total"])
    return t


def pastry():
    d = np.array([[float(v) for v in t.split(",")] for t in PASTRY.split()]); block, P, Y = d[:, 0].astype(int), d[:, 2:5], d[:, 5:]
    a, b, c = P.T; X = np.column_stack([np.ones(28), P, a * b, a * c, b * c, P ** 2]); G = (d[:, [1]] == np.arange(1, 16)) * 1.0
    Z = (block[:, None] == np.arange(1, 8)) * 1.0; W = Z[:, :-1] - Z[:, -1:]; rows = []
    missing = np.linalg.svd(proj(X, G))[0][:, :5]; full = np.hstack([X, missing]); L = np.hstack([np.zeros((5, 10)), np.eye(5)])
    for y, known in zip(Y.T, PASTRY_PUBLISHED):
        m = sm.OLS(y, np.hstack([X, W])).fit(); free = sm.OLS(y, np.hstack([G, W])).fit(); f = (m.ssr - free.ssr) / (m.df_resid - free.df_resid) / free.mse_resid
        rows.append(dict(SSE=float(m.ssr), DFE=int(m.df_resid), PureError=float(free.ssr), DFPure=int(free.df_resid), LackOfFitF=float(f), LackOfFitP=float(stats.f.sf(f, m.df_resid - free.df_resid, free.df_resid))))
        pure, quadratic = mixed.fit(full, y, [block]), mixed.fit(X, y, [block]); close(np.r_[pure["theta"], quadratic["theta"]], known[3:], 1.1e-4)
        F, df, _ = mixed.kr_f(observed(full, y, block, pure), L); assert abs(df - known[0]) < .05 and abs(F - known[1]) < .0051 and abs(stats.f.sf(F, 5, df) - known[2]) < 6e-5, (df, F)
        rows[-1]["PublishedComponents"] = known[5:]
    return dict(Name="pastry dough", Runs=P.tolist(), Blocks=block.tolist(), Y=Y.tolist(), Responses=rows)


def observed(X, y, block, res):
    """The fit RES with the observed instead of the expected information matrix of the variances."""
    Z = mixed.indicator(block); G = [Z @ Z.T, np.eye(len(y))]; Vi = np.linalg.inv(sum(t * g for t, g in zip(res["theta"], G))); Phi = np.linalg.inv(X.T @ Vi @ X); P = Vi - Vi @ X @ Phi @ X.T @ Vi
    W = np.linalg.inv([[y @ P @ g @ P @ h @ P @ y - np.trace(P @ g @ P @ h) / 2 for h in G] for g in G]); S = [X.T @ Vi @ g @ Vi @ X for g in G]
    extra = sum(W[i, j] * (X.T @ Vi @ G[i] @ Vi @ G[j] @ Vi @ X - S[i] @ Phi @ S[j]) for i in range(2) for j in range(2))
    return dict(res, W=W, PhiA=Phi + 2 * Phi @ extra @ Phi)


def power(rows, W, mus):
    """Rows: list of the columns of every term, the intercept first; MUS: per term the possible means for an effect of 2 sd."""
    ssr = lambda A, mu: float(sm.OLS(mu, np.hstack(A + [W])).fit().ssr); out = []; dfe = len(W) - np.linalg.matrix_rank(np.hstack(rows + [W]))
    for k, patterns in enumerate(mus, 1):
        lam = min(ssr(rows[:k] + rows[k + 1:], mu) - ssr(rows, mu) for mu in patterns); df = rows[k].shape[1]
        out.append([df, int(dfe), lam, float(stats.ncf.sf(stats.f.isf(.05, df, dfe), df, dfe, lam))])
    return out


def main():
    cases = []; rng = np.random.default_rng(11)
    # quadratic in two factors, 3 unequal blocks, some settings repeated within and between blocks
    P = np.array([[-1, -1], [1, 1], [0, 0], [0, 0], [-1, 1], [1, -1], [0, 0], [1, 0], [-1, 0], [0, 1], [0, -1], [0, 0], [1, 1], [-1, -1], [1, 0.0]])
    block = np.array([1] * 4 + [2] * 5 + [3] * 6)
    y = (20 + 3 * P[:, 0] - 2 * P[:, 1] + P[:, 0] * P[:, 1] - 1.5 * P[:, 0] ** 2 + 1.2 * P[:, 1] ** 2 + np.array([0, 2.0, -1.5])[block - 1] + rng.normal(0, .8, 15)).round(2)
    d = pd.DataFrame(dict(a=P[:, 0], b=P[:, 1], y=y, block=block)); d["cell"] = [f"{u}/{v}" for u, v in P]
    terms = ["a", "b", "a:b", "I(a ** 2)", "I(b ** 2)"]; ref = reference(d, terms, " + ".join(terms)); X = mixed.quadratic(P)
    t = compare(ref, X, X, [[i] for i in range(6)], d)
    m = sm.OLS(y, np.hstack([X, pd.get_dummies(d.block).to_numpy(float)[:, :-1] - pd.get_dummies(d.block).to_numpy(float)[:, -1:]])).fit(); close(t["SE"], m.bse[:6])
    cases.append(dict(Name="quadratic, three blocks", Runs=P.tolist(), Blocks=block.tolist(), Y=y.tolist(), Terms=["a", "b", "a:b", "a^2", "b^2"], Coefficients=m.params[:6].tolist(), StandardError=m.bse[:6].tolist(), PValue=m.pvalues[:6].tolist(), **ref))
    # dose (3 levels) by catalyst (3 labels), two unequal blocks: a term with several columns
    dose = np.array([-1, 0, 1, -1, 0, 1, -1, 0, 1, -1, 1, 0, 0, -1, 1.0]); cat = np.array(list("AAABBBCCCABCABC")); block = np.array([1, 1, 2, 2, 1, 1, 1, 2, 2, 2, 2, 1, 1, 2, 1])
    y = (10 + 2 * dose + np.where(cat == "B", 1.5, 0) - np.where(cat == "C", 1, 0) + np.where(cat == "C", 1.2, 0) * dose + 1.3 * (block == 2) + rng.normal(0, .6, 15)).round(2)
    d = pd.DataFrame(dict(dose=dose, cat=cat, y=y, block=block)); d["cell"] = [f"{u}/{v}" for u, v in zip(dose, cat)]
    ref = reference(d, ["dose", "C(cat, Sum)", "dose:C(cat, Sum)"], "dose*C(cat, Sum)"); ind = np.column_stack([cat == "B", cat == "C"]).astype(float); eff = ind - (cat == "A")[:, None]
    f = lambda I: np.column_stack([np.ones(15), dose, I, dose[:, None] * I]); compare(ref, f(ind), f(eff), [[0], [1], [2, 3], [4, 5]], d)
    label = lambda s: (cat == s) * 1.0; pairs = [label(u) - label(v) for u, v in ("AB", "AC", "BC")]; column = lambda v: v[:, None]
    unequal = power([np.ones((15, 1)), column(dose), eff, column(dose) * eff], column(np.where(block == 1, 1.0, -1.0)), [[dose], pairs, [dose * p for p in pairs]])
    cases.append(dict(Name="dose by catalyst, two blocks", Dose=dose.tolist(), Catalyst=cat.tolist(), Blocks=block.tolist(), Y=y.tolist(), Terms=["Dose", "Catalyst", "Dose:Catalyst"], Power_DF_DFE_Lambda_Power=unequal, **ref))
    # mixed: Stroup as a treatment-coded model with two categorical factors; hypotheses L = U'X
    s = np.array([[float(x) for x in t.split(",")] for t in mixed.STROUP.split()]); a, b = s[:, 1].astype(int), s[:, 2].astype(int); y = s[:, 3]; g1, g2 = s[:, 0], 10 * s[:, 0] + s[:, 1]
    A, B = np.column_stack([a == 2, a == 3]) * 1.0, (b == 2)[:, None] * 1.0; X = np.hstack([np.ones((24, 1)), A, B, A * B]); Ae, Be = A - (a == 1)[:, None], B - (b == 1)[:, None]; Xe = np.hstack([np.ones((24, 1)), Ae, Be, Ae * Be])
    res = mixed.fit(X, y, [g1, g2]); rows = []
    for g in ([1, 2], [3], [4, 5]):
        L = basis(np.delete(Xe, g, 1), Xe[:, g]).T @ X; F, m, scale = mixed.kr_f(res, L); rows.append([len(g), float(m), float(F), float(stats.f.sf(F, len(g), m))])
    assert [round(r[2], 2) for r in rows] == [4.07, 19.39, 4.02] and np.allclose([r[1] for r in rows], [6, 9, 9])
    cases.append(dict(Name="stroup terms", Terms=["A", "B", "A:B"], WholePlotFactor=a.tolist(), SubplotFactor=b.tolist(), Blocks=g1.astype(int).tolist(), WholePlots=g2.astype(int).tolist(), Y=y.tolist(), DF_DenominatorDF_F_P=rows))
    cases.append(pastry())
    two_blocks = float(stats.ncf.sf(stats.f.isf(.05, 1, 4), 1, 4, 8.0))          # 2^2 twice, one replicate per block, linear, effect 2 sd: 8 - 3 - 1 = 4 df
    path = Path(__file__).with_name("doe_blocked_analysis_reference.json")
    path.write_text(json.dumps(dict(generator="make_doe_blocked_analysis_fixture.py", cases=cases, PowerTwoBlocks=two_blocks), separators=(",", ":")) + "\n")
    print(path, path.stat().st_size, "bytes; power", two_blocks, unequal, "; stroup", rows); print([(t["LackOfFitF"], t["LackOfFitP"], t["DFPure"]) for t in cases[-1]["Responses"]])
    for c in cases[:2]: print(c["Name"], "DFE", c["DFE"], "pure", c["DFPure"], "LOF F %.6f p %.6f" % (c["LackOfFitF"], c["LackOfFitP"]), "R2 %.6f adj %.6f pred %.6f" % (c["R2"], c["AdjustedR2"], c["PredictedR2"]), "F", np.round(c["Partial"]["F"], 4), "Blocks SS %.4f" % c["BlockSS"])


if __name__ == "__main__":
    main()

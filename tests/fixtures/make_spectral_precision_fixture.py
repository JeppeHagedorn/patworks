"""Reference numbers for SpectralPrecisionTest (assessSpectralPrecision).

An independent NumPy port of the pair-contrast variance-component estimator
that patworks.validation.assessSpectralPrecision applies to every
wavelength. It deliberately uses a different route from the MATLAB code:

* every pair of scans of the same material is enumerated explicitly (no
  grouping by subsets of shared factors, no Moebius inversion);
* pairs are pooled by the exact set of factors they share; the mean half
  squared difference of each pattern is regressed on [1, factor differs]
  with the pair counts as weights (signed estimate: weighted least squares);
* the constrained estimate is the exact nonnegative least-squares solution,
  found by enumerating every support set (feasible LS solutions only, the
  lowest weighted residual wins), not by an active-set iteration;
* the projected response is checked against b' Sigma_f b, with Sigma_f the
  matrix-valued (p-by-p) signed moment estimate, before it is written.

Scope variances for a report averaging m scans on each of k preparations:
repeatability = s2_prep/k + s2_scan/(k m); intermediate adds the varying
Day/Analyst/Instrument components; scan = s2_scan/m.

The averaging check pools, within each cell of identical factor IDs, the
variance of means of consecutive blocks of m scans (acquisition order).

Run from the repository root:
    python3 tests/fixtures/make_spectral_precision_fixture.py
"""
import itertools
import json
from pathlib import Path

import numpy as np

FACTORS = ["Preparation", "Day", "Analyst", "Instrument", "Lab"]


def pattern_table(material, ids, Y):
    """Mean half squared differences per exact sharing pattern (brute force)."""
    n, f = ids.shape
    sums, counts, outer = {}, {}, {}
    for i in range(n):
        for j in range(i + 1, n):
            if material[i] != material[j]:
                continue
            key = tuple(bool(ids[i, k] == ids[j, k]) for k in range(f))
            d = Y[i] - Y[j]
            sums[key] = sums.get(key, 0) + 0.5 * d * d
            outer[key] = outer.get(key, 0) + 0.5 * np.outer(d, d)
            counts[key] = counts.get(key, 0) + 1
    keys = sorted(sums)
    A = np.array([[1.0] + [0.0 if s else 1.0 for s in key] for key in keys])
    w = np.array([counts[k] for k in keys], dtype=float)
    T = np.array([sums[k] / counts[k] for k in keys])
    M = np.array([outer[k] / counts[k] for k in keys])
    return A, w, T, M


def weighted_ls(A, w, t):
    sw = np.sqrt(w)
    return np.linalg.lstsq(A * sw[:, None], t * sw, rcond=None)[0]


def exact_nnls(A, w, t):
    """Weighted NNLS by enumerating supports (fine for <= 6 variables)."""
    p = A.shape[1]
    best, best_obj = np.zeros(p), np.sum(w * t * t)
    for r in range(1, p + 1):
        for support in itertools.combinations(range(p), r):
            cols = list(support)
            sub = A[:, cols]
            if np.linalg.matrix_rank(sub) < len(cols):
                continue
            v = weighted_ls(sub, w, t)
            if np.any(v < -1e-13):
                continue
            full = np.zeros(p)
            full[cols] = np.maximum(v, 0)
            obj = np.sum(w * (t - A @ full) ** 2)
            if obj < best_obj - 1e-15 * max(1.0, best_obj):
                best, best_obj = full, obj
    return best


def components(material, ids, Y):
    A, w, T, M = pattern_table(material, ids, Y)
    signed = np.column_stack([weighted_ls(A, w, T[:, c]) for c in range(T.shape[1])])
    constrained = np.column_stack([exact_nnls(A, w, T[:, c]) for c in range(T.shape[1])])
    # Matrix-valued signed components: the same weighted LS on every entry.
    q = Y.shape[1]
    sigma = np.stack([weighted_ls(A, w, M[:, a, b]) for a in range(q) for b in range(q)], axis=1)
    sigma = sigma.reshape(A.shape[1], q, q)
    return signed, constrained, sigma, A, w


def scope_rows(sources, varying, ks, ms):
    rows, labels = [], []
    within = any(name in sources and varying[sources.index(name)]
                 for name in ("Day", "Analyst", "Instrument"))
    labs = "Lab" in sources and varying[sources.index("Lab")]
    for scope in ["scan", "repeatability", "intermediate", "reproducibility"]:
        # Scopes the layout cannot support are not estimable (NaN in MATLAB).
        if scope == "intermediate" and not within or scope == "reproducibility" and not labs:
            continue
        for k in ks:
            if scope == "scan" and k != 1:
                continue
            for m in ms:
                wv = np.zeros(len(sources))
                wv[0] = 1.0 / (k * m)
                if scope != "scan":
                    wv[sources.index("Preparation")] = 1.0 / k
                if scope in ("intermediate", "reproducibility"):
                    for name in ("Day", "Analyst", "Instrument"):
                        if name in sources and varying[sources.index(name)]:
                            wv[sources.index(name)] = 1.0
                if scope == "reproducibility" and "Lab" in sources:
                    wv[sources.index("Lab")] = 1.0
                rows.append(wv)
                labels.append([scope, k, m])
    return np.array(rows), labels


def averaging_check(material, ids, order, Y, ms):
    keys = [tuple([material[i]] + list(ids[i])) for i in range(len(material))]
    out = []
    for m in ms:
        ss, df, blocks = np.zeros(Y.shape[1]), 0, 0
        for key in sorted(set(keys)):
            rows = [i for i in range(len(keys)) if keys[i] == key]
            rows.sort(key=lambda i: order[i])
            K = len(rows) // m
            if K < 2:
                continue
            means = np.array([Y[rows[b * m:(b + 1) * m]].mean(axis=0) for b in range(K)])
            ss += ((means - means.mean(axis=0)) ** 2).sum(axis=0)
            df += K - 1
            blocks += K
        out.append({"Scans": m, "Blocks": blocks, "DF": df,
                    "Observed": (ss / df).tolist() if df > 0 else [0.0] * Y.shape[1]})
    return out


def crossed_case():
    """Two materials, preparations nested in day, instrument crossed within preparation."""
    rng = np.random.default_rng(20261216)
    rows = []
    scans_per_prep = {"M1": [3, 2, 4, 3], "M2": [2, 4, 3, 2]}
    for mat, counts in scans_per_prep.items():
        for p, c in enumerate(counts):
            day = "D1" if p < 2 else "D2"
            for s in range(c):
                rows.append((mat, f"{mat}-P{p + 1}", day, "I1" if s % 2 == 0 else "I2"))
    n = len(rows)
    material = [r[0] for r in rows]
    ids = np.array([[r[1], r[2], r[3]] for r in rows])
    # Three channels with correlated effects and different scales.
    loadings = {"scan": [0.6, -0.3, 0.2], "prep": [1.0, 0.8, -0.5],
                "day": [0.3, 0.3, 0.9], "inst": [0.5, -0.4, 0.1]}
    base = {"M1": np.array([10.0, 4.0, -2.0]), "M2": np.array([12.0, 3.5, -1.0])}
    eff = {}
    def effect(key, name):
        if key not in eff:
            eff[key] = rng.standard_normal() * np.array(loadings[name]) + 0.05 * rng.standard_normal(3)
        return eff[key]
    X = np.zeros((n, 3))
    for i, r in enumerate(rows):
        X[i] = (base[r[0]] + effect(("p", r[1]), "prep") + effect(("d", r[2]), "day")
                + effect(("i", r[3]), "inst")
                + rng.standard_normal() * np.array(loadings["scan"]) + 0.05 * rng.standard_normal(3))
    return material, ids, ["Preparation", "Day", "Instrument"], X


def negative_case():
    """One material, three preparations of two scans: preparation means agree too well."""
    material = ["A"] * 6
    ids = np.array([["P1"], ["P1"], ["P2"], ["P2"], ["P3"], ["P3"]])
    X = np.array([[0.0, 1.0], [2.0, 1.2], [1.9, 0.9], [0.1, 1.1], [1.0, 1.05], [1.0, 1.15]])
    return material, ids, ["Preparation"], X


def drift_case():
    """Two preparations of eight scans with a linear drift in acquisition order."""
    rng = np.random.default_rng(7)
    material = ["A"] * 16
    ids = np.array([["P1"]] * 8 + [["P2"]] * 8)
    order = np.r_[np.arange(8), np.arange(8)][::-1].copy()   # rows stored in reverse order
    trend = 0.5 * order
    X = np.column_stack([np.r_[np.zeros(8), np.full(8, 3.0)] + trend + 0.1 * rng.standard_normal(16),
                         0.2 * rng.standard_normal(16)])
    return material, ids, ["Preparation"], X, order


def case_record(name, material, ids, factors, X, b, ks, ms, order=None):
    if order is None:
        order = np.arange(len(material))
    Y = X if b is None else np.column_stack([X, X @ b])
    signed, constrained, sigma, A, w = components(material, ids, Y)
    p = X.shape[1]
    if b is not None:
        for s in range(signed.shape[0]):
            projected = b @ sigma[s][:p, :p] @ b
            assert abs(projected - signed[s, p]) < 1e-9 * max(1.0, abs(projected)), "b' Sigma b identity"
    sources = ["Scan"] + factors
    varying = [True] + [len(set(ids[:, j])) > 1 for j in range(ids.shape[1])]
    W, labels = scope_rows(sources, varying, ks, ms)
    return {
        "Name": name,
        "Material": material,
        "Factors": factors,
        "IDs": {f: ids[:, j].tolist() for j, f in enumerate(factors)},
        "Order": [int(o) + 1 for o in order],
        "X": X.tolist(),
        "Coefficients": None if b is None else b.tolist(),
        "Sources": sources,
        "Signed": signed.T.tolist(),          # columns x sources
        "Constrained": constrained.T.tolist(),
        "Patterns": int(A.shape[0]),
        "Pairs": int(w.sum()),
        "Scope": [l[0] for l in labels],
        "Preparations": [l[1] for l in labels],
        "Scans": [l[2] for l in labels],
        "ScopeVariance": (W @ constrained).T.tolist(),   # columns x scope rows
        "Averaging": averaging_check(material, ids, order, Y, ms),
    }


def main():
    m1, i1, f1, x1 = crossed_case()
    m2, i2, f2, x2 = negative_case()
    m3, i3, f3, x3, o3 = drift_case()
    cases = [
        case_record("crossed", m1, i1, f1, x1, np.array([1.5, -0.7, 0.4]), [1, 2], [1, 2, 4]),
        case_record("negative", m2, i2, f2, x2, None, [1], [1, 2]),
        case_record("drift", m3, i3, f3, x3, None, [1], [1, 2, 4], order=o3),
    ]
    out = Path(__file__).with_name("spectral_precision_reference.json")
    out.write_text(json.dumps({"_comment": __doc__.strip().splitlines()[0], "Cases": cases},
                              indent=1) + "\n", encoding="utf-8")
    print(f"wrote {out}")


if __name__ == "__main__":
    main()

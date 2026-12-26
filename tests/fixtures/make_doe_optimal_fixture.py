"""Reference optima for the native D- and I-optimal design search.

Independent of PATworks and of any exchange algorithm: every optimum below is
found by exhaustive enumeration of all subsets (no repeated candidate) or all
multisets (repeats allowed) of the candidate rows, with the criterion computed
directly (numpy slogdet / solve). Closed forms are asserted where they exist.

Criteria for n selected candidate rows X (rows of C) and fixed rows F:
    M = X'X + F'F
    D: log det M                       (larger is better)
    I: trace(inv(M) B)                 (smaller is better)
B is the moment matrix of the model terms under the uniform distribution on
the factor region (closed forms: E[x^a] = 1/(a+1) for even a on [-1, 1], 0
for odd a; a category indicator has mean 1/L; on the full simplex with m
parts E[prod x_i^a_i] = (m-1)! prod(a_i!) / (m-1+sum a_i)!).

JSON layout, one entry per case in "cases":
    C, F, B           matrices as lists of rows (F may be empty)
    n                 number of rows to select
    AvoidDuplicates   true = subsets, false = multisets
    BestLogDet, BestI the exhaustive optima
    OptimalD, OptimalI  every optimal selection (1-based candidate indices,
                      sorted), listed when there are at most 12 of them
    NumOptimalD, NumOptimalI  how many selections attain the optimum
"closedForms" holds the analytic values quoted by the MATLAB tests.

Needs numpy. Run from the repository root:
    python3 tests/fixtures/make_doe_optimal_fixture.py
"""
import itertools
import json
import math
from pathlib import Path

import numpy as np

TOL = 1e-9


def grid(levels_per_factor):
    """Cartesian grid, first factor fastest (the order of patworks.doe.design)."""
    points = [[]]
    for levels in levels_per_factor:
        points = [p + [v] for v in levels for p in points]
    return np.array(points, float)


def quadratic(points):
    """Columns 1, x_i, x_i x_j (i<j), x_i^2: the order of patworks.doe.modelMatrix."""
    points = np.atleast_2d(points)
    k = points.shape[1]
    cols = [np.ones(len(points))] + [points[:, i] for i in range(k)]
    cols += [points[:, i] * points[:, j] for i in range(k) for j in range(i + 1, k)]
    cols += [points[:, i] ** 2 for i in range(k)]
    return np.column_stack(cols)


def linear(points):
    points = np.atleast_2d(points)
    return np.column_stack([np.ones(len(points)), points])


def cube_moment(exponents):
    """E[prod x_i^e_i] on [-1, 1]^k."""
    value = 1.0
    for e in exponents:
        value *= 0.0 if e % 2 else 1.0 / (e + 1)
    return value


def quadratic_exponents(k):
    rows = [[0] * k]
    for i in range(k):
        rows.append([int(i == c) for c in range(k)])
    for i in range(k):
        for j in range(i + 1, k):
            rows.append([int(c in (i, j)) for c in range(k)])
    for i in range(k):
        rows.append([2 * int(i == c) for c in range(k)])
    return np.array(rows)


def moments_from_exponents(E, moment):
    q = len(E)
    return np.array([[moment(E[s] + E[t]) for t in range(q)] for s in range(q)])


def simplex_moment(exponents, parts):
    """E[prod x_i^e_i] for the uniform distribution on the simplex with `parts` parts."""
    value = math.factorial(parts - 1)
    for e in exponents:
        value *= math.factorial(int(e))
    return value / math.factorial(parts - 1 + int(sum(exponents)))


def enumerate_best(C, F, B, n, avoid_duplicates):
    N, q = C.shape
    FtF = F.T @ F if len(F) else np.zeros((q, q))
    outer = np.einsum("ij,ik->ijk", C, C)
    chooser = itertools.combinations if avoid_duplicates else itertools.combinations_with_replacement
    logdets, ivalues, selections = [], [], []
    for sel in chooser(range(N), n):
        M = FtF + outer[list(sel)].sum(axis=0)
        sign, logdet = np.linalg.slogdet(M)
        if sign <= 0 or logdet < -60 or np.linalg.cond(M) > 1e13:
            continue
        selections.append(sel)
        logdets.append(logdet)
        ivalues.append(np.trace(np.linalg.solve(M, B)))
    logdets, ivalues = np.array(logdets), np.array(ivalues)
    best_d, best_i = logdets.max(), ivalues.min()
    opt_d = [selections[i] for i in np.nonzero(logdets >= best_d - TOL)[0]]
    opt_i = [selections[i] for i in np.nonzero(ivalues <= best_i * (1 + TOL))[0]]
    return best_d, best_i, opt_d, opt_i


def case(name, C, B, n, avoid_duplicates, F=None, note=""):
    C = np.asarray(C, float)
    F = np.zeros((0, C.shape[1])) if F is None else np.asarray(F, float)
    best_d, best_i, opt_d, opt_i = enumerate_best(C, F, B, n, avoid_duplicates)
    eb = np.linalg.eigvalsh(np.asarray(B, float))
    entry = dict(Name=name, Note=note, C=C.tolist(), F=F.tolist(), B=np.asarray(B).tolist(), n=n,
                 MomentRank=int(np.sum(eb > len(eb) * np.finfo(float).eps * eb[-1])),
                 AvoidDuplicates=bool(avoid_duplicates), BestLogDet=float(best_d), BestI=float(best_i),
                 NumOptimalD=len(opt_d), NumOptimalI=len(opt_i))
    if len(opt_d) <= 12:
        entry["OptimalD"] = [[int(i) + 1 for i in sel] for sel in opt_d]
    if len(opt_i) <= 12:
        entry["OptimalI"] = [[int(i) + 1 for i in sel] for sel in opt_i]
    print(f"{name:26s} N={C.shape[0]:2d} q={C.shape[1]} n={n:2d} dup={'no ' if avoid_duplicates else 'yes'} "
          f"det={math.exp(best_d):.9g} ({len(opt_d)} optimal)  I={best_i:.9f} ({len(opt_i)} optimal)")
    return entry


def main():
    cases = []
    three = [-1.0, 0.0, 1.0]

    # one factor, quadratic, candidates -1, 0, 1 (repeats allowed)
    g1 = grid([three])
    C1 = quadratic(g1)
    B1 = moments_from_exponents(quadratic_exponents(1), cube_moment)
    for n in (3, 4, 6, 8):
        cases.append(case(f"quadratic1_n{n}", C1, B1, n, False))

    # two factors, quadratic, 3 x 3 grid
    g2 = grid([three, three])
    C2 = quadratic(g2)
    B2 = moments_from_exponents(quadratic_exponents(2), cube_moment)
    for n in (6, 9):
        cases.append(case(f"quadratic2_n{n}_subset", C2, B2, n, True))
    for n in (8, 12):
        cases.append(case(f"quadratic2_n{n}_repeats", C2, B2, n, False))

    # three factors, first-order model, 3^3 grid: two-level fractions are optimal
    g3 = grid([three, three, three])
    C3 = linear(g3)
    B3 = np.diag([1.0, 1 / 3, 1 / 3, 1 / 3])
    for n in (4, 8):
        cases.append(case(f"linear3_n{n}", C3, B3, n, True))

    # DOEDesignTest case: six explicit candidates, one forced run, first-order model
    cand = np.array([[20, 4], [20, 8], [50, 4], [50, 8], [80, 4], [80, 8]], float)
    coded = np.column_stack([(cand[:, 0] - 50) / 30, (cand[:, 1] - 6) / 2])
    forced = np.array([[(35 - 50) / 30, (5 - 6) / 2]])
    Bp = np.diag([1.0, 1 / 3, 1 / 3])
    # region given by listed prediction runs: the upper-right quadrant of the 3 x 3 grid
    quadrant = quadratic(np.array([[0.0, 0.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0]]))
    cases.append(case("prediction_runs_quadrant_n7", C2, quadrant.T @ quadrant / 4.0, 7, True, None,
                      "I-criterion averaged over the four listed runs (0,0), (1,0), (0,1), (1,1) in coded units"))
    # region given by listed prediction runs that span every term: the whole 3 x 3 grid
    cases.append(case("prediction_runs_grid_n7", C2, C2.T @ C2 / 9.0, 7, True, None,
                      "I-criterion averaged over the nine grid runs (moment matrix of full rank)"))
    cases.append(case("forced_run", linear(coded), Bp, 4, True, linear(forced),
                      "Temperature 20..80, pH 4..8; forced run (35, 5); closed forms det 88, I 4/11"))

    # replicated design rows: fixed rows enter divided by sqrt(replicates)
    centre = quadratic(np.array([[0.0, 0.0]])) / math.sqrt(2.0)
    keep = ~np.all(g2 == 0, axis=1)
    cases.append(case("replicates2_centre", C2[keep], B2, 6, True, centre,
                      "3 x 3 grid without the centre (it is a fixed centre run); Replicates=2, CenterPoints=1"))

    # candidates alone cannot identify the model; the forced run supplies the rank
    low = linear(np.array([[-1, -1], [-1, 0], [-1, 1.0]]))
    cases.append(case("rank_from_forced_run", low, Bp, 2, True, linear(np.array([[1.0, 0.0]]))))

    # three-part mixture, quadratic model in the first two parts, {3,4} lattice
    comps = [c for c in itertools.product(range(5), repeat=3) if sum(c) == 4]
    # order of patworks.doe.design: compositions(total, parts), first part slowest
    lattice = np.array(sorted(comps), float) / 4
    Cm = quadratic(lattice[:, :2])
    Bm = moments_from_exponents(quadratic_exponents(2), lambda e: simplex_moment(e, 3))
    cases.append(case("mixture3_quadratic_n6", Cm, Bm, 6, True, None,
                      "optimum: the three vertices and three edge midpoints, det 2^-12"))

    # one continuous factor (3 levels) x one category with 3 labels, interaction model
    gc = grid([three, [1.0, 2.0, 3.0]])
    ind2, ind3 = (gc[:, 1] == 2).astype(float), (gc[:, 1] == 3).astype(float)
    Cc = np.column_stack([np.ones(9), gc[:, 0], ind2, ind3, gc[:, 0] * ind2, gc[:, 0] * ind3])
    Bc = np.array([[1, 0, 1 / 3, 1 / 3, 0, 0],
                   [0, 1 / 3, 0, 0, 1 / 9, 1 / 9],
                   [1 / 3, 0, 1 / 3, 0, 0, 0],
                   [1 / 3, 0, 0, 1 / 3, 0, 0],
                   [0, 1 / 9, 0, 0, 1 / 9, 0],
                   [0, 1 / 9, 0, 0, 0, 1 / 9]])
    cases.append(case("category_interaction_n6", Cc, Bc, 6, True))

    # ill-conditioned: three-part mixture with narrow ranges, lattice step 0.001
    lo, hi = np.array([.330, .330, .334]), np.array([.333, .333, .340])
    fine = np.array([c for c in itertools.product(range(330, 341), repeat=3) if sum(c) == 1000], float) / 1000
    fine = fine[np.all((fine >= lo - 1e-12) & (fine <= hi + 1e-12), axis=1)]
    Cn = quadratic(fine[:, :2])
    # enumerate on an orthonormal basis of the column space (the criterion order is the same)
    Q, R = np.linalg.qr(Cn)
    Qs = Q * math.sqrt(len(Cn))
    Rinv = np.linalg.inv(R / math.sqrt(len(Cn)))
    # moments: the average over the candidate rows (identity after orthonormalisation)
    Bn = Cn.T @ Cn / len(Cn)
    entry = case("narrow_mixture_n7", Qs, Rinv.T @ Bn @ Rinv, 7, True, None,
                 "C is the raw model matrix (condition number about 1.4e6); the enumeration used "
                 "its orthonormalised columns, which leaves the order of both criteria unchanged; "
                 "B is the average of f f' over the candidate rows")
    entry["C"] = Cn.tolist()
    entry["B"] = Bn.tolist()
    entry["ConditionNumberC"] = float(np.linalg.cond(Cn))
    best = [i - 1 for i in entry["OptimalD"][0]]
    entry["BestLogDet"] = float(2 * np.log(np.linalg.svd(Cn[best], compute_uv=False)).sum())
    # A moment matrix in raw coordinates carries errors of order cond(C)^2 * eps (about 1e-4
    # here), so this case is a D-criterion reference only.
    for key in ("BestI", "OptimalI", "NumOptimalI"):
        entry[key] = None
    cases.append(entry)

    closed = {
        "quadratic1_det": {"3": 4, "4": 8, "6": 32, "8": 72},
        "quadratic1_I": {"3": 4 / 5, "4": 8 / 15, "8": 4 / 15},
        "quadratic2_det_full_3x3": 5184,
        "linear3_det": {"4": 256, "8": 4096},
        "linear3_I": {"4": 1 / 2, "8": 1 / 4},
        "forced_run_det": 88,
        "forced_run_I": 4 / 11,
        "mixture3_quadratic_det": 2.0 ** -12,
        "continuous_D_optimum_quadratic2_det": None,
    }
    # checks of the closed forms against the enumeration
    byname = {c["Name"]: c for c in cases}
    for n, det in closed["quadratic1_det"].items():
        assert abs(math.exp(byname[f"quadratic1_n{n}"]["BestLogDet"]) - det) < 1e-9
    for n, value in closed["quadratic1_I"].items():
        assert abs(byname[f"quadratic1_n{n}"]["BestI"] - value) < 1e-12
    assert abs(math.exp(byname["quadratic2_n9_subset"]["BestLogDet"]) - 5184) < 1e-6
    for n, det in closed["linear3_det"].items():
        assert abs(math.exp(byname[f"linear3_n{n}"]["BestLogDet"]) - det) < 1e-8
        assert abs(byname[f"linear3_n{n}"]["BestI"] - closed["linear3_I"][n]) < 1e-12
    assert abs(math.exp(byname["forced_run"]["BestLogDet"]) - 88) < 1e-9
    assert abs(byname["forced_run"]["BestI"] - 4 / 11) < 1e-12
    assert byname["forced_run"]["OptimalD"] == [[1, 2, 5, 6]]
    assert abs(math.exp(byname["mixture3_quadratic_n6"]["BestLogDet"]) - 2.0 ** -12) < 1e-15

    # continuous D-optimal measure for the two-factor quadratic (multiplicative algorithm)
    w = np.full(9, 1 / 9)
    for _ in range(20000):
        M = C2.T @ (C2 * w[:, None])
        w = w * np.einsum("ij,ij->i", C2 @ np.linalg.inv(M), C2) / 6
    closed["continuous_D_optimum_quadratic2_det"] = float(np.linalg.det(C2.T @ (C2 * w[:, None])))
    closed["continuous_D_optimum_quadratic2_weights"] = w.tolist()

    # average prediction variance of the D-optimal 12-run designs (all four are mirror images)
    c12 = byname["quadratic2_n12_repeats"]
    values = []
    for sel in c12["OptimalD"]:
        X = C2[np.array(sel) - 1]
        values.append(float(np.trace(np.linalg.solve(X.T @ X, B2))))
    assert max(values) - min(values) < 1e-12
    closed["quadratic2_n12_average_variance_of_D_optimal"] = values[0]
    closed["quadratic2_n12_average_variance_of_I_optimal"] = c12["BestI"]
    # plan-level values of the replicated case: 2 x 6 design rows + 1 centre run = 13 runs
    rep = byname["replicates2_centre"]
    Crep, Frep = np.array(rep["C"]), np.array(rep["F"]) * math.sqrt(2.0)
    X = np.vstack([Crep[np.array(rep["OptimalD"][0]) - 1]] * 2 + [Frep])
    closed["replicates2_centre_plan_logdet"] = float(np.linalg.slogdet(X.T @ X)[1])
    X = np.vstack([Crep[np.array(rep["OptimalI"][0]) - 1]] * 2 + [Frep])
    closed["replicates2_centre_plan_average_variance"] = float(np.trace(np.linalg.solve(X.T @ X, B2)))
    assert abs(closed["replicates2_centre_plan_logdet"] - (rep["BestLogDet"] + 6 * math.log(2.0))) < 1e-10
    assert abs(closed["replicates2_centre_plan_average_variance"] - rep["BestI"] / 2) < 1e-12

    # diagnostics of two classical plans (closed forms)
    X4 = linear(grid([[-1.0, 1.0], [-1.0, 1.0]]))
    X9 = C2
    def diag(X, B, check):
        n, q = X.shape
        Minv = np.linalg.inv(X.T @ X)
        var = np.einsum("ij,ij->i", check @ Minv, check)
        return dict(DEfficiency=float(np.exp(np.linalg.slogdet(X.T @ X)[1] / q) / n),
                    AveragePredictionVariance=float(np.trace(Minv @ B)),
                    MaxPredictionVariance=float(var.max()), GEfficiency=float(q / (n * var.max())))
    closed["diagnostics_2x2_linear"] = diag(X4, Bp, linear(g2))
    closed["diagnostics_3x3_quadratic"] = diag(X9, B2, C2)
    assert abs(closed["diagnostics_2x2_linear"]["AveragePredictionVariance"] - 5 / 12) < 1e-14
    assert abs(closed["diagnostics_2x2_linear"]["MaxPredictionVariance"] - 3 / 4) < 1e-14
    assert abs(closed["diagnostics_3x3_quadratic"]["MaxPredictionVariance"] - 29 / 36) < 1e-12

    # fields that exist since 1.2.0, for the 2 x 2 factorial with the first-order model: X'X = 4 I
    s4 = np.linalg.svd(X4, compute_uv=False)
    lev4 = np.einsum("ij,ij->i", X4 @ np.linalg.inv(X4.T @ X4), X4)
    assert np.allclose(s4, 2.0) and np.allclose(lev4, 0.75) and np.allclose(X4.T @ X4, 4 * np.eye(3))
    closed["diagnostics_2x2_linear_existing_fields"] = dict(ConditionNumber=1.0, SingularValues=[2.0, 2.0, 2.0], Leverage=[0.75] * 4,
                                                             LogDetInformation=math.log(64.0), NormalizedTermGram=np.eye(3).tolist(),
                                                             Rank=3, NumTerms=3, NumRuns=4, ResidualDegreesOfFreedom=1)
    assert abs(np.linalg.slogdet(X4.T @ X4)[1] - math.log(64.0)) < 1e-14
    # largest prediction variance of the I-optimal 8-run design (repeats allowed): on the three-level
    # grid, and over the whole square by a dense search (401 x 401); the reported maximum lies between
    c8 = byname["quadratic2_n8_repeats"]
    fine = np.linspace(-1, 1, 401)
    dense = quadratic(np.array([[a, b] for a in fine for b in fine]))
    on_grid, on_square = [], []
    for sel in c8["OptimalI"]:                      # the optimal designs are mirror images of one another
        X8 = C2[np.array(sel) - 1]
        Minv8 = np.linalg.inv(X8.T @ X8)
        on_grid.append(float(np.einsum("ij,ij->i", C2 @ Minv8, C2).max()))
        on_square.append(float(np.einsum("ij,ij->i", dense @ Minv8, dense).max()))
    assert max(on_grid) - min(on_grid) < 1e-12 and max(on_square) - min(on_square) < 1e-12
    closed["quadratic2_n8_I_optimal_max_variance"] = dict(ThreeLevelGrid=on_grid[0], WholeSquare=on_square[0])

    # uniform moments on the triangle x1 + x2 <= 0 inside [-1, 1]^2 (first-order model)
    closed["triangle_moments_linear"] = [[1, -1 / 3, -1 / 3], [-1 / 3, 1 / 3, 0], [-1 / 3, 0, 1 / 3]]
    # uniform moments on the full three-part simplex
    closed["simplex3_moments"] = {"A": 1 / 3, "A2": 1 / 6, "AB": 1 / 12, "A3": 1 / 10, "A2B": 1 / 30,
                                  "A4": 1 / 15, "A3B": 1 / 60, "A2B2": 1 / 90}

    out = dict(Description="Exhaustive optima and closed forms for DOEOptimalDesignTest and "
                           "DOEExchangeEngineTest; written by make_doe_optimal_fixture.py",
               Tolerance=TOL, cases=cases, closedForms=closed)
    target = Path(__file__).resolve().parent / "doe_optimal_reference.json"
    target.write_text(json.dumps(out, indent=1) + "\n", encoding="utf-8")
    print("wrote", target)


if __name__ == "__main__":
    main()

"""Reference values for patworks.doe.internal.exchangeDesign, the region sample
and seeded plans of patworks.doe.design.

Self-contained and independent of MATLAB (numpy only). It holds a Python
implementation of the specification: modified Fedorov exchange (Cook and
Nachtsheim 1980) with Fedorov's (1972) determinant ratio on a whitened
candidate matrix; D phase, then for the I criterion a phase on
trace(inv(M) B); ridge 1e-2 while the unridged matrix has a reciprocal
condition of 1e-4 or less; starts and the region sample from Mersenne
Twister doubles only (numpy RandomState.random_sample gives the doubles of
MATLAB's rand for RandStream('mt19937ar','Seed',s), s > 0).

Sections of doe_exchange_reference.json (indices 1-based):
  Cases        exchange sequences from explicit starts (every accepted
               exchange, final design, status of every start)
  SeedStarts   the starts a Seed must give
  RegionCases  region samples (number of points, draws, moment matrix)
  DesignCases  SelectedCandidateIndices of patworks.doe.design for stated
               seeds

Before writing, the script asserts that
  * every recorded ratio or gain equals its direct recomputation from the two
    designs (1e-8 relative; ratios of ridge-phase exchanges against the
    ridged determinants);
  * the stored sequences do not change under 4-eps relative noise on the
    candidate matrix, an orthogonal change of basis or reversed columns;
  * for every case, several hundred further starts that need the ridge give
    identical sequences under noise;
  * no stored decision to use or drop the ridge is within 1 % of a limit;
  * every seeded plan is unchanged under noise.

Run:  python3 tests/fixtures/make_doe_exchange_fixture.py
"""
import itertools
import json
import math
import os
import numpy as np

# ---------------------------------------------------------------- schema, grid, model matrix, region moments
def schema(names, types=None, bounds=None, levels=None, groups=None):
    p = len(names)
    types = types or ["continuous"] * p
    out = []
    for k in range(p):
        b = None
        if bounds is not None:
            b = bounds[k]
        elif types[k] == "continuous":
            b = (-1.0, 1.0)
        elif types[k] == "mixture":
            b = (0.0, 1.0)
        lv = levels[k] if levels is not None else None
        g = ""
        if types[k] == "mixture":
            g = groups[k] if groups is not None else "mixture"
        out.append(dict(name=names[k], type=types[k], bounds=b, levels=lv, group=g))
    return out


def compositions(total, parts):
    if parts == 1:
        return [[total]]
    out = []
    for first in range(total + 1):
        for rest in compositions(total - first, parts - 1):
            out.append([first] + rest)
    return out


def grid_runs(sch, degree=3, three_levels=True):
    """Coded candidate grid of patworks.doe.design (rows = runs, first factor fastest)."""
    p = len(sch)
    units, columns = [], []
    handled = [False] * p
    for k in range(p):
        if handled[k]:
            continue
        f = sch[k]
        if f["type"] == "mixture":
            members = [i for i in range(p) if sch[i]["group"] == f["group"] and sch[i]["type"] == "mixture"]
            for i in members:
                handled[i] = True
            lat = np.array(compositions(degree, len(members)), float) / degree
            lo = np.array([sch[i]["bounds"][0] for i in members])
            hi = np.array([sch[i]["bounds"][1] for i in members])
            keep = np.all((lat >= lo - 1e-12) & (lat <= hi + 1e-12), axis=1)
            units.append(lat[keep])
            columns.append(members)
        else:
            handled[k] = True
            columns.append([k])
            if f["type"] == "categorical":
                vals = np.arange(1, len(f["levels"]) + 1, dtype=float)[:, None]
            else:
                phys = f["levels"]
                if phys is None:
                    phys = np.linspace(f["bounds"][0], f["bounds"][1], 3 if three_levels else 2)
                phys = np.asarray(phys, float)
                vals = (2 * (phys - f["bounds"][0]) / (f["bounds"][1] - f["bounds"][0]) - 1)[:, None]
            units.append(vals)
    coded = np.zeros((1, p))
    for vals, cols in zip(units, columns):
        prev = coded.shape[0]
        coded = np.tile(coded, (vals.shape[0], 1))
        coded[:, cols] = np.repeat(vals, prev, axis=0)
    return coded


def basis_info(sch):
    """Mirror of modelMatrix.m basis: returns list of (factor index, level or None)."""
    dropped = set()
    groups = []
    for f in sch:
        if f["type"] == "mixture" and f["group"] not in groups:
            groups.append(f["group"])
    for g in groups:
        members = [i for i, f in enumerate(sch) if f["group"] == g and f["type"] == "mixture"]
        dropped.add(members[-1])
    basis = []
    for k, f in enumerate(sch):
        if k in dropped:
            continue
        if f["type"] == "categorical":
            for level in range(2, len(f["levels"]) + 1):
                basis.append((k, level))
        else:
            basis.append((k, None))
    return basis


def model_terms(sch, model="linear"):
    basis = basis_info(sch)
    d = len(basis)
    category = [b[1] is not None for b in basis]
    source = [b[0] for b in basis]
    terms = [np.zeros(d, int)] + [row for row in np.eye(d, dtype=int)]
    if model != "linear":
        for left in range(d):
            for right in range(left + 1, d):
                if category[left] and category[right] and source[left] == source[right]:
                    continue
                row = np.zeros(d, int)
                row[[left, right]] = 1
                terms.append(row)
    if model == "quadratic":
        for k in range(d):
            if not category[k]:
                row = np.zeros(d, int)
                row[k] = 2
                terms.append(row)
    return np.array(terms, int)


def model_matrix(sch, coded, model="linear", terms=None):
    basis = basis_info(sch)
    coded = np.atleast_2d(np.asarray(coded, float))
    n = coded.shape[0]
    B = np.zeros((n, len(basis)))
    for c, (k, level) in enumerate(basis):
        if level is None:
            B[:, c] = coded[:, k]
        else:
            B[:, c] = (coded[:, k] == level).astype(float)
    if terms is None:
        terms = model_terms(sch, model)
    X = np.ones((n, terms.shape[0]))
    for t in range(terms.shape[0]):
        for c in np.nonzero(terms[t])[0]:
            X[:, t] *= B[:, c] ** terms[t, c]
    return X, terms


# ---------------------------------------------------------------- moments
def _even_moment(a):
    """E[x^a] for x ~ U(-1,1)."""
    return 0.0 if a % 2 else 1.0 / (a + 1)


def analytic_moments(sch, terms):
    """Moment matrix B[s,t] = E[f_s f_t] for the uniform distribution on the
    product region: continuous U(-1,1), categorical uniform over labels,
    mixture group uniform on the FULL simplex (bounds must be [0,1]).
    Closed forms: 1/(a+1) for even a; 1/L for a single indicator; Dirichlet(1)
    moments (m-1)! * prod(a_i!) / (m-1+sum a)! for a simplex with m parts."""
    basis = basis_info(sch)
    q = terms.shape[0]
    B = np.ones((q, q))
    # blocks: one per continuous factor, per categorical factor, per mixture group
    cont = [(c,) for c, (k, lv) in enumerate(basis) if lv is None and sch[k]["type"] == "continuous"]
    cat = {}
    mix = {}
    for c, (k, lv) in enumerate(basis):
        if lv is not None:
            cat.setdefault(k, []).append(c)
        elif sch[k]["type"] == "mixture":
            mix.setdefault(sch[k]["group"], []).append(c)
    for s in range(q):
        for t in range(q):
            e = terms[s] + terms[t]
            val = 1.0
            for (c,) in cont:
                val *= _even_moment(int(e[c]))
            for k, cols in cat.items():
                active = sum(1 for c in cols if e[c] > 0)
                L = len(sch[k]["levels"])
                if active == 1:
                    val *= 1.0 / L
                elif active > 1:
                    val *= 0.0
            for g, cols in mix.items():
                m = len(cols) + 1  # parts in the group (one dropped)
                a = [int(e[c]) for c in cols]
                num = math.factorial(m - 1)
                for ai in a:
                    num *= math.factorial(ai)
                val *= num / math.factorial(m - 1 + sum(a))
            B[s, t] = val
    return B



# ---------------------------------------------------------------- region sample
SAMPLE_SEED = 5489          # fixed; never the caller's stream
SAMPLE_TARGET = 20000       # points wanted
SAMPLE_BATCH = 20000        # draws per batch
SAMPLE_MAX_DRAWS = 2_000_000
SAMPLE_MAX_CALLBACK_ROWS = 200_000   # rows sent through ConstraintFcn at most (plus the batch that crosses it)
SAMPLE_MINIMUM = 2000       # fewer accepted points: the sample is not used


def decode(sch, X):
    """Physical values as FactorSchema.decode computes them (continuous factors)."""
    P = np.array(X, float)
    for k, f in enumerate(sch):
        if f["type"] == "continuous":
            P[:, k] = f["bounds"][0] + (X[:, k] + 1.0) * (f["bounds"][1] - f["bounds"][0]) / 2.0
    return P


def sample_region(sch, constraint=None):
    """Uniform sample of the feasible region, coded. One uniform double per
    factor and row: U = rand(stream, batch, p) in MATLAB (column-major), here
    RandomState.random_sample((p, batch)).T. Continuous 2u-1; category
    min(floor(L u), L-1)+1; mixture group lower + (1-sum(lower)) * e/sum(e)
    with e = -log(u), rejected when a part exceeds its upper bound by more than
    1e-12. The constraint (callable on the PHYSICAL array of the rows inside
    the bounds) is applied last. Stops when the accepted share so far cannot
    reach SAMPLE_MINIMUM within the remaining budget.
    Returns (coded rows, draws, callback rows, enough)."""
    rs = np.random.RandomState(SAMPLE_SEED)
    p = len(sch)
    groups = []
    for f in sch:
        if f["type"] == "mixture" and f["group"] not in groups:
            groups.append(f["group"])
    out = []
    got = drawn = callback_rows = 0
    while got < SAMPLE_TARGET and drawn < SAMPLE_MAX_DRAWS and callback_rows < SAMPLE_MAX_CALLBACK_ROWS:
        U = rs.random_sample((p, SAMPLE_BATCH)).T
        X = np.zeros((SAMPLE_BATCH, p))
        ok = np.ones(SAMPLE_BATCH, bool)
        for k, f in enumerate(sch):
            if f["type"] == "continuous":
                X[:, k] = 2 * U[:, k] - 1
            elif f["type"] == "categorical":
                L = len(f["levels"])
                X[:, k] = np.minimum(np.floor(U[:, k] * L), L - 1) + 1
        for g in groups:
            members = [i for i, f in enumerate(sch) if f["group"] == g and f["type"] == "mixture"]
            lo = np.array([sch[i]["bounds"][0] for i in members])
            hi = np.array([sch[i]["bounds"][1] for i in members])
            E = -np.log(U[:, members])
            V = lo + (1 - lo.sum()) * (E / E.sum(axis=1, keepdims=True))
            ok &= np.all(V <= hi + 1e-12, axis=1)
            X[:, members] = V
        rows = X[ok]
        if constraint is not None and len(rows):
            callback_rows += len(rows)
            rows = rows[constraint(decode(sch, rows))]
        out.append(rows)
        got += len(rows)
        drawn += SAMPLE_BATCH
        reach = got + got / drawn * (SAMPLE_MAX_DRAWS - drawn)
        if constraint is not None and callback_rows:
            reach = min(reach, got + got / callback_rows * max(SAMPLE_MAX_CALLBACK_ROWS - callback_rows, 0))
        if reach < SAMPLE_MINIMUM:
            break
    X = np.vstack(out)[:SAMPLE_TARGET]
    return X, drawn, callback_rows, len(X) >= SAMPLE_MINIMUM

# ---------------------------------------------------------------- problems
def cartesian_neighbors(levels_per_factor):
    """For a full Cartesian grid in gridRuns order (first factor fastest):
    neighbors(index) = indices that differ in exactly one coordinate (plus self)."""
    radices = np.array(levels_per_factor)
    strides = np.concatenate([[1], np.cumprod(radices)[:-1]])

    def neighbors(index):
        digits = (index // strides) % radices
        out = [index]
        for c, r in enumerate(radices):
            base = index - digits[c] * strides[c]
            out.extend(base + v * strides[c] for v in range(r) if v != digits[c])
        return np.array(out)
    return neighbors


def problem(name):
    P = dict(name=name, F=None, neighbors=None, avoid_dup=True, B=None)
    if name == "guide-mixture-process":       # the example of docs/DOE.md
        s = schema(["Temperature", "pH", "Water", "Ethanol", "Acetone"],
                   types=["continuous", "continuous", "mixture", "mixture", "mixture"],
                   bounds=[(20, 80), (4, 8), (.2, .8), (0, .8), (0, .8)])
        g = grid_runs(s, degree=5)
        keep = ~((decode(s, g)[:, 0] > 70) & (g[:, 4] > .5))
        P.update(schema=s, grid=g, keep=keep, coded=g[keep], model="linear", n=16)
        P["constraint"] = lambda X: ~((X[:, 0] > 70) & (X[:, 4] > .5))     # physical: Temperature, ..., Acetone
    elif name == "guide-mixture-process-quadratic":
        P = problem("guide-mixture-process")
        del P["C"], P["terms"]
        P.update(name=name, model="quadratic", n=20)
    elif name == "lesson-21x21-quadratic":    # examples/learn/experimentalDesignPlanning.m
        s = schema(["Temperature", "pH"], bounds=[(30, 70), (5, 7)])
        a = np.linspace(-1, 1, 21)
        T, PH = np.meshgrid(a, a)
        g = np.column_stack([T.ravel(order="F"), PH.ravel(order="F")])
        P.update(schema=s, coded=g, model="quadratic", n=12)
    elif name.startswith("cube"):             # cube-K-MODEL-N
        _, k, model, n = name.split("-")
        k, n = int(k), int(n)
        s = schema([f"x{i+1}" for i in range(k)])
        g = grid_runs(s)
        P.update(schema=s, coded=g, model=model, n=n, neighbors=cartesian_neighbors([3] * k))
    elif name == "mixed-process-category-mixture":
        s = schema(["T", "P", "S", "Cat", "A", "B", "C"],
                   types=["continuous"] * 3 + ["categorical"] + ["mixture"] * 3,
                   bounds=[(0, 1)] * 3 + [None] + [(.1, .7), (.1, .7), (0, .6)],
                   levels=[None] * 3 + [["a", "b", "c"]] + [None] * 3)
        g = grid_runs(s, degree=10)
        P.update(schema=s, coded=g, model="quadratic", n=40)
    else:
        raise KeyError(name)
    if "C" not in P:
        P["C"], P["terms"] = model_matrix(P["schema"], P["coded"], P["model"])
    return P



def region_moments(P):
    """Moment matrix of the feasible region: analytic when the region is a
    plain product (no constraint, every mixture part bounded by [0, 1]),
    sampled otherwise. Returns (B, source, region rows or None)."""
    s = P["schema"]
    plain = P.get("constraint") is None and all(
        f["type"] != "mixture" or tuple(f["bounds"]) == (0.0, 1.0) for f in s)
    if plain:
        return analytic_moments(s, P["terms"]), "analytic", None
    X, drawn, _, enough = sample_region(s, P.get("constraint"))
    assert enough
    Fm, _ = model_matrix(s, X, terms=P["terms"])
    return Fm.T @ Fm / Fm.shape[0], "sampled", Fm

# ---------------------------------------------------------------- the search
ACCEPT = 1e-9        # an exchange must raise det (or lower I) by more than this, relatively
TIE = 1e-9           # candidates within this relative band of the best count as tied
RIDGE = 1e-2         # added to the whitened information matrix while it is poorly conditioned
COND_LIMIT = 1e-4    # the ridge is on while the reciprocal condition of the unridged matrix <= this
SINGULAR = 1e-12     # reciprocal condition at or below which a design cannot be used
MIN_RATIO = 1e-8     # I phase: refuse an exchange that divides det by more than 1/MIN_RATIO
MAX_PASSES = 100


def recip_cond(M):
    """Reciprocal 2-norm condition of a symmetric matrix from its eigenvalues
    (MATLAB: e = eig((M+M')/2); max(min(e),0)/max(e)). Not LAPACK's rcond
    estimate: the value decides whether the ridge is used, so it has to be the
    same number in every implementation."""
    e = np.linalg.eigvalsh((M + M.T) / 2.0)
    return max(e[0], 0.0) / e[-1] if e[-1] > 0 else 0.0


def _refresh(Cw, Fw, sel, ridge):
    q = Cw.shape[1]
    X = Cw[sel]
    M = Fw.T @ Fw + X.T @ X + ridge * np.eye(q)
    L = np.linalg.cholesky(M)                 # raises when not positive definite
    Linv = np.linalg.solve(L, np.eye(q))
    Minv = Linv.T @ Linv
    Z = Cw @ Minv
    d = np.einsum("ij,ij->i", Z, Cw)
    return Minv, Z, d


def _apply(Cw, Minv, d, zi, di, v, j, ratio_j):
    """Rank-2 update for design row x_i -> candidate x_j."""
    xj = Cw[j]
    zj = Minv @ xj
    dj = float(xj @ zj)
    dji = float(v[j])
    g11, g12, g22 = (di - 1.0) / -ratio_j, -dji / -ratio_j, (1.0 + dj) / -ratio_j
    u = Cw @ zj
    d = d - (g11 * u * u + 2.0 * g12 * u * v + g22 * v * v)
    P = np.column_stack([zj, zi])
    Minv = Minv - P @ np.array([[g11, g12], [g12, g22]]) @ P.T
    Minv = (Minv + Minv.T) / 2.0
    return Minv, d, (g11, g12, g22), u


def _phase_d(Cw, Fw, sel, avoid, max_passes, trace, decisions):
    """status: converged | max-passes | failed"""
    N, q = Cw.shape
    n = len(sel)
    in_design = np.zeros(N, bool)
    in_design[sel] = True
    rc = recip_cond(Fw.T @ Fw + Cw[sel].T @ Cw[sel])
    decisions.append(rc)
    ridge = RIDGE if rc <= COND_LIMIT else 0.0
    used_ridge = ridge > 0
    passes = exchanges = 0
    status = "max-passes"
    for _ in range(max_passes):
        passes += 1
        try:
            Minv, _, d = _refresh(Cw, Fw, sel, ridge)
        except np.linalg.LinAlgError:
            status = "failed"
            break
        changed = 0
        for pos in range(n):
            xi = Cw[sel[pos]]
            zi = Minv @ xi
            di = float(xi @ zi)
            v = Cw @ zi
            ratio = (1.0 + d) * (1.0 - di) + v * v
            if avoid:
                ratio[in_design] = -np.inf
            top = ratio.max()
            if not top > 1.0 + ACCEPT:
                continue
            j = int(np.argmax(ratio >= top - TIE * top))
            Minv, d, _, _ = _apply(Cw, Minv, d, zi, di, v, j, ratio[j])
            trace.append(("d", pos, int(sel[pos]), j, float(ratio[j]), ridge > 0))
            in_design[sel[pos]] = np.count_nonzero(sel == sel[pos]) > 1
            in_design[j] = True
            sel[pos] = j
            changed += 1
        exchanges += changed
        if ridge > 0:
            rc = recip_cond(Fw.T @ Fw + Cw[sel].T @ Cw[sel])
            decisions.append(rc)
            if rc > COND_LIMIT:
                ridge = 0.0                   # well conditioned: plain passes from here
            elif changed == 0:
                if rc > SINGULAR:
                    ridge = 0.0               # estimable and nothing left to gain with the ridge
                else:
                    status = "failed"
                    break
        elif changed == 0:
            status = "converged"
            break
    if status == "max-passes" and ridge > 0:
        status = "failed"                     # stopped with the ridge still on
    return sel, passes, exchanges, status, used_ridge


def _phase_i(Cw, Fw, Bw, sel, avoid, max_passes, trace):
    """status: converged | max-passes | failed"""
    N, q = Cw.shape
    n = len(sel)
    in_design = np.zeros(N, bool)
    in_design[sel] = True
    passes = exchanges = 0
    status = "max-passes"
    tracked = None
    for _ in range(max_passes):
        passes += 1
        if recip_cond(Fw.T @ Fw + Cw[sel].T @ Cw[sel]) <= SINGULAR:
            return sel, passes, exchanges, "failed", np.nan
        try:
            Minv, Z, d = _refresh(Cw, Fw, sel, 0.0)
        except np.linalg.LinAlgError:
            return sel, passes, exchanges, "failed", np.nan
        phi = np.einsum("ij,ij->i", Z @ Bw, Z)
        crit = float(np.sum(Minv * Bw))
        tracked = crit if tracked is None else tracked
        changed = 0
        for pos in range(n):
            xi = Cw[sel[pos]]
            zi = Minv @ xi
            di = float(xi @ zi)
            v = Cw @ zi
            bzi = Bw @ zi
            pii = float(zi @ bzi)
            w = Cw @ (Minv @ bzi)
            ratio = (1.0 + d) * (1.0 - di) + v * v
            ok = ratio >= MIN_RATIO
            gain = np.full(N, -np.inf)
            gain[ok] = ((1.0 - di) * phi[ok] + 2.0 * v[ok] * w[ok] - (1.0 + d[ok]) * pii) / ratio[ok]
            if avoid:
                gain[in_design] = -np.inf
            top = gain.max()
            if not top > ACCEPT * crit:
                continue
            j = int(np.argmax(gain >= top - TIE * crit))
            zj0 = Minv @ Cw[j]
            a = Cw @ (Minv @ (Bw @ zj0))
            pjj = float(zj0 @ (Bw @ zj0))
            pji = float(zj0 @ bzi)
            Minv, d, (g11, g12, g22), u = _apply(Cw, Minv, d, zi, di, v, j, ratio[j])
            g1 = g11 * u + g12 * v
            g2 = g12 * u + g22 * v
            phi = phi - 2.0 * (g1 * a + g2 * w) + g1 * g1 * pjj + 2.0 * g1 * g2 * pji + g2 * g2 * pii
            trace.append(("i", pos, int(sel[pos]), j, float(gain[j]), False))
            crit -= gain[j]
            tracked -= gain[j]
            in_design[sel[pos]] = np.count_nonzero(sel == sel[pos]) > 1
            in_design[j] = True
            sel[pos] = j
            changed += 1
        exchanges += changed
        if changed == 0:
            status = "converged"
            break
    return sel, passes, exchanges, status, tracked


def draw_starts(seed, N, n, num_starts, avoid_duplicates):
    """Starts from uniform doubles only, all drawn before any search.
    Without repeats: the first n positions of the ascending (stable) sort of N
    doubles; MATLAB: [~,order] = sort(rand(stream,N,1)); order(1:n).
    With repeats: MATLAB min(floor(N*rand(stream,n,1)),N-1)+1.
    seed: int > 0, or a RandomState that continues."""
    rs = seed if isinstance(seed, np.random.RandomState) else np.random.RandomState(int(seed))
    starts = []
    for _ in range(num_starts):
        if avoid_duplicates:
            starts.append(np.argsort(rs.random_sample(N), kind="stable")[:n])
        else:
            starts.append(np.minimum(np.floor(N * rs.random_sample(n)), N - 1).astype(int))
    return starts


def whiten(C, F):
    A = np.vstack([C, F])
    R = np.linalg.qr(A, mode="r")
    diag = np.abs(np.diag(R))
    q = C.shape[1]
    if R.shape[0] < q or diag.min() <= max(A.shape) * np.finfo(float).eps * diag.max():
        raise ValueError("patworks:doe:RankDeficient")
    scale = np.sqrt(A.shape[0])
    Cw = scale * np.linalg.solve(R.T, C.T).T
    Fw = scale * np.linalg.solve(R.T, F.T).T if len(F) else F
    offset = 2.0 * np.log(diag).sum() - q * np.log(A.shape[0])
    return Cw, Fw, R, scale, offset


def exchange_design(C, n, fixed=None, criterion="d", moments=None, region_rows=None,
                    avoid_duplicates=True, num_starts=10, seed=2300, starts=None, trace=None,
                    max_passes=MAX_PASSES):
    """Returns (selected sorted 0-based indices, info)."""
    C = np.asarray(C, float)
    N, q = C.shape
    F = np.zeros((0, q)) if fixed is None else np.asarray(fixed, float).reshape(-1, q)
    Cw, Fw, R, scale, offset = whiten(C, F)
    Bw = None
    info = dict(Values=[], Passes=[], Exchanges=[], Converged=[], Status=[], RidgeStarts=0, FailedStarts=0,
                BestStart=-1, Tracked=[], Decisions=[], UsedRidge=[],
                CandidateCondition=float(np.linalg.cond(R)))
    if criterion == "i":
        if region_rows is not None:
            Zr = scale * np.linalg.solve(R.T, np.asarray(region_rows, float).T).T
            Bw = Zr.T @ Zr / Zr.shape[0]
        else:
            Rinv = np.linalg.inv(R)
            Bw = scale ** 2 * Rinv.T @ np.asarray(moments, float) @ Rinv
        Bw = (Bw + Bw.T) / 2.0
        eb = np.linalg.eigvalsh(Bw)
        info["MomentRank"] = int(np.sum(eb > q * np.finfo(float).eps * eb[-1]))
    if starts is None:
        starts = draw_starts(seed, N, n, num_starts, avoid_duplicates)
    info["Starts"] = [np.array(s, int).copy() for s in starts]
    best_value, best_sel = -np.inf, None
    for k, start in enumerate(starts):
        sel = np.array(start, int)
        start_trace, decisions = [], []
        if trace is not None:
            trace.append(start_trace)
        sel, passes, exchanges, status, used_ridge = _phase_d(Cw, Fw, sel, avoid_duplicates, max_passes, start_trace, decisions)
        info["RidgeStarts"] += int(used_ridge)
        value, tracked = -np.inf, np.nan
        if status != "failed" and criterion == "i":
            sel, p2, e2, status2, tracked = _phase_i(Cw, Fw, Bw, sel, avoid_duplicates, max_passes, start_trace)
            passes += p2
            exchanges += e2
            status = status2 if status == "converged" or status2 == "failed" else status
        if status != "failed":
            Xf = np.vstack([Cw[sel], Fw])                      # direct evaluation, not the tracked value
            if recip_cond(Xf.T @ Xf) <= SINGULAR:
                status = "failed"
            else:
                Rf = np.linalg.qr(Xf, mode="r")
                if criterion == "d":
                    value = 2.0 * np.log(np.abs(np.diag(Rf))).sum() + offset
                else:
                    T = np.linalg.solve(Rf.T, np.eye(q))
                    value = -float(np.sum((T.T @ T) * Bw))
        failed = status == "failed"
        info["FailedStarts"] += int(failed)
        info["Values"].append(np.nan if failed else (value if criterion == "d" else -value))
        info["Tracked"].append(np.nan if failed else tracked)
        info["Passes"].append(passes)
        info["Exchanges"].append(exchanges)
        info["Converged"].append(status == "converged")
        info["Status"].append(status)
        info["Decisions"].append(decisions)
        info["UsedRidge"].append(bool(used_ridge))
        if not failed and (best_sel is None or value > best_value + TIE * max(1.0, abs(best_value))):
            best_value, best_sel = value, np.sort(sel)
            info["BestStart"] = k
    if best_sel is None:
        raise ValueError("patworks:doe:RankDeficient")
    return best_sel, info

# ---------------------------------------------------------------- checks used while building the fixture
EPS = np.finfo(float).eps


def steps(trace):
    return [[x[:4] for x in t] for t in trace]


def direct_values(C, F, B, start, start_trace):
    """Recompute every traced exchange directly from the two designs: det ratio (of the ridged
    whitened matrices for a ridge-phase exchange) and the difference of trace(inv(M) B)."""
    Cw, Fw, _, _, _ = whiten(C, F)
    q = C.shape[1]
    sel = np.array(start)
    out = []
    for phase, pos, old, new, value, ridge in start_trace:
        assert sel[pos] == old
        before = sel.copy()
        sel[pos] = new
        if phase == "d":
            if ridge:
                Mb = Fw.T @ Fw + Cw[before].T @ Cw[before] + RIDGE * np.eye(q)
                Ma = Fw.T @ Fw + Cw[sel].T @ Cw[sel] + RIDGE * np.eye(q)
            else:
                Xb, Xa = np.vstack([C[before], F]), np.vstack([C[sel], F])
                Mb, Ma = Xb.T @ Xb, Xa.T @ Xa
            out.append(float(np.exp(np.linalg.slogdet(Ma)[1] - np.linalg.slogdet(Mb)[1])))
        else:
            Xb, Xa = np.vstack([C[before], F]), np.vstack([C[sel], F])
            out.append(float(np.trace(np.linalg.solve(Xb.T @ Xb, B)) - np.trace(np.linalg.solve(Xa.T @ Xa, B))))
    return out


def noisy(C, t):
    return C * (1 + np.random.default_rng(50 + t).uniform(-4 * EPS, 4 * EPS, C.shape))


def run(C, n, F, crit, B, avoid, starts, max_passes=MAX_PASSES):
    trace = []
    sel, info = exchange_design(C, n, F, crit, B, None, avoid, len(starts), None, [s.copy() for s in starts], trace, max_passes)
    return sel, info, trace


# ---------------------------------------------------------------- problems with fixed rows, region cases, the design mirror
def quad2_fixed():
    """3 x 3 grid without the two fixed settings; fixed rows: centre run and a forced run (0.5, -0.5),
    Replicates = 2, so they enter divided by sqrt(2)."""
    s = schema(["x1", "x2"])
    g = grid_runs(s)
    g = g[~np.all(g == 0, axis=1)]
    C, terms = model_matrix(s, g, "quadratic")
    F = model_matrix(s, np.array([[0.5, -0.5], [0.0, 0.0]]), terms=terms)[0] / math.sqrt(2.0)
    return dict(schema=s, C=C, terms=terms, F=F, n=6)


def quad3_fixed():
    """3^3 grid without the centre; one fixed centre run; 9 further runs: saturated (9 + 1 = 10 terms)."""
    s = schema(["x1", "x2", "x3"])
    g = grid_runs(s)
    g = g[~np.all(g == 0, axis=1)]
    C, terms = model_matrix(s, g, "quadratic")
    F = model_matrix(s, np.zeros((1, 3)), terms=terms)[0]
    return dict(schema=s, C=C, terms=terms, F=F, n=9)


def region_case(name, sch, model, constraint=None, note=""):
    X, drawn, callback_rows, enough = sample_region(sch, constraint)
    entry = dict(Name=name, Note=note, Enough=bool(enough), NumPoints=int(len(X)) if enough else 0, NumAccepted=int(len(X)),
                 NumDraws=int(drawn), NumConstraintRows=int(callback_rows))
    if enough:
        Fm, terms = model_matrix(sch, X, model)
        entry["Moments"] = (Fm.T @ Fm / len(X)).tolist()
        lo = np.array([f["bounds"][0] if f["type"] == "mixture" else -np.inf for f in sch])
        hi = np.array([f["bounds"][1] if f["type"] == "mixture" else np.inf for f in sch])
        assert np.all(X >= lo - 1e-12) and np.all(X <= hi + 1e-12)
    print(f"region {name:28s}: accepted {len(X):5d}, draws {drawn:7d}, rows through the constraint {callback_rows:6d}, used {enough}")
    return entry


def design_reference(sch, family, num_runs, model, seed, num_starts, avoid, forced=None, center_points=0, replicates=1,
                     degree=3, constraint=None, C_noise=None, candidates=None, prediction=None):
    """Mirror of the optimal branch of patworks.doe.design up to the selected candidates.
    forced, candidates, prediction: coded rows. Continuous factors only for center_points (the centre is coded 0).
    Returns SelectedCandidateIndices (1-based, rows of the candidate table or grid before filtering),
    the search info, the region source, the candidate count and the plan's model matrix
    [forced; design rows repeated Replicates times; centre]."""
    grid = grid_runs(sch, degree) if candidates is None else np.asarray(candidates, float)
    original = np.arange(len(grid))
    if constraint is not None:
        mask = constraint(decode(sch, grid))
        grid, original = grid[mask], original[mask]
    _, first = np.unique(grid, axis=0, return_index=True)                 # unique(...,'rows','stable')
    first = np.sort(first)
    grid, original = grid[first], original[first]
    p = len(sch)
    forced = np.zeros((0, p)) if forced is None else np.asarray(forced, float).reshape(-1, p)
    assert center_points == 0 or all(f["type"] == "continuous" for f in sch)
    centre = np.zeros((center_points, p))
    fixed = np.vstack([forced, centre])
    C, terms = model_matrix(sch, grid, model)
    Fm = model_matrix(sch, fixed, terms=terms)[0] if len(fixed) else np.zeros((0, C.shape[1]))
    if avoid and len(fixed):
        keep = ~np.array([any(np.array_equal(row, f) for f in fixed) for row in grid])
        grid, C, original = grid[keep], C[keep], original[keep]
    additional = (num_runs - len(fixed)) // replicates
    assert additional * replicates + len(fixed) == num_runs
    moments = rows = None
    source = "none"
    if prediction is not None:
        rows, source = model_matrix(sch, np.asarray(prediction, float), terms=terms)[0], "prediction-runs"
    else:
        plain = constraint is None and all(f["type"] != "mixture" or tuple(f["bounds"]) == (0.0, 1.0) for f in sch)
        if plain:
            moments, source = analytic_moments(sch, terms), "analytic"
        else:
            X, _, _, enough = sample_region(sch, constraint)
            assert enough
            rows, source = model_matrix(sch, X, terms=terms)[0], "sampled"
    Cs = C if C_noise is None else C * (1 + np.random.default_rng(50 + C_noise).uniform(-4 * EPS, 4 * EPS, C.shape))
    if family == "d":
        sel, info = exchange_design(Cs, additional, Fm / math.sqrt(replicates), "d", None, None, avoid, num_starts, seed)
    else:
        sel, info = exchange_design(Cs, additional, Fm / math.sqrt(replicates), "i", moments, rows, avoid, num_starts, seed)
    plan_matrix = np.vstack([Fm[:len(forced)]] + [C[sel]] * replicates + [Fm[len(forced):]])
    region_B = moments if moments is not None else rows.T @ rows / len(rows)
    Rp = np.linalg.qr(plan_matrix, mode="r")                  # as diagnostics does: QR, never X'X
    Tp = np.linalg.solve(Rp.T, np.eye(Rp.shape[0]))
    info["PlanLogDet"] = float(2.0 * np.log(np.abs(np.diag(Rp))).sum())
    info["PlanAverageVariance"] = float(np.sum((Tp.T @ Tp) * region_B))
    return [int(v) + 1 for v in original[sel]], info, source, len(grid)


# ---------------------------------------------------------------- the fixture
def main():
    SEQUENCE_CASES = [
        # name, problem, criterion, AvoidDuplicates, starts stored, MaxPasses
        ("quadratic2_3x3_n8", "cube-2-quadratic-8", "i", True, 3, MAX_PASSES),
        ("quadratic2_3x3_n8_repeats", "cube-2-quadratic-8", "i", False, 4, MAX_PASSES),
        ("quadratic2_3x3_n6_repeats", "cube-2-quadratic-6", "i", False, 4, MAX_PASSES),
        ("quadratic3_n14", "cube-3-quadratic-14", "i", True, 3, MAX_PASSES),
        ("quadratic3_n10_saturated_repeats", "cube-3-quadratic-10", "d", False, 4, MAX_PASSES),
        ("quadratic4_n20", "cube-4-quadratic-20", "i", True, 2, MAX_PASSES),
        ("interactions5_n16_saturated", "cube-5-interactions-16", "d", True, 4, MAX_PASSES),
        ("mixture_process_quadratic_n20", "guide-mixture-process-quadratic", "i", True, 2, MAX_PASSES),
        ("mixture_process_quadratic_n15_saturated", "guide-mixture-process-quadratic", "d", True, 3, MAX_PASSES),
        ("quadratic2_fixed_rows_n6", quad2_fixed, "i", True, 3, MAX_PASSES),
        ("quadratic3_fixed_row_n9_saturated", quad3_fixed, "d", True, 4, MAX_PASSES),
        ("quadratic4_n20_one_pass", "cube-4-quadratic-20", "d", True, 2, 1),
    ]
    N_OVERRIDE = {"mixture_process_quadratic_n15_saturated": 15}

    cases = []
    summary = dict(starts=0, ridge_starts=0, exchanges=0, ridge_exchanges=0, extra_ridge_starts=0, extra_starts=0)
    for name, prob, crit, avoid, nstarts, max_passes in SEQUENCE_CASES:
        P = prob() if callable(prob) else problem(prob)
        C = P["C"]
        n = N_OVERRIDE.get(name, P["n"])
        N, q = C.shape
        F = P.get("F")
        F = np.zeros((0, q)) if F is None else F
        if callable(prob):
            B, source = analytic_moments(P["schema"], P["terms"]), "analytic"
        else:
            B, source, _ = region_moments(P)
        seed = 100 + len(name) * 7 + n
        starts = draw_starts(seed, N, n, nstarts, avoid)
        sel, info, trace = run(C, n, F, crit, B, avoid, starts, max_passes)
        # (a) last-bit noise on the stored starts
        for t in range(6):
            sel2, info2, tr2 = run(noisy(C, t), n, F, crit, B, avoid, starts, max_passes)
            assert steps(tr2) == steps(trace) and list(sel2) == list(sel) and info2["Status"] == info["Status"], (name, "noise", t)
        # (b) orthogonal change of basis, (c) reversed columns
        Q = np.linalg.qr(np.random.default_rng(9).normal(size=(q, q)))[0]
        for label, T in (("rotation", Q), ("reversed", np.eye(q)[::-1])):
            sel3, info3, tr3 = run(C @ T, n, F @ T, crit, T.T @ B @ T, avoid, starts, max_passes)
            assert steps(tr3) == steps(trace) and list(sel3) == list(sel), (name, label)
        # (d) no stored ridge decision close to a limit
        for decisions in info["Decisions"]:
            for rc in decisions:
                for limit in (COND_LIMIT, SINGULAR):
                    assert not (limit / 1.01 < rc < limit * 1.01), (name, "ridge decision near a limit", rc)
        # (e) several hundred further starts that need the ridge: identical sequences under noise
        extra_ridge = extra_total = 0
        rs = np.random.RandomState(4242)
        while extra_ridge < 300 and extra_total < 900:
            more = draw_starts(rs, N, n, 30, avoid)
            _, info_m, tr_m = run(C, n, F, crit, B, avoid, more, max_passes)
            keep = [k for k in range(len(more)) if info_m["UsedRidge"][k]]
            extra_total += len(more)
            if not keep:
                continue
            chosen = [more[k] for k in keep]
            _, info_b, tr_b = run(C, n, F, crit, B, avoid, chosen, max_passes)
            for t in range(2):
                _, info_n, tr_n = run(noisy(C, t), n, F, crit, B, avoid, chosen, max_passes)
                assert steps(tr_n) == steps(tr_b) and info_n["Status"] == info_b["Status"], (name, "ridge starts under noise")
            extra_ridge += len(chosen)
        per_start = []
        worst = 0.0
        for k, start in enumerate(starts):
            direct = direct_values(C, F, B, start, trace[k])
            for step, value in zip(trace[k], direct):
                worst = max(worst, abs(step[4] - value) / abs(value))
            final = np.array(start)
            for step in trace[k]:
                final[step[1]] = step[3]
            per_start.append(dict(Start=[int(v) + 1 for v in start],
                                  Exchanges=[[1 if step[0] == "d" else 2, step[1] + 1, step[2] + 1, step[3] + 1] for step in trace[k]],
                                  Values=direct,
                                  RidgePhase=[bool(step[5]) for step in trace[k]],
                                  UsedRidge=info["UsedRidge"][k],
                                  Final=sorted(int(v) + 1 for v in final),
                                  Status=info["Status"][k],
                                  Criterion=None if info["Status"][k] == "failed" else float(info["Values"][k]),
                                  Passes=int(info["Passes"][k]), Converged=bool(info["Converged"][k])))
        assert worst < 1e-8, (name, worst)
        if max_passes == 1:
            assert not any(info["UsedRidge"]) and info["Status"][info["BestStart"]] == "max-passes"
            full = run(C, n, F, crit, B, avoid, starts)[1]
            assert all(p > 1 for p in full["Passes"])          # the unrestricted search needs more passes
        n_ridge_ex = sum(step[5] for t in trace for step in t)
        summary["starts"] += nstarts; summary["ridge_starts"] += info["RidgeStarts"]
        summary["exchanges"] += sum(len(t) for t in trace); summary["ridge_exchanges"] += n_ridge_ex
        summary["extra_ridge_starts"] += extra_ridge; summary["extra_starts"] += extra_total
        print(f"{name:40s} N={N:4d} q={q:2d} n={n:2d} f={len(F)} {crit} MaxPasses={max_passes:3d}: exchanges per start {[len(t) for t in trace]}, "
              f"starts with ridge {info['RidgeStarts']}/{nstarts}, status {sorted(set(info['Status']))}, best start {info['BestStart'] + 1}; "
              f"ratio/gain vs direct {worst:.1e}; further ridge starts identical under noise {extra_ridge} (of {extra_total} drawn)")
        cases.append(dict(Name=name, Criterion=crit, AvoidDuplicates=avoid, n=n, MaxPasses=max_passes, C=C.tolist(), F=F.tolist(), B=B.tolist(),
                          MomentsSource=source, Starts=per_start, Selected=[int(v) + 1 for v in sel], BestStart=int(info["BestStart"]) + 1,
                          RidgeStarts=int(info["RidgeStarts"]), FailedStarts=int(info["FailedStarts"]),
                          CandidateCondition=info["CandidateCondition"]))
    print("sequence cases:", summary)

    # ---------------------------------------------------------------- 2. starts a Seed must give
    seed_starts = []
    for seed, N, n, avoid, count in ((7, 9, 6, True, 3), (7, 9, 8, False, 3), (2300, 2187, 12, True, 2), (2300, 50000, 10, True, 2),
                                     (4294967295, 27, 14, False, 2)):
        st = draw_starts(seed, N, n, count, avoid)
        seed_starts.append(dict(Seed=seed, NumCandidates=N, n=n, AvoidDuplicates=avoid, NumStarts=count,
                                Starts=[[int(v) + 1 for v in s] for s in st]))
    # the doubles themselves: MATLAB's documented first values of the default generator (seed 5489)
    first = np.random.RandomState(5489).random_sample(5)
    assert np.allclose(first, [0.8147, 0.9058, 0.1270, 0.9134, 0.6324], atol=5e-5)
    uniform_check = dict(Seed=5489, First=first.tolist())

    # ---------------------------------------------------------------- 3. region samples
    guide = problem("guide-mixture-process")
    region_cases = [
        region_case("guide_mixture_process", guide["schema"], "linear", guide["constraint"],
                    "docs/DOE.md example: Temperature 20-80, pH 4-8, Water .2-.8, Ethanol 0-.8, Acetone 0-.8; not (Temperature>70 and Acetone>.5)"),
        region_case("bounded_mixture", schema(["A", "B", "C"], types=["mixture"] * 3, bounds=[(.1, .7), (.1, .7), (0, .6)]), "quadratic"),
        region_case("one_part_at_most_0p02", schema(["A", "B", "C"], types=["mixture"] * 3, bounds=[(0, .02), (0, 1), (0, 1)]), "linear"),
        region_case("narrow_mixture", schema(["A", "B", "C"], types=["mixture"] * 3, bounds=[(.330, .333), (.330, .333), (.334, .340)]), "linear",
                    None, "narrow bounds are no obstacle: the draw is made between the lower bounds (pseudo-components), half is accepted"),
        region_case("one_part_at_most_0p001", schema(["A", "B", "C"], types=["mixture"] * 3, bounds=[(0, .001), (0, 1), (0, 1)]), "linear",
                    None, "0.2 % accepted: runs to the limit of 2e6 draws and is used (more than 2000 points)"),
        region_case("one_part_at_most_0p0002", schema(["A", "B", "C"], types=["mixture"] * 3, bounds=[(0, .0002), (0, 1), (0, 1)]), "linear",
                    None, "0.04 % accepted: cannot reach 2000 points within 2e6 draws, stops after the first batch"),
        region_case("triangle", schema(["x1", "x2"]), "linear", lambda X: X[:, 0] + X[:, 1] <= 0, "x1 + x2 <= 0; exact moments [1 -1/3 -1/3; -1/3 1/3 0; -1/3 0 1/3]"),
        region_case("constraint_3_percent", schema(["x1", "x2"]), "linear", lambda X: X[:, 0] > 0.94,
                    "x1 > 0.94: 3 % accepted; the sample ends at the 200000-row limit of the constraint"),
        region_case("constraint_half_percent", schema(["x1", "x2"]), "linear", lambda X: X[:, 0] > 0.99,
                    "x1 > 0.99: 0.5 % accepted; cannot reach 2000 points within 200000 constraint rows, stops after the first batch"),
        region_case("constraint_never", schema(["x1", "x2"]), "linear", lambda X: X[:, 0] == 0.123, "measure zero"),
    ]
    tri = [c for c in region_cases if c["Name"] == "triangle"][0]
    tri_gap = np.max(np.abs(np.array(tri["Moments"]) - np.array([[1, -1 / 3, -1 / 3], [-1 / 3, 1 / 3, 0], [-1 / 3, 0, 1 / 3]])))
    print(f"triangle: largest difference between sampled and exact moments {tri_gap:.4f}")
    assert tri_gap < 0.01

    # ---------------------------------------------------------------- 4. seeded plans of patworks.doe.design
    two = schema(["Temperature", "pH"], bounds=[(20, 80), (4, 8)])
    three = schema(["A", "B", "C"])
    DESIGNS = [
        dict(Name="d_quadratic_two_factors_6_runs", schema=two, Family="d", NumRuns=6, Model="quadratic", NumStarts=3, AvoidDuplicates=True,
             Call='design(doetest.processSchema(),Family="d-optimal",NumRuns=6,Model="quadratic",NumStarts=3,Seed=s)'),
        dict(Name="i_quadratic_two_factors_8_runs_repeats", schema=two, Family="i", NumRuns=8, Model="quadratic", NumStarts=3, AvoidDuplicates=False,
             Call='design(doetest.processSchema(),Family="i-optimal",NumRuns=8,Model="quadratic",NumStarts=3,AvoidDuplicates=false,Seed=s)'),
        dict(Name="i_quadratic_three_factors_forced_and_centre", schema=three, Family="i", NumRuns=14, Model="quadratic", NumStarts=3,
             AvoidDuplicates=True, forced=[[1.0, 1.0, 1.0]], center_points=1,
             Call='design(FactorSchema(["A","B","C"],Bounds=repmat([-1 1],3,1)),Family="i-optimal",NumRuns=14,Model="quadratic",NumStarts=3,'
                  'ForcedRuns=table(1,1,1,VariableNames=["A","B","C"]),CenterPoints=1,Seed=s)'),
        dict(Name="i_guide_mixture_process", schema=guide["schema"], Family="i", NumRuns=16, Model="linear", NumStarts=3, AvoidDuplicates=True,
             degree=5, constraint=guide["constraint"],
             Call='the docs/DOE.md mixture-process example with Family="i-optimal", NumStarts=3, Seed=s'),
        dict(Name="d_guide_mixture_process_quadratic", schema=guide["schema"], Family="d", NumRuns=15, Model="quadratic", NumStarts=3, AvoidDuplicates=True,
             degree=5, constraint=guide["constraint"],
             Call='the docs/DOE.md mixture-process example with Model="quadratic", NumRuns=15 (saturated), NumStarts=3, Seed=s'),
    ]
    design_cases = []
    for D in DESIGNS:
        kw = dict(forced=D.get("forced"), center_points=D.get("center_points", 0), degree=D.get("degree", 3), constraint=D.get("constraint"))
        plans = []
        for seed in (1, 7, 2300):
            chosen, info, source, count = design_reference(D["schema"], D["Family"], D["NumRuns"], D["Model"], seed, D["NumStarts"], D["AvoidDuplicates"], **kw)
            for t in range(4):
                again = design_reference(D["schema"], D["Family"], D["NumRuns"], D["Model"], seed, D["NumStarts"], D["AvoidDuplicates"], C_noise=t, **kw)[0]
                assert again == chosen, (D["Name"], seed, "noise")
            plans.append(dict(Seed=seed, SelectedCandidateIndices=chosen, BestStart=info["BestStart"] + 1, RidgeStarts=info["RidgeStarts"],
                              SearchValue=float(info["Values"][info["BestStart"]]), LogDetInformation=info["PlanLogDet"],
                              AveragePredictionVariance=info["PlanAverageVariance"]))
        distinct = len({tuple(pl["SelectedCandidateIndices"]) for pl in plans})
        source = source if D["Family"] == "i" else "none"
        print(f"design {D['Name']:44s}: candidates {count:3d}, region {source:8s}, distinct plans over 3 seeds {distinct}, "
              f"starts with ridge {[pl['RidgeStarts'] for pl in plans]}")
        design_cases.append(dict(Name=D["Name"], Call=D["Call"], Family=D["Family"], NumRuns=D["NumRuns"], Model=D["Model"], NumStarts=D["NumStarts"],
                                 AvoidDuplicates=D["AvoidDuplicates"], RegionSource=source, CandidateCount=count, Plans=plans))
    assert sum(len({tuple(pl["SelectedCandidateIndices"]) for pl in dc["Plans"]}) > 1 for dc in design_cases) >= 3   # the Seed matters

    json.dump(dict(Description="Reference values for the native optimal-design engine: exchange sequences from explicit starts, the starts a Seed gives, "
                               "region samples and seeded plans; generated by make_doe_exchange_fixture.py from an independent Python implementation "
                               "of the specification. Indices are 1-based. Exchanges rows: phase (1 D, 2 I), position, candidate removed, candidate added.",
                   Tolerances=dict(Accept=ACCEPT, Tie=TIE, Ridge=RIDGE, ConditionLimit=COND_LIMIT, Singular=SINGULAR, MinRatio=MIN_RATIO, MaxPasses=MAX_PASSES),
                   Sample=dict(Seed=SAMPLE_SEED, Target=SAMPLE_TARGET, Batch=SAMPLE_BATCH, MaxDraws=SAMPLE_MAX_DRAWS,
                               MaxConstraintRows=SAMPLE_MAX_CALLBACK_ROWS, Minimum=SAMPLE_MINIMUM),
                   Cases=cases, SeedStarts=seed_starts, UniformCheck=uniform_check, RegionCases=region_cases, DesignCases=design_cases),
              open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "doe_exchange_reference.json"), "w"))
    print("wrote doe_exchange_reference.json")


if __name__ == "__main__":
    main()

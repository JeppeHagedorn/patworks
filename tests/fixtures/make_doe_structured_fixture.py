"""Reference designs for optimal split-plot and blocked plans (tests/fixtures/doe_structured_reference.json).

Independent of PATworks and of its update formulas:
  "enumerated"  exhaustive optima of small problems, criterion from the definition: random whole-plot or block
                effects through V = I + eta*Z*Z', fixed blocks through explicit sum-to-zero block columns.
  "published"   designs printed in Jones, B. and Goos, P. (2012), I-optimal versus D-optimal split-plot response
                surface designs, Journal of Quality Technology 44, 85-101 (working paper 2012002, University of
                Antwerp), Tables 2, 4, 8 and 10, with log det(X'inv(V)X) and the average prediction variance.
  "sequences"   exchange searches from explicit starts in which every candidate move is evaluated from scratch.
All indices are 1-based. Needs numpy. Run from the repository root:
    python3 tests/fixtures/make_doe_structured_fixture.py
"""
import itertools
import json
from pathlib import Path

import numpy as np

ACCEPT = TIE = 1e-9
RIDGE, COND_LIMIT, SINGULAR, MIN_RATIO = 1e-2, 1e-4, 1e-12, 1e-8

PUBLISHED = {  # whole plots, runs per plot, runs (one character per factor, first factor(s) hard to change)
    "T2:D": (4, 5, "-- -- -0 -+ -+ 0- 0- 00 00 0+ +- +- +0 ++ ++ +- +- +0 ++ ++"),
    "T2:I": (4, 5, "-- -- -0 -+ -+ 0- 00 00 00 0+ 0- 00 00 00 0+ +- +- +0 ++ ++"),
    "T4:I": (7, 4, "-+- -++ --- --+ --- --+ -+0 -0- -++ -0+ -+- --0 0+- 000 0-- 0++ +++ ++- +-+ +-- +-0 +++ +0+ ++- ++0 +-- +-+ +0-"),
    "T4:II": (7, 4, "--0 -0+ -++ -+- --+ -++ -00 --- -0- --- --+ -+0 0+- 0++ 000 0-- +-- +-+ ++- +++ +0- ++0 +++ +-+ +0+ +-0 ++- +--"),
    "T4:III": (7, 4, "--+ -0- -+0 --- -+- -++ -0+ --0 0-+ 000 000 000 0++ 000 000 0-- 00+ 0-0 000 0+- +-0 +0+ +++ ++- +-+ +-- +0- ++0"),
    "T4:IV": (7, 4, "-0+ -+- -+0 --- -++ -0- --+ --0 00- 000 0++ 0-0 0+- 0-+ 000 000 00+ 0+0 0-- 000 +-- +00 ++- +0+ +0- +00 +++ +-+"),
    "T8:D": (10, 3, "--+- --++ ---+ -00- -0++ -0-0 -+-- -+-+ -++- -+-- -++0 -+0+ 0-++ 0-00 0--- 0000 00-+ 00+- +-+- +--- +-0+ +-+0 +--- +--+ ++0- ++++ ++-0 +++- ++++ ++-+"),
    "T8:I": (10, 3, "--0+ ---0 --+- -0+0 -00+ -0-- -+0- -+-+ -+++ 0--- 0-00 0-++ 0000 0000 00-+ 0000 0000 00+- 0++0 0+0+ 0+-- +-+0 +--+ +-0- +0-- +000 +0++ ++0+ ++-0 +++-"),
    "T10:D": (21, 2, "-+--+ -+++- --0-- -++-+ --+++ -++-- ---++ -+--- ---+- -0+00 --+-+ -+-+0 ----+ --++- --+-- -+-+- ---00 -+0++ 000-0 0+-0+ 00-0- 0+0-0 00-++ 0+++- +--+- +++-- +-00+ +++++ +---- +0++- +--++ +++-+ +0--+ ++-+0 +-+-- ++00+ +-00- ++--+ +-+++ ++-+- +-+-+ ++---"),
    "T10:I": (21, 2, "-+000 --+-- -0++0 ----+ ---+- -++-+ -+--- --0++ -+-++ -0+-+ -+++- -0-0- 00000 0-+++ 000-0 0++++ 00000 0+-+- 0+0-+ 00+00 0-00- 00--0 00+0- 0-0-0 0+000 00-++ 000+- 0-+00 0++-- 00000 +-+-+ ++-0- +-00+ +++-0 +0-0+ +-++- ++0++ +---- +--+0 +00-- +00+0 ++--+"),
}


def grid(k, levels):
    """First factor fastest, the order of patworks.doe.design."""
    axes = np.meshgrid(*[np.array(levels, float)] * k, indexing="ij")
    return np.stack(axes, -1).reshape(-1, k)[:, ::-1]


def model(points, quadratic):
    k = points.shape[1]
    cols = [np.ones(len(points))] + [points[:, i] for i in range(k)]
    if quadratic:
        cols += [points[:, i] * points[:, j] for i in range(k) for j in range(i + 1, k)]
        cols += [points[:, i] ** 2 for i in range(k)]
    return np.column_stack(cols)


def moments(k, quadratic):
    """Moments of the model terms, factors uniform on [-1, 1]."""
    unit = np.eye(k, dtype=int)
    e = [np.zeros(k, int)] + list(unit)
    if quadratic:
        e += [unit[i] + unit[j] for i in range(k) for j in range(i + 1, k)] + list(2 * unit)
    return np.array([[np.prod([0.0 if x % 2 else 1.0 / (x + 1) for x in a + b]) for b in e] for a in e])


def information(X, plot, block, effects, eta_plot, eta_block):
    """q-by-q information matrix of the model terms, block contrasts eliminated (Schur complement)."""
    n, q = X.shape
    V = np.eye(n)
    if plot is not None:
        V = V + eta_plot * (np.asarray(plot)[:, None] == np.asarray(plot)[None])
    if effects == "random":
        V = V + eta_block * (np.asarray(block)[:, None] == np.asarray(block)[None])
    A = X
    if effects == "fixed":
        labels = sorted(set(block))
        last = np.asarray(block) == labels[-1]
        A = np.column_stack([X] + [(np.asarray(block) == a) * 1.0 - last for a in labels[:-1]])
    M = A.T @ np.linalg.solve(V, A)
    if A.shape[1] == q:
        return M
    return M[:q, :q] - M[:q, q:] @ np.linalg.solve(M[q:, q:], M[q:, :q])


def recip_cond(M):
    e = np.linalg.eigvalsh((M + M.T) / 2)
    return max(e[0], 0.0) / e[-1] if e[-1] > 0 else 0.0


def first_seen(rows):
    seen = {}
    return np.array([seen.setdefault(tuple(r), len(seen)) for r in rows])


def enumerate_case(name, k, levels, quadratic, sizes, kind, effects="none", eta=1.0):
    G = grid(k, levels)
    C, B = model(G, quadratic), moments(k, quadratic)
    hard = first_seen(G[:, :1]) if kind == "plot" else np.zeros(len(G), int)
    unit = np.repeat(np.arange(len(sizes)), sizes)
    plot, block = (unit, None) if kind == "plot" else (None, unit)
    options = [[c for h in range(hard.max() + 1)
                for c in itertools.combinations_with_replacement(np.flatnonzero(hard == h), m)] for m in sizes]
    if len(set(sizes)) == 1:
        designs = itertools.combinations_with_replacement(options[0], len(sizes))
    else:
        designs = itertools.product(*options)
    # information of each unit separately, so that a design is a sum over its units
    n_units, fixed = len(sizes), effects == "fixed"
    parts, sums = [], []
    for m, opts in zip(sizes, options):
        S = C[np.array(opts)]
        t = S.sum(1)
        cross = np.einsum("aji,ajk->aik", S, S)
        if fixed:
            parts.append(cross)
            sums.append(t)
        else:
            parts.append(cross - eta / (1 + m * eta) * np.einsum("ai,aj->aij", t, t))
    lookup = [{c: i for i, c in enumerate(o)} for o in options]
    best_d, best_i, sel_d, sel_i, count = -np.inf, np.inf, None, None, 0
    while True:
        chunk = list(itertools.islice(designs, 20000))
        if not chunk:
            break
        count += len(chunk)
        idx = np.array([[lookup[u][c[u]] for u in range(n_units)] for c in chunk])
        M = sum(parts[u][idx[:, u]] for u in range(n_units))
        if fixed:  # eliminate sum-to-zero contrasts: W'X and W'W assembled from the unit sums
            T = np.stack([sums[u][idx[:, u]] for u in range(n_units)], 1)
            WX = T[:, :-1] - T[:, -1:]
            WW = np.diag(sizes[:-1]).astype(float) + sizes[-1]
            M = M - np.einsum("aki,kl,alj->aij", WX, np.linalg.inv(WW), WX)
        sign, logdet = np.linalg.slogdet(M)
        ok = (sign > 0) & (np.linalg.cond(M) < 1e10)
        logdet = np.where(ok, logdet, -np.inf)
        average = np.full(len(chunk), np.inf)
        average[ok] = np.einsum("aij,ji->a", np.linalg.inv(M[ok]), B)
        if logdet.max() > best_d + 1e-10:
            best_d, sel_d = logdet.max(), [i for c in chunk[int(logdet.argmax())] for i in c]
        if average.min() < best_i - 1e-10:
            best_i, sel_i = average.min(), [i for c in chunk[int(average.argmin())] for i in c]
    M = information(C[sel_d], plot, block, effects, eta, eta)
    assert abs(np.linalg.slogdet(M)[1] - best_d) < 1e-9
    M = information(C[sel_i], plot, block, effects, eta, eta)
    assert abs(np.trace(np.linalg.solve(M, B)) - best_i) < 1e-9
    print(f"{name:38s} {count:7d} designs  det {np.exp(best_d):.8g}  I {best_i:.10g}")
    return dict(Name=name, Candidates=G.tolist(), Model="quadratic" if quadratic else "linear", Unit=(unit + 1).tolist(),
                Kind=kind, BlockEffects=effects, VarianceRatio=eta, BestLogDet=best_d, BestI=best_i,
                OneD=[int(i) + 1 for i in sel_d], OneI=[int(i) + 1 for i in sel_i], NumDesigns=count)


def published():
    out = []
    for name, (plots, size, text) in PUBLISHED.items():
        P = np.array([["-0+".index(c) - 1 for c in r] for r in text.split()], float)
        plot, X, B = np.repeat(np.arange(plots), size), model(P, True), moments(P.shape[1], True)
        rows = []
        for eta in (0.1, 1.0, 10.0):
            M = information(X, plot, None, "none", eta, 0)
            rows.append([eta, np.linalg.slogdet(M)[1], np.trace(np.linalg.solve(M, B))])
        out.append(dict(Name=name, WholePlot=(plot + 1).tolist(), Runs=P.astype(int).tolist(), EtaLogDetI=rows))
    return out


def sequence_case(name, k, num_hard, plots, size, criterion, eta, seed, block=None, effects="none", num_starts=3):
    """Every move of the search in exchangeStructured.m, each candidate evaluated by refactorising the whole design."""
    G = grid(k, [-1, 0, 1])
    C, B = model(G, True), moments(k, True)
    N, q = C.shape
    n = plots * size
    plot = np.repeat(np.arange(plots), size)
    hard = first_seen(G[:, :num_hard]) if num_hard else np.zeros(N, int)
    groups = [np.flatnonzero(hard == h) for h in range(hard.max() + 1)]
    soft = G[:, num_hard:]
    R = np.linalg.qr(C, mode="r")
    Cw = np.sqrt(N) * np.linalg.solve(R.T, C.T).T
    Bw = N * np.linalg.solve(R.T, np.linalg.solve(R.T, B).T)
    use_plot = plot if num_hard else None

    def info(sel, ridge):
        return information(Cw[sel], use_plot, block, effects, eta, eta) + ridge * np.eye(q)

    def score(M, phase):
        s, logdet = np.linalg.slogdet(M)
        if s <= 0:
            return -np.inf, -np.inf
        return logdet, logdet if phase == 1 else -np.log(np.trace(np.linalg.solve(M, Bw)))

    rs = np.random.RandomState(seed)
    starts, trace, finals, values = [], [], [], []
    for start in range(num_starts):
        uw, ur = rs.random_sample(plots), rs.random_sample(n)
        h = np.minimum((uw * len(groups)).astype(int), len(groups) - 1)
        sel = np.array([groups[h[w]][min(int(u * len(groups[h[w]])), len(groups[h[w]]) - 1)] for w, u in zip(plot, ur)])
        starts.append(dict(HardGroup=(h + 1).tolist() if num_hard else [1], Selected=(sel + 1).tolist()))
        ridge = RIDGE if recip_cond(info(sel, 0)) <= COND_LIMIT else 0.0
        for phase in (1, 2) if criterion == "i" else (1,):
            for _ in range(100):
                changed = 0
                for w in range(plots) if num_hard else [None]:
                    unit = np.flatnonzero(plot == w) if num_hard else np.arange(n)
                    if num_hard:
                        logdet, current = score(info(sel, ridge), phase)
                        gain, moved = np.full(len(groups), -np.inf), {}
                        for t in range(len(groups)):
                            if t == h[w]:
                                continue
                            g = groups[t]
                            D = ((soft[g][None] - soft[sel[unit]][:, None]) ** 2).sum(2)
                            m = g[np.argmax(D <= D.min(1, keepdims=True) + 1e-9, axis=1)]
                            trial = sel.copy()
                            trial[unit] = m
                            l, v = score(info(trial, ridge), phase)
                            if l - logdet >= np.log(MIN_RATIO):
                                gain[t], moved[t] = v - current, m
                        if gain.max() > ACCEPT:
                            t = int(np.argmax(gain >= gain.max() - TIE))
                            trace.append([start + 1, phase, 1, w + 1, int(h[w]) + 1, t + 1, float(gain[t]), int(ridge > 0)])
                            h[w] = t
                            sel[unit] = moved[t]
                            changed += 1
                    g = groups[h[w]] if num_hard else np.arange(N)
                    for i in unit:
                        M0 = info(sel, ridge)
                        logdet0 = np.linalg.slogdet(M0)[1]
                        trial = np.tile(sel, (len(g), 1))
                        trial[:, i] = g
                        Ms = [info(t, ridge) for t in trial]
                        ratio = np.array([np.exp(np.linalg.slogdet(M)[1] - logdet0) if np.linalg.slogdet(M)[0] > 0 else 0.0 for M in Ms])
                        if phase == 1:
                            if not ratio.max() > 1 + ACCEPT:
                                continue
                            j, value = int(np.argmax(ratio >= ratio.max() * (1 - TIE))), None
                            value = ratio[j]
                        else:
                            i0 = np.trace(np.linalg.solve(M0, Bw))
                            gain = np.array([(i0 - np.trace(np.linalg.solve(M, Bw))) / i0 if r >= MIN_RATIO else -np.inf
                                             for M, r in zip(Ms, ratio)])
                            if not gain.max() > ACCEPT:
                                continue
                            j = int(np.argmax(gain >= gain.max() - TIE))
                            value = gain[j]
                        trace.append([start + 1, phase, 2, int(i) + 1, int(sel[i]) + 1, int(g[j]) + 1, float(value), int(ridge > 0)])
                        sel[i] = g[j]
                        changed += 1
                if ridge > 0:
                    rc = recip_cond(info(sel, 0))
                    if rc > COND_LIMIT or (changed == 0 and rc > SINGULAR):
                        ridge = 0.0
                    elif changed == 0:
                        raise RuntimeError("start failed")
                elif changed == 0:
                    break
        final = sel.copy()
        cell = plot if num_hard else np.zeros(n, int)
        cell = cell * 1000 + (0 if block is None else np.asarray(block))
        for c in np.unique(cell):
            final[cell == c] = np.sort(final[cell == c])
        finals.append((final + 1).tolist())
        M = information(C[final], use_plot, block, effects, eta, eta)
        values.append(np.linalg.slogdet(M)[1] if criterion == "d" else np.trace(np.linalg.solve(M, B)))
    print(f"{name:38s} {len(trace):4d} moves, values {np.round(values, 6)}")
    return dict(Name=name, NumFactors=k, NumHard=num_hard, WholePlot=(plot + 1).tolist() if num_hard else [],
                Block=[] if block is None else (np.asarray(block) + 1).tolist(), BlockEffects=effects, VarianceRatio=eta,
                Criterion=criterion, Seed=seed, Starts=starts, Trace=trace, Selected=finals, Values=values)


if __name__ == "__main__":
    three, two = [-1, 0, 1], [-1, 1]
    cases = []
    for eff in ("fixed", "random"):
        cases += [enumerate_case(f"one factor, blocks 3+3, {eff}", 1, three, True, [3, 3], "block", eff),
                  enumerate_case(f"one factor, blocks 2+2+2, {eff}", 1, three, True, [2, 2, 2], "block", eff),
                  enumerate_case(f"one factor, blocks 4+3, {eff}", 1, three, True, [4, 3], "block", eff),
                  enumerate_case(f"two factors linear, blocks of 2, {eff}", 2, two, False, [2] * 4, "block", eff),
                  enumerate_case(f"three factors linear, blocks 4+4, {eff}", 3, two, False, [4, 4], "block", eff)]
    cases += [enumerate_case("split plot linear, 4 plots of 2", 2, two, False, [2] * 4, "plot"),
              enumerate_case("split plot linear, 2 subplot factors", 3, two, False, [2] * 4, "plot"),
              enumerate_case("split plot quadratic, 3 plots of 3", 2, three, True, [3] * 3, "plot"),
              enumerate_case("split plot quadratic, 5 plots of 2", 2, three, True, [2] * 5, "plot")]
    cases += [enumerate_case(f"split plot quadratic, 4 of 2, eta {e:g}", 2, three, True, [2] * 4, "plot", eta=e) for e in (0.1, 1.0, 10.0)]
    seq = [sequence_case("split plot 4 of 5, D", 2, 1, 4, 5, "d", 1.0, 1), sequence_case("split plot 4 of 5, I", 2, 1, 4, 5, "i", 1.0, 1),
           sequence_case("split plot 7 of 4, I", 3, 1, 7, 4, "i", 1.0, 2, num_starts=2),
           sequence_case("two hard factors, 10 of 3, D", 4, 2, 10, 3, "d", 1.0, 1, num_starts=1),
           sequence_case("fixed blocks 4 of 4, D", 2, 0, 4, 4, "d", 1.0, 1, block=np.repeat(np.arange(4), 4), effects="fixed"),
           sequence_case("random blocks 4 of 4, I", 2, 0, 4, 4, "i", 1.0, 1, block=np.repeat(np.arange(4), 4), effects="random"),
           sequence_case("plots of 3 in 2 fixed blocks, I", 2, 1, 6, 3, "i", 1.0, 3, block=np.repeat(np.arange(2), 9), effects="fixed")]
    data = dict(generator="make_doe_structured_fixture.py", enumerated=cases, published=published(), sequences=seq)
    path = Path(__file__).with_name("doe_structured_reference.json")
    path.write_text(json.dumps(data, separators=(",", ":")) + "\n")
    print(path, path.stat().st_size, "bytes")

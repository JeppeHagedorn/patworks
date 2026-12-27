"""Reference values for patworks.doe.internal.directSearch.

Self-contained and independent of MATLAB (numpy only).

Cases: random second-order surfaces in coded units with their exact largest and
smallest value. A quadratic function on a region with flat faces has its largest
value at a stationary point of one of the faces, so every face is tried: each
factor at its low bound, at its high bound or free, with and without the linear
condition, with the unit sum of every mixture group, for every combination of
labels. Nothing is searched. Before writing, the script checks every case
against a dense sample of the region: no point is better, and for up to three
free dimensions the best point comes close.

Example: two responses of a simulated process (invented coefficients, normal
noise, rounded; 17 runs of a face-centred central composite plan) fitted by
least squares, and the best settings for five goals. They come from a dense grid
that is refined around its 40 best separate points.

Run:
    python3 tests/fixtures/make_doe_direct_search_fixture.py
        writes doe_direct_search_reference.json beside this file
    python3 tests/fixtures/make_doe_direct_search_fixture.py --study [surfaces]
        counts how often the search misses the largest value. It runs the
        algorithm of directSearch.m, written again in Python, on random
        surfaces with an exact optimum, on such surfaces with two tops of nearly
        the same height, and on limits, margins and desirability of three
        responses against a refined dense grid.
"""
import argparse
import itertools
import json
from pathlib import Path

import numpy as np


# ---------------------------------------------------------------- regions
class Region:
    """Factors: ("continuous",), ("categorical", labels) or
    ("mixture", group, low, high). condition = (a, b) keeps a*x <= b."""

    def __init__(self, factors, condition=None):
        self.factors, self.condition = factors, condition
        self.p = len(factors)
        self.kind = np.array([f[0] for f in factors])
        self.continuous = np.flatnonzero(self.kind == "continuous")
        self.categorical = np.flatnonzero(self.kind == "categorical")
        self.numeric = np.flatnonzero(self.kind != "categorical")
        self.labels = np.array([f[1] if f[0] == "categorical" else 1 for f in factors])
        self.low, self.high = -np.ones(self.p), np.ones(self.p)
        self.scale, self.divisor = np.ones(self.p), np.ones(self.p)
        names = []
        for k, f in enumerate(factors):
            if f[0] == "mixture":
                self.low[k], self.high[k] = f[2], f[3]
                if f[1] not in names:
                    names.append(f[1])
        self.groups = [np.array([k for k, f in enumerate(factors) if f[0] == "mixture" and f[1] == name])
                       for name in names]
        self.pairs = []
        for m in self.groups:
            low, high = self.low[m].copy(), self.high[m].copy()
            self.low[m] = np.maximum(low, 1 - (high.sum() - high))
            self.high[m] = np.maximum(self.low[m], np.minimum(high, 1 - (low.sum() - low)))
            width = (self.high[m] - self.low[m]).max()
            self.scale[m] = self.divisor[m] = width/2
            self.pairs += [(up, down) for up in m for down in m if up != down]

    def allowed(self, x):
        if self.condition is None:
            return np.ones(len(x), bool)
        return x @ self.condition[0] <= self.condition[1] + 1e-12

    def grid(self):
        """Three levels, thirds of a mixture, every label; none above 20000 rows."""
        units, done = [], set()
        for k, f in enumerate(self.factors):
            if k in done:
                continue
            if f[0] == "continuous":
                units.append(([k], np.array([[-1.], [0.], [1.]])))
            elif f[0] == "categorical":
                units.append(([k], np.arange(1., f[1] + 1)[:, None]))
            else:
                m = next(g for g in self.groups if k in g)
                done |= set(m)
                v = np.array([c for c in itertools.product(range(4), repeat=len(m)) if sum(c) == 3])/3
                keep = np.all((v >= self.low[m] - 1e-12) & (v <= self.high[m] + 1e-12), 1)
                units.append((list(m), v[keep]))
        rows = np.prod([len(v) for _, v in units])
        if not 1 <= rows <= 20000:
            return np.zeros((0, self.p))
        x = np.zeros((1, self.p))
        for m, v in units:
            n = len(x)
            x = np.tile(x, (len(v), 1))
            x[:, m] = np.repeat(v, n, 0)
        return x[self.allowed(x)]

    def sample(self, number, seed=5489):
        """Uniform over the region; the doubles of rand(stream,number,p) in MATLAB."""
        stream, out, have = np.random.RandomState(seed), [], 0
        while have < number:
            u = stream.random_sample(number*self.p).reshape(self.p, number).T
            x, keep = np.zeros((number, self.p)), np.ones(number, bool)
            x[:, self.continuous] = 2*u[:, self.continuous] - 1
            for k in self.categorical:
                x[:, k] = np.minimum(np.floor(self.labels[k]*u[:, k]), self.labels[k] - 1) + 1
            for m in self.groups:
                e = -np.log(u[:, m])
                x[:, m] = self.low[m] + (1 - self.low[m].sum())*e/e.sum(1, keepdims=True)
                keep &= np.all(x[:, m] <= self.high[m] + 1e-12, 1)
            x = x[keep & self.allowed(x)]
            out.append(x)
            have += len(x)
        return np.vstack(out)[:number]


# ---------------------------------------------------------------- surfaces with a known optimum
class Surface:
    """constant + x*linear + x*quadratic*x', and per label (after the first) of a
    category a change of the constant and of the slopes."""

    def __init__(self, region, stream, peak=False):
        p, z = region.p, region.numeric
        self.region = region
        self.constant = stream.normal()
        self.linear, self.quadratic = np.zeros(p), np.zeros((p, p))
        self.linear[z] = stream.normal(size=len(z))
        q = stream.normal(size=(len(z), len(z)))
        self.quadratic[np.ix_(z, z)] = (q + q.T)/2 - (1.5*np.eye(len(z)) if peak else 0)
        self.effects = []
        for k in region.categorical:
            for label in range(2, region.labels[k] + 1):
                slopes = np.zeros(p)
                slopes[z] = .7*stream.normal(size=len(z))
                self.effects.append((k, label, stream.normal(), slopes))

    def round(self, digits):
        self.constant = round(self.constant, digits)
        self.linear, self.quadratic = self.linear.round(digits), self.quadratic.round(digits)
        self.effects = [(k, label, round(c, digits), s.round(digits)) for k, label, c, s in self.effects]
        return self

    def __call__(self, x):
        value = self.constant + x @ self.linear + np.einsum("ij,jk,ik->i", x, self.quadratic, x)
        for k, label, constant, slopes in self.effects:
            value = value + (x[:, k] == label)*(constant + x @ slopes)
        return value

    def largest(self, sign=1):
        """Exact largest value of sign*surface over the region, and where."""
        r = self.region
        z = r.numeric
        sums = np.array([[float(k in m) for k in z] for m in r.groups]).reshape(-1, len(z))
        best, where = -np.inf, None
        for labels in itertools.product(*[range(1, r.labels[k] + 1) for k in r.categorical]):
            constant, linear = self.constant, self.linear.copy()
            for k, label, c, s in self.effects:
                if labels[list(r.categorical).index(k)] == label:
                    constant, linear = constant + c, linear + s
            condition = None if r.condition is None else (r.condition[0][z], r.condition[1])
            value, x = every_face(sign*constant, sign*linear[z], sign*self.quadratic[np.ix_(z, z)],
                                  r.low[z], r.high[z], sums, condition)
            if value > best:
                best, where = value, np.zeros(r.p)
                where[z] = x
                where[r.categorical] = labels
        return sign*best, where


def every_face(constant, linear, quadratic, low, high, sums, condition):
    """max constant+linear*x+x*quadratic*x', low<=x<=high, sums*x=1, a*x<=b."""
    p, best, where = len(linear), -np.inf, None
    faces = np.array(list(itertools.product((0, 1, 2), repeat=p)))       # low, high, free
    cases = [(sums, np.ones(len(sums)))]
    if condition is not None:
        cases.append((np.vstack([sums, condition[0]]), np.r_[np.ones(len(sums)), condition[1]]))
    for a, b in cases:
        k = len(b)
        for first in range(0, len(faces), 4096):
            face = faces[first:first + 4096]
            free = face == 2
            fixed = np.where(face == 0, low, np.where(face == 1, high, 0.))
            m, rhs = np.zeros((len(face), p + k, p + k)), np.zeros((len(face), p + k))
            m[:, :p, :p] = 2*quadratic*(free[:, :, None] & free[:, None, :])
            m[:, range(p), range(p)] += ~free
            rhs[:, :p] = np.where(free, -(linear + 2*fixed @ quadratic), fixed)
            m[:, p:, :p] = a[None]*free[:, None, :]
            m[:, :p, p:] = np.swapaxes(m[:, p:, :p], 1, 2)
            rhs[:, p:] = b - fixed @ a.T
            i, j = np.nonzero(np.abs(m[:, p:, :p]).sum(2) == 0)          # a condition without a free factor
            m[i, p + j, p + j] = 1
            # A singular face is flat along a line that ends on a smaller face.
            regular = np.linalg.cond(m) < 1e12
            if not regular.any():
                continue
            x = np.linalg.solve(m[regular], rhs[regular][:, :, None])[:, :p, 0]
            keep = np.all((x >= low - 1e-10) & (x <= high + 1e-10), 1)
            keep &= np.all(np.abs(x @ sums.T - 1) < 1e-10, 1)
            if condition is not None:
                keep &= x @ condition[0] <= condition[1] + 1e-10
            x = x[keep]
            if len(x):
                value = constant + x @ linear + np.einsum("ij,jk,ik->i", x, quadratic, x)
                if value.max() > best:
                    best, where = value.max(), x[value.argmax()]
    return best, where


# ---------------------------------------------------------------- the search, written again
def search(region, score, points, starts=20, rounds=400):
    """The steps of directSearch.m. Returns score, setting, rounds."""
    p = region.p
    s = score(points)
    usable = s > -np.inf
    points, s = points[usable], s[usable]
    span = s.max() - s.min()
    order = np.argsort(np.round((s.max() - s)/max(span, np.finfo(float).tiny)*1e9), kind="stable")
    points, s = points[order], s[order]
    rows = []
    for wanted, smallest in ((-(-starts//2), 1.), (starts, .25)):
        smallest = np.where(region.kind == "categorical", .5, smallest)
        apart = lambda row: np.any(np.abs(points - points[row])/region.divisor > smallest, 1)
        left = np.ones(len(points), bool)
        for row in rows:
            left &= apart(row)
        while len(rows) < wanted and left.any():
            rows.append(int(np.argmax(left)))
            left &= apart(rows[-1])
    x, s = points[rows].copy(), s[rows].copy()
    step, misses, last = np.full(len(x), .2), np.zeros(len(x), int), np.zeros_like(x)
    stream, count = np.random.RandomState(5489), 0
    active = np.arange(len(x))
    unit = np.eye(p)[region.continuous]
    while len(active) and count < rounds:
        count += 1
        directions = 2*stream.random_sample(100*p).reshape(p, 100).T - 1
        trials = [trial_settings(region, x[i], directions.copy(), last[i], step[i], unit) for i in active]
        values = score(np.vstack(trials)).reshape(len(active), -1)
        for k, i in enumerate(active):
            j = int(np.argmax(values[k]))
            if values[k, j] - s[i] > 1e-12*span + 8*np.spacing(abs(s[i])):
                move = (trials[k][j] - x[i])/region.divisor
                move[region.categorical] = 0
                last[i] = move/max(np.abs(move).max(), np.finfo(float).tiny)
                x[i], s[i], misses[i] = trials[k][j], values[k, j], 0
                step[i] = min(2*step[i], .2)
            else:
                last[i], misses[i] = 0, misses[i] + 1
                if misses[i] == 2:
                    step[i], misses[i] = step[i]/2, 0
        active = np.flatnonzero(step >= 1e-4)
    best = 0
    for i in range(1, len(x)):
        if s[i] > s[best] + 1e-9*span + 8*np.spacing(abs(s[best])):
            best = i
    return s[best], x[best], count


def trial_settings(region, x, d, last, step, unit):
    if np.any(last):
        d[:50] = last + .3*d[:50]
        d[0] = last
    d[:, region.categorical] = 0
    for m in region.groups:
        d[:, m] -= d[:, m].mean(1, keepdims=True)
    d = d/np.maximum(np.abs(d).max(1, keepdims=True), 1)*region.scale
    moves = np.vstack([d, unit, -unit])
    trials = inside(region, x + np.vstack([step*moves, step/4*moves]))
    more = []
    for size in (step, step/4):
        for up, down in region.pairs:
            y = x.copy()
            amount = max(min(size*region.scale[up], region.high[up] - x[up], x[down] - region.low[down]), 0)
            y[up], y[down] = x[up] + amount, x[down] - amount
            more.append(y)
    for k in region.categorical:
        for label in range(1, region.labels[k] + 1):
            y = x.copy()
            y[k] = label
            more.append(y)
    return np.vstack([trials] + more)


def inside(region, x):
    c = region.continuous
    x[:, c] = np.clip(x[:, c], -1, 1)
    for m in region.groups:
        low, high = region.low[m], region.high[m]
        v = np.clip(x[:, m], low, high)
        missing = 1 - v.sum(1, keepdims=True)
        room = np.where(missing > 0, high - v, v - low)
        total = room.sum(1, keepdims=True)
        x[:, m] = np.clip(v + room*(missing/np.where(total == 0, 1, total)), low, high)
    return x


# ---------------------------------------------------------------- dense grid with refinement
def refined_grid(score, p, levels, keep=40, passes=12):
    """Largest score on a grid over [-1, 1]^p, refined around the best separate points."""
    axis = np.linspace(-1, 1, levels)
    x = np.array(np.meshgrid(*[axis]*p, indexing="ij")).reshape(p, -1).T
    s = np.concatenate([score(block) for block in np.array_split(x, max(1, len(x)//200000))])
    order, centres = np.argsort(-s, kind="stable"), []
    for i in order[:20000]:
        if all(np.abs(x[i] - c).max() > .15 for c in centres):
            centres.append(x[i])
        if len(centres) == keep:
            break
    local = np.array(list(itertools.product(np.linspace(-1, 1, 21 if p < 3 else 11), repeat=p)))
    best, where, width = -np.inf, None, 2*(axis[1] - axis[0])
    for c in centres:
        w, value = width, score(c[None])[0]
        for _ in range(passes*3):
            trial = np.clip(c + w*local, -1, 1)
            t = score(trial)
            if t.max() > value:
                c, value = trial[t.argmax()], t.max()
            else:
                w /= 2
        if value > best:
            best, where = value, c
    return best, where


# ---------------------------------------------------------------- random problems
def mixture(stream, parts, bounded, group="blend"):
    while True:
        if not bounded:
            return [("mixture", group, 0., 1.)]*parts
        low = stream.uniform(0, .25, parts).round(2)
        high = np.minimum(1, low + stream.uniform(.1, .6, parts)).round(2)
        if low.sum() < .9 and high.sum() > 1.1:
            return [("mixture", group, float(a), float(b)) for a, b in zip(low, high)]


def factors_of(family, p, stream):
    box = [("continuous",)]
    if family == "box":
        return box*p
    if family == "mixture":
        return mixture(stream, p, False)
    if family == "bounded mixture":
        return mixture(stream, p, True)
    if family == "mixture and process":
        return mixture(stream, 3, stream.rand() < .5) + box*(p - 3)
    if family == "two mixtures":
        return mixture(stream, 3, True, "a") + mixture(stream, p - 3, False, "b")
    if family == "categories":
        return box*(p - 2) + [("categorical", int(stream.randint(2, 5))) for _ in range(2)]
    if family == "mixture, category, process":
        return mixture(stream, 3, True) + [("categorical", 3)] + box*(p - 4)
    raise ValueError(family)


def problem(family, p, constrained, stream, peak=False):
    region = Region(factors_of(family, p, stream))
    surface = Surface(region, stream, peak)
    if constrained:
        a = np.zeros(p)
        a[region.numeric] = stream.normal(size=len(region.numeric))
        a = (a/np.abs(a).max()).round(3)
        cut = np.quantile(region.sample(4000) @ a, stream.uniform(.15, .7))
        region.condition = (a, round(float(cut), 3))
    return region, surface


STUDY = [("box", p) for p in (1, 2, 3, 4, 5, 6, 8)] + [("mixture", p) for p in (3, 4, 6)] + \
    [("bounded mixture", p) for p in (3, 5, 7)] + [("mixture and process", p) for p in (4, 6)] + \
    [("two mixtures", 5), ("categories", 3), ("categories", 5), ("categories", 7), ("mixture, category, process", 6)]


def summary(label, gaps, counts):
    g = np.array(gaps)
    print(f"{label:44s} {len(g):5d} {(g > 1e-2).sum():5d} {(g > 1e-3).sum():5d} {(g > 1e-4).sum():5d} "
          f"{(g > 1e-5).sum():5d}   {g.max():8.1e}  {int(np.median(counts)):4d} {max(counts):4d}", flush=True)
    return g


def study(number):
    print(f"{'shortfall as a share of the range':44s} cases >1e-2 >1e-3 >1e-4 >1e-5   largest    rounds (median, most)")
    total = []
    for family, p in STUDY:
        for constrained in (False, True):
            stream = np.random.RandomState(1000*p + 7*len(family) + constrained)
            gaps, counts = [], []
            for repeat in range(number if p < 8 else max(number//5, 1)):
                region, surface = problem(family, p, constrained, stream, peak=repeat % 2 == 1)
                best, _ = surface.largest()
                worst, _ = surface.largest(-1)
                score = lambda x: np.where(region.allowed(x), surface(x), -np.inf)
                got, _, rounds = search(region, score, np.vstack([region.grid(), region.sample(20000)]))
                assert got <= best + 1e-9*(best - worst)
                gaps.append((best - got)/(best - worst))
                counts.append(rounds)
            total.append(summary(f"{family}, {p} factors{', condition' if constrained else ''}", gaps, counts))
    # Two tops within 1 % of the range, one on each side of the first factor.
    for p in (3, 4, 5, 6):
        stream, gaps, counts, repeat = np.random.RandomState(99 + p), [], [], 0
        while len(gaps) < max(number//2, 1):
            repeat += 1
            region, surface = problem("box", p, True, stream, peak=repeat % 2 == 1)
            tops = []
            for region.low[0], region.high[0] in ((-1, 0), (0, 1)):
                tops.append(surface.largest())
            region.low[0], region.high[0] = -1, 1
            if any(x is None or abs(x[0]) < .2 for _, x in tops):
                continue
            best, worst = max(tops[0][0], tops[1][0]), surface.largest(-1)[0]
            if abs(tops[0][0] - tops[1][0]) > .01*(best - worst):
                continue
            score = lambda x: np.where(region.allowed(x), surface(x), -np.inf)
            got, _, rounds = search(region, score, np.vstack([region.grid(), region.sample(20000)]))
            gaps.append((best - got)/(best - worst))
            counts.append(rounds)
        total.append(summary(f"two tops, {p} factors, condition", gaps, counts))
    # Scores with kinks: three responses. No exact optimum; a refined dense grid instead.
    for p, levels in ((2, 401), (3, 81)):
        for goal in ("limits on two responses", "deepest inside three limits", "desirability"):
            stream, gaps, counts = np.random.RandomState(50 + p), [], []
            for _ in range(max(number//2, 1)):
                region = Region([("continuous",)]*p)
                surfaces = [Surface(region, stream, peak) for peak in (True, False, False)]
                points = np.vstack([region.grid(), region.sample(20000)])
                score = goal_score(goal, surfaces, points, stream)
                got, _, rounds = search(region, score, points)
                best, _ = refined_grid(score, p, levels)
                gaps.append(max(best - got, 0))
                counts.append(rounds)
            total.append(summary(f"{goal}, {p} factors", gaps, counts))
    summary("all", np.concatenate(total), [0])


def goal_score(goal, surfaces, points, stream):
    y = np.stack([f(points) for f in surfaces], 1)
    low, span = y.min(0), np.ptp(y, 0)
    limit = np.quantile(y, stream.uniform(.1, .6), axis=0)

    def score(x):
        v = np.stack([f(x) for f in surfaces], 1)
        if goal == "limits on two responses":
            broken = np.maximum((v[:, 1:] - limit[1:])/span[1:], 0).max(1)
            return np.where(broken > 0, -broken, (v[:, 0] - low[0])/span[0])
        if goal == "deepest inside three limits":
            return ((limit - v)/span).min(1)
        return np.prod(np.maximum((v - low)/span, 0), 1)**(1/3)
    return score


# ---------------------------------------------------------------- fixture
CASES = [("box2", "box", 2, False, 3), ("box2_condition", "box", 2, True, 5),
         ("box3", "box", 3, False, 7), ("box3_condition", "box", 3, True, 9),
         ("box5_condition", "box", 5, True, 11), ("box8", "box", 8, False, 13),
         ("mixture3", "mixture", 3, False, 15), ("mixture4_condition", "mixture", 4, True, 17),
         ("bounded4", "bounded mixture", 4, False, 19),
         ("bounded5_condition", "bounded mixture", 5, True, 21),
         ("mixture_process5_condition", "mixture and process", 5, True, 23),
         ("two_mixtures6", "two mixtures", 6, False, 25), ("categories4", "categories", 4, False, 27),
         ("categories5_condition", "categories", 5, True, 29),
         ("mixture_category_process5_condition", "mixture, category, process", 5, True, 31)]


def fixture_case(name, family, p, constrained, seed):
    stream = np.random.RandomState(seed)
    region, surface = problem(family, p, constrained, stream, peak=seed % 4 == 1)
    surface.round(3)
    best, where = surface.largest()
    worst, _ = surface.largest(-1)
    dense = surface(region.sample(200000))
    assert dense.max() <= best + 1e-12 and dense.min() >= worst - 1e-12, name
    dimensions = len(region.numeric) - len(region.groups)
    if dimensions <= 3:
        assert best - dense.max() < .02*(best - worst), name
    condition = region.condition or (np.zeros(p), 0.)
    return {
        "Name": name, "Types": list(region.kind),
        "Bounds": [[f[2], f[3]] if f[0] == "mixture" else [-1., 1.] if f[0] == "continuous" else [1, f[1]]
                   for f in region.factors],
        "NumLabels": [int(v) for v in region.labels],
        "Groups": [f[1] if f[0] == "mixture" else "" for f in region.factors],
        "Constant": surface.constant, "Linear": surface.linear.tolist(), "Quadratic": surface.quadratic.tolist(),
        "LabelFactor": [int(k) + 1 for k, _, _, _ in surface.effects],
        "LabelCode": [label for _, label, _, _ in surface.effects],
        "LabelConstant": [c for _, _, c, _ in surface.effects],
        "LabelSlopes": [s.tolist() for _, _, _, s in surface.effects],
        "Constrained": constrained, "ConditionCoefficients": condition[0].tolist(), "ConditionLimit": condition[1],
        "Largest": best, "Smallest": worst, "LargestAt": where.tolist()}


def example():
    low, high = np.array([40, 5, 10.]), np.array([80, 8, 60.])
    corners = np.array(list(itertools.product((-1., 1.), repeat=3)))[:, ::-1]
    stars = np.array([s*np.eye(3)[k] for k in range(3) for s in (-1, 1)])
    runs = np.vstack([corners, stars, np.zeros((3, 3))])

    def rows(x):
        a, b, c = x.T
        return np.stack([np.ones(len(x)), a, b, c, a*b, a*c, b*c, a*a, b*b, c*c], 1)
    truth = np.array([[88, 3, 1.2, 4, -1.5, -2, .4, -5.5, -4, -2.2], [1.15, .62, .18, .42, .05, .3, 0, .16, .22, .05]]).T
    stream = np.random.RandomState(4)
    clean = rows(runs) @ truth
    y = np.c_[(clean[:, 0] + stream.normal(0, .9, 17)).round(1), (clean[:, 1] + stream.normal(0, .07, 17)).round(2)]
    coefficients = np.linalg.lstsq(rows(runs), y, rcond=None)[0]
    residual = np.sqrt(((y - rows(runs) @ coefficients)**2).sum(0)/7)
    root = np.linalg.inv(np.linalg.qr(rows(runs))[1])
    # Half width of the 95 % range of one new run; 2.3646... is t(0.975) with 7 degrees of freedom.
    half = lambda x: 2.3646242515927844*np.sqrt(1 + ((rows(x) @ root)**2).sum(1))[:, None]*residual
    region = Region([("continuous",)]*3)
    fit = lambda x: rows(x) @ coefficients
    values = fit(np.vstack([region.grid(), region.sample(20000)]))
    span = np.ptp(values, 0)

    def limited(impurity, new_run=False):
        def score(x):
            v = fit(x)
            margin = half(x) if new_run else np.zeros_like(v)
            broken = np.maximum(np.maximum((85 - v[:, 0] + margin[:, 0])/span[0],
                                           (v[:, 1] + margin[:, 1] - impurity)/span[1]), 0)
            return np.where(broken > 0, -broken, (v[:, 0] - 85)/span[0])
        return score
    goals = [("highest_yield", lambda x: fit(x)[:, 0]), ("lowest_impurity", lambda x: -fit(x)[:, 1]),
             ("yield_with_limit", limited(1.3)),
             ("impossible_limits", limited(.5)),
             ("new_run_within_limits", limited(1.3, True))]
    best = []
    for name, score in goals:
        value, where = refined_grid(score, 3, 81)
        best.append({"Name": name, "Score": value, "Coded": where.tolist(), "Predicted": fit(where[None])[0].tolist()})
    return {"Runs": (low + (runs + 1)/2*(high - low)).tolist(), "Responses": y.tolist(),
            "Bounds": np.c_[low, high].tolist(), "Coefficients": coefficients.tolist(),
            "ResponseRange": span.tolist(), "Best": best}


def main():
    parser = argparse.ArgumentParser(description="Reference values of the direct search.")
    parser.add_argument("--study", nargs="?", type=int, const=100, metavar="surfaces",
                        help="count the misses of the search instead (default 100 surfaces per line)")
    options = parser.parse_args()
    if options.study:
        study(options.study)
        return
    content = {"_comment": "Generated by tests/fixtures/make_doe_direct_search_fixture.py; see its docstring.",
               "Cases": [fixture_case(*case) for case in CASES], "Example": example()}
    target = Path(__file__).with_name("doe_direct_search_reference.json")
    target.write_text(json.dumps(content, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {target.name} ({target.stat().st_size} bytes)")


if __name__ == "__main__":
    main()

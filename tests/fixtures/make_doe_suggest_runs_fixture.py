"""Reference values for the search of the next runs (tests/fixtures/doe_suggest_runs_reference.json).

Independent Python implementation, written from the equations below with full matrices and their inverses, scipy's
normal distribution and 60-digit arithmetic; no number comes from PATworks. Read by DOENoisyImprovementTest and
DOEStopAdviceTest.

    k(x,x') = v (1 + a + a^2/3) exp(-a) prod_c rho_c^[labels differ],  a^2 = 5 sum_j (u_j - u'_j)^2/l_j^2
    y_i     = f(x_i) + shift of the block + scatter;  constant mean with a flat prior; all scaled by the SD of y
LogImprovement   z and log(phi(z) + z Phi(z)) with 60 digits
Cases            runs with results, parameter sets with weights, "At" = all runs (with one that has no result) and
                 drawn true values there ("Values", one set per row). Average and Deviation: the true response at New
                 given the results AND the drawn values, from the joint covariance of results, At and New. So they
                 also show that the results say nothing more once the true values at the runs are known.
  LogGain        log of sum_t w_t s h((m_t - best_t)/s), for a maximum and a minimum
  Scores         goals with two responses: the drawn values m + s z with the stored normal numbers, the score u
                 of every draw, and log mean of softplus(d) + 0.05/(1 + d^2), d = (u - best u at the runs)/0.01;
                 Gain: mean of the improvement without smoothing, in the unit of the goal
Chance           several limits: product over the responses of the weighted chance per set, true mean and one new run
Range            d'inv(C)d and its chi-square tail for two rounds and two responses
Needs numpy, scipy and mpmath. Run from the repository root:
    python3 tests/fixtures/make_doe_suggest_runs_fixture.py
"""

import json, os
import mpmath as mp
import numpy as np
import scipy
from scipy.stats import chi2, norm

rng = np.random.default_rng(1400)
number = lambda x: np.asarray(x, float).tolist()
mp.mp.dps = 60


def log_h(z):
    z = mp.mpf(float(z))
    if z > -1e3:
        return mp.log(mp.npdf(z) + z * mp.ncdf(z))
    # Asymptotic series of the Mills ratio; the terms fall by a factor z^2 > 1e6
    total, term = mp.mpf(0), mp.mpf(1)
    for j in range(1, 14):
        term *= -(2 * j - 1) / z**2
        total -= term
    return -z * z / 2 - mp.log(2 * mp.pi) / 2 + mp.log(total)


class Process:
    """One response. theta: lengths, scatter, output variance, rho per category, block variance (all on the log scale)."""

    def __init__(self, unit, labels, block, y, theta, weight, name):
        self.unit, self.labels, self.block, self.y = map(np.asarray, (unit, labels, block, y))
        self.theta, self.weight, self.name = np.asarray(theta), np.asarray(weight), name
        self.center, self.scale = np.mean(y), np.std(y, ddof=1)
        self.L, self.C = self.unit.shape[1], self.labels.shape[1]
        self.has_blocks = len(set(block)) > 1

    def parameters(self, k):
        t = self.theta[k]
        rho = 1 / (1 + np.exp(-t[self.L + 2 : self.L + 2 + self.C]))
        return np.exp(t[: self.L]), np.exp(t[self.L]), np.exp(t[self.L + 1]), rho, np.exp(t[-1]) if self.has_blocks else 0.0

    def kernel(self, k, ua, la, ub, lb):
        length, _, v, rho, _ = self.parameters(k)
        a = np.sqrt(5 * (((ua[:, None] - ub[None]) / length) ** 2).sum(2))
        out = v * (1 + a + a * a / 3) * np.exp(-a)
        for c in range(self.C):
            out *= np.where(la[:, c][:, None] != lb[:, c][None], rho[c], 1)
        return out

    def given(self, k, observed, values, new):
        """Mean and SD at NEW = (unit, labels). OBSERVED: list of (unit, labels, covariance to add); flat prior on the mean."""
        u = np.vstack([o[0] for o in observed])
        l = np.vstack([o[1] for o in observed])
        A = self.kernel(k, u, l, u, l) + scipy.linalg.block_diag(*[o[2] for o in observed])
        # refine the inverse: A is close to singular where a run and its true value stand side by side
        inverse = np.array(mp.matrix(A.tolist()) ** -1, dtype=object).reshape(A.shape)
        t = np.array([mp.mpf(float(x)) for x in (values - self.center) / self.scale])
        one = np.array([mp.mpf(1)] * len(t))
        q = one @ inverse @ one
        b = (one @ inverse @ t) / q
        c = self.kernel(k, *new, u, l)
        mean, sd = [], []
        for row in c:
            g = inverse @ np.array([mp.mpf(float(x)) for x in row])
            h = 1 - g @ one
            mean.append(float(b + g @ (t - b)))
            variance = self.parameters(k)[2] - np.array([mp.mpf(float(x)) for x in row]) @ g + h * h / q
            sd.append(float(mp.sqrt(variance)))
        return self.center + self.scale * np.array(mean), self.scale * np.array(sd)

    def results(self, k):
        _, s, _, _, w = self.parameters(k)
        same = self.block[:, None] == self.block[None]
        return self.unit, self.labels, (s + 1e-9) * np.eye(len(self.y)) + w * same


def separate(n, p, smallest):
    """N points in the unit cube, no two closer than SMALLEST."""
    points = [rng.random(p)]
    while len(points) < n:
        x = rng.random(p)
        if min(np.linalg.norm(x - z) for z in points) > smallest:
            points.append(x)
    return np.round(points, 3)


out = dict(Versions=dict(numpy=np.__version__, scipy=scipy.__version__, mpmath=mp.__version__))
z = np.r_[3, 1.5, 0.3, 0, -0.5, -0.999, -1, -1.001, -1.5, -3, -8, -20, -37.5, -40, -1e2, -1e3, -1e4, -1e5, -1e6, -9.9e6, -1e7, -1.01e7, -4.5e7, -1e8]
out["LogImprovement"] = [number(z), [float(log_h(x)) for x in z]]

EXTRA = 1e-12
cases = []
for name in ("blocks", "category"):
    p, S, T = 2, 3, 6
    at = separate(9, p, 0.22)
    labels = np.zeros((9, 0)) if name == "blocks" else rng.integers(1, 3, (9, 1)).astype(float)
    block = np.array([1, 1, 1, 1, 2, 2, 3, 3] if name == "blocks" else [1] * 8)
    unit = at[:8]                                                    # run 9 has no result yet
    y = np.column_stack([60 + 20 * np.sin(3 * unit[:, 0]) - 9 * unit[:, 1], 1 + unit[:, 0] * unit[:, 1]])
    y = np.round(y + rng.normal(0, 1, y.shape) * [2.0, 0.05], 2)
    weight = np.array([0.5, 0.3, 0.2])
    fits = []
    for r in range(2):
        theta = np.column_stack([rng.normal(-0.4, 0.3, (S, p)), rng.normal(-3, 0.5, S), rng.normal(0, 0.4, S)]
                                + ([rng.normal(-2.5, 0.4, S)] if name == "blocks" else [rng.normal(0.5, 0.5, S)]))
        fits.append(Process(unit, labels[:8], block, y[:, r], np.round(theta, 3), weight, name))
    sets = np.tile([1, 2, 3], 2)
    new = (np.round(np.vstack([rng.random((4, p)), at[3] + [0.004, -0.003]]), 3), np.ones((5, labels.shape[1])))
    record = dict(Name=name, Unit=number(unit), Labels=number(labels[:8]), Block=block.tolist(), At=number(at), AtLabels=number(labels),
                  New=number(new[0]), NewLabels=number(new[1]), Weight=number(weight), Sets=sets.tolist(), Extra=EXTRA, Responses=[])
    drawn, averages, deviations, normals = [], [], [], []
    for r, fit in enumerate(fits):
        spread = [np.eye(9) * EXTRA]
        values = np.round(np.interp(np.arange(9), np.arange(8), y[:, r])[None] + rng.normal(0, 0.25, (T, 9)) * fit.scale, 4)
        average, deviation = np.empty((5, T)), np.empty((5, T))
        for t, k in enumerate(sets - 1):
            observed = [fit.results(k), (at, labels, spread[0])]
            average[:, t], deviation[:, t] = fit.given(k, observed, np.r_[fit.y, values[t]], new)
            alone = fit.given(k, observed[1:], values[t], new)
            assert np.allclose(average[:, t], alone[0], rtol=1e-7) and np.allclose(deviation[:, t], alone[1], rtol=1e-7)
        gain = {}
        for sign, key in ((1, "LogGainMaximize"), (-1, "LogGainMinimize")):
            best = (sign * values).max(1)
            total = [mp.fsum(mp.mpf(float(weight[k] / 2)) * mp.mpf(float(deviation[i, t]))
                             * mp.exp(log_h((sign * average[i, t] - best[t]) / deviation[i, t]))
                             for t, k in enumerate(sets - 1)) for i in range(5)]
            gain[key] = [float(mp.log(g)) for g in total]
        record["Responses"].append(dict(Y=number(fit.y), Theta=number(fit.theta), Values=number(values), Average=number(average),
                                        Deviation=number(deviation), **gain))
        drawn.append(values), averages.append(average), deviations.append(deviation)
        normals.append(np.round(rng.normal(size=T), 3))

    # Scores of goals. u per draw as in the plan of the function; floor: smallest value at the runs less 0.2 SD
    scale, span = fits[0].scale, np.array([25.0, 1.5])
    at_new = [averages[r] + deviations[r] * normals[r] for r in range(2)]
    target, top = float(np.round(np.median(y[:, 0]), 1)), float(np.round(np.median(y[:, 1]), 2))
    ends = np.array([[y[:, 0].min(), y[:, 0].max()], [y[:, 1].min(), y[:, 1].max()]]).round(2)

    def limited(value, floor, f):
        broken = (f[1] - top) / span[1]
        return np.where(broken > 0, -broken, np.maximum(value(f[0]) - floor, 0) / scale)

    def two_goals(f):
        first = np.clip((f[0] - ends[0, 0]) / (ends[0, 1] - ends[0, 0]), 0, 1)
        second = np.clip((ends[1, 1] - f[1]) / (ends[1, 1] - ends[1, 0]), 0, 1)
        return (first**2 * second) ** (1 / 3)                        # importance 2 and 1

    rows = dict(target=(lambda f: -abs(f[0] - target) / scale, scale, False))
    for key, value in (("maximizeWithLimit", lambda v: v), ("targetWithLimit", lambda v: -abs(v - target))):
        floor = value(drawn[0]).min() - 0.2 * scale
        rows[key] = (lambda f, v=value, b=floor: limited(v, b, f), scale, True)
    rows["onlyLimits"] = (lambda f: np.minimum((f[0] - ends[0].mean()) / span[0], (top - f[1]) / span[1]), 1.0, False)
    rows["twoGoals"] = (two_goals, 1.0, True)
    record["Goals"] = dict(Target=target, Top=top, Low=float(ends[0].mean()), Range=number(span), Ends=number(ends), Scale=scale,
                           Normals=number(np.column_stack(normals)))
    for key, (u, unit_of_gain, cut) in rows.items():
        best, each = u(drawn).max(1), u([a for a in at_new])
        d = (each - best) / 0.01
        smooth = np.logaddexp(0, d) + 0.05 / (1 + d * d)
        plain = np.maximum(each, 0) - np.maximum(best, 0) if cut else each - best
        record["Goals"][key] = dict(Score=number(np.log(smooth.mean(1))), Gain=number(unit_of_gain * np.maximum(plain, 0).mean(1)), Best=number(best))

    # Chance of the limits for the true response and for one new run, from the results alone
    limits = np.array([[ends[0].mean(), ends[0, 1]], [-np.inf, top]])
    chance = np.ones((2, 5))
    for r, fit in enumerate(fits):
        each = np.zeros((2, 5))
        for k in range(S):
            m, s = fit.given(k, [fit.results(k)], fit.y, new)
            _, scatter, _, _, shift = fit.parameters(k)
            for i, extra in enumerate((0, fit.scale**2 * (scatter + shift))):
                sd = np.sqrt(s**2 + extra)
                each[i] += weight[k] * (norm.cdf(limits[r, 1], m, sd) - norm.cdf(limits[r, 0], m, sd))
        chance *= each
    record["Chance"], record["ChanceLow"], record["ChanceHigh"] = number(chance), [limits[0, 0], -1e9], number(limits[:, 1])
    cases.append(record)
out["Cases"] = cases

rounds = []
for r in range(2):
    B = rng.normal(size=(2, 4, 4))
    C = np.round([b @ b.T + np.eye(4) for b in B], 3)
    predicted, y = np.round(rng.normal(size=(4, 2)) * 3, 2), np.round(rng.normal(size=(4, 2)) * 4, 2)
    use = [[0, 1, 2, 3], [0, 2, 3]] if r else [[0, 1, 2], [0, 1, 2]]   # missing: run 2 of response 2; changed: run 4 of round 1
    distance = [float((y[u, k] - predicted[u, k]) @ np.linalg.inv(C[k][np.ix_(u, u)]) @ (y[u, k] - predicted[u, k])) for k, u in enumerate(use)]
    rounds.append(dict(Predicted=number(predicted), Covariance=number(C.transpose(1, 2, 0)), Y=number(y), Number=[len(u) for u in use],
                       Distance=distance, PValue=[float(chi2.sf(d, len(u))) for d, u in zip(distance, use)]))
out["Range"] = rounds

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "doe_suggest_runs_reference.json")
with open(path, "w") as f:
    json.dump(out, f, indent=None, separators=(",", ":"))
    f.write("\n")
print(os.path.getsize(path), "bytes")

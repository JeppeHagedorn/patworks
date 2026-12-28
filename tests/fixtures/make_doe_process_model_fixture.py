"""Reference values for patworks.doe.GaussianProcessModel (tests/fixtures/doe_process_model_reference.json).

Independent Python implementation, written from the equations below with full matrices and their inverses; no number
comes from PATworks. Read by DOEGaussianProcessModelTest.

    k(x,x') = v (1 + a + a^2/3) exp(-a) prod_c rho_c^[labels differ],  a^2 = 5 sum_j (u_j - u'_j)^2/l_j^2
    A       = K + w [same block] + (s + 1e-9) I
    J       = r' inv(A) r/2 + log det(A)/2 - log prior,  r = y - b,  b = 1'inv(A)y / 1'inv(A)1
theta = [log l_j; log s; log v; logit rho_c; log w]. u is the share of the range of a continuous factor, and of the
range that a mixture part can reach given the bounds of the other parts. The response is centred and divided by its SD.

Per case:
  Objective, Gradient   J at Theta, and its derivatives by a five-point difference formula
  Best, BestObjective   smallest J found by scipy (L-BFGS-B from 12 starts, polished with BFGS)
  Sets, Weights         Best + inv(sqrtm(H)) z for the stored numbers z, with H from central differences of the
                        gradient (eigenvalues below 0.25 raised to it), and their importance weights
  Mean, SD, SDNewRuns   prediction at New, averaged over the sets: true mean, and average of 3 new runs in one new block
  Joint                 mean and covariance of one new run at each of New, in the blocks NewBlocks
  LeaveOneOut           every run predicted from the others by the same formulas, one run deleted at a time; the same
                        for the second-order model with covariance s I + w [same block]. s and w: weighted means
Awkward                 six runs with a covariance that no data can have (blocks: 1 with 2, 2 with 3, but 1 not with 3) and a Best
                        near two bounds. So every rule of the sets acts: an eigenvalue below 0.25, sets on a bound, a
                        weight above 0.25, and sets whose covariance is not positive definite (J = 1e10, weight 0)
ExpectedDistance        E|f - T| of a normal variable by numerical integration
Needs numpy and scipy. Run from the repository root:
    python3 tests/fixtures/make_doe_process_model_fixture.py
"""

import itertools, json, os
import numpy as np
import scipy
from scipy.integrate import quad
from scipy.linalg import sqrtm
from scipy.optimize import minimize
from scipy.stats import norm

rng = np.random.default_rng(20261228)
number = lambda x: np.asarray(x, float).tolist()


class Case:
    """Factors: name -> ("continuous", low, high) | ("mixture", low, high) | ("categorical", labels)."""

    def __init__(self, name, factors, runs, y, blocks=None):
        self.name, self.factors, self.runs = name, factors, np.asarray(runs, float)
        self.blocks = np.ones(len(runs), int) if blocks is None else np.asarray(blocks)
        self.has_blocks = blocks is not None
        self.same = self.blocks[:, None] == self.blocks[None]
        kinds = [f[0] for f in factors.values()]
        self.numeric = [j for j, k in enumerate(kinds) if k != "categorical"]
        self.category = [j for j, k in enumerate(kinds) if k == "categorical"]
        parts = [j for j, k in enumerate(kinds) if k == "mixture"]
        F = list(factors.values())
        self.low, self.high = {}, {}
        for j in self.numeric:
            low, high = F[j][1:]
            if j in parts:                                  # what the other parts leave
                others = [F[i][1:] for i in parts if i != j]
                low, high = max(low, 1 - sum(o[1] for o in others)), min(high, 1 - sum(o[0] for o in others))
            self.low[j], self.high[j] = low, high
        self.free = len(self.numeric) - bool(parts)
        self.y = np.asarray(y, float)
        self.center, self.scale = self.y.mean(), self.y.std(ddof=1)
        self.t = (self.y - self.center) / self.scale
        self.L, self.C = len(self.numeric), len(self.category)
        self.q = self.L + 2 + self.C + self.has_blocks

    def read(self, theta):
        L, C = self.L, self.C
        w = np.exp(theta[-1]) if self.has_blocks else 0.0
        return np.exp(theta[:L]), np.exp(theta[L]), np.exp(theta[L + 1]), 1 / (1 + np.exp(-theta[L + 2 : L + 2 + C])), w

    def k(self, theta, a, b):
        l, _, v, rho, _ = self.read(theta)
        out = np.empty((len(a), len(b)))
        for i, x in enumerate(a):
            for j, z in enumerate(b):
                r2 = sum(((x[f] - z[f]) / (self.high[f] - self.low[f]) / l[n]) ** 2 for n, f in enumerate(self.numeric))
                d = np.sqrt(5 * r2)
                out[i, j] = v * (1 + d + d * d / 3) * np.exp(-d)
                for c, f in enumerate(self.category):
                    out[i, j] *= rho[c] if x[f] != z[f] else 1
        return out

    def covariance(self, theta, rows=slice(None)):
        _, s, _, _, w = self.read(theta)
        X = self.runs[rows]
        return self.k(theta, X, X) + w * self.same[rows][:, rows] + (s + 1e-9) * np.eye(len(X))

    def objective(self, theta):
        l, s, v, rho, w = self.read(theta)
        A = self.covariance(theta)
        if np.linalg.eigvalsh(A)[0] <= 0:
            return 1e10
        inverse = np.linalg.inv(A)
        b = inverse.sum(0) @ self.t / inverse.sum()
        r = self.t - b
        logs = lambda x, centre, sd: -0.5 * ((np.log(x) - centre) / sd) ** 2
        prior = logs(l, np.log(0.7) + 0.5 * np.log(self.free), 0.8).sum() + logs(s, np.log(0.05), 1.5) + logs(v, 0, 0.7)
        prior += (2.5 * np.log(rho) + 1.5 * np.log(1 - rho)).sum() + (logs(w, np.log(0.05), 1.5) if self.has_blocks else 0)
        return 0.5 * r @ inverse @ r - 0.5 * np.linalg.slogdet(inverse)[1] - prior

    def gradient(self, theta, h=2e-3):
        f = lambda e, m: self.objective(theta + m * h * e)
        return np.array([(8 * (f(e, 1) - f(e, -1)) - f(e, 2) + f(e, -2)) / (12 * h) for e in np.eye(self.q)])

    def limits(self):
        low = [np.log(0.025)] * self.L + [np.log(1e-6), np.log(1e-3)] + [-6.0] * self.C + [np.log(1e-6)] * self.has_blocks
        high = [np.log(50)] * self.L + [np.log(4), np.log(50)] + [6.0] * self.C + [np.log(4)] * self.has_blocks
        return np.array(low), np.array(high)

    def best(self):
        low, high = self.limits()
        found = None
        for i in range(12):
            start = np.r_[np.log(0.7 * np.sqrt(self.free)) + rng.normal(0, 0.8, self.L), np.log(10.0 ** rng.uniform(-3, 0)),
                          rng.normal(0, 0.5), rng.normal(0.5, 1, self.C), [np.log(0.1)] * self.has_blocks]
            r = minimize(self.objective, np.clip(start, low, high), jac=self.gradient, method="L-BFGS-B",
                         bounds=list(zip(low, high)), options=dict(maxiter=200, ftol=1e-14, gtol=1e-8))
            if found is None or r.fun < found.fun:
                found = r
        assert np.all((found.x > low + 0.01) & (found.x < high - 0.01)), self.name
        r = minimize(self.objective, found.x, jac=self.gradient, method="BFGS", options=dict(gtol=1e-9))
        return (r.x, r.fun) if r.fun < found.fun else (found.x, found.fun)

    def curvature(self, best, h=1e-3):
        H = np.array([(self.gradient(best + h * e) - self.gradient(best - h * e)) / (2 * h) for e in np.eye(self.q)])
        return (H + H.T) / 2

    def sets(self, best, z):
        values, V = np.linalg.eigh(self.curvature(best))
        root = np.linalg.inv(sqrtm(V @ np.diag(np.maximum(values, 0.25)) @ V.T).real)
        theta = np.clip(best + z @ root, *self.limits())
        logw = np.array([-self.objective(t) for t in theta]) + 0.5 * (z**2).sum(1)
        w = np.exp(logw - logw.max())
        w = np.minimum(w / w.sum(), 0.25)
        return theta, w / w.sum()

    def posterior(self, theta, new, rows=slice(None), blocks=None):
        """Scaled mean and covariance of the true response at NEW, plus the shift of the block when BLOCKS is given."""
        *_, w = self.read(theta)
        inverse = np.linalg.inv(self.covariance(theta, rows))
        c = self.k(theta, new, self.runs[rows])
        prior = self.k(theta, new, new)
        if blocks is not None:
            c = c + w * (blocks[:, None] == self.blocks[rows][None])
            prior = prior + w * (blocks[:, None] == blocks[None])
        total = inverse.sum()
        b = inverse.sum(0) @ self.t[rows] / total
        h = 1 - c @ inverse.sum(1)
        return b + c @ inverse @ (self.t[rows] - b), prior - c @ inverse @ c.T + np.outer(h, h) / total

    def second_order(self):
        """Columns of the full second-order model; the last mixture part and the first label are the reference."""
        kinds = [f[0] for f in self.factors.values()]
        parts = [j for j, k in enumerate(kinds) if k == "mixture"]
        columns = []                                        # (factor, values)
        for j, f in enumerate(self.factors.values()):
            x = self.runs[:, j]
            if f[0] == "continuous":
                columns.append((j, 2 * (x - f[1]) / (f[2] - f[1]) - 1))
            elif f[0] == "mixture" and j != parts[-1]:
                columns.append((j, x))
            elif f[0] == "categorical":
                columns += [(j, (x == c + 1.0).astype(float)) for c in range(1, len(f[1]))]
        F = [np.ones(len(self.y))] + [c for _, c in columns]
        F += [a * b for (i, a), (j, b) in itertools.combinations(columns, 2) if i != j]
        F += [c * c for j, c in columns if kinds[j] != "categorical"]
        return np.column_stack(F)

    def leave_out(self, theta, w):
        """Errors in response units and in standard deviations; one run deleted at a time."""
        n, S = len(self.y), len(theta)
        e, z = np.zeros((n, S)), np.zeros((n, S))
        for s, t in enumerate(theta):
            for i in range(n):
                rest = np.arange(n) != i
                m, C = self.posterior(t, self.runs[[i]], rest, self.blocks[[i]])
                e[i, s] = self.t[i] - m[0]
                z[i, s] = e[i, s] / np.sqrt(C[0, 0] + self.read(t)[1] + 1e-9)
        return self.scale * e @ w, z @ w

    def leave_out_second_order(self, s, w):
        n, F = len(self.y), self.second_order()
        if n <= F.shape[1]:
            return None, None, F.shape[1]
        A = s * np.eye(n) + w * (self.blocks[:, None] == self.blocks[None])
        e, z = np.empty(n), np.empty(n)
        for i in range(n):
            r = np.arange(n) != i
            inverse = np.linalg.inv(A[np.ix_(r, r)])
            M = np.linalg.inv(F[r].T @ inverse @ F[r])
            b = M @ F[r].T @ inverse @ self.t[r]
            c = A[i, r]
            e[i] = self.t[i] - F[i] @ b - c @ inverse @ (self.t[r] - F[r] @ b)
            h = F[i] - c @ inverse @ F[r]
            z[i] = e[i] / np.sqrt(A[i, i] - c @ inverse @ c + h @ M @ h)
        return self.scale * e, z, F.shape[1]


def spread(n, p):
    """A random Latin hypercube on 0..1, two decimals."""
    return np.round(np.stack([(rng.permutation(n) + 0.5) / n for _ in range(p)], 1), 2)


def scaled(u, *bounds):
    return np.column_stack([np.round(a + (b - a) * u[:, j], 3) for j, (a, b) in enumerate(bounds)])


def blends(n, bounds):
    """Random blends of three parts inside their bounds, three decimals."""
    out = []
    while len(out) < n:
        x = np.round(rng.dirichlet([1, 1, 1]), 3)
        x[2] = round(1 - x[0] - x[1], 3)
        if all(a <= v <= b for v, (a, b) in zip(x, bounds)):
            out.append(x)
    return np.array(out)


C = lambda a, b: ("continuous", a, b)
noise = lambda n, s: s * rng.normal(size=n)
cases = []

X = scaled(spread(8, 2), (40, 80), (5, 8))
X = np.vstack([X, X[[2, 2]]])                               # a setting made three times
y = 80 - ((X[:, 0] - 62) / 9) ** 2 - 4 * (X[:, 1] - 6.4) ** 2 + noise(10, 1.5)
cases.append((Case("two factors, repeats", {"T": C(40, 80), "pH": C(5, 8)}, X, y), scaled(spread(4, 2), (40, 80), (5, 8))))

X = scaled(spread(16, 3), (0, 10), (-1, 1), (100, 200))
y = np.sin(X[:, 0] / 2) + X[:, 1] * X[:, 2] / 200 + noise(16, 0.05)
cases.append((Case("three factors", {"A": C(0, 10), "B": C(-1, 1), "C": C(100, 200)}, X, y),
              scaled(spread(4, 3), (0, 10), (-1, 1), (100, 200))))

X = scaled(spread(24, 5), *[(0, 1)] * 5)
y = 10 * np.exp(-3 * ((X[:, 0] - 0.6) ** 2 + (X[:, 1] - 0.3) ** 2)) + 2 * X[:, 2] + noise(24, 0.4)
cases.append((Case("five factors", {n: C(0, 1) for n in "ABCDE"}, X, y), scaled(spread(3, 5), *[(0, 1)] * 5)))

X = np.column_stack([scaled(spread(18, 2), (20, 60), (1, 9)), rng.permutation(np.tile([1, 2, 3], 6))])
y = 0.1 * X[:, 0] - 0.2 * (X[:, 1] - 4) ** 2 + np.array([0, 1.5, -1])[X[:, 2].astype(int) - 1] + noise(18, 0.3)
new = np.column_stack([scaled(spread(4, 2), (20, 60), (1, 9)), [1, 2, 3, 2]])
cases.append((Case("category", {"T": C(20, 60), "Time": C(1, 9), "Resin": ("categorical", ["P", "Q", "R"])}, X, y), new))

bounds = [(0.1, 0.9), (0.2, 0.5), (0.0, 0.3)]               # the first part can only reach 0.2 to 0.8
X = blends(12, bounds)
y = 4 * X[:, 0] * X[:, 1] + 3 * X[:, 2] - 6 * X[:, 2] ** 2 + noise(12, 0.03)
cases.append((Case("mixture", {n: ("mixture", *b) for n, b in zip(["Water", "Ethanol", "Acetone"], bounds)}, X, y), blends(4, bounds)))

X = scaled(spread(15, 2), (0, 100), (2, 4))
X[3, 0] = 102.5                                             # made just outside the bound
g = np.array([1] * 6 + [2] * 5 + [3] + [4] * 3)             # block 3 has a single run
y = 50 - ((X[:, 0] - 40) / 20) ** 2 + 3 * X[:, 1] + np.array([0, 3.0, -2.5, 1.0])[g - 1] + noise(15, 0.5)
cases.append((Case("blocks", {"Load": C(0, 100), "Flow": C(2, 4)}, X, y, g), scaled(spread(5, 2), (0, 100), (2, 4))))

out = {"About": __doc__, "Versions": dict(numpy=np.__version__, scipy=scipy.__version__), "Cases": []}
for case, new in cases:
    best, value = case.best()
    theta = best + 0.3 * rng.normal(size=case.q)
    z = norm.ppf(np.stack([(rng.permutation(16) + 0.5) / 16 for _ in range(case.q)], 1))
    sets, w = case.sets(best, z)
    mean = [case.posterior(t, new)[0] for t in sets]
    cov = [case.posterior(t, new)[1] for t in sets]
    M = w @ np.array(mean)
    apart = np.array(mean) - M
    S2 = w @ np.array([np.diag(c) for c in cov]) + w @ apart**2
    s = np.array([case.read(t)[1] for t in sets])
    b = np.array([case.read(t)[4] for t in sets])
    old = np.array([1, 2, 7, 7, 3])[: len(new)] if case.has_blocks else np.full(len(new), 7)
    each = [case.posterior(t, new, blocks=old) for t in sets]
    J = w @ np.array([m for m, _ in each])
    joint = sum(a * (c + np.outer(m - J, m - J) + v * np.eye(len(new))) for a, (m, c), v in zip(w, each, s))
    e, zz = case.leave_out(sets, w)
    e2, z2, terms = case.leave_out_second_order(w @ s, w @ b)
    F = list(case.factors.values())
    record = dict(
        Name=case.name, FactorNames=list(case.factors), Types=[f[0] for f in F],
        Bounds=[[0, 0] if f[0] == "categorical" else list(f[1:]) for f in F],
        Labels=next((f[1] for f in F if f[0] == "categorical"), []),
        Runs=number(case.runs), Y=number(case.y), Blocks=case.blocks.tolist() if case.has_blocks else [],
        FreeDimension=case.free, Theta=number(theta), Objective=case.objective(theta), Gradient=number(case.gradient(theta)),
        Best=number(best), BestObjective=value, Normals=number(z), Sets=number(sets), Weights=number(w),
        New=number(new), Mean=number(case.center + case.scale * M), SD=number(case.scale * np.sqrt(S2)),
        SDNewRuns=number(case.scale * np.sqrt(S2 + w @ (b + s / 3))), NewBlocks=old.tolist(),
        JointMean=number(case.center + case.scale * J), JointCovariance=number(case.scale**2 * joint),
        LeaveOneOut=number(e), Standardized=number(zz), NumTerms=terms,
        SecondOrder=[] if e2 is None else number(e2), SecondOrderStandardized=[] if e2 is None else number(z2))
    out["Cases"].append(record)
    print(case.name, "J", round(value, 4), "theta", np.round(best, 2), "largest weight", w.max().round(3))

rows = [0, 1, 2, 6, 7, 8]                                   # of the last case
few = Case("awkward", case.factors, case.runs[rows], case.y[rows], case.blocks[rows])
few.same = np.ones((6, 6), bool)
few.same[0, 2] = few.same[2, 0] = False
best = np.array([-3.0, 0.4, -3.2, 2.4, -0.3])
sets, w = few.sets(best, z)
failed = np.array([few.objective(t) for t in sets]) == 1e10
low, high = few.limits()
assert np.linalg.eigvalsh(few.curvature(best))[0] < 0.24 and w.max() > 0.26 and 0 < failed.sum() < 8
assert ((sets == low) | (sets == high)).any() and w[failed].max() == 0
mean, cov = zip(*[few.posterior(t, new) for t in sets[~failed]])
M = w[~failed] @ np.array(mean)
S2 = w[~failed] @ (np.array([np.diag(c) for c in cov]) + (np.array(mean) - M) ** 2)
F = list(few.factors.values())
out["Awkward"] = dict(
    Name=few.name, FactorNames=list(few.factors), Types=[f[0] for f in F], Bounds=[list(f[1:]) for f in F], Labels=[],
    Runs=number(few.runs), Y=number(few.y), Blocks=few.blocks.tolist(), SameBlock=number(few.same),
    Best=number(best), Normals=number(z), Sets=number(sets), Weights=number(w), Failed=failed.astype(int).tolist(),
    New=number(new), Mean=number(few.center + few.scale * M), SD=number(few.scale * np.sqrt(S2)))
print(few.name, "weights", w.round(3), "failed", np.flatnonzero(failed) + 1)

distance = []
for m, s, t in [(1.0, 0.5, 1.0), (1.0, 0.5, 1.4), (-2.0, 1.5, 0.3), (5.0, 0.01, 4.0), (0.0, 3.0, -0.5)]:
    f = lambda x: abs(x - t) * norm.pdf(x, m, s)
    ends = [m - 12 * s, min(max(t, m - 12 * s), m + 12 * s), m + 12 * s]
    distance.append([m, s, t, sum(quad(f, a, b, epsabs=1e-13, epsrel=1e-13)[0] for a, b in zip(ends, ends[1:]) if b > a)])
out["ExpectedDistance"] = distance

path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "doe_process_model_reference.json")
with open(path, "w") as f:
    json.dump(out, f, indent=None, separators=(",", ":"))
    f.write("\n")
print(os.path.getsize(path), "bytes")

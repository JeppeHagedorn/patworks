"""Reference values for the DOE windows and the functions they call (tests/fixtures/doe_windows_reference.json).

Independent Python implementation; no number comes from PATworks. Read by DOEWindowSupportTest and by the tests of
the prediction-error curve and of the search for best settings.
  Precision   standard error over the region against the share of the region, in units of the run-to-run SD
  Example     a simulated process: invented coefficients, normal noise, rounded; 17 runs of a face-centred central
              composite plan with 3 centre runs, two responses, least-squares fit
  Best        settings with the best predictions inside the limits, by SLSQP from the 40 best points of the region
  Goals       share of the region, and of one slice, where the predictions keep the limits
  Confirm     half widths of prediction intervals for the average of 1 and 3 new runs
  Impossible  limits that no setting keeps
  Power       partial t tests with fixed blocks and whole plots; Kenward-Roger (1997) degrees of freedom. The third
              plan is the I-optimal split-plot design of Jones and Goos (2012), Table 4
  Opening     power and prediction variance of the plan that the planning window opens with
Region points: RandomState(5489).random_sample equals MATLAB's rand(RandStream('mt19937ar','Seed',5489),20000,p),
filled column by column.
Needs numpy and scipy. Run from the repository root:
    python3 tests/fixtures/make_doe_windows_fixture.py
"""

import itertools, json, math, os
import numpy as np
from scipy import stats
from scipy.optimize import minimize


def terms(p, model):
    I = np.eye(p, dtype=int)
    T = [np.zeros(p, int)] + list(I)
    if model == "quadratic":
        T += [I[a] + I[b] for a, b in itertools.combinations(range(p), 2)] + list(2 * I)
    return np.array(T)


mm = lambda D, T: np.stack([np.prod(np.atleast_2d(D) ** t, axis=1) for t in T], 1)


def sample(p):
    return 2 * np.random.RandomState(5489).random_sample(20000 * p).reshape(p, 20000).T - 1


def curve(X, Z):
    R = np.linalg.qr(X, mode="r")
    v = np.sort((np.linalg.solve(R.T, Z.T) ** 2).sum(0))
    n = len(v)
    return [float(math.sqrt(v[max(1, -(-k * n // 100)) - 1])) for k in range(101)], float(v.mean())


out = {"About": __doc__}
# 1. prediction error over the region
cases = []
g = lambda p, L: np.array(list(itertools.product(np.linspace(-1, 1, L), repeat=p)))[:, ::-1]
for name, D, model in (
    ("one factor, two runs", np.array([[-1.0], [1.0]]), "linear"),
    ("2-by-2 factorial", g(2, 2), "linear"),
    ("3-by-3 factorial", g(2, 3), "quadratic"),
):
    T = terms(D.shape[1], model)
    c, m = curve(mm(D, T), mm(sample(D.shape[1]), T))
    cases.append(dict(Name=name, Runs=D.tolist(), Model=model, StandardError=c, SampleMeanVariance=m))
u = np.random.RandomState(5489).random_sample(60000).reshape(3, 20000).T
e = -np.log(u)
P = e / e.sum(1, keepdims=True)
D = np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1], [1 / 3] * 3])
keep = lambda A: np.c_[np.ones(len(A)), A[:, 0], A[:, 1]]
c, m = curve(keep(D), keep(P))
cases.append(
    dict(
        Name="three-part mixture, vertices and centroid",
        Runs=D.tolist(),
        Model="linear",
        StandardError=c,
        SampleMeanVariance=m,
    )
)
out["Precision"] = cases
# 2. example experiment
low, high = np.array([40, 5, 10.0]), np.array([80, 8, 60.0])
p = 3
D = np.vstack([g(3, 2), [s * np.eye(3)[k] for k in range(3) for s in (-1, 1)], np.zeros((3, 3))])
T = terms(3, "quadratic")
by = np.array([88, 3.0, 1.2, 4.0, -1.5, -2.0, 0.4, -5.5, -4.0, -2.2])
bi = np.array([1.15, 0.62, 0.18, 0.42, 0.05, 0.30, 0, 0.16, 0.22, 0.05])
rng = np.random.RandomState(4)
X = mm(D, T)
y = np.c_[(X @ by + rng.normal(0, 0.9, 17)).round(1), (X @ bi + rng.normal(0, 0.07, 17)).round(2)]
n, q = X.shape
G = np.linalg.inv(X.T @ X)
B = G @ X.T @ y
r = y - X @ B
s2 = (r**2).sum(0) / (n - q)
tc = stats.t.isf(0.025, n - q)
h = np.einsum("ij,jk,ik->i", X, G, X)
pe = ((y[14:] - y[14:].mean(0)) ** 2).sum(0)
sse = (r**2).sum(0)
lof = sse - pe
F = (lof / (n - q - 2)) / (pe / 2)
sst = ((y - y.mean(0)) ** 2).sum(0)
press = ((r / (1 - h[:, None])) ** 2).sum(0)
ex = dict(
    FactorNames=["Temperature", "pH", "Time"],
    Units=["degC", "", "min"],
    Bounds=np.c_[low, high].tolist(),
    ResponseNames=["Yield", "Impurity"],
    ResponseUnits=["%", "%"],
    CodedRuns=D.tolist(),
    PhysicalRuns=(low + (D + 1) / 2 * (high - low)).tolist(),
    Responses=y.tolist(),
    TermNames=[
        "Intercept",
        "Temperature",
        "pH",
        "Time",
        "Temperature:pH",
        "Temperature:Time",
        "pH:Time",
        "Temperature^2",
        "pH^2",
        "Time^2",
    ],
    Coefficients=B.tolist(),
    StandardError=np.sqrt(np.outer(np.diag(G), s2)).tolist(),
    ResidualSD=np.sqrt(s2).tolist(),
    DFE=n - q,
    CriticalT=float(tc),
    R2=(1 - sse / sst).tolist(),
    PredictedR2=(1 - press / sst).tolist(),
    LackOfFitF=F.tolist(),
    LackOfFitP=stats.f.sf(F, n - q - 2, 2).tolist(),
)
f = lambda C: mm(C, T) @ B
half = lambda C, m: tc * np.sqrt(np.outer(np.einsum("ij,jk,ik->i", mm(C, T), G, mm(C, T)) + 1 / m, s2))
# 3. best settings: SLSQP from the best 40 of 27+20000 points; the scale of a goal is the best value the response reaches alone
Z = np.vstack([g(3, 3), sample(3)])
bd = [(-1, 1)] * 3


def solve(obj, cons=(), rank=None):
    v = np.array([obj(z) for z in Z[:0]]) if rank is None else rank
    best = None
    for z in Z[np.argsort(v)[:40]]:
        o = minimize(
            obj, z, method="SLSQP", bounds=bd, constraints=list(cons), options=dict(ftol=1e-14, maxiter=500)
        )
        if o.success and all(c["fun"](o.x) > -1e-9 for c in cons) and (best is None or o.fun < best.fun):
            best = o
    return best


Y = f(Z)
one = lambda k: (lambda z: f(z)[0, k])
top = -solve(lambda z: -one(0)(z), rank=-Y[:, 0]).fun
bottom = solve(one(1), rank=Y[:, 1]).fun
cy = [dict(type="ineq", fun=lambda z: one(0)(z) - 85), dict(type="ineq", fun=lambda z: 1.3 - one(1)(z))]
bad = ~((Y[:, 0] >= 85) & (Y[:, 1] <= 1.3))
best = []


def add(name, goals, obj, rank):
    o = solve(obj, cy, np.where(bad, 1e9, rank))
    x = o.x
    best.append(
        dict(
            Name=name,
            Goals=goals,
            Limits=[[85, None], [None, 1.3]],
            Coded=x.tolist(),
            Physical=(low + (x + 1) / 2 * (high - low)).tolist(),
            Predicted=f(x)[0].tolist(),
            HalfWidthNewRun=half(x[None], 1)[0].tolist(),
            Desirability=float(-obj(x)) if goals[1] == "minimize" else float((f(x)[0, 0] - 85) / (top - 85)),
        )
    )


add(
    "yield as high as possible, impurity within its limit",
    ["maximize", "limit"],
    lambda z: -one(0)(z),
    -Y[:, 0],
)
D2 = lambda z: -math.sqrt(
    max((one(0)(z) - 85) / (top - 85), 1e-300) * max((1.3 - one(1)(z)) / (1.3 - bottom), 1e-300)
)
add(
    "yield high, impurity low",
    ["maximize", "minimize"],
    D2,
    np.array([-math.sqrt(max((a - 85) / (top - 85), 0) * max((1.3 - b) / (1.3 - bottom), 0)) for a, b in Y]),
)
# the 95 % range of a new run, not only the prediction, inside the limits
hw = half(Z, 1)
inside = (Y[:, 0] - hw[:, 0] >= 85) & (Y[:, 1] + hw[:, 1] <= 1.3)
hz = lambda z: half(z[None], 1)[0]
ci = [
    dict(type="ineq", fun=lambda z: one(0)(z) - hz(z)[0] - 85),
    dict(type="ineq", fun=lambda z: 1.3 - one(1)(z) - hz(z)[1]),
]
o = solve(lambda z: -one(0)(z), ci, np.where(inside, -Y[:, 0], 1e9))
x = o.x
best.append(
    dict(
        Name="as the first, with the range of a new run inside the limits",
        Goals=["maximize", "limit"],
        Limits=[[85, None], [None, 1.3]],
        Require="interval",
        Coded=x.tolist(),
        Physical=(low + (x + 1) / 2 * (high - low)).tolist(),
        Predicted=f(x)[0].tolist(),
        HalfWidthNewRun=hz(x).tolist(),
        Desirability=float((f(x)[0, 0] - 85) / (top - 85)),
        RegionShare=float(inside[27:].mean()),
    )
)
out["Best"] = dict(BestAlone=[float(top), float(bottom)], Cases=best)
S = Y[27:]
ok = (S[:, 0] >= 85) & (S[:, 1] <= 1.3)
G1 = 61
ax = np.linspace(-1, 1, G1)
w = np.ones(G1)
w[[0, -1]] = 0.5
W = np.outer(w, w) / np.outer(w, w).sum()
A, Bb = np.meshgrid(ax, ax)
sl = f(np.c_[A.ravel(), Bb.ravel(), np.zeros(G1 * G1)])
met = ((sl[:, 0] >= 85) & (sl[:, 1] <= 1.3)).reshape(G1, G1)
out["Goals"] = dict(
    Limits=[[85, None], [None, 1.3]],
    RegionShare=float(ok.mean()),
    SliceAt="Time at its centre, GridSize 61",
    SliceShare=float((W * met).sum()),
    NumMetGridPoints=int(met.sum()),
)
x = np.array([[0, 0, 0.2]])
out["Confirm"] = dict(
    Physical=(low + (x[0] + 1) / 2 * (high - low)).tolist(),
    NumRuns=[1, 3],
    Predicted=f(x)[0].tolist(),
    HalfWidth=[half(x, 1)[0].tolist(), half(x, 3)[0].tolist()],
)
# 4. limits that no setting can keep. A response's range = largest minus smallest prediction over the 27 grid and 20000 region points.
span = Y.max(0) - Y.min(0)
lims = lambda z: np.array([(85 - one(0)(z)) / span[0], (one(1)(z) - 0.5) / span[1]])
rank = np.maximum(np.maximum((85 - Y[:, 0]) / span[0], (Y[:, 1] - 0.5) / span[1]), 0)
best2 = None
for z in Z[np.argsort(rank)[:40]]:  # smallest t with every violation <= t
    o = minimize(
        lambda v: v[3],
        np.r_[z, lims(z).max()],
        method="SLSQP",
        bounds=bd + [(None, None)],
        constraints=[dict(type="ineq", fun=lambda v: v[3] - lims(v[:3]))],
        options=dict(ftol=1e-14, maxiter=500),
    )
    if o.success and (best2 is None or o.fun < best2.fun):
        best2 = o
x = best2.x[:3]
out["Impossible"] = dict(
    ResponseRange=span.tolist(),
    ImpurityAlone=dict(
        Goals=["minimize"],
        Limits=[[None, 0.5]],
        Predicted=float(bottom),
        Score=float(-(bottom - 0.5) / span[1]),
    ),
    Both=dict(
        Goals=["maximize", "limit"],
        Limits=[[85, None], [None, 0.5]],
        Predicted=f(x)[0].tolist(),
        Coded=x.tolist(),
        Score=float(-best2.x[3]),
    ),
)


# 5. power. W = sum-to-zero block columns, V = I + ratio*Zw*Zw'; Kenward-Roger degrees of freedom of one contrast at the assumed ratio
#    (theta = [ratio 1]). The runs are printed or searched designs, entered as data.
def power_case(C, blocks, plots, ratio, columns, effect=2.0):
    C = np.array(C, float)
    n = len(C)
    T3 = terms(C.shape[1], "quadratic")
    X = mm(C, T3)
    q0 = X.shape[1]
    if blocks is not None:
        E = np.eye(max(blocks))[np.array(blocks) - 1]
        X = np.c_[X, E[:, :-1] - E[:, -1:]]
    rows = []
    if plots is None:
        G1_ = [np.eye(n)]
    else:
        E = np.eye(max(plots))[np.array(plots) - 1]
        G1_ = [E @ E.T, np.eye(n)]
    V = sum(t * g for t, g in zip([ratio, 1.0] if plots is not None else [1.0], G1_))
    Vi = np.linalg.inv(V)
    Phi = np.linalg.inv(X.T @ Vi @ X)
    P0 = Vi - Vi @ X @ Phi @ X.T @ Vi
    J = np.array([[0.5 * np.trace(P0 @ a @ P0 @ b) for b in G1_] for a in G1_])
    Wc = np.linalg.inv(J)
    for k in columns:
        b = effect if T3[k].max() == 2 else effect / 2
        v = Phi[k, k]
        lam = b * b / v
        g = np.array([Phi[k] @ X.T @ Vi @ a @ Vi @ X @ Phi[:, k] for a in G1_])
        df = float(2 * v * v / (g @ Wc @ g)) if plots is not None else float(n - np.linalg.matrix_rank(X))
        rows.append(
            dict(
                Column=int(k),
                EffectSize=effect,
                Noncentrality=float(lam),
                DFE=df,
                Power=float(stats.ncf.sf(stats.f.isf(0.05, 1, df), 1, df, lam)),
            )
        )
    return dict(CodedRuns=C.tolist(), Blocks=blocks, WholePlots=plots, Ratio=ratio, Terms=rows)


two_blocks = [
    [0, 0, -1],
    [-1, 1, -1],
    [0, -1, 0],
    [0, -1, 0],
    [0, 0, 0],
    [1, 0, 0],
    [-1, -1, 1],
    [-1, 1, 1],
    [1, 1, 1],
    [-1, -1, -1],
    [1, -1, -1],
    [1, 1, -1],
    [-1, 0, 0],
    [-1, 0, 0],
    [0, 1, 0],
    [1, -1, 1],
    [0, 0, 1],
    [0, 0, 1],
]
split_blocks = [
    [0, 0, -1],
    [0, 0, 0],
    [0, -1, 1],
    [-1, -1, -1],
    [-1, 1, 0],
    [-1, 0, 1],
    [0, 0, -1],
    [0, 0, 0],
    [0, 1, 0],
    [1, 1, -1],
    [1, -1, 0],
    [1, 0, 1],
    [0, 0, 0],
    [0, 0, 0],
    [0, 1, 1],
    [-1, 1, -1],
    [-1, -1, 0],
    [-1, 0, 1],
    [0, 0, 0],
    [0, -1, 1],
    [0, 1, 1],
    [1, -1, -1],
    [1, 1, 0],
    [1, 0, 1],
]
published = [
    [-1, 1, -1],
    [-1, 1, 1],
    [-1, -1, -1],
    [-1, -1, 1],
    [-1, -1, -1],
    [-1, -1, 1],
    [-1, 1, 0],
    [-1, 0, -1],
    [-1, 1, 1],
    [-1, 0, 1],
    [-1, 1, -1],
    [-1, -1, 0],
    [0, 1, -1],
    [0, 0, 0],
    [0, -1, -1],
    [0, 1, 1],
    [1, 1, 1],
    [1, 1, -1],
    [1, -1, 1],
    [1, -1, -1],
    [1, -1, 0],
    [1, 1, 1],
    [1, 0, 1],
    [1, 1, -1],
    [1, 1, 0],
    [1, -1, -1],
    [1, -1, 1],
    [1, 0, -1],
]  # Jones and Goos (2012), Table 4, I-optimal, 7 whole plots of 4
out["Power"] = [
    power_case(two_blocks, [1] * 9 + [2] * 9, None, 0, [1, 2, 3]),
    power_case(split_blocks, [1] * 12 + [2] * 12, [i // 3 + 1 for i in range(24)], 1, [1, 2, 7, 9]),
    power_case(published, None, [i // 4 + 1 for i in range(28)], 1, [1, 2, 7, 9]),
]
# 6. the plan the window opens with: found by the reference search of the exchange fixture with Seed 2300 (3 factors, quadratic, 17 runs, 3 centre runs)
opening = np.array(
    [
        [0, -1, -1],
        [1, -1, -1],
        [-1, 0, -1],
        [0, 1, -1],
        [1, 1, -1],
        [-1, -1, 0],
        [0, 0, 0],
        [1, 0, 0],
        [-1, 1, 0],
        [0, -1, 1],
        [1, -1, 1],
        [-1, 0, 1],
        [0, 1, 1],
        [1, 1, 1],
        [0, 0, 0],
        [0, 0, 0],
        [0, 0, 0],
    ],
    float,
)
X = mm(opening, T)
G7 = np.linalg.inv(X.T @ X)
mom = lambda e: 0.0 if e % 2 else 1 / (e + 1)
B7 = np.array([[np.prod([mom(a + b_) for a, b_ in zip(s_, t_)]) for t_ in T] for s_ in T])
cv, _ = curve(X, mm(Z[27:], T))
pts = np.vstack([Z[:27], opening])
top_ = np.einsum("ij,jk,ik->i", mm(pts, T), G7, mm(pts, T)).max()
cv[100] = float(max(cv[100], math.sqrt(top_)))
out["Opening"] = dict(
    power_case(opening, None, None, 0, range(1, 10)),
    AveragePredictionVariance=float(np.trace(G7 @ B7)),
    MaxPredictionVariance=float(top_),
    StandardError=cv,
)
out["Example"] = ex
json.dump(
    out,
    open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "doe_windows_reference.json"), "w"),
    indent=1,
)
if __name__ == "__main__":
    print("responses", y.tolist())
    print("R2", ex["R2"], "pred", ex["PredictedR2"], "LoF p", ex["LackOfFitP"], "SD", ex["ResidualSD"])
    print("alone", top, bottom)
    for b in best:
        print(
            b["Name"],
            np.round(b["Physical"], 4),
            np.round(b["Predicted"], 5),
            np.round(b["HalfWidthNewRun"], 4),
            round(b["Desirability"], 6),
        )
    print(out["Impossible"])
    print(
        [
            [
                (r["Column"], round(r["DFE"], 3), round(r["Noncentrality"], 4), round(r["Power"], 4))
                for r in p["Terms"]
            ]
            for p in out["Power"]
        ]
    )
    o = out["Opening"]
    print(
        "opening",
        o["AveragePredictionVariance"],
        o["MaxPredictionVariance"],
        o["StandardError"][50],
        o["StandardError"][99:],
        [round(r["Power"], 4) for r in o["Terms"]],
    )
    print(out["Goals"], out["Confirm"])
    print(
        [(c["Name"], c["StandardError"][50], c["StandardError"][100], c["SampleMeanVariance"]) for c in cases]
    )

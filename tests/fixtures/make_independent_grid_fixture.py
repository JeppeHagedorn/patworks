"""Independent references for IndependentGridTest (tests/fixtures/independent_grid.json).

Synthetic, seeded data in six regimes (ordinary, nearly collinear, wide,
weighted metrics, 1e-9 and 1e9 scale) plus a contaminated two-variable set
for the raw minimum covariance determinant. Every reference is computed here
from first principles with the Python standard library (CPython 3.10 or
later); nothing is exported from PATworks.

Run from the repository root (standard library only, no third-party
packages):

    python3 -I tests/fixtures/make_independent_grid_fixture.py

The output is deterministic. On another platform the C math library can
differ in the last bit, so a regenerated file agrees with the checked-in one
to about 1e-16 relative per array (integer supports exactly), far inside the
test's 1e-12 and 1e-10 budgets.

Optional: --libraries recomputes the same quantities with NumPy, SciPy and
scikit-learn (the weighted slope with sklearn LinearRegression; pass
--statsmodels to use statsmodels WLS instead), records their versions and
writes library_grid.json to the current directory, never over the
checked-in fixture. Pass that file to testSupport.comparisonGrid to compare
against the libraries; the tests never need Python or these packages.
scikit-learn's MinCovDet is a randomized search that can stop in a local
minimum, so its support and center are kept as a separate witness
(MCD-sklearn*); the committed fixture and MCDObjectiveTest use the
exhaustive optimum.
"""
import json
import math
import platform
import statistics
import sys
from itertools import combinations
from pathlib import Path
from random import Random


dot = lambda a, b: math.fsum(x*y for x, y in zip(a, b))
mv = lambda a, v: [dot(row, v) for row in a]
minus = lambda a, b, k=1: [x-k*y for x, y in zip(a, b)]
mean = statistics.fmean
transpose = lambda a: list(zip(*a))


def pca(x, z, y):
    """Two singular directions by orthogonal iteration on the data."""
    residual = x
    pred = [0]*len(z)
    rec = [[0]*len(x[0]) for _ in z]
    for _ in range(2):
        v = [math.cos(j) for j in range(len(x[0]))]
        for i in range(5000):
            a = mv(transpose(residual), mv(residual, v))
            u = [t/math.hypot(*a) for t in a]
            if math.dist(u, v) < 3e-15:
                break
            v = u
        else:
            raise ValueError("unresolved eigengap")
        scores = mv(x, u)
        residual = [minus(r, u, s) for r, s in zip(residual, mv(residual, u))]
        pred = minus(pred, mv(z, u), -dot(scores, y)/dot(scores, scores))
        rec = [minus(r, u, -s) for r, s in zip(rec, mv(z, u))]
    return rec, pred


def nipals(x, z, y):
    pred = [0]*len(z)
    for _ in range(2):
        a = mv(transpose(x), y)
        w = [t/math.hypot(*a) for t in a]
        t, tz = mv(x, w), mv(z, w)
        p = [v/dot(t, t) for v in mv(transpose(x), t)]
        b = dot(t, y)/dot(t, t)
        pred = minus(pred, tz, -b)
        x = [minus(r, p, s) for r, s in zip(x, t)]
        z = [minus(r, p, s) for r, s in zip(z, tz)]
        y = minus(y, t, b)
    return pred, x


def limits(residual):
    # With two LVs the required beta and F quantiles have elementary inverses.
    n = len(residual)
    cal = (n-1)**2/n * (1-.05**(2/(n-3)))
    new = (n*n-1)/n * (.05**(-2/(n-2))-1)
    g = [[dot(i, j)/(n-1) for i in residual] for j in residual]
    trace = sum(r[i] for i, r in enumerate(g))
    second = sum(dot(r, r) for r in g)
    third = sum(g[i][j]*dot(a, b) for i, a in enumerate(g) for j, b in enumerate(g))
    h = 1-2*trace*third/(3*second**2)
    base = 1+statistics.NormalDist().inv_cdf(.95)*h*math.sqrt(2*second)/trace+second*h*(h-1)/trace**2
    return [cal, new, trace*base**(1/h)]


def sg(row, mode, d):
    # Orthogonal polynomials on -3..3, including the end-polynomial case.
    def value(j):
        if 0 <= j < len(row):
            return row[j]
        if mode == "constant":
            return 0
        if mode == "wrap":
            return row[j % len(row)]
        if mode == "mirror":
            return row[-j if j < 0 else 2*len(row)-2-j]
        return row[0 if j < 0 else -1]
    result = []
    for i in range(len(row)):
        mid = max(3, min(len(row)-4, i)) if mode == "interp" else i
        t = i-mid
        poly = [[1, j, j*j-4, j**3-7*j] for j in range(-3, 4)]
        b = [dot(v, [value(mid+j) for j in range(-3, 4)])/dot(v, v) for v in transpose(poly)]
        basis = [[1,t,t*t-4,t**3-7*t], [0,1,2*t,3*t*t-7],
                 [0,0,2,6*t], [0,0,0,6], [0,0,0,0]]
        result.append(dot(b, basis[d]))
    return result


def direct_stats(y, p, w):
    """RMSE, MAE, R2, slope, SEP, Syx. Reliability weights sum to one."""
    w = [v/sum(w) for v in w]
    norm2 = lambda v: dot(w, [a*a for a in v])
    centered = lambda v: [a-dot(w, v) for a in v]
    r = minus(p, y)
    a, b = centered(y), centered(p)
    slope = dot([u*v for u,v in zip(a,b)], w)/norm2(a)
    k = dot(w,w)
    return [math.sqrt(norm2(r)),dot(w,map(abs,r)),1-norm2(r)/norm2(a),
            slope, math.sqrt(norm2(centered(r))/(1-k)),
            math.sqrt(norm2(minus(b,a,slope))/(1-2*k))]


def case(kind, n, p, scale):
    rng = Random(538)
    x = [[scale*(math.sin(.4*j)+rng.gauss(0, .35)) for j in range(p)] for _ in range(n+5)]
    if kind == "collinear":
        for i, r in enumerate(x):
            r[-1] = r[1]+1e-10*math.sin(1.7*i)
    for r in x:
        r[0] = 0
    x, z = x[:n], x[n:]
    y = [r[1]-2*r[3]+rng.gauss(0,.1)*scale for r in x]
    yh = [v+rng.gauss(0,.32)*scale for v in y]
    w = [i*i if kind == "weighted" else 1 for i in range(n)]
    mu = list(map(mean, transpose(x)))
    a = [minus(r,mu) for r in x]
    b = [minus(r,mu) for r in z]
    c = [v-mean(y) for v in y]
    rec,pcr = pca(a,b,c)
    pls,resid = nipals(a,b,c)
    ref = minus(mu,[mean(mu)]*p)
    axis = [i-(p-1)/2 for i in range(p)]
    detrend,msc,snv,autoscale = [],[],[],[]
    for r in z:
        u = [v-mean(r) for v in r]
        detrend.append(minus(u,axis,dot(u,axis)/dot(axis,axis)))
        msc.append(minus([v*dot(ref,ref)/dot(u,ref) for v in u],[mean(mu)]*p,-1))
        snv.append([v/statistics.pstdev(r) for v in u])
        autoscale.append([(v-mean(col))/(statistics.pstdev(col) or 1) for v,col in zip(r,transpose(x))])
    truth = [int(i%3==0) for i in range(n)]
    labels = [v ^ int(i%4==0) for i,v in enumerate(truth)]
    tn,fp,fn,tp = [sum(v for a,b,v in zip(truth,labels,w) if 2*a+b==j) for j in range(4)]
    class_stats = [(tn+tp)/sum(w), (tp/(tp+fn)+tn/(tn+fp))/2,
                   (tp*tn-fp*fn)/math.sqrt((tp+fp)*(tp+fn)*(tn+fp)*(tn+fn))]
    # Each 3-point mean is differenced with GapSize=3, divisor 3.
    # The explicit first/second stencils below cover the interior only.
    return dict(name=kind,scale=scale,x=x,z=z,y=y,yhat=yh,w=w,truth=truth,labels=labels,
                pls=[v+mean(y) for v in pls],pcr=[v+mean(y) for v in pcr],
                pca=[minus(r,mu,-1) for r in rec],limits=limits(resid),snv=snv,msc=msc,
                detrend=detrend,autoscale=autoscale,reg=direct_stats(y,yh,w),classification=class_stats,
                filters={f"{m}{d}":sg(z[0],m,d) for m in ["nearest","mirror","wrap","interp","constant"] for d in range(5)},
                first=[(z[0][j+2]+z[0][j+1]-z[0][j-1]-z[0][j-2])/9 for j in range(2,p-2)],
                second=[(z[0][j+2]-z[0][j+1]-z[0][j-1]+z[0][j-2])/9 for j in range(2,p-2)])


def mcd():
    rng = Random(319)
    x = [[rng.gauss(0,1),rng.gauss(0,1)] for _ in range(11)] + [[8,9],[-7,6]]

    def det(indices):
        a,b = transpose([x[i] for i in indices])
        return statistics.variance(a)*statistics.variance(b)-statistics.covariance(a,b)**2
    best = min(combinations(range(len(x)),8),key=det)
    return dict(x=x,subset=[i+1 for i in best],center=list(map(mean,transpose([x[i] for i in best]))))


def libraries(data, use_statsmodels=False):
    """Second implementation of every calculation in the six regimes."""
    import numpy as np
    import scipy
    from scipy import linalg, ndimage, signal, stats
    import sklearn
    from sklearn import metrics
    from sklearn.preprocessing import StandardScaler
    from sklearn.cross_decomposition import PLSRegression
    from sklearn.covariance import MinCovDet
    from sklearn.linear_model import LinearRegression

    data['versions'].update(numpy=np.__version__, scipy=scipy.__version__,
                            sklearn=sklearn.__version__, statsmodels="not run")
    if use_statsmodels:
        import statsmodels
        import statsmodels.api as sm
        data['versions']['statsmodels'] = statsmodels.__version__
    data['wls'] = "statsmodels.WLS" if use_statsmodels else "sklearn.LinearRegression"

    for c in data['cases']:
        x, z, y, p, w = [np.asarray(c[key], float) for key in ('x', 'z', 'y', 'yhat', 'w')]
        pls = PLSRegression(n_components=2, scale=False).fit(x, y)
        c['pls'] = pls.predict(z).ravel().tolist()

        # Compare projections and predictions without aligning loading signs.
        mu = x.mean(0)
        u, s, v = np.linalg.svd(x-mu, full_matrices=False)
        scores = (z-mu) @ v[:2].T
        c['pca'] = (scores @ v[:2]+mu).tolist()
        c['pcr'] = (scores @ ((u[:, :2].T @ (y-y.mean()))/s[:2])+y.mean()).tolist()
        c['snv'] = stats.zscore(z, axis=1).tolist()
        c['autoscale'] = StandardScaler().fit(x).transform(z).tolist()
        c['detrend'] = signal.detrend(z).tolist()
        design = np.c_[mu, np.ones(x.shape[1])]
        coeff = np.linalg.lstsq(design, z.T, rcond=None)[0]
        c['msc'] = ((z-coeff[1, :, None])/coeff[0, :, None]).tolist()
        for key in c['filters']:
            c['filters'][key] = signal.savgol_filter(
                z[0], 7, 3, deriv=int(key[-1]), mode=key[:-1]).tolist()
        smooth = ndimage.uniform_filter1d(z[0], 3, mode='nearest')
        for key, taps in [('first', [-1., 0., 1.]), ('second', [1., -2., 1.])]:
            result = ndimage.correlate1d(smooth, np.asarray(taps)/3, mode='nearest')
            c[key] = result[2:-2].tolist()

        # Reconstruct the training residuals in scikit-learn. Use their
        # singular values and SciPy quantiles, independently of limits().
        n = len(x)
        res = x-pls.inverse_transform(pls.transform(x))
        eig = linalg.svdvals(res-res.mean(0))**2/(n-1)
        a, b, d = [(eig**k).sum() for k in (1, 2, 3)]
        h = 1-2*a*d/(3*b**2)
        q = a*(1+stats.norm.ppf(.95)*h*np.sqrt(2*b)/a + b*h*(h-1)/a**2)**(1/h)
        c['limits'] = [(n-1)**2/n * stats.beta.ppf(.95, 1, (n-3)/2),
                       2*(n*n-1)/(n*(n-2)) * stats.f.ppf(.95, 2, n-2), q]

        if use_statsmodels:
            regression = sm.WLS(p, sm.add_constant(y), weights=w).fit()
            slope, residual = regression.params[1], regression.resid
        else:
            regression = LinearRegression().fit(y[:, None], p, sample_weight=w)
            slope = regression.coef_[0]
            residual = p-regression.predict(y[:, None])
        # PATworks treats weights as reliability weights, not replication counts.
        k = np.sum((w/w.sum())**2)
        c['reg'] = [np.sqrt(metrics.mean_squared_error(y, p, sample_weight=w)),
                    metrics.mean_absolute_error(y, p, sample_weight=w),
                    metrics.r2_score(y, p, sample_weight=w), slope,
                    np.sqrt(np.cov(p-y, aweights=w, ddof=1)),
                    np.sqrt(np.average(residual**2, weights=w)/(1-2*k))]
        c['classification'] = [f(c['truth'], c['labels'], sample_weight=w)
                               for f in (metrics.accuracy_score, metrics.balanced_accuracy_score,
                                         metrics.matthews_corrcoef)]
    model = MinCovDet(support_fraction=8/13, random_state=319).fit(np.array(data['mcd']['x']))
    data['mcd']['sklearnSubset'] = (np.flatnonzero(model.raw_support_)+1).tolist()
    data['mcd']['sklearnCenter'] = model.raw_location_.tolist()


if __name__=="__main__":
    data=dict(versions=dict(python=platform.python_version()),mcd=mcd(),
              cases=[case(name,9 if name=='wide' else 24,19 if name=='wide' else 11,scale)
                     for name,scale in [('ordinary',1),('collinear',1),('wide',1),('weighted',1),('tiny',1e-9),('large',1e9)]])
    optional = '--libraries' in sys.argv or '--statsmodels' in sys.argv
    if optional:
        libraries(data, use_statsmodels='--statsmodels' in sys.argv)
    target=Path.cwd()/'library_grid.json' if optional else Path(__file__).with_name('independent_grid.json')
    target.write_text(json.dumps(data,allow_nan=False,indent=2)+'\n',encoding='utf-8',newline='\n')

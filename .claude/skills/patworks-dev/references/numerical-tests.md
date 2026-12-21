# Numerical tests and speed claims

Use this when reproducing a numerical failure, adding an independent
regression test, or checking that a performance change keeps accuracy and
model-selection decisions.

## Reproduce first

Record the MATLAB release, the commit, `which('patworks.Pipeline','-all')`
(a second PATworks on the path shadows the checkout), any optional backend
(Parallel Computing, Statistics) and the smallest failing input. Keep the
same seed, precision and split indices when comparing implementations.

## Choose an independent check

| Target | Small test | Failure it exposes |
| --- | --- | --- |
| Regression metrics | Values computed by hand from the signed errors | Reversed bias, wrong denominator, wrong rows dropped |
| PLS | Full-rank, all-component predictions against an intercept plus QR least squares on well-conditioned data | Missing centring or intercept |
| PCA | Reconstruction or the retained projector against SVD, with a gap at the cut-off | Sign flips and equivalent rotations failing a naive comparison |
| Preprocessing | Change only held-out rows and compare the fitted calibration parameters | Training leakage |
| Model selection | Fixed folds; compare per-fold predictions, pooled score and selected settings | Fold averaging or changed tie handling |

A deterministic metric check with one missing prediction, a non-zero bias
and three retained pairs (SEP uses the n - 1 divisor; the tolerance allows
ordinary double rounding at this scale):

```matlab
y = [2; 4; 6; 8];
p = [1; 6; 11; NaN];
r = patworks.metrics.regressionStatistics(y, p);
t = r.Summary;
assert(t.N == 3 && t.MissingPairs == 1, "Expected three retained pairs")
assert(abs(t.Bias - 2) < 1e-12, "Bias must average prediction minus reference")
assert(abs(t.RMSE - sqrt(10)) < 1e-12, "RMSE must pool three squared errors")
assert(abs(t.SEP - 3) < 1e-12, "SEP must divide the centred SSE by n - 1")
```

Turn each distinct behaviour into a named `matlab.unittest` test in
`tests/`, with the failing scale or fold in the diagnostic. Assert shapes
and finite masks before tolerance checks. Check rank deficiency, tied
components and zeros against the documented behaviour separately from the
ordinary cases. Use `verifyError` with the real error ID for rejected
inputs. Show the check failing before the fix and passing after it.

## Test a speed claim

Follow [optimisation.md](optimisation.md). In short: profile the
representative workflow first; time warmed function handles with `timeit`
outside the profiler; keep input generation and pool start-up outside the
handle unless start-up is what you measure; compare like-for-like serial
and parallel settings and record the pool size. Exercise a small and a
representative large input, and a stress case such as nearly collinear
columns, before recommending the faster code; avoid normal equations for
ill-conditioned least squares. Report the maximum absolute and
scale-relative differences, any decision changes and the elapsed seconds
separately.

## Verify

If MATLAB is available locally (`which matlab`), run the focused tests
first (`runtests("tests/<Name>Test.m")`), then the relevant suite. Either
way the CI run described in `CLAUDE.md` remains the gate. Tell incomplete
dependencies (skipped by `assume*`) apart from failed assertions, and list
cases that did not run.

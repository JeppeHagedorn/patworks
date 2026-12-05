# PLS inner-relation score definitions

An inner-relation plot compares predictor scores `t_a` with observed-response
scores `u_a` for the **same** component. Later components require careful
response deflation. Reusing one response projection across every component
can hide the residual structure the plot is intended to diagnose.

`patworks.inspector.plsInnerRelations(model,X,Y)` is a diagnostic over a
fitted continuous-response model. It does not fit preprocessing, loadings,
regression lines or thresholds. A supplied fitted pipeline applies only its
fitted prefix. Observed responses are required, including for held-out data;
predicted responses are not substitutes for observed responses in this plot.

## Default: deflated response scores

Let `T` denote predictor scores obtained from the fitted model, `Q` denote
effective response **regression loadings**, and `F_0` denote the observed
response block in its fitted centered/scaled units. For component `a`:

```
F_(a-1) = F_0 - sum_(j<a) t_j q_j'
u_a     = F_(a-1) q_a / (q_a' q_a)
F_a     = F_(a-1) - t_a q_a'
```

All preceding components are deflated even when only nonconsecutive
components are requested for display. Held-out samples use the same fitted
means, scales, rotations and loadings; the held-out set is not recentered.

In this convention the response regression loading absorbs the inner
coefficient. For ordinary calibration data, the least-squares relation
between `t_a` and `u_a` therefore has slope near one by construction.
This is not evidence of perfect predictive accuracy: scatter about that
line and independent held-out behavior remain informative. The plotting
layer estimates its relation line from the supplied calibration split
and applies that fixed line to any held-out split.

## Unit response direction

`YScoreMode="unit-direction"` uses

```
u_a = F_(a-1) q_a / norm(q_a)
```

with the same response deflation. This exposes the response-loading
magnitude rather than absorbing it into the vertical score scale. Its
calibration slope is ordinarily `norm(q_a)` instead of one. With several
responses this is a direction in the fitted response-block units; it
must not be labeled as one physical target variable.

## Global response projection

`YScoreMode="projection"` is deliberately distinct:

```
U = F_0 pinv(Q')
```

For native PLS this preserves the existing model's public response
projection. It is useful for compatibility and comparisons, but it is not
the sequential deflated score definition. In a one-response model, columns
of this global projection are collinear. Their apparent component-wise
similarity should not be interpreted as independent inner relations.

## Native response scaling

The 0.11.0 diagnostic accepts native continuous `PLS` models and
compatible fitted prefixes. It uses their stored `YLoadings`, `YStd`,
`XStd`, coefficients and rotations with the formulas above. `ResponseLoadings`
and `RawResponseLoadings` therefore retain the native effective loading
convention. No external-engine factors or opaque response-score normalization
are interpreted through a retired adapter. A migration to a different
algorithm requires a fresh calibration and independent checks.

## Undefined components and interpretation

An unstable fitted component or zero response loading cannot define an
inner response score. Such columns contain `NaN`, `ValidComponents=false`
and an explicit `InvalidReasons` entry. They must be labeled as undefined,
rather than rendered as a zero-valued cloud or used to fit a relation line.
The diagnostics retain finite per-row response residual sums of squares.

The function accepts fitted native `PLS`, a compatible fitted
pipeline. PCA, PLSDA and arbitrary external structures are rejected. Model-specific
score signs and normalization remain intact. A high calibration
correlation in these supervised latent variables is not an independent
validation statistic or a guarantee of linearity on future measurements.

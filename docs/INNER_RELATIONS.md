# PLS inner-relation plots

`patworks.inspector.PLSInspector` now provides a component
overview for fitted native PLS models and compatible fitted native pipelines.
External model adapters are retired from the 0.11.0 distribution.

```matlab
inspector = patworks.inspector.PLSInspector( ...
    fittedModel,Xcal,Ycal,XTest=Xtest,YTest=Ytest);
[fig,ax,view] = inspector.createInnerRelationsPlot( ...
    Components=1:4,Colormap="viridis");
```

Each panel compares the corresponding **X score `t_a` and observed-response
score `u_a`**. Calibration, test and validation samples have distinct
markers. Calibration fits are fixed when external splits are displayed.
Color ranges and categorical assignments are shared across the splits.
The new plot defaults follow the requested MATLAB startup palette:
**Viridis** for continuous values and sequential **tab10** categories.
No external colormap function is needed; the maps are bundled.

The default response score removes all preceding predicted response
contributions before projecting the remaining observed response block.
Selecting components `[4 2]` still performs the preceding deflations.
Held-out responses use calibration means, scales, loadings and rotations;
they are not centered again or used to refit comparison lines.

```matlab
data = inspector.getInnerRelations("test",Components=[4 2]);
viewData = view.getData();
exportgraphics(fig,"inner_relations.png",Resolution=200)
```

`getData` returns score coordinates and split-wise descriptive correlation,
RMSE and response-line R2. External errors use the calibration line. These
are inner-score diagnostics, **not cross-validated prediction metrics**.
Datatips identify samples; annotations and original component numbers are
also supported. `render` accepts an existing axes vector for composition
and preserves its labels and hold states. `inspector.closeFigures()` closes
the inspector's own figures.

Clicks now select the same original sample across all component panels;
Shift-click toggles additional samples. `view.selectSamples("calibration",[7 12])`
provides the same interaction from code. `view.exportSelected()` returns
the selected identities and score values for each displayed component.
Use `OriginalRows`, `TestOriginalRows` and `ValidationOriginalRows` in the
inspector wrapper to retain source identities after filtering or reordering.

The [component and Cook's-distance views](OUTLIER_DIAGNOSTICS.md) share
the selection contract:

```matlab
[~,~,qView] = inspector.createLatentDiagnosticsPlot();
[~,~,cookView] = inspector.createCooksDistancePlot();
selectionLink = patworks.plotting.linkSelections( ...
    {view,qView,cookView},LinkComponents=true);
```

Keep `selectionLink` while exploring; `delete(selectionLink)` disconnects
the views. A selected test sample is absent from the calibration-only Cook
view. Selecting or exporting samples does not remove observations or refit
the model. The beer inner-relations Learn sheet demonstrates this workflow.

## Score conventions matter

The default `YScoreMode="deflated"` uses effective response regression
loadings. These loadings absorb the inner coefficient, so a calibration
line slope near one is expected by construction. A slope near one is not
evidence of perfect prediction. Scatter, held-out behavior and actual
prediction errors remain important.

`YScoreMode="unit-direction"` normalizes each response direction to unit
length instead; its calibration slope retains the loading magnitude.
`YScoreMode="projection"` explicitly requests the preexisting global
response-rotation projection, without sequential deflation. With one
response, global projection columns are collinear and should not be
mistaken for separate deflated inner relations.

```matlab
inspector.createInnerRelationsPlot(YScoreMode="unit-direction");
```

With multiple responses, `u_a` represents a direction in the complete
fitted response block. `TargetIndex` chooses the observed response used
for coloring; it does not change `u_a` into that individual target.
Undefined/unstable response directions are labelled, with NaN scores and
no invented fitted line. The [mathematical definitions](INNER_RELATIONS_MATH.md)
explain the native response scaling, effective loadings and deflation
conventions. These conventions do not convert external model factors.

## Native models and raw score arrays

Use a fitted native `PLS` or compatible pipeline with observed
responses. PCA, PLSDA, arbitrary external structures and rotated sequential
relations are rejected explicitly. Native `getYScores` and model
`transform(X,Y)` retain their own projection behavior; observed-Y inner
relations are a separate explicit diagnostic.

For custom figures or physical sample labels, construct
`patworks.plotting.InnerRelationsPlot(T,U,...)` directly with optional
test/validation scores, `SampleIDs`, annotations and `ComponentNumbers`.
The standalone display relies on the caller to supply correctly defined
scores. Observed responses are required for model-derived inner relations;
predicted responses are not a substitute.

Run `demoInnerRelations` for generated calibration/held-out data. The demo
shows strong first components alongside later components whose apparent
calibration relationships fail on new samples. Its component count is
illustrative, rather than tuned using those test responses.

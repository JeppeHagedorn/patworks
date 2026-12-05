# Interactive component and influence diagnostics

Run `demoOutlierDiagnostics` for three linked examples using generated spectra. Base MATLAB is sufficient. Selection highlights samples; it never deletes observations, changes a fit or chooses a component count for you.

Q/T² paths support native **PCA, PCR, continuous PLS, RobustPCA and RobustPLS**, including compatible fitted preprocessing pipelines. Cook calculations support native **MLR, PCR and continuous PLS**. Robust or weighted estimators, classifiers, mixture models and tensor models require their own influence definitions and are not silently treated as ordinary least squares.

```matlab
model = patworks.regression.PLS(NumComponents=3).fit(Xcal,Ycal);
qview = patworks.plotting.LatentDiagnosticsPlot(model,Xcal, ...
    XTest=Xtest,SampleIDs=calIDs,OriginalRows=calRows, ...
    TestSampleIDs=testIDs,TestOriginalRows=testRows);
cview = patworks.plotting.RegressionInfluencePlot(model,Xcal,Ycal, ...
    SampleIDs=calIDs,OriginalRows=calRows);
qview.show(); cview.show();
link = patworks.plotting.linkSelections({qview,cview},LinkComponents=true);
qview.selectSamples("calibration",calRows(7));
selected = cview.exportSelected();
% cview.exportSelected("selected-diagnostics.csv") writes an explicit CSV.
```

Keep `link` for synchronization. `delete(link)` disconnects views. An interactive `InnerRelationsPlot` can join the same link. A sample absent from a destination view clears that destination's selection: test samples can be highlighted in Q/T² and inner relations without being assigned a calibration Cook value.

The component dropdown and Left/Right or Home/End keys change the cumulative component count in an owned diagnostics figure. Cook's response dropdown selects the **observed Y column**. Click replaces selection; Shift-click toggles a sample. `setComponent(k)` and `setResponse(q)` offer the same controls programmatically. Selection persists across these changes.

Sample identity is `(Cohort, OriginalRow)`, using `calibration`, `test` and `validation` (`train` and `val` are accepted aliases). `SampleIDs` are display labels and may repeat within or across cohorts. `selectSamples("repeated-name")` reports ambiguity; select an explicit cohort and original row instead. `getSampleMap()` returns the complete identity table. `selectSamples(struct('Cohort',..., 'OriginalRow',...))` transfers several cohorts atomically. Index panels show positions in the provided cohort; exports also retain original source rows.

## Q and score distance

For the first $a$ fitted factors, the reconstruction residual is $e_i^{(a)}=x_i-\hat x_i^{(a)}$, and $Q_i^{(a)}=\|e_i^{(a)}\|^2$. These are cumulative residuals, **not individual-component Q values**. Computation uses fitted preprocessing, predictor origin and factor geometry. Q is reported in squared estimator-input units after reversing the estimator's internal feature scaling; preprocessing can therefore change its physical interpretation.

Score distance is $T_i^{2(a)}=(t_{i,1:a}-c_{1:a})C_{1:a,1:a}^{-1}(t_{i,1:a}-c_{1:a})^\mathsf T$, evaluated through a Cholesky factor rather than an explicit inverse. PCA uses fitted sample eigenvalues; native PLS retains its population score-variance convention. Robust models use their fitted robust origin and score covariance. The increment `T2Increment(:,a)` is the conditional difference between successive cumulative distances, which need not equal an unadjusted score-coordinate contribution.

PCR fitted with `FitIntercept=false` uses singular-value second moments about zero. Its plot is labelled **zero-origin score distance**; it is not centered-covariance Hotelling inference. Exhausted or numerically unidentified directions have invalid flags and NaN values. Defaults show valid prefixes; explicitly requested invalid prefixes show an undefined panel.

Limits are descriptive percentiles of the **calibration** distances. Query rows do not choose or alter these limits. `Confidence=.95` sets the percentile probability; it does not establish 95% future coverage or a classical F-test. Inspect `getData().Geometry`, `Limits`, `ValidComponents` and `InvalidReasons` for the exact definition. Rotated/sparse sequential paths are rejected rather than assigned an invented prefix decomposition.

## Cook's distance and deleted-case influence

Run `demoOutlierDiagnostics` and open the second figure for the linked
Cook's distance and residual-versus-leverage plots. In the checkout,
`demoPipelineTuning` opens the same diagnostics for the selected pipeline
in its final stage. For your own fitted model, pass its original calibration
predictors and references in their training row order.

```matlab
cook = patworks.plotting.RegressionInfluencePlot(model,Xcal,Ycal);
cook.show();
```

For a fixed least-squares design of rank $r$, residual degrees of freedom $n-r$, residual $e_{iq}$, leverage $h_{ii}$ and residual variance $s_q^2$, classical Cook's distance is

$$
D_{iq}=\frac{e_{iq}^2}{r s_q^2}\frac{h_{ii}}{(1-h_{ii})^2}.
$$

`Method="conditional"` is exact for the stated fixed least-squares design. For PCR/PLS it conditions on the fitted score basis and preprocessing: it does **not** measure the change from learning the latent basis again after deleting a row. A response residual and leverage plot accompanies the influence curve. The red `4/N` line is a screening heuristic, not a confidence limit or an automatic removal rule. Zero residual variance, unit leverage and insufficient residual degrees of freedom remain explicitly undefined.

`Method="refit"` performs actual deleted-case fits with the configured settings and compares their predictions over the calibration predictor rows. For adaptive latent models this is **Cook-style prediction influence**, normalized using the full model's conditional design rank and residual MSE; it does not claim an estimated classical PLS effective degrees of freedom. Read `Definition`, `ExactClassicalCook`, `Normalizer`, `RefitStatus` and error fields before interpreting failed or unstable deletions. Only calibration cohorts are accepted for Cook calculations.

```matlab
refitView = patworks.plotting.RegressionInfluencePlot(model,Xcal,Ycal, ...
    Method="refit",NJobs=1,SampleMetadata=struct('Batch',batchIDs));
```

Deleted-case work starts or reuses a pool when Parallel Computing Toolbox is available. Set `NJobs=1` to run the refits serially. Aligned training fields belong in `SampleMetadata` so each deletion removes the corresponding metadata row. Axis and other non-row metadata belong in `Metadata`.

## Numerical use without figures

```matlab
paths = patworks.inspector.latentDiagnostics(model,Xcal,XTest=Xtest);
influence = patworks.inspector.regressionInfluence(model,Xcal,Ycal);
refitted = patworks.inspector.regressionInfluence(model,Xcal,Ycal, ...
    Method="refit",NJobs="auto");
detector = patworks.outliers.CooksDistance(model).fit(Xcal,Ycal);
flags = detector.predict(Xcal,Ycal);
```

`paths.Calibration.Q` and `T2` are samples by requested component count.
`influence.CooksDistance` is samples by response by component count; its
`Leverage` is samples by component count. MLR has one full-design path.
The detector defaults to the last
path and returns `-1` above its screening threshold, `1` below it and `NaN`
where undefined. Pass `Components` to select paths explicitly. Detector
scoring verifies the retained calibration predictors and responses.

`PLSInspector` exposes `getRegressionInfluence`,
`createCooksDistancePlot` and `createLatentDiagnosticsPlot`. PCA inspectors
also expose `getLatentDiagnostics` and `createLatentDiagnosticsPlot`.

## Composing and exporting

`LatentDiagnosticsPlot.render(ax)` takes three axes; `RegressionInfluencePlot.render(ax)` takes two. Caller palettes, labels, existing graphics and hold states are retained. Supplied figures receive no keyboard callbacks or controls. Owned figures use the PATworks light theme, tab10 cohort colors and red limit lines; explicit `Colors` RGB rows override cohort colors. Repeated `show` keeps one active owned figure. `closeFigures` closes only owned figures.

`getData()` returns the fixed numerical diagnostic snapshot and current selection. Changing the display count does no fitting. `exportSelected()` returns a table of current component/response values and stable identities without creating a figure. High distances flag questions to investigate; they do not by themselves distinguish bad acquisition, valid rare process states, model inadequacy or a response-recording error.

The cumulative PCA residual definition follows [Jackson and Mudholkar (1979)](https://www.stat.cmu.edu/technometrics/70-79/VOL-21-03/v2103341.pdf). Score distance and control-limit interpretation are distinguished in the [NIST multivariate control guidance](https://www.itl.nist.gov/div898/handbook/pmc/section5/pmc543.htm). The fixed-design influence definition is [Cook (1977)](https://doi.org/10.1080/00401706.1977.10489493).

## Source verification

On MATLAB R2026b Update 1, the complete suite passed **2,419 tests in 148
files**, with no failures or skips. Code analysis of 676 MATLAB files found
no errors. A separate 47-test numerical run passed with Statistics/PCT
paths hidden; optional products remain physically installed. Cook refits
also passed on two thread workers and two process workers, including a
worker call that correctly used serial nested execution.

The three-figure generated-data demo passed and its plots were visually
reviewed. The enhanced `beerInnerRelations` Learn source and rebuilt clean
`.mlx` passed independently with identical metrics. Local evidence and
source hashes are recorded in `artifacts/outlier_diagnostics/VALIDATION.json`.
These features are included in
[PATworks 0.12.0](../release/0.12.0/PATworks_MATLAB_0.12.0.mltbx).
The release-adjacent `release/0.12.0/VALIDATION.json` records the actual
archive integrity, source binding and temporary-registration checks.

# Diagnostics: unusual and influential samples

Find calibration outliers, or new samples whose prediction should not be
trusted. **Hotelling T²**: distance from the calibration centre *inside*
the model; high = extreme, the prediction extrapolates. **Q residual**:
the part of the spectrum the model does *not* describe; high = something
new (interferent, fault). Limits come from the calibration rows at 95 %:
about one calibration sample in twenty exceeds each by chance.

## Flag samples

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");
test = data.role("test");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)}), cal);

map = patworks.plot.outlierMap(model, data, ColorBy="role");   % T2 vs Q, every row
map.save("outlier-map.png");
T = patworks.diagnostics.sampleDiagnostics(model, data, NJobs=1);
flagged = T(T.ReducedT2 > 1 | T.ReducedQ > 1, :);   % each row vs its own limits
writetable(flagged, "flagged-samples.csv");
[~, worst] = max(T.Q);
patworks.plot.contributions(model, data, T.SampleID(worst));   % wavelengths carrying its Q
```

The map's T² line is the new-sample limit; `ReducedT2` holds calibration
rows to their own, lower one. Quadrants: `good leverage` (T² high, often
a range edge), `orthogonal outlier` (Q high), `bad leverage` (both: check
first). Without `Role` give the map `Calibration=cal`. A narrow
contribution peak points to a band, a broad offset to baseline/scatter.

## One table per sample: sampleDiagnostics

```matlab
[T, limits] = patworks.diagnostics.sampleDiagnostics(model, data, NJobs=1);
suspect = T(T.Archetype ~= "inlier", :);
calRows = T(T.Training, :);
influential = calRows(calRows.NormalizedCooksD > 1, ["SampleID" "CooksDistance"]);
fprintf("Q limit %.3g, T2 limit %.3g\n", limits.QCritical, limits.T2Critical);
```

One row per row of `data` (`Row`, `SampleID`, `Occurrence`, `Cohort`,
`Training`, `Leverage`, `StudentizedResidual`, `T2`, `Q`, `CooksDistance`;
scaled by their limits `ReducedT2`, `ReducedQ`, `NormalizedCooksD`, above
1 = above; `Archetype`). Calibration rows alone set the limits.

- **Two T² limits.** Calibration rows are held to
  `limits.T2CalibrationLimit`, new rows to `limits.T2PredictionLimit`;
  `ReducedT2` uses the row's own (`T2Critical` = the calibration one).
- **Cook's distance** (line 4/N) is for calibration rows only (new rows
  `NaN`). `Method="refit"` refits without each row (slow).
- **Studentized residual**: calibration rows e/(s√(1−h)), new rows the
  prediction form e/(s√(1+h)); the line is |2|. A new row above it is
  `influential-assay-suspect`: check its reference value.
- **Models**: PLS; also PCR, PLS-DA, RobustPLS, KernelPLS, with `NaN`
  where a statistic is undefined (`sampleDiagnosticsSupport(model)` says
  why). Others raise `patworks:diagnostics:UnsupportedModel`.

In a window, with flags: [apps-workflow](apps-workflow.md).

## Check new samples without a plot

```matlab
t2Detector = fit(patworks.outliers.HotellingT2(model), cal);
qDetector  = fit(patworks.outliers.QResiduals(model), cal);
trusted = predictResiduals(t2Detector, test) <= t2Detector.PredictionLimit & ...
    predictResiduals(qDetector, test) <= qDetector.CriticalValue;
```

## Mistakes to avoid

- Deleting flagged samples without a reason: a flag is a question; check
  spectrum, reference and history, record the decision.
- Reading Q and T² as facts: both change with preprocessing and LVs.
- Judging a new row by Cook's distance, or a calibration row against the
  prediction limit.
- Using RMSEP after removing test samples that predicted badly.

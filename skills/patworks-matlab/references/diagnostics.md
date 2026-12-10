# Diagnostics: unusual and influential samples

Find samples a fitted PLS or PCA model does not fit: calibration outliers,
or new samples whose prediction should not be trusted.

- **Hotelling T²**: distance from the calibration centre *inside* the
  model. High T² = extreme sample; its prediction extrapolates.
- **Q residual**: the part of the spectrum the model does *not* describe.
  High Q = something new (interferent, fault, contamination).

Limits are set on calibration samples at 95 % confidence: about one
calibration sample in twenty exceeds each by chance.

## Flag samples

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");
test = data.role("test");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)}), cal);

% T2 against Q for all samples; limits from the calibration rows.
map = patworks.plot.outlierMap(model, data, ColorBy="role");
map.save("outlier-map.png");

diagnostics = map.Data;   % SampleID, T2, Q, Quadrant: one row per sample
diagnostics.Role = data.Samples.Role;   % same row order as data
flagged = diagnostics(diagnostics.Quadrant ~= "regular", :);
disp(flagged)
fprintf("Limits: T2 %.2f, Q %.3g (%.0f %% confidence)\n", ...
    map.Info.T2Limit, map.Info.QLimit, 100 * map.Info.Confidence);
writetable(flagged, "flagged-samples.csv");
```

| `Quadrant` | T² | Q | Meaning |
| --- | --- | --- | --- |
| `regular` | below | below | like the calibration samples |
| `good leverage` | above | below | extreme but well described; often useful, at the range edge |
| `orthogonal outlier` | below | above | contains variation the model lacks |
| `bad leverage` | above | above | extreme and badly described; check first |

With a `Role` column the limits are set on the calibration rows; without
one, pass them: `patworks.plot.outlierMap(model, newData, Calibration=cal)`.

## Why is a sample flagged?

```matlab
[~, worst] = max(diagnostics.Q);
worstID = diagnostics.SampleID(worst);
patworks.plot.contributions(model, data, worstID);   % wavelengths carrying its Q
patworks.plot.distances(model, data, Statistic="q", ColorBy="role");   % Q per sample as bars
```

A narrow contribution peak points to a band; a broad offset to baseline or
scatter the preprocessing did not remove.

## Influential calibration samples

```matlab
cooks = patworks.plot.distances(model, cal, Statistic="cooks");
influential = cooks.Data(cooks.Data.OutsideLimit, ["SampleID" "Value"]);
```

Cook's distance: how much predictions change when one calibration sample
is left out. Its line (4/n) is a screening aid.

## Check new samples without a plot

```matlab
t2Detector = fit(patworks.outliers.HotellingT2(model), cal);
qDetector  = fit(patworks.outliers.QResiduals(model), cal);
t2 = predictResiduals(t2Detector, test);   % one T2 value per sample
q  = predictResiduals(qDetector, test);   % one Q value per sample
trusted = t2 <= t2Detector.PredictionLimit & q <= qDetector.CriticalValue;
fprintf("%d of %d test samples are inside both limits\n", sum(trusted), numel(trusted));
```

## Mistakes to avoid

- Deleting flagged samples without a stated reason. A flag is a question:
  check the spectrum, reference value and sample history, then record the
  decision in the script.
- Reading Q and T² as facts about the sample: both change with the
  preprocessing and the number of LVs.
- Using RMSEP after removing test samples that predicted badly.

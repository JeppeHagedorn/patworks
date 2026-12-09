# Diagnostics: unusual and influential samples

Use this module to find samples a fitted PLS or PCA model does not fit:
outliers in the calibration set, or new samples whose prediction should not
be trusted. Two statistics do most of the work:

- **Hotelling T²**: how far a sample lies from the calibration centre
  *inside* the model. High T² = extreme sample, prediction is an extrapolation.
- **Q residual**: how much of the spectrum the model does *not* describe.
  High Q = something new in the spectrum (interferent, fault, contamination).

Limits are set on calibration samples at 95 % confidence, so about one
calibration sample in twenty exceeds each limit by chance.

## Flag samples

```matlab
data = patworks.datasets.load("beer");
cal  = data.role("calibration");
test = data.role("test");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)}), cal);

% T2 against Q for calibration and test; limits come from the calibration rows.
map = patworks.plot.outlierMap(model, data, ColorBy="role");
map.save("outlier-map.png");

diagnostics = map.Data;                           % SampleID, T2, Q, Quadrant: one row per sample
diagnostics.Role = data.Samples.Role;             % same row order as data
flagged = diagnostics(diagnostics.Quadrant ~= "regular", :);
disp(flagged)
fprintf("Limits: T2 %.2f, Q %.3g (%.0f %% confidence)\n", ...
    map.Info.T2Limit, map.Info.QLimit, 100 * map.Info.Confidence);
writetable(flagged, "flagged-samples.csv");
```

| `Quadrant` | T² | Q | Meaning |
| --- | --- | --- | --- |
| `regular` | below | below | like the calibration samples |
| `good leverage` | above | below | extreme but well described; often a useful sample at the edge of the range |
| `orthogonal outlier` | below | above | contains variation the model lacks |
| `bad leverage` | above | above | extreme and badly described; check first |

Pass a data set **with** a `Role` column and the limits are set on its
calibration rows. For data without roles, pass the calibration set
explicitly: `patworks.plot.outlierMap(model, newData, Calibration=cal)`.

## Why is a sample flagged?

```matlab
[~, worst] = max(diagnostics.Q);
worstID = diagnostics.SampleID(worst);
patworks.plot.contributions(model, data, worstID);       % which wavelengths carry its Q residual
patworks.plot.distances(model, data, Statistic="q", ColorBy="role");   % Q per sample as bars
```

A narrow peak in the contribution plot points to a specific band; a broad
offset points to baseline or scatter the preprocessing did not remove.

## Influential calibration samples

```matlab
cooks = patworks.plot.distances(model, cal, Statistic="cooks");
influential = cooks.Data(cooks.Data.OutsideLimit, ["SampleID" "Value"]);
```

Cook's distance measures how much the predictions change when one
calibration sample is left out. Its line (4/n) is a screening aid.

## Check new samples in code, without a plot

```matlab
t2Detector = fit(patworks.outliers.HotellingT2(model), cal);
qDetector  = fit(patworks.outliers.QResiduals(model), cal);
t2 = predictResiduals(t2Detector, test);          % one T2 value per sample
q  = predictResiduals(qDetector, test);           % one Q value per sample
trusted = t2 <= t2Detector.PredictionLimit & q <= qDetector.CriticalValue;
fprintf("%d of %d test samples are inside both limits\n", sum(trusted), numel(trusted));
```

## Mistakes to avoid

- Deleting flagged samples and refitting without a stated reason. A flag
  is a question: check the spectrum, the reference value and the sample
  history, then record the decision in the script.
- Setting limits on the samples being judged. Limits come from calibration.
- Reading Q and T² of one model as facts about the sample: both change with
  the preprocessing and the number of latent variables.
- Using RMSEP after removing test samples that predicted badly.

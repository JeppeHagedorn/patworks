# Exporting: run a model outside MATLAB

Export when software must predict without MATLAB. For a colleague
who has MATLAB, save the model in a MAT file ([reporting](reporting.md)).

## One source file

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
test = d.role("test");
model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=4)}), cal);
info = patworks.io.exportModel(model, "beer_model.py", CalibrationX=cal.X);
disp(info.Operation)   % predict
```

Python then uses `import beer_model`. `"BeerModel.java"` writes the
Java class `BeerModel`. The file must be new. Export the whole fitted
pipeline: the code then takes raw spectra in calibration channel order.

`CalibrationX` adds `assess` (output, T2, Q and leverage with limits and
flags) to a final PLS, PCR or PCA. Give the raw training matrix (`cal.X`,
not `cal`) in fit order. The T2 and Q limits are those MATLAB applies to
new samples, at `Confidence=0.95`. If one is undefined the export stops
(`patworks:io:ExportLimit`): fit fewer components. A PCR without intercept
needs `LimitMethod="percentile"`. A flag asks for review.

## A bundle the receiver can check

This one checks the wavelength axis and accepts gaps.

```matlab
axisInfo = struct("XAxis", cal.Axis, "XAxisUnits", cal.AxisUnits);
x = cal.X;
x(1:6:end,101:108) = NaN;   % calibration gaps
recipe = patworks.Pipeline({patworks.io.FeatureSchema(), ...
    patworks.preprocessing.FittedImputer(Strategy="mean"), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)});
gapModel = fit(recipe, x, cal.Y, Metadata=axisInfo);
probes = test.X(1:3,:);   % rows the receiver may see
probes(1,101:108) = NaN;
bundle = patworks.io.exportBundle(gapModel, "beer_bundle", probes, ...
    Metadata=axisInfo, CalibrationX=x, CalibrationMetadata=axisInfo, ModelID="beer-01");
assert(bundle.MissingInputs)   % NaN is accepted
```

For PCA end the recipe with `patworks.decomposition.PCA(NumComponents=3)` and
leave out `cal.Y`. Omit the imputer if there are no gaps.

The folder must be new. It holds `Calibration.py`, `Calibration.java`, the
probes with MATLAB's outputs, `manifest.json`, a README and two check
programs. The receiver confirms sender and `ModelID`, then runs there:

```sh
python -I -B verify.py
javac Calibration.java Verify.java
java -cp . Verify
```

Python 3.8+ or JDK 8+ suffices. A mismatch is an error. A pass
means agreement with MATLAB on the probes, not an accurate model.

## Call the code

```python
import Calibration
meta = {"XAxis": axis, "XAxisUnits": "nm"}   # only with a FeatureSchema
result = Calibration.assess(row, meta)
print(result["output"], result["t2"], result["t2_limit"], result["t2_flag"])
```

```java
Calibration.Metadata meta = new Calibration.Metadata(null, axis, "nm", null);
Calibration.Assessment a = Calibration.assess(row, meta);
System.out.println(a.output[0] + " " + a.t2 + " " + a.t2Limit + " " + a.t2Flag);
```

`q` and `leverage` have the same three entries. `predict(row, meta)` gives
the outputs only; PCA has `transform` instead, SVM-DA `decision` and
`classify`. Without a schema omit `meta`.

## What can be exported

| Part | Exported | Refused |
| --- | --- | --- |
| Model | PLS, PCR, PCA, MLR, SVR, LS-SVM, SVM-DA | PLS-DA, SIMCA, robust, kernel and local PLS, trees, networks, ensembles; single-precision PLS |
| Step | row-wise preprocessing, PCA scores, scaling, variable selectors, a leading `FeatureSchema` | instrument transfer, filters across samples, smoothing re-tuned for each spectrum |

An unsupported part stops the export (`patworks:io:UnsupportedExport`).
Try the export before you settle on a recipe.

## Gaps

- Exported code has no TSR, PMP or EM. NaN is accepted only when the pipeline
  starts with a `FittedImputer` (a `FeatureSchema` may precede it) with
  `Strategy` `"mean"`, `"median"` or `"constant"`; `"interpolate"` is refused.
- An exported `MissingX="em"` model rejects NaN: refit with the imputer and
  validate again, since predictions change. One that did not converge is
  refused unless `AllowNonconvergedEM=true`.
- Inf is always rejected.
- Leave the training NaN in `CalibrationX` for such an imputer pipeline or
  an EM model outside a pipeline.

## Confidentiality

Every export holds the fitted parameters, which reveal the mean and spread
of the calibration spectra; a bundle adds the probes. An SVR, LS-SVM or
SVM-DA with a nonlinear kernel (the default of SVR and LS-SVM) also embeds
individual training rows. It is refused unless `AllowTrainingData=true`:
ask the data owner first, never set it just to clear the error.
`Kernel="linear"` embeds none.

## Mistakes to avoid

- Exporting only the final PLS step, or preprocessing the spectra before
  calling the code: the preprocessing is lost or applied twice.
- No `FeatureSchema` when the channel order or axis can change: the code
  then cannot detect it.
- Real spectra as probes when the receiver may not see them.

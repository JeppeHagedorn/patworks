# Exporting: run a model outside MATLAB

Export when plant software must predict without MATLAB. For a colleague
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

`"BeerModel.java"` writes Java: the file name is the class name, so
capitalise it. The file must be new. Export the whole fitted pipeline: the
code then takes raw spectra (a `double` row in calibration channel order).

`CalibrationX` adds `assess` (output, T2, Q and leverage with limits and
flags) to a final PLS, PCR or PCA. Give the raw training matrix (`cal.X`,
not `cal`) in fit order. `Confidence=0.95` sets the percentile of the
limits. A flag asks for review; it is not a prediction uncertainty.

## A bundle the receiver can check

This one also checks the wavelength axis and accepts gaps.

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

The new folder holds `Calibration.py`, `Calibration.java`, the probes with
MATLAB's outputs, `manifest.json`, a README and two check programs. The
receiver confirms sender and `ModelID`, then runs in that folder:

```sh
python -I -B verify.py
javac Calibration.java Verify.java
java -cp . Verify
```

Python 3.8 or JDK 8, or later, suffices. A mismatch exits with an error. A pass
means the code agrees with MATLAB on the probes, not that the model is
accurate. Calls:

```python
import Calibration
meta = {"XAxis": axis, "XAxisUnits": "nm"}   # only with a FeatureSchema
result = Calibration.assess(row, meta)
print(result["output"], result["t2_flag"], result["q_flag"])
```

`predict(row, meta)` gives the outputs only. PCA has `transform`, SVM-DA
`decision` and `classify`. Without a schema omit `meta`.

## What can be exported

| Part | Exported | Refused |
| --- | --- | --- |
| Model | PLS, PCR, PCA, MLR, SVR, LS-SVM, SVM-DA | PLS-DA, SIMCA, robust, kernel and local PLS, trees, networks, ensembles; single-precision PLS |
| Step | row-wise preprocessing, scaling, variable selectors, a leading `FeatureSchema` | instrument transfer, filters across samples, smoothing re-tuned for each spectrum |

An unsupported part stops the export (`patworks:io:UnsupportedExport`); no
step is skipped. Try the export before you settle on a recipe.

## Gaps

- Exported code has no TSR or PMP. NaN is accepted only when the pipeline
  starts with a `FittedImputer` (a `FeatureSchema` may precede it) with
  `Strategy` `"mean"`, `"median"` or `"constant"`; `"interpolate"` is refused.
- An exported `MissingX="em"` model rejects NaN. One that did not converge
  is refused unless `AllowNonconvergedEM=true`: refit another way first.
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

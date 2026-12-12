# Handoff: input identity, registration and model reports

A calibration is only valid for spectra measured on its axis, in its column
order and in its units. These tools keep that true after the model leaves
your session: a `FeatureSchema` step that refuses misaligned spectra, a
registration step that corrects a constant axis shift, a file importer that
keeps axis and sample identity, and a folder report of the fitted model. The
rule that matters most: **put `patworks.io.FeatureSchema` first in every
pipeline that will predict spectra read from files**, so a model is never
applied to columns it was not fitted on.

## Which one do I use?

| You need to | Use | Note |
| --- | --- | --- |
| Stop prediction on spectra with another axis, order or units | `patworks.io.FeatureSchema()` as the first pipeline step | `Alignment="reorder"` puts reordered columns back by name or axis value |
| Correct one constant shift of each spectrum against a reference | `patworks.adaptation.SpectralRegistration` | crops channels without support; never extrapolates |
| Correct shifts that vary along the axis | `patworks.adaptation.PiecewiseSpectralRegistration` | [Preprocessing](PREPROCESSING.md) |
| Read spectra from CSV, JCAMP-DX, SPC, OPUS or MRSpectra files | `patworks.io.importSpectra` | keeps the axis, sample identities and file hashes; see [Data](DATA.md) |
| Write a folder report (HTML, JSON, PNG) of a fitted PLS model | `patworks.validation.writeModelReport` | prefer `patworks.report.calibration` for a full report ([Reports](REPORTS.md)) |

## Worked example

Fit a beer calibration with a feature schema in front, then present the
test spectra with their columns (and axis) reversed, as a file exported in
descending wavelength order would:

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration"); test = d.role("test");
template = patworks.Pipeline({patworks.io.FeatureSchema(), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
model = fit(template, cal);                    % learns the axis (nm) and its order

flipped = test.metadata();                     % XAxis, XAxisUnits, SampleIDs
flipped.XAxis = flip(flipped.XAxis);
try
    predict(model, fliplr(test.X), Metadata=flipped);
catch err
    disp(err.identifier)                       % patworks:io:FeatureAxis: refused
end

reorder = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
    patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)}), cal);
yhat = predict(reorder, fliplr(test.X), Metadata=flipped);   % columns put back in order
max(abs(yhat - predict(reorder, test)))        % 0: the same predictions

wrongUnits = test.metadata(); wrongUnits.XAxisUnits = "cm-1";
try
    predict(model, test.X, Metadata=wrongUnits);
catch err
    disp(err.identifier)                       % patworks:io:FeatureUnits
end
```

The default `Alignment="strict"` refuses the reversed spectra: with axis
values only, the columns must arrive in the calibration order, and here the
axis values no longer match column by column. `Alignment="reorder"` asks for
the columns to be put back in calibration order, and the predictions are the
same as for the test spectra as stored. A change of unit is always refused;
nothing is converted.

## Explicit feature identity

`patworks.io.FeatureSchema` is an ordinary fitted transformer. It learns
`Metadata.FeatureNames`, `XAxis`, `XAxisUnits` and optional `FeatureUnits`
from calibration (a `SpectralData` passes its axis and units). Names or axis
coordinates are required; the fields learned at fit must also be present at
prediction. Names and coordinates must be unique. Unit strings must match;
no unit conversion is guessed.

For a matrix with your own metadata:

<!-- not run: template for your own data -->
```matlab
metadata = struct('FeatureNames',["bandA" "bandB" "bandC"], ...
    'XAxis',[900 1000 1100],'XAxisUnits',"nm");
schema = patworks.io.FeatureSchema(Alignment="reorder");
schema = schema.fit(Xcal,Metadata=metadata);
Xaligned = schema.transform(Xnew,Metadata=incomingMetadata);
canonicalMetadata = schema.transformMetadata(incomingMetadata);
```

`Alignment="reorder"` restores calibration order using names, or unique
coordinates if calibration had no names. It rejects missing or unknown
variables rather than inserting values. `AxisTolerance=0` requires exact
coordinate agreement; a positive tolerance is absolute in the axis units. A
tolerance spanning neighbouring coordinates is rejected as ambiguous.
Reordering does not interpolate measurements.

## Learned reference registration

For local peak displacements, use the anchor-based
`PiecewiseSpectralRegistration` ([Preprocessing](PREPROCESSING.md)).

`patworks.adaptation.SpectralRegistration` estimates one bounded constant
shift for each spectrum relative to a fixed reference. Calibration learns
the mean reference, or accepts an explicit reference. Metadata provides a
strictly increasing or decreasing physical `XAxis` and its `XAxisUnits`.
Nonuniform grids are accepted. Predictions must retain that input grid and
unit string; use a separate explicit resampling/conversion step when needed.

<!-- not run: template for your own data -->
```matlab
registration = patworks.adaptation.SpectralRegistration(MaxShift=.8);
registration = registration.fit(Xcal,Metadata=spectralMetadata);
[Xregistered,diagnostics] = registration.register( ...
    Xnew,Metadata=spectralMetadata);
registeredMetadata = registration.transformMetadata(spectralMetadata);
```

The shift search compares centered, unit-norm profiles, reducing sensitivity
to constant offsets and positive intensity gains. A coarse bounded grid
brackets scalar refinement; `SearchPoints` and `ShiftTolerance` govern this
search. Output intensities preserve input units. A positive reported shift
samples the incoming spectrum at `OutputAxis + shift`. `Shifts` is in physical
axis units; `Objective` and `AtBoundary` make fit quality/range limitations
inspectable. Constant profiles are explicitly unsupported.

All channels lacking support under the full allowed shift range are cropped
at calibration. Prediction never extrapolates or fills edge values, and
`transformMetadata` records the retained physical coordinates and labels.
This changes output width and should precede downstream model fitting.
Held-out spectra do not update the reference, target axis or search bounds.
The model is a MATLAB value and supports ordinary MAT persistence.

This method estimates constant shifts, not local warping or independent peak
deformations; use `PiecewiseSpectralRegistration` for those.

## Import spectra from files

<!-- not run: template for your own data -->
```matlab
data = patworks.io.importSpectra("spectra.csv");
spc = patworks.io.importSpectra("spectrum.spc");
```

Tables whose column names include numbers are read as tidy tables
(`readTable`: numeric names become the axis, other columns sample metadata);
other numeric CSV/TSV/text tables retain their variable names and reject
nonnumeric columns. Native JCAMP-DX, SPC, OPUS and MRSpectra readers preserve their documented axes,
sample identities and source positions. `MissingVariables` controls nonfinite
binary-variable handling. Explicit metadata can overlay known physical
coordinates/units; apart from numeric tidy-table headers, the importer does
not infer physical meaning from a header.
The result includes `X`, `Metadata`, `Rows`, `Columns` and source hashes.

Unknown formats fail explicitly and do not invoke an interactive import
chooser. `Method` can select a supported binary layout for an unconventional
extension. The retired `Engine="plstoolbox"` route raises `patworks:io:NativeOnly`.
Read [DATA.md](DATA.md) for bounded supported variants;
no external reader or DataSet implementation is required.

## Model report

<!-- not run: template for your own data -->
```matlab
report = patworks.validation.writeModelReport(fittedModel,Xcal,ycal, ...
    XTest=Xtest,YTest=ytest,OutputFolder="validation_report", ...
    Title="Calibration and independent test", ...
    Provenance=struct('Dataset',"measurement campaign A", ...
        'Split',"batch holdout"));
```

The report uses the fitted PLS model or pipeline as it is (it never refits)
and writes:

- HTML with escaped user text and relative image links.
- JSON with actual split/response RMSE, MAE, bias, predictive R2, sample
  counts, supplied provenance and an explicitly supplied or pipeline-retained
  feature schema.
- PNG observed-versus-predicted plots and component inner relations using
  the new [score definitions](DIAGNOSTICS.md#inner-relation-scores). Inner-relation lines
  are fitted on calibration only and then applied to held-out scores.
- A readable model description and its SHA256. The description fingerprints
  public fitted numerical factors and preprocessing step types; it is not
  complete model serialization. Raw matrices and fitted model objects are
  not exported.

`MaxPlotComponents=6` limits the inner-relation overview by default and the
summary records the components actually shown. Metrics use every supplied
response. These are descriptive calibration/held-out results, not an
automatically nested validation or calibrated uncertainty claim.

`OutputFolder` must be new or empty. The function does not overwrite or
age-delete existing reports, open a browser, automate Office or save a
permanent MATLAB path. Only figures it creates are closed. The caller's
folder and original random-stream handle/state are restored, including
error cleanup.

## See also

- [Data](DATA.md): `SpectralData`, file readers and a `FeatureSchema`-first
  pipeline.
- [Calibration transfer](CALIBRATION_TRANSFER.md): moving a model to another
  instrument (DS, PDS, SST).
- [Reports](REPORTS.md) and [PAT development workflow](PAT_DEVELOPMENT_WORKFLOW.md).
- Demo: `demoHandoffExpansion` ([examples](../examples/README.md)).

# Input identity, physical registration and model handoff

These native companions extend the workflow around the existing PATworks
estimators. They preserve the Python port's DS/PDS/SST and interpolation
behavior. All entry points remain under `patworks`; no bare `register`,
`import`, `report`, `pca` or `pls` function is added to MATLAB's path.

## Explicit feature identity

`patworks.io.FeatureSchema` is an ordinary fitted transformer.
It learns `Metadata.FeatureNames`, `XAxis`, `XAxisUnits` and optional
`FeatureUnits` from calibration. Names or axis coordinates are required;
learned fields must also be present at prediction. Names and coordinates
must be unique. Unit strings must match; no unit conversion is guessed.

<!-- not run: template for your own data -->
```matlab
metadata = struct('FeatureNames',["bandA" "bandB" "bandC"], ...
    'XAxis',[900 1000 1100],'XAxisUnits',"nm");
schema = patworks.io.FeatureSchema(Alignment="reorder");
schema = schema.fit(Xcal,Metadata=metadata);
Xaligned = schema.transform(Xnew,Metadata=incomingMetadata);
canonicalMetadata = schema.transformMetadata(incomingMetadata);
```

The default `Alignment="strict"` rejects an altered column order.
`Alignment="reorder"` explicitly restores calibration order using names,
or unique coordinates if calibration had no names. It rejects missing or
unknown variables rather than inserting values. `AxisTolerance=0` requires
exact coordinate agreement; a positive tolerance is absolute in the named
axis units. A tolerance spanning neighboring coordinate matches is rejected
as ambiguous. Reordering does not interpolate measurements.

The schema can be the first step of a native pipeline so variable checks
remain attached to the fitted predictor. This is preferable to validating
a test matrix once and later forgetting its wavelength identity.

## Learned reference registration

For local peak displacements, use the anchor-based piecewise transformer.
The same example inspects spike replacements and extracts per-band areas
and peak positions. [Preprocessing](PREPROCESSING.md)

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
deformations. It is an independent native companion, not a claim of numerical
equivalence to every PLS_Toolbox alignment/transfer variant. Measure the
end-to-end fit/application workload before claiming a speed advantage.

## Import through native readers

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

## Native validation report

<!-- not run: template for your own data -->
```matlab
report = patworks.validation.writeModelReport(fittedModel,Xcal,ycal, ...
    XTest=Xtest,YTest=ytest,OutputFolder="validation_report", ...
    Title="Calibration and independent test", ...
    Provenance=struct('Dataset',"measurement campaign A", ...
        'Split',"batch holdout"));
```

The report reuses the fitted continuous PLS model/pipeline and exports:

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

## Tests before implementation

The central runner recorded 23 expected failures while the four public
entry points were absent. Tests then preceded implementation:

| Class | Contracts |
| --- | --- |
| `FeatureSchemaHandoffExpansionTest` | Nine native cases: strict/reorder behavior, metadata propagation, duplicate/missing identities, units, explicit tolerance, decreasing axes, pipeline prediction. |
| `RegistrationHandoffExpansionTest` | Seven native cases: analytical subchannel shifts, fixed mean reference, decreasing grids, cropped support, axis/unit rejection, degenerate reference, persistence. |
| `ImportReportHandoffExpansionTest` | Six native cases: generated CSV values/names/hash, unsupported formats, nonnumeric data rejection, independent held-out metrics/escaped HTML, figures/folder/RNG preservation, no overwrites. |

Execution evidence is written by the parent development queue and full
release checks. These contracts do not claim tests of every binary instrument
format, locally warped spectra, automatic unit conversion or a complete
serialized prediction deployment package.

The first green execution passed all 23 cases with zero failures/incomplete
tests (`artifacts/development_queue/044_green_handoff.result.json`). The
registration metadata contract was subsequently strengthened to check that
per-variable unit labels are cropped in the same order as their coordinates;
the final full-suite run includes that assertion.

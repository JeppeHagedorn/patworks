# Linked diagnostic and spectral contributions

`patworks.plotting.InfluenceExplorer` connects a Q-versus-Hotelling-T²
overview to the selected samples' input spectra and model-input Q/T²
contributions. It uses an already fitted PCA/PLS model or a supported fitted
pipeline. Construction, clicks and selection never recalibrate that model.

```matlab
viewer = patworks.plotting.InfluenceExplorer(fittedModel,Xcal, ...
    XTest=Xtest,XAxis=wavelength, ...
    SampleIDs=calibrationIDs,TestSampleIDs=testIDs, ...
    OriginalRows=calibrationSourceRows,TestOriginalRows=testSourceRows, ...
    XAxisLabel="Wavelength (nm)");
[fig,ax] = viewer.show();
viewer.selectSamples("test",[103 119]);
selected = viewer.exportSelected();
exportgraphics(selected.Figure,"selected-contributions.png");
```

The four axes are Q versus T², the supplied input spectrum, Q contribution
and T² contribution. Click a point to replace the selection. Shift-click
adds a point or removes it when already selected. Multiple programmatic
selections overlay individual curves; they are not silently averaged.
Sample IDs and source row numbers remain available in datatips and exports.

## Identity and inclusion

`OriginalRows` maps each provided calibration row to a distinct positive
integer row number in its source. `IncludedRows` selects **row positions in
the provided matrix**, using indices or a full logical mask. Numeric index
order is retained. The test/validation counterparts are
`TestOriginalRows`, `TestIncludedRows`, `ValidationOriginalRows` and
`ValidationIncludedRows`. The external matrix arguments are `XTest` and
`XValidation`.

`SampleIDs`, `TestSampleIDs` and `ValidationSampleIDs` contain one stable
identifier per provided row. IDs must be unique within each cohort.
Finite numeric IDs are converted without rounding adjacent values;
undefined categorical IDs are rejected.
`selectSamples(["sample-B","sample-A"])` preserves requested order;
IDs repeated between cohorts require the explicit cohort form:
`selectSamples("test",originalRows)`. Excluded and unknown samples cannot
be selected. `selectSamples([])` clears the selection. Cohort names are
`"calibration"`, `"test"` and `"validation"`.

`Metadata`, `TestMetadata` and `ValidationMetadata` supply static feature
metadata to the fitted preprocessing prefix. Sample identity belongs in the
explicit ID and row arguments above. The viewer requires preprocessing to
preserve sample rows. Feature selection/reordering and PCA feature reduction
are supported when their fitted metadata transformation is valid.

## Scientific conventions

The default `Convention="native"` uses the existing
`patworks.inspector.modelContributions` definitions. Each Q curve contains
squared residual amplitudes in estimator-input units. Each T² curve contains
squared amplitudes from the orthonormal polar loading factor and retained
score normalization. Their row sums recover the displayed native distances.
The native T² decomposition is one explicitly defined allocation across
model inputs; it is not a unique physical attribution.

`ContributionMode="signed"`, or `setContributionMode("signed")`, shows
signed amplitudes. Signed amplitudes must be squared before summing to
recover the distances. Switching display mode does not change the overview
statistics or the stored signed/squared export fields.

`Convention="native"` is the supported convention. Retired external
contribution/threshold conventions raise `patworks:NativeOnly`. Native Q/T2
units and score covariance are documented explicitly; external model factors
or limits must not be silently reinterpreted as native fitted state.

## Axes, colors and lifecycle

The spectrum panel always shows the input matrix as supplied, using
`XAxis` or input feature indices. The contribution panels show **final
model-input variables** after the fitted prefix. Feature selection and
reordering retain the corresponding physical coordinates when the fitted
prefix propagates them. PCA removes the
wavelength axis, so contribution panels use model-input component indices;
the viewer does not back-project these values to original wavelengths.

Without `ColorBy` values, the three cohorts use distinct tab10 colors and
markers. Optional `ColorBy`, `TestColorBy` and `ValidationColorBy` share a
single scale. Continuous colors use bundled Viridis; categorical colors
use bundled tab10. `ColorMode` can explicitly select either interpretation.
Each selected curve retains its point color and an ID/cohort legend label.

`viewer.render(ax)` accepts four distinct axes in one figure. It retains
caller graphics, nonempty labels and hold states. Selection updates replace
only viewer-owned curves. `exportSelected` returns numeric arrays, identity
mapping, both coordinate axes, convention/units and the same current figure;
it creates no additional figure. `closeFigures` closes only figures created
by `show`, leaving caller-supplied figures open. Deleting the viewer removes
its own graphics and closes its own figures.

`examples/demoInfluenceExplorer.m` generates an unusual held-out spectrum
with a localized peak and starts with a two-sample comparison. It uses no
external datasets. Native contracts live in `tests/InfluenceExplorerTest.m`;
retired option rejection is covered by `NativeOnlyContractsTest`.

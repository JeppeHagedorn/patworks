# Spectra carry their axis

**The idea.** A spectrum is not just a row of numbers: every column has a
position on an axis (a wavelength, a wavenumber, a shift), a unit, and a step
to its neighbour. `patworks.SpectralData` keeps the matrix, its axis, the
responses and a table of sample metadata together, and every step, model and
plot that receives it keeps them together too. Two practical consequences
follow. Positions such as "keep up to 500 nm" are read as axis values, not
column numbers. And anything computed per column step, such as a derivative,
is in units of that step, not of the axis.

## See it

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
fprintf("%d variables, %g to %g %s\n", cal.NumVariables, cal.Axis(1), cal.Axis(end), cal.AxisUnits);

% The same step, two kinds of input.
step = patworks.preprocessing.RangeSelector(End=500);
withAxis = transform(fit(step, cal), cal);       % SpectralData: End is 500 nm
asMatrix = transform(fit(step, cal.X), cal.X);   % plain matrix: End is column 500
fprintf("Kept with the axis: %d variables; from the bare matrix: %d\n", ...
    withAxis.NumVariables, size(asMatrix, 2));

% Derivatives are per variable step. The beer axis has 2 nm steps.
ramp = patworks.SpectralData(3 * cal.Axis, Axis=cal.Axis, AxisUnits="nm");   % slope 3 per nm
slope = transform(fit(patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Derivative=1), ramp), ramp);
fprintf("Derivative per step: %.1f; per nm: %.1f\n", slope.X(100), slope.X(100) / 2);
```

The beer spectra run from 400 to 2250 nm in 2 nm steps. `RangeSelector(End=500)`
keeps 400 to 500 nm (51 variables) when it gets the spectra with their axis,
and the first 499 columns (up to 1396 nm) when it gets the bare matrix,
where the only positions it knows are column numbers. The ramp rises by 3 per
nm; its Savitzky-Golay derivative is 6, because the filter differentiates per
column, and each column is 2 nm.

## What goes wrong otherwise

- **Column numbers in place of axis values.** A range written as columns
  silently selects a different region on an instrument with another
  resolution or start, or after an earlier step has cut the spectrum. Axis
  values mean the same region everywhere.
- **Derivative units.** Comparing derivative spectra from instruments with
  different steps, or reading a derivative as "absorbance per nm", needs the
  division by the step (raised to the derivative order). The model does not
  care, as long as every spectrum it sees has the same step.
- **Spectra that do not share an axis.** Two instruments rarely sample the
  same positions. Stacking their matrices column by column pairs different
  wavelengths. Interpolate onto one axis first (`resample`), and check the
  axis of new spectra at prediction time.
- **Metadata that drifts away from its rows.** Sorting, deleting or
  averaging a matrix and its sample table separately is how batch labels end
  up on the wrong spectra. Selecting rows of a `SpectralData` keeps them
  aligned.

<details>
<summary>Why a derivative has the step in it</summary>

A Savitzky-Golay filter fits a polynomial in the column index k to each
window and returns the derivative of that polynomial with respect to k. If the
axis is λ = λ₀ + h·k with step h, then d/dλ = (1/h)·d/dk, and the D-th
derivative with respect to λ is the D-th derivative with respect to k divided
by hᴰ. For the beer data, h = 2 nm: a first derivative per nm is half the
filter output, a second derivative a quarter.

</details>

## In PATworks

- `patworks.SpectralData(X, Axis=..., AxisUnits=..., Y=..., Samples=...)`;
  `role`, `where`, `window`, `rows`, `average` and `resample` return new,
  aligned objects ([Data](../DATA.md)).
- Steps that take positions (`RangeSelector`, `IndexSelector`,
  `ConstantBaseline`, `SNIPBaseline`, ...) read them as axis values when the
  data carry an axis; `PositionUnits="index"` or `"axis"` makes the choice
  explicit.
- `patworks.io.FeatureSchema` records the axis and units at calibration and
  checks them when new spectra arrive.
- Every `patworks.plot` function labels its axes from the data.

## Further reading

- [Data](../DATA.md) and [Preprocessing](../PREPROCESSING.md) guides.
- Savitzky A., Golay M. J. E. (1964). Smoothing and differentiation of data
  by simplified least squares procedures. *Analytical Chemistry* 36,
  1627–1639.

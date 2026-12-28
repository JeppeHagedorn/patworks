# PATworks Visual & Interactive Style (MATLAB R2026b)

PATworks enforces a single publication-grade visual and interactive grammar across all plot classes (`patworks.plotting.*`), inspectors (`patworks.inspector.*`), standalone diagnostic functions, UI apps, demos, Learn Live Scripts, and HTML reports—locally on each figure without mutating `groot` session defaults.

## Color & Marker Grammar

- **Continuous values & images (`viridis`):** Continuous sample colorings (`ColorBy`), score/residual maps, and count/intensity images use the bundled 256-sample **Viridis** colormap with a labeled `Helvetica` colorbar.
- **Categorical values & line series (`tab10` / Modern Tableau 10):** Sorted categories and multi-line series take consecutive **Modern Tableau 10** colors (`#4E79A7` steel blue, `#F28E2B` amber orange, `#59A14F` sage green, `#E15759` coral red, `#B07AA1` plum purple, `#9C755F` warm brown, `#FF9DA7` soft pink, `#79706E` warm grey, `#EDC948` muted gold, `#76B7B2` slate teal; classic Vega-10 remains accessible as `"vega10"`). Beyond 10 categories, colors cycle while cycling distinct marker shapes (`Style.CycleMarkers`). Rainbow colormaps such as `turbo` or `jet` are never used.
- **Dataset roles:** Calibration/training, test, and validation cohorts use the first three `tab10` colors (`#4E79A7`, `#F28E2B`, `#59A14F`) paired with distinct markers (`o`, `s`, `^`). Spectral line views coloured by a value show the cohort by line style instead (solid, dashed, dash-dot).
- **Thresholds, alarms & excluded spectral bands:** Statistical limits (`Q`, `T²`, `4/N` Cook screening, EWMA/CUSUM control limits, allowable method-error limits, explained-variance targets, `±MaxShift` registration bounds) and excluded wavelength intervals use **`tab10` coral red (`#E15759`)**.
- **Neutral references:** `1:1` parity lines, zero-residual baselines, score-origin crosshairs and the correlation-loading circles (solid at 100 %, dashed at 50 % explained; descriptive, not statistical limits) use neutral greys (`Style.ReferenceColor`, `Style.ZeroLineColor`).
- **Signed maps:** signed matrices (loading heatmaps, `landscape(..., Diverging=true)`) use the perceptually uniform orange–white–blue `divergingMap` with symmetric colour limits `[-m m]`, never coral.
- **Biplot variables:** loading arrows and their labels are `tab10` brown (`#9C755F`), so they never read as a cohort or a limit.
- **Explicit overrides:** Caller-supplied `Color`, `Colormap`, and custom existing-axes `ColorOrder` settings are preserved (`PaletteConsistencyTest`).

## Typography, Proportions & Framing

- **Light R2026b theme:** Newly created figures and `uifigure` apps apply `Theme="light"` and white backgrounds (`patworks.plotting.internal.lightFigure`) so contrast and colors remain identical regardless of desktop light/dark theme.
- **Typography:** `Helvetica`, `14 pt` on standalone axes (`12 pt` automatically in multi-tile grids with 4+ panels), bold `15 pt` titles, `LineWidth = 1.5` for traces, `AxesLineWidth = 1.0`, `Box = "on"`, and subtle `GridAlpha = 0.15` grids (`patworks.plotting.Style`, `styleAxes`). Legends use `Interpreter = "none"` so underscores in sample or variable names are never mangled.
- **Text in app windows:** the plots of the app windows (`patworks.app.*`) give their text sizes in **pixels**, as the controls beside them: tick labels 12, titles 12 (bold), info lines 10, legends 10 or 11, axis labels 13.2 (1.1 times the tick labels). Axes, texts, legends, colour bars and labels of constant lines take points, and a point is 1 pixel on Linux but 1.33 pixels on Windows, so every size goes through `patworks.app.internal.AppTheme.points` (or `AppTheme.styleAxes`, `styleLegend` and `plotInPixels`, which use it and leave the tick labels of a `uiaxes`, in pixels already, as they are). A plot then looks the same on every system. Line widths, marker sizes and MATLAB's data tips stay in points, and so do all figures. After entries of a legend were added or renamed, call `AppTheme.measureLegend`: on Linux MATLAB otherwise keeps the sizes it measured first, and the entries overlap.
- **Spectroscopy-first aspect ratios & axis limits:** Spectral and loading displays default to wide landscape proportions (`[10.8 4.8]` in, `>2:1`) with **`XLimitMethod = "tight"`** (eliminating blank horizontal margins at wavelength ends) and **`YLimitMethod = "padded"`** (giving spectral peaks vertical breathing room). Scatter views pad both axes so boundary markers are never clipped by the box frame.
- **One-based MATLAB indexing:** Unspecified sample and feature coordinates default to `1:N` (`Spectrum 1 ... N`), matching MATLAB conventions across every plot and inspector.

## Chemometric Model-Spec Annotations & R2026b Interactivity

- **Model-specification cards (`metricsBox`):**
  - `PredictedVsActualPlot` & `PLSInspector`: Display cohort `n`, `#LVs` (when supplied), `RMSEC` / `RMSECV` / `RMSEP`, `R²`, and signed `Bias` in a non-overlapping `southeast` card that accumulates multi-cohort overlays.
  - `ScoresPlot` & `LoadingsPlot`: Include per-component explained variance directly in axis/legend labels (e.g., `PC1 (64.2%)` or `LV1 (58.4% X, 71.2% Y)`).
  - `ExplainedVariancePlot`, `QQPlot`, `ResidualDistributionPlot`, `InnerRelationsPlot`, `plotPLSComponentSelection`, `plotPairedModelComparison`, and `plotRegressionResiduals`: Surface key fit/diagnostic statistics in consistently styled cards.
- **Zoom-persistent decorations:** Excluded wavelength intervals use native `xregion`; residual confidence bands use `yregion`; thresholds and zero baselines use `xline` / `yline` so annotations never detach or clip during interactive zoom and pan.
- **Interactive exploration:**
  - Rich hover `DataTipTemplate` rows on lines, scatters, bars, and histograms (sample IDs, coordinates, reference/group values, signed errors, threshold ratios).
  - Clickable legends (`enableInteractiveLegend`) that toggle series visibility on click.
  - Linked multi-panel brushing/selection across `InfluenceExplorer`, `LatentDiagnosticsPlot`, `RegressionInfluencePlot`, `InnerRelationsPlot`, and `DetectionPerformancePlot` via `patworks.plotting.linkSelections`.
- **HTML handoff reports:** `writeModelReport`, `writeValidationReport`, `writePairedModelReport`, and `writeMethodPerformanceReport` share a single responsive CSS theme (`patworks.validation.internal.reportStyle`) with `tab10` / `Viridis` accents and `150 DPI` figure exports.

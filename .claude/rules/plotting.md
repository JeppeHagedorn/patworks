---
paths:
  - "+patworks/{+plotting,+inspector,+validation,+explain,+io,+app}/**/*.m"
---

# PATworks Plotting & Report Guardrails (R2026b)

- **Palette & Typography:** Use `viridis` for continuous scales, Modern Tableau 10 (`tab10`) for categorical series (`train` blue `#4E79A7`, `test` orange `#F28E2B`, `val` green `#59A14F`), and `tab10` coral red `#E15759` (`[0.8824 0.3412 0.3490]`) for thresholds, confidence limits, alarms, and excluded spectral regions. Use `Helvetica` (`14 pt` standalone, `12 pt` for `>=4` tiles), `Box="on"`, `GridAlpha=0.15`, and explicit `Theme="light"`.
- **Cohorts & Legends (owner rule):** Every figure has a legend that names what is drawn (cohorts, limits, fits); spectral stacks get one entry per cohort, not per trace. Calibration samples are always blue (`#4E79A7`) filled circles (`o`), test samples orange (`#F28E2B`) squares (`s`), validation green (`#59A14F`) triangles (`^`), from `patworks.plotting.Style.DatasetColors`/`DatasetMarkers`. With no `ColorBy`, views of several cohorts colour by cohort, never by y or the axes colour order; when coloured by a value, the marker still shows the cohort (in spectral line views, where markers at shared x positions read as spikes, the line style shows it instead: calibration solid, test dashed, validation dash-dot).
- **Shared Helpers:** Route axes formatting through `patworks.plotting.internal.styleAxes`, legends through `patworks.plotting.internal.enableInteractiveLegend` (do not skip when `lgd.ItemHitFcn` equals `@defaultItemHitCallback`), model-spec callouts (`#LVs`, `RMSEC/CV/P`, `R²`, `Bias`, `% var`) through `patworks.plotting.internal.metricsBox`, DataTips through `patworks.plotting.internal.attachDataTips`, and HTML CSS through `patworks.validation.internal.reportStyle`.
- **Text sizes in app windows (`+app`):** Sizes are pixels there, so that plot text matches the controls on every system. Set them through `patworks.app.internal.AppTheme`: `points` for a size of your own, `styleAxes` for axes and `styleLegend` for legends (after `enableInteractiveLegend`). Figures keep points.
- **Coordinates & Aspect:** Use **1-based MATLAB coordinates** (`1:N`, `"Spectrum 1..N"`) everywhere. Spectral plots use wide landscape proportions (`[1000 500]` px / `[10.8 4.8]` in) and `XLimitMethod="tight"`.
- **Graphics Safety & Performance:**
  - `Text` objects have no `.Annotation` property; never access `txt.Annotation`.
  - After applying point-unit text offsets (`Units="points"`), restore `Units="data"` so labels move during zoom/pan.
  - Use native 4-element RGBA `[r g b alpha]` on `Line.Color` (never `patch` transparency loops). For large spectral stacks (`N > 100`), draw with vectorized `plot(ax, x(:), Y.')` and avoid eager per-line `DataTipTemplate` instantiation.
  - Never set `daspect([1 1 1])` when X and Y axes do not share the same physical units and scale.

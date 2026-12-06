# Graphics: shared helpers and R2026b pitfalls

The visual contract is `docs/VISUAL_STYLE.md`; the user-facing gallery of
`patworks.plot` functions (one row per function, grouped by question) is
`docs/PLOTTING.md`, so add a new plot function there. The palette, typography and
coordinate rules are in `.claude/rules/plotting.md`. This file covers how to
implement them without reinventing helpers or tripping on R2026b behaviour.

## Use the shared helpers

| Need | Helper |
| --- | --- |
| Axes styling | `patworks.plotting.internal.styleAxes(ax, Mode="spectral"\|"scatter"\|"bar"\|"matrix", Compact=tf)` |
| Clickable legends | `patworks.plotting.internal.enableInteractiveLegend(lgd)` |
| Model-spec card (`#LVs`, `RMSEC/CV/P`, `R²`, `Bias`, `% var`) | `patworks.plotting.internal.metricsBox(ax, lines, Location=...)` (tagged `PATworksMetricsBox`) |
| Hover data tips | `patworks.plotting.internal.attachDataTips(h, rowSpecs)` |
| Light figure | `patworks.plotting.internal.lightFigure` |
| HTML report CSS | `patworks.validation.internal.reportStyle` |

Figures set palettes locally. Never change `groot` defaults.

## R2026b pitfalls

- **Legends:** R2026b pre-populates `lgd.ItemHitFcn` with
  `@defaultItemHitCallback`, so an `isempty(lgd.ItemHitFcn)` guard silently
  skips wiring. Always call `enableInteractiveLegend(lgd)`.
- **Text objects** have no `.Annotation` property (unlike `Line`, `Scatter`,
  `Patch`). Never touch `txt.Annotation`.
- **Point offsets:** after offsetting a label with `txt.Units = "points"`,
  set `txt.Units = "data"` again so it pans and zooms with the data.
- **Aspect ratio:** use `daspect([1 1 1])` / `axis equal` only when X and Y
  share physical units (e.g. predicted vs actual). Never on QQ plots or
  residual plots.
- **Transparency:** use 4-element RGBA on `Line.Color`, not `patch`
  workarounds.
- **Large spectral stacks (N > 100 lines):** draw with one vectorised
  `plot(ax, x(:), Y.')` and avoid creating a `DataTipTemplate` per line
  (about 700 ms at N = 1000). Use lazy or cursor-mode callbacks.
- **Zoom-safe decorations:** excluded intervals with `xregion`, bands with
  `yregion`, limits with `xline`/`yline`.

## Testing plots

Create figures with `Visible="off"` in tests and close them in teardown
(`addTeardown(@close, fig)`). Assert on graphics properties (colours, tags,
`XLimitMethod`, legend strings), not on screenshots.

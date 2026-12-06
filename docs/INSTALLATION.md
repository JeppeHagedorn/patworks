# Installing PATworks

PATworks 0.19.0 needs MATLAB R2026b and nothing else: every serial algorithm
runs in base MATLAB, and Parallel Computing Toolbox and Statistics and Machine
Learning Toolbox are optional. You can install the packaged toolbox (an
`.mltbx` archive) or work from a source checkout. The rule that matters most:
put only the toolbox root on the path (the installer and `patworks.setup` do
this); never add `+patworks` folders or use `addpath(genpath(...))`.

## Which one do I use?

| Route | Use it when | Do |
| --- | --- | --- |
| Packaged toolbox | You want to use PATworks | Open the `.mltbx` file in MATLAB and select **Install** |
| Source checkout | You want the latest source, the tests or to contribute | `cd` to the checkout root, then `patworks.setup` |

## Worked example

From a source checkout (after installing the archive, skip the first line):

```matlab
patworks.setup                                  % adds the repository root only
d = patworks.datasets.load("beer");
model = fit(patworks.regression.PLS(NumComponents=4, Scale=false), d.role("calibration"));
patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
which patworks.Pipeline -all                    % which copy is active
```

The plot shows predicted against reference extract for the calibration and
test beers; if it appears, the toolbox and its bundled data are on the path.
`which ... -all` should list exactly one copy.

## Install a completed archive

1. Open the `.mltbx` file with MATLAB and select **Install**.
2. The add-on identifier remains `c34a7296-2a27-41f3-8e54-fa8f047b7224`,
   supporting MATLAB's normal add-on upgrade path.
3. Run `patworks.GettingStarted` or `demoWavelengthSelection`. The latter
   displays the PLS component selection plot and returns the external RMSEP.

MATLAB registers the add-on paths and restores them at startup. The installer
maps the toolbox root, `examples` and `examples/learn`. `docs`, `skills` and
`third_party` are included without their own path entries. Do not add
`+package` folders directly to the path.

When switching from a checkout, remove its old path entry and work from a
different Current Folder; MATLAB prioritizes the Current Folder over add-ons.
Check the active copy with `which patworks.Pipeline -all` and
`which beerPLSCalibration -all`. Reopen existing live documents after an upgrade.

## Use a source checkout

Add only the checkout root, then call `patworks.setup`. Add `examples` and
`examples/learn` when opening demonstrations or Learn sheets. Each Learn
sheet is one plain-text Live Script (`examples/learn/<name>.m`): it opens in
the Live Editor with formatted text and inline figures, and runs like any
script.

```matlab
patworks.setup
patworks.GettingStarted
```

With an older add-on installed, put both the checkout and its `examples`
folder first on the path to run the checkout's demos. From the checkout root:

```matlab
patworksRoot = pwd;
addpath(patworksRoot,fullfile(patworksRoot,'examples'),'-begin')
which demoInfluenceExplorer -all
```

The first resolved demo should be under the checkout. Staged defaults are included in the 0.16.1 installer.

The build runs its analysis, discovery, test and coverage gates before
packaging. Tests and developer tools are checkout-only resources.

## Dependencies and data

Serial native models, preprocessing and spectral readers use base MATLAB.
No PLS_Toolbox or DataSet installation is used by the new
distribution.

Parallel Computing Toolbox enables supported parallel work. `NJobs=1` or
`[]` selects serial execution; automatic mode falls back when resources are
unavailable. Explicit parallel requests require PCT when independent tasks
exist. Statistics and Machine Learning Toolbox enables selected MATLAB
SVM/tree, experimental-design and explanation interfaces. Ordinary use needs
neither Python nor network access.

The beer, tablets, corn, barley, straw, glucose, iris and Dorrit studies are
bundled; load them with `patworks.datasets.load` (as `SpectralData`) or
`patworks.datasets.loadStudy` (the original struct; the only route for the
three-way Dorrit tensor). The coffee and
fermentation CSV loaders retain table/matrix outputs. Authors and source
terms are in [the study notice](../third_party/PUBLIC_STUDIES_NOTICE.md).
No vendor DataSet classes or external engine source are packaged.

All Learn sheets run without external vendor installations; see
[Learn status](history/LEARN_PORT.md).

## Earlier versions

The sealed 0.11.0 and earlier installers retain their original code and
scope. The 0.7.0 installer uses `chemotools.*`; the PATworks namespace began
with 0.8.0. Saved objects with earlier class identities require an explicit
migration or refitting; an add-on upgrade does not rename serialized classes.
See [release status](history/RELEASE.md).

Earlier installers are kept unchanged under `release/<version>/`, each with
its `VALIDATION.json`: the 0.16.1 Windows preview (staged demos and
hyperspectral preview), the [0.13.0 release](history/RELEASE.md#0130-windows-preview)
(component selection plot, more wavelength selectors, scoring with a
calibrated detector) and the 0.12.0 installer `PATworks_MATLAB_0.12.0.mltbx`,
named **PATworks (Preview)** (interactive Q/T² diagnostics, Cook's distance
and linked selections). Building an archive does not install or publish it.

Manage or uninstall a completed toolbox through **Home > Add-Ons > Manage
Add-Ons**. No permanent path or personal agent configuration is changed by
the source checkout itself.

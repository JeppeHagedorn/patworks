# Install PATworks

## Current release (`0.18.0`, MATLAB R2026b)

PATworks `0.18.0` targets **MATLAB R2026b**. Run `demoBootstrapWorkflows` for
simultaneous `sup-t` VIP/coefficient bands, moving-block and wild Mammen
resampling, and `QueryX` Jackknife+-after-Bootstrap intervals; run
`demoFastHyperspectral` or pass the local folder with the four UCPH files to
`demoBjerringGranules(folder)`. Run `d = demoMethodPerformance;` and open
`patworks.validation.methodPerformanceApp(d.Study)` to assess a study.
Use `demoPairedModelComparison` to compare models on held-out beers,
`demoWavelengthSelection` to exercise wavelength selection and
`demoCrossValidationDesigns` to inspect a batch validation plan.

### Earlier installers

The `0.16.1` Windows preview (`release/0.16.1/PATworks_MATLAB_0.16.1.mltbx`)
and adjacent `VALIDATION.json` record the prior staged-demo and hyperspectral
preview snapshot.

The [0.13.0 release](RELEASE.md#0130-windows-preview) introduced the component selection plot,
additional wavelength selectors, and scoring with a calibrated detector.

The historical **0.12.0** installer was distributed separately as
`PATworks_MATLAB_0.12.0.mltbx`, named **PATworks (Preview)**, adding
interactive component Q/T² diagnostics, Cook's distance and linked selections
in the beer inner-relations Learn sheet. Consult its adjacent
`release/0.12.0/VALIDATION.json` and [release evidence](RELEASE.md) for
historical snapshot details. Current PATworks `0.18.0` requires MATLAB R2026b.

Existing sealed installers are unchanged. Building an archive does not
install it or publish it.

## Install a completed archive

1. Open the `.mltbx` file with MATLAB and select **Install**.
2. The add-on identifier remains `c34a7296-2a27-41f3-8e54-fa8f047b7224`,
   supporting MATLAB's normal add-on upgrade path.
3. Run `patworks.GettingStarted` or `demoWavelengthSelection`. The latter
   displays the PLS component selection plot and returns the external RMSEP.

MATLAB registers the add-on paths and restores them at startup. The installer
maps the toolbox root, `examples` and `examples/learn`. Readable Learn sources,
`docs`, `skills` and `third_party` are included without their own path entries.
Do not add `+package` folders or `examples/learn/source` directly to the path.

When switching from a checkout, remove its old path entry and work from a
different Current Folder; MATLAB prioritizes the Current Folder over add-ons.
Check the active copy with `which patworks.Pipeline -all` and
`which beerPLSCalibration -all`. Reopen existing live documents after an upgrade.

## Use a source checkout

Add only the checkout root, then call `patworks.setup`. Add `examples` and
`examples/learn` when opening demonstrations or live sheets. The readable
companions under `examples/learn/source` share names with the `.mlx` files
and should not be added to the same execution path.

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

Beer, iris, corn and Dorrit studies are bundled as numeric
resources accessed with `patworks.datasets.loadStudy`. The coffee and
fermentation CSV loaders retain table/matrix outputs. Authors and source
terms are in [the study notice](../third_party/PUBLIC_STUDIES_NOTICE.md).
No vendor DataSet classes or external engine source are packaged.

All 19 Learn source/live pairs run without external vendor installations.
Readable-source and rebuilt-live checks are separate release gates; see
[Learn status](LEARN_PORT.md). Source migration does not certify an older
`.mlx` file or an already installed earlier toolbox.

## Earlier versions

The sealed 0.11.0 and earlier installers retain their original code and
scope. The 0.7.0 installer uses `chemotools.*`; the PATworks namespace began
with 0.8.0. Saved objects with earlier class identities require an explicit
migration or refitting; an add-on upgrade does not rename serialized classes.
See [release status](RELEASE.md).

Manage or uninstall a completed toolbox through **Home > Add-Ons > Manage
Add-Ons**. No permanent path or personal agent configuration is changed by
the source checkout itself.

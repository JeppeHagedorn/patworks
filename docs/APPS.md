# Apps

PATworks apps are small windows that each do one job visually and hand back
ordinary PATworks objects, so you return to your script with a result rather
than a session. They are **experimental**: names and layout may change until
they are released.

| App | Job | Returns |
| --- | --- | --- |
| `patworks.app.Data` | Look at the spectra, cut axis ranges and exclude samples with a reason | the curated data, the `patworks.Curation` record, the original data and an optional first recipe step |
| `patworks.app.Preprocessing` | Build a preprocessing recipe on live spectra | the unfitted `Pipeline`, the fitted one and the processed data |
| `patworks.app.Classification` | Choose a classifier (PLS-DA, SIMCA, SVM-DA, k-NN) and its tuning value by cross-validation | the unfitted and fitted `Pipeline`, the CV result and the per-class reports |

More windows (CV scheme, variable selection, model) follow the same rules
below.

## The window

<!-- not run -->
```matlab
d = patworks.datasets.load("beer");
app = patworks.app.Preprocessing(d.role("calibration"));
```

Every app window has the same layout: inputs and settings in the sidebar on
the left, plots on the right, and a status bar at the bottom. The status bar
shows the last action (or, in coral, why a change was not applied) and how
long the last update took: compute (fits and transforms) and draw (bringing
the window up to date). At the bottom of the sidebar, **Copy as code** puts
the script that reproduces the result on the clipboard, and the primary
button (**Use recipe**) hands the result back. While there are changes that
were not handed back, the window title ends with •; undoing back to the
state you handed back (or opened with) clears it. The time is shown in coral
only when an update took longer than its budget (300 ms for an edit, 150 ms
for a selection).

The plots follow the window size: they are the tiles of one MATLAB tiled
layout, so stacked plots keep their x axes aligned and fill the plot area,
share one colour bar beside the stack when the spectra are coloured by a
value, and stay readable down to 1024 × 768. Each plot's title says what it
shows and the line under it which view is drawn (*40 spectra*, or *Density
of all 500 spectra · lines: 20 most atypical*). `Position=[left bottom width
height]` opens the window at that size. The axis labels come from the
data (a `SpectralData` gives, for example, *Absorbance* and *Wavelength
(nm)*; an axis in cm⁻¹ runs from high to low), and the legend, in one row
above the plot (never over the spectra), names each cohort with its size,
for example *Calibration · 40* (the `Role` of a `SpectralData`; a plain
matrix is *Calibration*), and every mark drawn on the spectra.

## Waiting for the result

<!-- not run -->
```matlab
r = patworks.app.Preprocessing.pick(cal);   % waits until you press Use recipe
if ~isempty(r)
    recipe = r.Recipe;                      % the unfitted Pipeline, ready for cross-validation
end
```

`pick` opens the window like the constructor (same inputs and options),
waits (`uiwait`) and returns `result(app)` when you press the primary
button, or `[]` when you close the window. The window closes either way.

## Every action is a method

Every control calls a public method, so a session can be scripted, tested or
replayed without clicking. `Visible="off"` creates the window hidden.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
app = patworks.app.Preprocessing(cal, Steps=["SNV" "SavGol"], Visible="off");
setOption(app, 2, "Window", 21);    % what editing Window in the window does
undo(app);                          % Window is 15 again
redo(app);
r = result(app);                    % Recipe, Fitted, Processed
code = generateCode(app);           % the same as Copy as code
close(app)
```

- `result(app)` returns value objects. Pressing the primary button also
  fires the `Committed` event with the same value, for code that waits on
  the window: `addlistener(app, 'Committed', @(~, e) disp(e.Result))`.
- A change is tried first and kept only when it runs. A setting that a step
  rejects (for example `PolyOrder` not below `Window`) is reported in coral
  under the settings and in the status bar, and the recipe stays as it was.
  From code, the same change raises the step's error.
- `undo` and `redo` (Ctrl+Z, Ctrl+Shift+Z) step through the last 50
  changes; the tooltips of the Undo and Redo buttons name the change
  (*Undo: Excluded C23 (failed scan)*). Selecting an item is not a change.
- `app.Timings` has one row per update: `Action` (as the status bar says
  it, for example `SavGol Window → 17`), `ComputeMs`, `DrawMs`, `TotalMs`
  and `UpdateMs`, the part of `DrawMs` spent updating the graphics objects
  before `drawnow` renders them (`DrawMs - UpdateMs` is the rendering).
  The idle settle that draws every line again adds a row of its own,
  `Settled: every line drawn`. The status bar shows an edit in coral above
  300 ms, a selection above 150 ms and the first frame above 3 s.
- `close(app)` or `delete(app)` closes the window. Closing it with its close
  button asks first when changes were not handed back with the primary
  button.

## The GUI is optional

A window only calls the public API, the same functions a script would. Its
result is identical (`isequal`) to running its generated code on the same
inputs, so anything you do in a window you can also do, or redo, in a script:

```matlab
eval(code);                % defines recipe, fitted and pre from cal
isequal(fitted, r.Fitted)  % true
isequal(pre, r.Processed)  % true
```

The test suite checks this for every window. No function outside the apps
and plots needs a window, and closing a window leaves no timers or listeners
behind.

## Keyboard and mouse

Shortcuts work while the focus is not in a text field (keys typed into a
field are the field's own). F1 shows them, and the mouse actions, in an
overlay at the top right of the plots, with a button that opens this guide.

| Key | Action |
| --- | --- |
| Ctrl+Z (Cmd+Z) | Undo |
| Ctrl+Shift+Z or Ctrl+Y | Redo |
| ↑ ↓ | Select the previous or next item (a step in Preprocessing) |
| Delete | Remove the selected item |
| Ctrl+C | Copy as code |
| F1 | Show or hide the help |
| Esc | Hide the help; clear the named spectrum; in Data also clear the selection and end **Brush to cut** |
| B | Preprocessing: spectra before or after the selected step |

| Mouse, on a plot | Action |
| --- | --- |
| Click | Select the nearest spectrum (Data) |
| Shift+click | Add the nearest spectrum to the selection (Data) |
| Shift+drag | Add the spectra crossing the box to the selection (Data) |
| Right-drag | Cut the range dragged over (Data) |
| Drag | Pan along the axis (Data with **Brush to cut** on: cut the range) |
| Scroll | Zoom along the axis |
| Double-click | Reset the view (the **Reset view** button does the same) |
| Click | Preprocessing: mark the spectrum in both plots and name it in the status bar (*S017 · row 17 · y = 12.3*) |

## Every spectrum stays visible

Speed never hides a spectrum, because an outlier or an odd shape is what you
want to see. Spectra plots draw every spectrum as a line as long as the stack
has at most `LineBudget` values (spectra × points, default 2e5; the beer data,
60 × 576, is always drawn in full). Above the budget, while you edit:

- a density image shows **all** spectra (log count per pixel; the run
  between neighbouring points is filled, so a single steep spectrum on its
  own is still a continuous faint track). On an evenly spaced axis with
  more points than the plot is wide (about 600), neighbouring points are
  binned together: each spectrum fills the range from its lowest to its
  highest value there, so no point is left out. It is grey when the lines are
  coloured by y, so that the colours keep one meaning; the legend says
  *All N spectra (density)* and *K most atypical (lines)*;
- the 20 spectra farthest from the median spectrum, and any selected
  spectra, are drawn as lines on top of it;
- only a plot whose spectra changed switches: the raw spectra stay as they
  are while you edit the recipe;
- `IdleDelay` seconds (default 0.7) after the last edit one timer of the
  window draws every line in every plot at once (`settle(app)` does it
  now).

The line under each plot's title says which view is shown. Tick **Draw every line
while editing** (`showAllLines(app, true)`; offered only above the budget)
to keep lines on at all times, or pass a larger `LineBudget`. The vertical
range follows the visible part of the axis.

`tools/benchmarkPreprocessingApp.m` times start-up, edits and drawing on 500
× 2000 generated spectra in both views. Draw times depend on the graphics
hardware: measure with a visible window on the computer you work on.

## Data

<!-- not run -->
```matlab
d = patworks.datasets.load("beer");
r = patworks.app.Data.pick(d);    % waits until you press Use data
curated = r.Data;                 % the curated SpectralData
c = r.Curation;                   % what was left out, and why
```

`patworks.app.Data(d)` opens a `SpectralData` (or `patworks.app.Data(X, y,
Axis=wl)` a matrix; with no input the bundled beer data) to look at the
spectra before modelling and record what to leave out. Nothing is deleted:
the window builds a [`patworks.Curation`](DATA.md#record-curation-decisions)
and `result(app)` returns a struct with `Data` (the curated data), `Curation`,
`Original` (the data as opened) and `SuggestedFirstStep`.

- **Cut ranges.** Type a range and press **Cut**, drag with the right mouse
  button, or turn on **Brush to cut** and drag. Cut ranges are shaded on the
  plot and listed with **Remove cut**; the ends are included and overlapping
  ranges merge.
- **Exclude spectra.** Click a spectrum (Shift+click or Shift+drag adds to
  the selection) or pick it in the sample list, type a reason and press
  **Exclude selected** (or Delete). Exclusion is per scan: exactly the
  selected spectra go, and other replicate scans with the same `SampleID`
  stay (select them all to leave the specimen out). Excluded spectra stay
  on the plot as grey dashed lines on top of the others, marked ⊘ in
  italic grey in the sample list, and in the **Excluded** list with their
  reason (and *scan k* for a replicated `SampleID`). Picking one there
  selects it on the plot; **Include again** returns it. The plot's
  subtitle counts them (*58 included · 2 excluded (dashed)*) and the
  legend counts the included spectra of each cohort (*Calibration · 38*)
  plus *Excluded · 2*.
- **Views change only the display.** **Raw**, **SNV**, **Autoscale** and
  **Centre** (the active one is tinted, in bold). Autoscale and Centre
  are fitted on the included calibration spectra (every included
  spectrum when the data has no `Role`) and the kept columns, and then
  drawn for every spectrum: test and validation spectra never enter the
  fit, as for any preprocessing. SNV works on each spectrum alone, so it
  fits nothing. With no included calibration spectrum the window keeps (or
  returns to) the raw view and says so in the status bar. The lines break
  at each cut range rather than joining across it. Tick **Start the
  recipe with SNV** (or the view shown) to return the view's step as
  `SuggestedFirstStep` (for example `patworks.preprocessing.SNV()`): it
  becomes step 1 when the data goes to Preprocessing; the data itself is
  never transformed.
- **Colour by.** With a response, **Colour by** chooses between cohort
  (the default when there are several) and the response (viridis, with a
  colour bar; `setColorBy(app, "y")`).
- **The legend names everything drawn**, in one row above the plot: the
  cohorts, *Selected · S04*, *Excluded · 2*, each cut range (*Cut ·
  1880–2250 nm*, or *Cuts · 3 ranges*) and the guide (*Guide · 2.5*).
- **Aids act on nothing.** A guide line (`setGuide(app, 2.5)`) and sorting
  the sample list **atypical first** (farthest from the median calibration
  spectrum of the view; the ten most atypical are drawn dark, *10 most
  atypical*) help you look; neither selects or excludes anything.

Every control is a method: `cutRange`, `removeCut`, `setCutMode`,
`selectSpectra`, `excludeSelected`, `includeSamples`, `setView`,
`useViewAsFirstStep`, `setColorBy`, `setGuide`, `sortSamples`. `Curation=c` reopens the
window with an earlier record, and `generateCode(app)` writes the load, the
curation and the suggested step as script lines whose result is identical
to `result(app)`. See `help patworks.app.Data` for every method.

## Preprocessing

`patworks.app.Preprocessing(cal)` opens calibration spectra with the raw
spectra above and the preprocessed spectra below; see
[Preprocessing](PREPROCESSING.md#try-recipes-interactively-experimental) for
what it does and `help patworks.app.Preprocessing` for every method.

**Test and validation spectra.** Pass the whole data set and the recipe is
still fitted on the calibration rows only: a `SpectralData` with other roles
(`Samples.Role` test, validation, ...) is split into `d.role("calibration")`
and the rest, and a matrix takes `Test=` (and `TestY=` to colour it). The
other rows are drawn transformed by the calibration-fitted recipe, as cohorts
of their own, and `result(app).Test` holds them, transformed by
`result(app).Fitted`. Nothing is fitted on them, so the window shows what the
recipe does to new data. **Colour by** (`colorBy(app, "cohort")` or
`"value"`) starts with the cohort colours (calibration blue, test orange,
validation green) when there are several cohorts; coloured by y, the cohorts
keep apart by line style (calibration solid, test dashed, validation
dash-dot).

```matlab
d = patworks.datasets.load("beer");                 % 40 calibration, 20 test
app = patworks.app.Preprocessing(d, Steps=["SNV" "SavGol"], Visible="off");
r = result(app);
isequal(r.Test, transform(r.Fitted, d.role("test")))   % true
close(app)
```

**Bypass, compare, save.**

- **Bypass** (or `bypassStep(app, k)`) switches the selected step off without
  removing it: it stays in the list in grey with its settings, is left out of
  the fitted recipe, and the Code box names it in a comment above the
  `Pipeline` (`% Step 2 bypassed (not in the recipe): SavGol(...)`), so the
  code still gives `result(app)`. With a bypassed step selected the button
  reads **Restore**; undo also switches it back.
- A `RangeSelector` step shades the variables it cuts away in the raw plot
  (coral bands, as in the Data window). Very small or large preprocessed
  values put their scale in the lower y label (*Preprocessed (×10⁻³, a.u.)*).
  The Code box has one step per line and does not wrap.
- **Show the selected step** with **Before | After** (or the B key,
  `previewBefore(app, true)`) shows the spectra that reach the selected step
  or leave it: the quickest way to see what one step does.
- **Save recipe…** and **Load recipe…** (`saveRecipe(app, file)`,
  `loadRecipe(app, file)`) write and read a MAT-file holding the unfitted
  `Pipeline` as `recipe`. Loading is one change that undo takes back.
  `patworks.app.Preprocessing(cal, Recipe=pipeline)` starts from an existing
  unfitted `Pipeline` of catalogue steps; a step the app does not offer, or a
  setting it cannot edit, raises `patworks:app:UnsupportedStep`, and a fitted
  `Pipeline` `patworks:app:FittedRecipe`.
- Click a spectrum to mark it in both plots and name it in the status bar
  (`highlightSpectrum(app, k)`); Esc clears it.

## Classification

`patworks.app.Classification(d)` chooses a classifier and the value of its
main tuning parameter by cross-validation, for a `SpectralData` with a class
column (`d.classLabels()`: `Samples.Class`, or the column named by
`ClassColumn`) or a matrix `X` with its classes
(`patworks.app.Classification(X, labels)`). It is fitted on the calibration
rows; rows with another `Role` (or `Test=` and `TestLabels=` with a matrix)
are predicted by the calibration model only. `Recipe=` takes an unfitted
preprocessing `Pipeline` (from the Preprocessing window), refitted in every
training fold; `Splits=` a `makeSplits` design. Without one the folds are
stratified by class (`makeSplits(numel(y), Method="stratified", Labels=y,
NumFolds=5)`, fewer folds when a class has fewer than five rows), and the
code says so.

```matlab
d = patworks.datasets.load("iris");
app = patworks.app.Classification(d, Model="SIMCA", Visible="off");
runCrossValidation(app);
r = result(app);          % Model, Fitted, CV, Curve, Report, Test, TestReport
disp(r.Report.PerClass(:, ["Class" "Sensitivity" "Specificity"]))
close(app)
```

- **Classifiers.** `patworks.app.Classification.catalogue()` lists them:
  PLS-DA (number of components), SIMCA (components per class; rule,
  confidence and scaling), SVM-DA (box constraint C on a log grid, kernel
  rbf or linear, kernel width from the median heuristic) and k-NN (number of
  neighbours). The window has no code for any one of them: each is one
  descriptor (estimator class, tuning parameter and grid, other settings,
  kind and plot), so the other classifiers of `patworks.classification`
  can be added the same way.
- **Run cross-validation** (R, `runCrossValidation(app)`) calls
  `crossValidate` with `Scoring="balancedAccuracy"` for every grid value not
  yet run, with progress in the status bar and Cancel; each value is kept,
  so choosing another value, undo and redo are instant. The curve shows the
  CV error, 1 − balanced accuracy (or 1 − accuracy, **CV error**,
  `setErrorMetric(app, "accuracy")`), with the range over the folds and the
  error of the fit to all calibration rows. The lowest CV error (the first
  of ties: the fewest components) is marked, as `plsdaPathSearch` chooses;
  nothing is applied until you press **Use** or pick a value.
- **Confusion matrix and report.** The confusion matrix of the
  cross-validated predictions (before a run: of the fit, and its title says
  so), or of the test rows (**Confusion of**, `showReport(app, "test")`),
  with the per-class figures of merit of
  `patworks.metrics.classificationReport` under it: support, sensitivity,
  specificity, precision, F1, and how many were assigned to no class. Click
  a cell to list its samples.
- **SIMCA** accepts or rejects every sample for every class model, so a
  sample may be accepted by several classes or by none; the window never
  forces it into one. The report judges each class model on its own (its
  sensitivity: own members accepted; its specificity: all other samples
  rejected) from the memberships the folds' models give the held-out rows
  (`crossValidate(..., ReturnModels=true)` and `diagnostics(...).Membership`,
  written in the code), and the confusion counts acceptances (a row can
  count in several columns) with a **Not assigned** column.
- **The model plot** depends on the classifier: SIMCA the Coomans plot of
  two classes (`patworks.plot.classScores`: reduced distances with the class
  limits at 1); PLS-DA the scores of the first two components; SVM-DA the
  votes and k-NN the vote shares of two classes (**Classes … vs …**,
  `setClassPair(app, a, b)`). Points are coloured by true class; test rows
  are hollow (framed in the Coomans plot). The plot shows the calibration
  model on every row: calibration rows there are fitted, not
  cross-validated. Click a point to name the sample, its true class and its
  predicted class, or the classes that accept it (`highlightSample(app, k)`).
- **Use classifier** hands back `result(app)`; **Copy as code** gives the
  script (data, splits, `makeModel`, the curve loop, `model`, `fitted`,
  `cv`, `report`, `testPredicted`, `testReport`) that reproduces it exactly
  (`isequal`).

## See also

- [Preprocessing](PREPROCESSING.md), [Plotting](PLOTTING.md),
  [Visual style](VISUAL_STYLE.md).

# Apps

PATworks apps are small windows that each do one job visually and hand back
ordinary PATworks objects, so you return to your script with a result rather
than a session.

## Which window do I use?

| Task | Window | What it hands on |
| --- | --- | --- |
| Run a whole calibration in windows, with one script at the end | `patworks.app.Workbench(d)` | a `WorkflowState` holding every stage, and `generateCode(wb)` |
| Look at the spectra, cut ranges, leave out failed scans | `patworks.app.Data(d)` | the curated data and its `Curation` (to every later window) |
| See the structure: PCA, rotated or sparse PCA scores, maps, T² vs Q | `patworks.app.Explore(d)` | the PCA (or rotated or sparse PCA) model, its limits and the selected scans |
| Choose the cross-validation design and check it for leakage | `patworks.app.CVScheme(d)` | `Splits=` for Variable selection, Model and Classification |
| Build the preprocessing recipe | `patworks.app.Preprocessing(d)` | `Recipe=` for Variable selection, Model and Classification |
| Select wavelengths inside the folds | `patworks.app.VariableSelection(d)` | the recipe ending in the selector |
| Choose a regression model and its number of LVs | `patworks.app.Model(d)` | the unfitted and fitted model and its CV (to Diagnostics and Validation) |
| Compare preprocessing recipes × models on the same splits and pick one | `patworks.app.Compare(d)` | the selected recipe, its unfitted and fitted model and its CV (the recipe and model stages) |
| Choose a classifier and its tuning value | `patworks.app.Classification(d)` | the same, for a classifier |
| Find unusual or influential samples and see why | `patworks.app.Diagnostics(fitted, d)` | flags and a `Curation` proposal (back to Data, never applied) |
| Report the model: statistics per cohort, comparison, method performance | `patworks.app.Validation(fitted, d)` | the statistics, the comparison and the reports written |
| Apply the model to new data and see which predictions to trust | `patworks.app.Predict(fitted, newData, Calibration=cal)` | the predictions, their flags and reasons, the limits and RMSEP with references |
| Plan an experiment: which runs to do, and what they can show | `patworks.app.Experiment(factors)` | the plan and its run sheet; with results typed or read in, the input of Response surface |
| Find the best setting from the results of an experiment and check it | `patworks.app.ResponseSurface(plan, results)` | the models, the setting, its prediction and the check with new runs |
| Work without windows | `patworks.app.WorkflowState(d)` | the same chain of decisions, from code |

Each window can be opened on its own from the command line; the Workbench
opens the windows of a calibration for you and passes each one the inputs of
its stage. [Experiment](#experiment) and [Response surface](#response-surface)
are for designed experiments. They work on factors and results, not on
spectra, and are not stages of the Workbench.

## Worked example: a calibration in the Workbench

The README quick start opens the Workbench on the bundled beer data. Here is
a whole session from there, stage by stage. Each step says what to press in
the window; the code block below makes the same calls, because every button
and key calls a public method of the window (run it as it is to replay the
session without a screen, or leave out `Visible="off"` to watch it).

1. **Open the Workbench.** `wb = patworks.app.Workbench(d)`. The sidebar
   lists the eight stages, all *not started*; the main area's **Summary**
   tab shows the data (spectra, variables, the response) and fills in as
   the stages are done, and its **Script** tab is the assembled script.
   Choose a stage with ↑ ↓ (or 1-8) and
   press Enter, or click its **Open**. (No data in MATLAB yet? Open
   `patworks.app.Workbench()` and press **Import…** to read a CSV, Excel,
   JCAMP-DX, SPC or OPUS file; see [Workbench](#workbench).)
2. **Data.** Above about 1330 nm water absorbs nearly all light. Type 1330
   and 2250 under the cut range and press **Cut** (or drag over the range
   with the right mouse button). Press **Use data**. The stage shows
   *done* with a summary such as *1 cut*.
3. **CV scheme.** The window opens on the default design, venetian blinds
   with 5 splits; the map shows which beers each split tests and the
   integrity panel says no group or replicate leaks. Press **Use splits**.
4. **Preprocessing.** Choose SNV in the **Add a step …** list. The lower
   plot shows the spectra after SNV, test beers included (transformed by
   the calibration fit). Press **Use recipe**.
5. **Model.** PLS is selected. Set the tuning grid to 1-8 components and
   press **Run cross-validation** (R). The CV curve shows RMSECV and RMSEC
   for every component count (for PLS each fold is fitted once with the
   largest count and gives every smaller count the same numbers its own
   `crossValidate` gives, so the run is faster); press **Use** beside van der Voet's
   suggestion (or ← → to step through the grid). Press **Use model**.
6. **Diagnostics.** The sample map (Williams plot: leverage against
   studentized residual) and the predictions open on the fitted model.
   Click a point to name the beer; F flags the selected samples with a
   reason. Press **Use** to keep the flags in the workflow.
7. **Validation.** One row of statistics per cohort (RMSEC, RMSECV, RMSEP,
   bias, SEP, R², the reference SD and RPDC, RPDCV or RPDP as SD/RMSE). Under **Reports**, **Model report** writes the HTML
   report of the PLS model into a new folder. Press **Use results**.
8. **The summary and the script.** The **Summary** tab now shows every
   stage's outputs: the cut and the splits, SNV, PLS with 3 components and
   its RMSEC, RMSECV and RMSEP and their RPDs, the CV curve with the chosen value, the
   predicted values against the reference (CV and test), the flagged beer
   and the statistics table (`summary(wb)`). The **Script** tab holds one
   script that rebuilds every stage from Data to Model
   (`generateCode(wb)`); Ctrl+C copies the selected text. **Save…** keeps
   the workflow in a MAT file, and **Open…** (or
   `patworks.app.Workbench(Workflow=ws)`) reopens it.

Change an earlier stage, for example exclude a scan in Data, and the CV
scheme and everything after it turn *stale* (coral, in the sidebar and in
the Summary): nothing is recomputed
until you reopen those stages. Ctrl+Z in the Workbench takes back the last
hand-off.

```matlab
d  = patworks.datasets.load("beer");
wb = patworks.app.Workbench(d, Visible="off");   % 1  leave out Visible="off" to see it

app = open(wb, "data");                          % 2  Data
cutRange(app, 1330, 2250);                       %    Cut
commit(app);                                     %    Use data

app = open(wb, "splits");                        % 3  CV scheme: venetian, 5 splits
commit(app);                                     %    Use splits

app = open(wb, "recipe");                        % 4  Preprocessing
addStep(app, "SNV");                             %    Add a step: SNV
commit(app);                                     %    Use recipe

app = open(wb, "model");                         % 5  Model (PLS)
setGrid(app, 1, 8);
runCrossValidation(app);                         %    R
useSuggestion(app, "vanDerVoet");                %    Use beside van der Voet
commit(app);                                     %    Use model

app = open(wb, "diagnostics");                   % 6  Diagnostics
showMap(app, "williams");
commit(app);

app = open(wb, "validation");                    % 7  Validation
disp(app.Statistics)                             %    RMSEC, RMSECV, RMSEP per cohort
writeReport(app, "model", fullfile(pwd, "beer-model-report"));   % Model report
commit(app);                                     %    Use results

overview(wb)                                     % 8  the sidebar as a table: every stage done
s = summary(wb);                                 %    the Summary tab: each stage's outputs
code = generateCode(wb);                         %    the assembled script (Script tab)
save(wb, fullfile(pwd, "beer-workflow.mat"));    %    Save…
close(wb)                                        %    closes every window it opened

ws = patworks.app.WorkflowState.load(fullfile(pwd, "beer-workflow.mat"));
staleStages(ws)                                  % empty: every stage is current
```

`eval(code)` with `d` in the workspace makes `curated`, `cal`, `splits`,
`recipe`, `model`, `fitted` and `cv` again, each `isequal` to the stage in
`ws`; the Diagnostics and Validation stages are comments in it (their own
**Copy as code** writes their tables). The rest of this guide is the
reference for each window: the [workflow state](#workflow-state) and the
[Workbench](#workbench) near the end describe the stages in full.

## The windows at a glance

| App | Job | Returns |
| --- | --- | --- |
| `patworks.app.Data` | Look at the spectra, cut axis ranges and exclude samples with a reason | the curated data, the `patworks.Curation` record and an optional first recipe step |
| `patworks.app.Preprocessing` | Build a preprocessing recipe on live spectra | the unfitted `Pipeline`, the fitted one and the processed data |
| `patworks.app.CVScheme` | Choose and check a cross-validation scheme: split map, group and replicate leakage, y per test set, compare two schemes | the `makeSplits` split struct, its checks and the `makeSplits` options that make it |
| `patworks.app.VariableSelection` | Run selectors inside the CV folds; selection frequency, CV error with and without | the runs, the proposed regions, the accepted selection step and the recipe ending in it |
| `patworks.app.Model` | Choose a regressor and its tuning value by cross-validation; predicted vs reference | the unfitted and fitted `Pipeline` (recipe + model), the CV result and curve |
| `patworks.app.Compare` | Cross-validate several preprocessing recipes × regressors on the same splits; ranked leaderboard, overlaid CV curves, predicted vs reference of the selected candidate | the selected recipe, the unfitted and fitted `Pipeline`, its CV and curve, and the leaderboard |
| `patworks.app.Explore` | Explore a data set, or a fitted PCA as it is (`Model=`): PCA, rotated PCA or sparse PCA scores, UMAP or t-SNE map, loadings, T² vs Q at a chosen confidence, Q and T² contributions and Q/T² by number of components of a sample; select samples in every view | the latent model (unfitted and fitted PCA, RotatedPCA or SparsePCA), its T² and Q limits, the map and the selected scans |
| `patworks.app.Classification` | Choose a classifier (PLS-DA, SIMCA, SVM-DA, k-NN) and its tuning value by cross-validation | the unfitted and fitted `Pipeline`, the CV result and the per-class reports |
| `patworks.app.Validation` | Validate a fitted regression model or classifier: statistics per cohort, predicted vs reference, comparison with a baseline, method performance, reports | the statistics table, the predictions, the comparison, the method assessment and the reports written |
| `patworks.app.Diagnostics` | Look inside one fitted model: residuals, the PLS triage, latent and parameter views of any model, permutation importance and Shapley values; flag samples | the sample table and limits, the CV, importance and Shapley results, the flags and a `patworks.Curation` proposal (never applied) |
| `patworks.app.Predict` | Apply a fitted regression model to new data: axis check, T² and Q against the calibration limits, outside the calibration range, EWMA or CUSUM on the residuals; predictions over order or time, T² vs Q, RMSEP with references | the predictions with a reason per flag, the flags, the limits and the statistics |
| `patworks.app.Experiment` | Plan an experiment: suggested type of plan and number of runs, where the runs are, how precisely the plan predicts, which effects it can detect, run sheet with the results | the plan, run sheet, suggestion, precision and power, the held plan and the results |
| `patworks.app.ResponseSurface` | Analyse the results of an experiment: goals and limits, map of where they are met, best setting, terms and residuals, confirmation runs, which runs to make next and when to stop | one fitted model per response with its analysis, the setting with its prediction and range, the confirmation, the suggested runs |
| `patworks.app.Workbench` | Run a whole workflow: open each stage's window on the current state (Compare sets the recipe and model stages at once; Predict new data applies the model), keep what it hands back, show a Summary with the key figures, stale stages and the assembled script | the `patworks.app.WorkflowState` |

RPD is the sample SD of the reference values divided by the RMSE of the
same rows (**SD/RMSE**), and the label names the set: RPDC (fit), RPDCV
(cross-validation) and RPDP (test or new rows). Model, Compare, Validation,
Predict and the Workbench Summary show it that way, with the denominator
named, from `patworks.metrics.regressionStatistics`; an exact fit gives
`Inf`. For the SEP-based ratio use `patworks.metrics.rpd(y, yhat,
Denominator="sep")` on their predictions and label it SD/SEP. RPD depends
on the range of the references, so compare it only between models scored on
the same rows.

Every window follows the same rules below.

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
state you handed back (or opened with) clears it. The time is shown muted
within its budget (300 ms for an edit, 150 ms for a selection), in amber up
to twice the budget, and in coral above that.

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
The generated code uses the names of the variables you passed: the data
(`VariableName=`), and for a matrix the responses or labels (`YName=` in
Model and Variable selection, `LabelName=` in Classification); `pick` passes
both names on. A data variable named like one the script assigns (`model`,
`grid`, ...) is first copied to a free name (`modelData = model;`).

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
  `Settled: every line drawn` (without the rendering, which MATLAB does
  after it). The status bar shows the time muted within
  its budget (an edit 300 ms, a selection 150 ms, the first frame 3 s), in
  amber up to twice the budget (for an edit the 600 ms worst case) and in
  coral above that.
- `close(app)` closes the window and keeps `app`: `result(app)`,
  `generateCode(app)` and the read-only properties give the state at closing
  (`app.IsClosed` is true), and a change (an edit, undo, commit) raises
  `patworks:app:Closed`. Closing it with its close button does the same and
  asks first when changes were not handed back with the primary button. When the
  hand-off is refused, the window stays open and says why.
  `delete(app)` also deletes the object.

## Reopening a window as it was

Every window hands back a `Restore` field in `result(app)` and takes it back
as `Restore=`. Opened again on the same inputs with it, the window shows the
same decisions and view (model, grid, chosen value, the sample named, the
residual axis, the classes plotted; the recipe and preview; the scheme and the
one held for comparison; the components, colours and selection) and keeps
what it computed: every fit and cross-validation run (Model,
Classification), every selection run (VariableSelection), every PCA fit and
UMAP or t-SNE map (Explore), every scheme (CVScheme), the fitted steps
(Preprocessing, while their spectra are below a million numbers) and the
atypical order (Data). So `result` is identical and nothing runs again. On
other inputs (another recipe, other rows or folds) only the decisions are
taken back (Explore finds its selected scans, and Diagnostics its flags, again
by SampleID and scan, dropping those that are gone; without SampleIDs check the
flags after a change of the rows); a Restore that no longer fits opens the
window as usual and the status bar says why. In Data a `Curation=` given
with the Restore (an empty `patworks.Curation()` too) replaces its curation
(the view stays, the atypical order is ranked again), so proposed exclusions
can be reviewed in the window as it was. `Restore` is a plain struct (no
graphics), so it can be saved in a MAT file. `Restore` is
the one field of `result(app)` that the generated code does not make: compare
the other fields with `rmfield(r, "Restore")`.

A `Restore` saved by version 1.2.0 counts as made on other inputs: the decisions
come back, the computed results do not. VariableSelection repeats its runs while
it opens. In Model, Classification and Diagnostics run the cross-validation once
more (in Diagnostics also **Importance**, **Shapley** and **Effects** if you used
them), in Explore press **Compute** for a UMAP or t-SNE map, and in Validation
**Assess** for simulated intervals. When a candidate was selected in Compare, that
window opens as usual, without the earlier choices.

```matlab
beer = patworks.datasets.load("beer");
first = patworks.app.Model(beer, Visible="off");
runCrossValidation(first);
setValue(first, 4);
m = result(first);
close(first)
again = patworks.app.Model(beer, Restore=m.Restore, Visible="off");   % no CV runs
isequal(rmfield(result(again), "Restore"), rmfield(m, "Restore"))     % true
close(again)
```

## Handing results from one window to the next

The windows take and return the same names, so the result of one is the
input of the next:

| Option | Takes |
| --- | --- |
| `Curation=` | a `patworks.Curation` (Data, CVScheme, Explore, Diagnostics; Model and Classification take the curated data and use it only to name scans as the curation does, "scan 2" counted over the original data) |
| `Recipe=` | an unfitted preprocessing `Pipeline`, refitted on calibration rows (Diagnostics: the recipe of the fitted model, for its cross-validation) |
| `Splits=` | a `makeSplits` struct over the calibration rows |
| `Estimator=` | the catalogue name of the model or classifier to start with (Model, Classification); of the fitted model (Diagnostics) |
| `Restore=` | the `Restore` field of the window's earlier result |

| Result field | Holds |
| --- | --- |
| `Data` | the data the window worked on (Data: curated; VariableSelection: calibration rows) |
| `Recipe` | the output recipe (Preprocessing; VariableSelection: with the accepted step) |
| `Splits` | the split struct (CVScheme; VariableSelection: the folds used) |
| `Model`, `PCA` | the unfitted model `Pipeline` (Model, Classification); the unfitted PCA, RotatedPCA or SparsePCA (Explore) |
| `Fitted` | the fitted counterpart of the window's main output |
| `TestProcessed`, `TestPredicted` | test rows through the fitted recipe (Preprocessing); test predictions (Model, Classification, Validation) |
| `Samples` | selected scans: `Row`, `SampleID`, `Occurrence` (Explore) |
| `Response`, `CVOptions` | what was modelled (the column of `Y`; Classification: the class column, or `"labels"`) and the `crossValidate` options besides `Splits` (Model, Classification; they also return the `Splits` they used) |
| `Curation` | the curation record (Data); a proposal that excludes the flagged scans, never applied (Diagnostics) |
| `Restore` | every window: reopen it as it was |

The two windows for designed experiments hand over a plan and a table of
results instead. **Analyze results** in Experiment (`analyse(app)`) opens
Response surface on both. From a script, or with results of another day, pass
them yourself: `patworks.app.ResponseSurface(plan, results)`, with `results`
from `patworks.doe.joinResults`. Both windows return `Restore` as the others
do.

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

## Default cross-validation

Every window that cross-validates (Variable selection, Model,
Classification) uses the same design when you pass no `Splits=`, and the CV
scheme window opens on it too: **venetian blinds with 5 splits**. When the
`SampleID`s repeat (replicate scans of one specimen), the scans of a
specimen stay in one split (`Groups=` the SampleIDs), so no specimen is in
training and test at once. For classification the blinds run within each
class (`Labels=` the classes), so every class is in every split; with
replicates too, both apply. Fewer splits are used only when there are fewer
than five samples (specimens), or a class has fewer. The generated code
always shows the `makeSplits` call, for example:

<!-- not run -->
```matlab
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5, Groups=cal.SampleID);
```

Pass `Splits=` (from the CV scheme window or `makeSplits`) to use another
design.

Every window reads the calibration rows by one rule, so splits made in one
window index the same rows in another: the rows with `Role` "calibration";
every row when there is no `Role` column or every `Role` is blank. Some
blank roles among others are an error (`patworks:app:MissingRole`), never a
guess: give every row a `Role`, or pass `d.role("calibration")`. The CV
scheme window opened with `Rows="all"` is the one exception: it splits every
row whatever its role, so it needs no calibration rows and opens; the rows
without a role are counted as *No role* in each test set, and switching to
the calibration rows raises the same error.

When the design balances classes (Classification, or the CV scheme window
with `Classes=`), every class needs at least two samples (specimens:
replicate scans of one `SampleID` count once): one sample could never be
both trained on and tested, and `makeSplits` needs as many of each class as
splits. A smaller class is an error (`patworks:app:ClassSize`) that names
it. Merge it with another class or exclude it (in the [Data](#data)
window), or pass `Splits=` that do not balance by class (in the CV scheme
window: open it without `Classes=`).

## Keyboard and mouse

Shortcuts work while the focus is not in a text field (keys typed into a
field are the field's own). Cmd works as Ctrl in every shortcut but Ctrl+.
(Mac and iPad keyboards; MATLAB reports the modifier as `command`, a browser
may say `meta`; all three are accepted). In a read-only script area (the code pane of
CVScheme, Explore and Preprocessing, the Workbench script) only undo, redo
(Ctrl or Cmd) and F1 work, plus the Workbench stage keys (↑ ↓, 1-8);
arrows, Esc (and Ctrl+.), Delete and Enter stay the script's, so reading or copying it never changes the
selection, and Ctrl+C copies the text selected in it. F1 shows the
shortcuts, and the mouse actions, in an overlay on the right of the
plots (it scrolls when the list is longer than the window), with a button
that opens this guide.

| Key | Action |
| --- | --- |
| Ctrl+Z or Cmd+Z | Undo |
| Ctrl+Shift+Z, Ctrl+Y (Cmd+Shift+Z, Cmd+Y) | Redo |
| ↑ ↓ | Select the previous or next item (a step in Preprocessing); Model and Classification: the previous or next grid value, with 2-D tuning the second value; Experiment: a factor; Response surface: a response |
| Delete | Remove the selected item |
| Ctrl+C or Cmd+C | Copy as code |
| F1 | Show or hide the help (its × button closes it) |
| Esc, or Ctrl+. | Hide the help; clear the named spectrum or the selection; in Data also end **Brush to cut**; stop a run (Model, Classification, VariableSelection, Diagnostics, Validation's Assess, the search in Experiment, **Suggest runs** in Response surface). The **Clear** button of the status bar does the same, and **Stop** stops a run. Not Cmd+.: in MATLAB Online it closes the figure |
| 1, 2, 3, 4 | Experiment: the pages Factors, Plan and Results. Response surface: Goals, Model, Confirm and Next runs |
| ← → | Experiment: one run fewer or more (optimal and Latin hypercube plans). Response surface, page Next runs: the previous or next suggested run |
| R, T | Experiment: search the plan; show the next two factors in the first plot. Response surface, page Next runs: R suggests runs |
| V | VariableSelection: compare the runs by CV error or by their selection (heat map) |
| H | Validation: hold this model as the baseline of Compare. Experiment: hold this plan to compare with |
| F | Predict: mark the next flagged sample |
| B | Preprocessing: spectra before or after the selected step. Response surface: the map through the best setting |
| A, Shift+A | Diagnostics: add the next or previous sample of the table to the selection |
| X, Y (Shift: back) | Diagnostics: the next component on x or y of the scores map |

| Mouse, on a plot | Action |
| --- | --- |
| Click | Select the nearest spectrum (Data) |
| Shift+click | Add the nearest spectrum to the selection (Data); add or take out the nearest sample (Explore, Diagnostics) |
| Shift+drag | Add the spectra crossing the box to the selection (Data); the samples in the box (Explore, Diagnostics) |
| Right-drag | Cut the range dragged over (Data) |
| Drag | Pan, MATLAB's own (Data with **Brush to cut** on: cut the range) |
| Scroll, pinch | Zoom, MATLAB's own |
| Click a cell | Model and Classification with 2-D tuning: choose that pair of tuning values (on release, as a click on a point) |
| Click the map | Response surface: propose that setting (**Use my setting** takes it) |
| Click a circle, bar or dot | Experiment: name the runs or the term. Response surface: a point names its run and marks it in every plot |
| Double-click | Reset the view (the **Reset view** button does the same) |
| Toolbar (top right of a plot, on hover) | MATLAB's own axes toolbar: zoom in, zoom out, pan, restore view and data tips, as MATLAB provides them |
| Click | Preprocessing: mark the spectrum in both plots and name it in the status bar (*S017 · row 17 · y = 12.3*) |

Every window names a sample the same way: its SampleID and row (*S017 ·
row 17*), plus the scan (*· scan 2*) when replicate scans share the
SampleID, the same Occurrence that `patworks.Curation` uses: counted over
the data as given, so in a window opened with `Curation=` a scan keeps the
number it had before the exclusions; a window then
adds what it knows (cohort, reference, prediction). In the scatter plots of
Explore, Model and Classification a click acts on release and only when
the pointer moved at most 3 pixels, so a drag pans and never selects; a
click on empty space clears the selection.

Zoom and pan are MATLAB's own, on every data plot of every window: the
default axes toolbar (shown while the pointer is over a plot, floating over
its top right corner, so no tile changes size) and the default interactions
of a plot in a uifigure (scroll or pinch to zoom, drag to pan, double-click
to restore). PATworks adds no zoom keys or buttons of its own. The selection
works with them: a click (press and release without moving) still selects,
because MATLAB passes it to the plot while the interactions are on, and a
drag pans. Shift+drag draws a selection box in the spectra and scatter
plots: on the Shift press the plot turns MATLAB's interactions off until
the release, then on again. If a setup pans on a Shift+drag anyway (the
pan runs in the browser before MATLAB hears of the press), select with
Shift+click or the sample table instead. In Data, **Brush to cut** turns
the interactions off while it is on, so a drag cuts a range; the toolbar
still zooms. The view is never part of a window's state: zooming changes
neither `result(app)`, `generateCode(app)` nor `Restore`, and undo skips
it. To open sooner, a window puts the toolbar and interactions on its
plots at the first idle moment after its first frame is shown (for a window
opened during a run in another one, when that run ends), not while
it is built (`StartupSeconds` ends at the first frame); the help overlay
is likewise built the first time it is shown. A spectra plot fits its
vertical range to the spectra in the visible
axis range after every zoom or pan. MATLAB keeps the view from before your
first zoom for **Restore View**; when a window redraws a plot with new
limits (new data, another component, the 1:1 range of new predictions), it
makes those limits the view Restore View and a double-click return to, so
they never bring back limits of the data shown before.

### On a tablet (MATLAB Online on an iPad)

The iPad checks of 2026-12-12 and 2026-12-13 (MATLAB Online in Safari,
iPad with trackpad and keyboard) showed what such a setup delivers: an iPad
keyboard has no Esc key and sends Command for shortcuts, and MATLAB Online
closes the figure on Cmd+.. So:

- Cmd works as Ctrl (Cmd+Z, Cmd+Shift+Z, Cmd+Y, Cmd+C).
- Ctrl+. is Esc (the owner's key probe: it arrives as `period` with the
  `control` modifier). Not Cmd+.: MATLAB Online closes the figure on it
  (iPad check of 2026-12-13), before the window sees the key; PATworks
  gives Cmd+. no meaning. The status bar's **Clear** button does what Esc
  does; its **Stop** button (in the windows with long runs: Model,
  Classification, VariableSelection, Diagnostics, Validation for a
  regression model) is on while a run is in
  progress and stops it after the current step; the help overlay has a ×
  button.
- Zoom and pan are MATLAB's own (see above): the axes toolbar on every
  plot, and scroll, pinch and drag as MATLAB Online delivers them. The
  owner found MATLAB's navigation better than the push buttons and zoom
  keys of 1.0.0's first iPad fixes, which are gone.
- In MATLAB Online (as MATLAB reports it) a window is centred in the room
  left of MATLAB Online's figure list (170 px kept free on the right), so
  its right edge (Redo, the regions panel) is not cut off. It keeps 1024 px
  or more when the screen has room; on a narrower screen it takes what
  fits and the status bar says so.
- Keys typed into a field, an editable drop-down or an editable table
  (Validation's criteria) stay the field's.
- `ipadCheck(Windows="Keys")` opens a probe window that lists every key,
  scroll and press it receives: what a keyboard and trackpad send. What it
  received is reported even when the probe window was closed first.

Diagnostics' cross-validation is one `crossValidate` call and cannot be
stopped part-way (about a second on the bundled data); its importance,
Shapley values and refit Cook's distance stop between steps.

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
  window draws every line in every plot at once. While code runs, for
  example a cross-validation in another window or a script that pauses, it
  waits until that has ended; `settle(app)` draws the lines now.

The line under each plot's title says which view is shown. Tick **Draw every line
while editing** (`showAllLines(app, true)`; offered only above the budget)
to keep lines on at all times, or pass a larger `LineBudget`. The vertical
range follows the visible part of the axis.

`tools/benchmarkPreprocessingApp.m` times start-up, edits and drawing on 500
× 2000 generated spectra in both views. Draw times depend on the graphics
hardware: measure with a visible window on the computer you work on.
`tools/benchmarkAppStartup.m` opens every window on the bundled data, cold
and warm, and reports the open time, `StartupSeconds` and where the first
frame's time went (`Phases`).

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
`SuggestedFirstStep` and `Restore`. The data as opened is not repeated in it:
it stays `app.Original`.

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
spectra above and the preprocessed spectra below. The summary at the top
of the sidebar (the data's name on its own line, then the spectra and
variables) wraps in a row as tall as it needs, so a long name is never cut;
see
[Preprocessing](PREPROCESSING.md#try-recipes-interactively) for
what it does and `help patworks.app.Preprocessing` for every method.

**Test and validation spectra.** Pass the whole data set and the recipe is
still fitted on the calibration rows only: a `SpectralData` with other roles
(`Samples.Role` test, validation, ...) is split into `d.role("calibration")`
and the rest, and a matrix takes `Test=` (and `TestY=` to colour it). The
other rows are drawn transformed by the calibration-fitted recipe, as cohorts
of their own, and `result(app).TestProcessed` holds them, transformed by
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
isequal(r.TestProcessed, transform(r.Fitted, d.role("test")))   % true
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
  (coral bands, as in the Data window). A new Range step keeps every variable. On
  data whose axis is 1 to p (or that have no axis) **End** is the first variable
  *not* kept, so p + 1 keeps the last one. A recipe saved by version 1.2.0 can hold
  p there and then leaves the last variable out. Very small or large preprocessed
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

## CV scheme

<!-- not run -->
```matlab
d = patworks.datasets.load("glucose");
r = patworks.app.CVScheme.pick(d, Groups="Batch");   % waits until you press Use splits
splits = r.Splits;                                   % the makeSplits struct, for Splits=
```

`patworks.app.CVScheme(d)` is a small viewer for choosing a cross-validation
scheme and seeing whether it is honest before any model uses it. It takes a
`SpectralData` (for data with a `Role` column, its calibration rows, as
`d.role("calibration")`; **Rows** switches to every row, and `Rows="all"`
also opens data where only some rows have a `Role`, see [Default
cross-validation](#default-cross-validation)), or a vector of
responses `y` with optional `Groups=`, `SampleIDs=` and `Time=` vectors, or
an existing split struct (`Splits=`, shown as the method **Supplied
splits**). With no `Method=` it opens on the [default
design](#default-cross-validation), the same splits the other windows
use: venetian blinds, at most 5 splits (fewer for fewer specimens or a
smaller class with `Classes=`), and `Groups="SampleID"` when the SampleIDs
of the data repeat. For a vector `y`, `SampleIDs=ids` with repeated IDs
groups the same way: the code names the vector `sampleIDs`
(`Groups=sampleIDs`), and **Groups** offers it. With `Curation=` (from the [Data](#data) window) the excluded
scans are in no split: the splits index the rows of `apply(curation, d)`.

- **Method** and its settings: the `makeSplits` methods (k-fold, random,
  venetian, contiguous, group, stratified, leave one out, holdout, time,
  group-time) with only the settings each one uses (`NumFolds`,
  `NumRepeats`, `Seed`, `BlockSize`, `TestFraction`, `InitialTrainSize`,
  `TestSize`, `Gap`; 0 means the `makeSplits` default for the two time
  sizes). Every change makes the splits again with `makeSplits`; a setting
  it rejects is reported and the scheme stays as it was. Undo and redo
  recall the schemes from a cache.
- **Groups** (a `Samples` column: batches, or `SampleID` for replicate
  scans) are checked in every scheme; **Keep groups together** also passes
  them to `makeSplits`, so each group stays in one fold. **Classes** are
  balanced over the folds where `makeSplits` can (stratified, random,
  holdout, contiguous, venetian).
- **The map** has one row per sample and one column per split: training
  blue, test orange, unused light grey, gap purple; white lines separate
  repeats and, sorted by group, the groups (up to 20: more would be hidden
  by their lines). **Sort rows by** row order, y,
  group, time or test fold (a staircase when every row is tested once).
  Click a cell to name the sample and its role in that split.
- **How much is held out.** A thin strip above the map has one stacked bar
  per split in the same colours (test, training, gap, unused), with the
  test share written above it (up to 25 splits): a contiguous scheme of 4
  blocks reads *25 %* over every column. Click a bar for the counts
  (*Split 3: 10 test (25 %), 30 training (75 %)*). The table's **Held out
  per split** line says the same for the whole scheme, *25 % (10 of 40
  rows) · training 75 %*, as a range when the splits differ (*32.5–35 %
  (13–14 of 40 rows)*), *1 row (2.5 %)* for leave one out, and how many
  rows are never tested (holdout, time designs).
- **Integrity.** A group or a `SampleID` with rows in training *and* test
  of one split makes the CV error too optimistic. For replicate scans the
  window says: *Replicate scans of N SampleIDs (...) are split across
  training and test, so cross-validation will look better than it is;
  group the folds by SampleID.* It names them in coral above the table and marks their rows with a coral strip beside
  the map. Time designs on data with `Time=` are checked for time order.
  The table gives the scheme, how often each row is tested, the test rows
  per split, the groups, the replicates, the range of test-set medians of y
  and, with several roles, the cohorts in each test set.
- **y in each test set**: the test values of every split (orange squares,
  with their range and median) against the range and median of all rows,
  so a stratification failure or a fold of extremes shows.
- **Hold for compare** keeps the table of this scheme in a second column
  while you try another (`holdForCompare(app)`, `clearCompare(app)`).

`result(app).Splits` is the split struct exactly as `makeSplits` makes it
(pass it as `Splits=` to `crossValidate`, the searches and the other
windows), and `generateCode(app)` writes the call. `result(app)` also holds
`Checks` (what the integrity panel says), `Scheme` (the `makeSplits` options
as a struct: `makeSplits(n, Name, Value, ...)` of its fields makes the splits
again; supplied splits in fold order are `Method="predefined"` with
`FoldIDs`, other supplied splits `[]`) and `Restore`:

```matlab
d = patworks.datasets.load("beer");
app = patworks.app.CVScheme(d, Method="venetian", NumFolds=5, Visible="off");
s = result(app);
code = generateCode(app);   % cal = d.role("calibration"); splits = ...makeSplits(cal.NumSamples, ...)
eval(code);
isequal(splits, s.Splits)   % true
s.Scheme                    % Method "venetian", NumFolds 5
close(app)
```

Every control is a method: `setMethod`, `setOption`, `setGroups`,
`keepGroupsTogether`, `setClasses`, `setRows`, `sortRows`,
`holdForCompare`, `clearCompare`; `app.Checks` holds what the integrity
panel says. See `help patworks.app.CVScheme`.
## Variable selection

`patworks.app.VariableSelection(cal)` runs variable selectors **inside the
cross-validation folds** and shows how stable their choice is. Pick a
selector (VIP, iPLS, CARS and MC-UVE are listed; tick **More** for SPA,
CovSel and recursive PLS), set its main settings and the LVs of the PLS
model whose CV error is compared, and press **Run in CV folds** (R). A run
fits recipe + selector + PLS on the training rows of every fold with
`crossValidate`, keeps each fold's selection and turns the masks into
selection frequencies with `selectionStability` (its `Resamples` are the
training rows of the folds). Runs are slow by nature: the status bar shows
the fold and the time, **Cancel** (or **Stop** in the status bar, Esc,
Ctrl+.) stops at the next fold with nothing changed, and every run is cached by selector, settings and LVs, so undo,
redo and switching runs never compute again. Spectra and samples are never
subsampled for speed.

- **Top:** the mean calibration spectrum on the variables the selectors
  select from, with the proposed regions shaded green. With `Recipe=` that
  is the mean *after the recipe*, fitted on the calibration rows only, on
  the axis the recipe leaves (a cropping derivative, a `RangeSelector` or an
  `XAxisInterpolator` change it); the title (*Mean calibration spectrum
  after the recipe*), the line under it (*SNV → SIMCADerivative, fitted on
  the 40 calibration rows · 926 → 910 variables*), the y label and the
  legend say so. A step that centres every variable (`MeanCenter`,
  `StandardScaler`, `ParetoScaler`, ...) would make that mean 0 up to
  round-off, so it is left out of the plotted mean (the other steps are
  refitted without it; the axis is the same, as centring keeps every
  variable) and the title (*... without centring*), the line under it, the
  y label and the legend name it. Without a recipe it is the raw
  calibration mean.
- **Frequency:** how often each variable was selected over the training
  folds by the shown run, with the frequency limit (coral, dashed). It takes the
  lower half of the upper stack, under the spectrum on the same axis. With
  K folds frequencies come in steps of 1/K; they describe the procedure and
  are not p-values.
- **Compare the runs by** (lower left; V switches): **CV error**, the RMSE
  of every fold (dots) and the pooled RMSECV (bar, with its value) of the
  PLS model without the selection and with each run, all on the same folds;
  or **Selection per run**, a heat map with one labelled row per run over
  the axis (viridis, 0 to 1, the colour bar beside it), so several
  selectors compare at a glance; click a row to show that run. At most
  seven rows are drawn (about 16 px each, never squeezed): the last seven,
  or from the shown run when it is older, and the line under the title
  names them (*Runs 2–8 of 9*); ↑ ↓ and the run list reach the others.
  `showComparison(app, "runs")` does the same; the choice is a view setting
  (kept by `Restore`, not part of the result).
- **Proposed regions** (lower right, 280 px, so **Dismiss** and **Accept as
  ranges** fit a 1024 px window): consecutive variables selected in at
  least the threshold share of the folds (default 0.8). They are a proposal and are
  never applied by themselves. **Accept as step** appends the selector to
  the recipe (`result(app).Recipe`): it is refitted wherever the recipe is
  fitted, so cross-validation stays leak-free. **Accept as ranges** appends
  a `patworks.preprocessing.RangeSelector(Ranges=[a b; c d])` of the regions
  instead (axis values, so the same variables are kept wherever the axis
  is, also after a cut; for a matrix opened without `Axis=` the ranges are
  column numbers and the step an `IndexSelector` of those columns, so
  `Model(X, y, Recipe=r.Recipe)` works as well); they were chosen with every calibration sample, so
  a cross-validation of a model on them is optimistic, and the generated
  code says so. **Dismiss** hands back no selection.

`result(app).Selection` names what was accepted plainly: `Kind`
(`"selector"`, `"ranges"` or `"none"`), `Step` (the unfitted selector or
`RangeSelector`, `[]` for none) and `Ranges` (`[From To]` in axis units).
`result(app).Recipe` is the output recipe: the recipe you passed with `Step`
appended, or the recipe you passed (`[]` without one) when nothing was
accepted. The result also holds `Data`, `Splits`, `Runs`, `Threshold`,
`Selected`, `Regions`, `Decision` and `Restore`.

The folds default to the [shared design](#default-cross-validation) (5
venetian blinds, replicate scans of a `SampleID` kept together); pass `Splits=` (a `makeSplits` result) and
`Recipe=` (an unfitted preprocessing `Pipeline`) to use your own. The code
calls them `splits` and `recipe`.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
app = patworks.app.VariableSelection(cal, Visible="off");
setOption(app, "NumComponents", 3);   % VIP of a 3-LV PLS model per fold
run(app);
acceptAsSelector(app);
r = result(app);                      % r.Recipe ends in r.Selection.Step, the fold-refitted selector
close(app)
```

`result(app)` equals (`isequal`) the struct `selection` that
`generateCode(app)` makes: the VIP selector carries its supporting PLS model
as a value (`FoldPLSSelector(SupportModel=...)`), not as a function handle.
See `help patworks.app.VariableSelection` for every method.

## Model

`patworks.app.Model(d)` chooses a regression model and the value of its main
tuning parameter by cross-validation. It takes the data (a `SpectralData`, or
`X` and `y`), an optional preprocessing recipe (`Recipe=`, an unfitted
`Pipeline`, for example `result(...).Recipe` of the Preprocessing window, a
selector step included) and optional splits (`Splits=`, a `makeSplits` struct
over the calibration rows; by default the [shared
design](#default-cross-validation), written in the code). The model is fitted on the calibration rows only; test and
validation rows are predicted by that calibration model.

- **Model** lists the regressors of the catalogue (PLS, PCR, LS-SVM, k-NN;
  `patworks.app.Model.catalogue()`), with their settings below it.
- **Tuning grid** is the parameter the CV curve runs over: the number of
  components for PLS and PCR, Gamma (on a log scale) for LS-SVM, the number
  of neighbours for k-NN (`setGrid(app, from, to, count)`).
- **Run cross-validation** (R, `runCrossValidation(app)`) runs
  `patworks.modelSelection.crossValidate` of the whole `Pipeline`, recipe
  included, at every grid value, so every step is refitted in each training
  fold, and fits it on all calibration rows for the RMSEC. The status bar
  shows the progress; the button turns into **Cancel** (Esc) while it runs. Each
  value is computed once and kept, so choosing another value, undo, redo
  and going back to settings that were run are instant.
- The **CV curve** shows RMSECV (solid) and RMSEC (dashed) against the
  tuning value, with the range of the fold RMSEs, the chosen value and two
  aids: the lowest RMSECV and, for component counts, the value of van der
  Voet's randomisation test (`patworks.metrics.randomizationTest`: the fewest
  components whose cross-validated errors are not significantly larger than
  at the lowest RMSECV, p ≥ 0.05). When the calibration SampleIDs repeat,
  the test takes the replicate scans of one SampleID as one unit
  (`Groups=`), as the folds do, and the aid says *by SampleID*. Nothing is
  chosen for you: **Use** beside
  an aid (`useSuggestion(app, "vanDerVoet")`) sets it as a change you can
  undo.
- **2-D tuning.** A model with a second natural tuning parameter offers
  **2-D: also tune …** under the grid (`setTuning2D(app, true)`): LS-SVM
  with the rbf kernel tunes the kernel scale `KernelScale` beside `Gamma`.
  **Run cross-validation** then cross-validates every pair of the two grids
  (`setGrid2(app, from, to, count)`; by default nine values in
  quarter-decade steps, one decade either side of √p, p the variables the
  model gets, where the `"auto"` median heuristic lands for autoscaled data;
  the grid uses only the data's width, never its values, so with `Scale` off
  set the grid yourself) and the CV curve becomes a heatmap
  of the RMSECV: the first parameter across, the second up, a colour bar,
  the value in each cell when there are at most 49, the lowest pair marked
  and the chosen pair framed. When the lowest pair lies on an edge of a
  grid, the info line says which (*lowest on the edge: Gamma high*): the
  best value may lie beyond it, so widen that grid. Click a cell (press and
  release without moving; a drag pans) or use `setValue(app, value,
  value2)`, the second value list, or ↓ ↑ to choose a pair; ← → still step
  the first value. A double-click only shows every cell again: the pair
  its first click chose is withdrawn, with the undo history and the
  unsaved mark as they were. The lowest RMSECV is the only aid (van der
  Voet compares component counts).
  `result(app).Curve` has one row per pair (both values, then RMSECV,
  RMSEC and FoldRMSE; the first value varies fastest, as
  `ndgrid(grid, grid2)`), and the code loops over the pairs with
  `makeModel(value, value2)`. A setting that leaves the second parameter
  without effect (a linear kernel) turns 2-D tuning off, as a change you
  can undo; models with one parameter keep the curve. Without 2-D tuning
  the option keeps its default (`KernelScale="auto"`), so the 1-D window
  and its code are as before.
- **Predicted vs reference** shows the cross-validated predictions of the
  calibration rows (the fitted ones before a run, labelled so) and the test
  rows predicted by the calibration model, with a 1:1 line; the residuals
  are drawn against the reference value or the sample row. Statistics
  (RMSEC, RMSECV, RMSEP, R² and bias) come from `patworks.metrics`; when the
  splits do not test every row exactly once, the RMSECV is that of all held-out
  predictions pooled, and the plot keeps the fitted predictions, labelled so.
  Click a point to name the sample and ring it in both plots (Esc, or a click on
  empty space, clears it); drag pans, scroll zooms, double-click resets.

```matlab
d = patworks.datasets.load("beer");
recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
app = patworks.app.Model(d, Recipe=recipe, Visible="off");
setGrid(app, 1, 6);
runCrossValidation(app);
setValue(app, 4);
r = result(app);          % Model, Fitted, CV, Curve, TestPredicted, Response, Splits, CVOptions, Restore
code = generateCode(app); % makeModel, grid, curve, model, fitted, cv, testPredicted, response, cvOptions
close(app)

app = patworks.app.Model(d, Estimator="LSSVM", Visible="off");
setTuning2D(app, true);   % Gamma x KernelScale
runCrossValidation(app);  % 13 x 9 pairs
useSuggestion(app, "lowest");
r = result(app);          % r.Curve: Gamma, KernelScale, RMSECV, RMSEC, FoldRMSE (one row per pair)
close(app)
```

**Adding a model.** The window has no code for any particular model: each
regressor is one descriptor in
`patworks.app.internal.EstimatorCatalogue.entries("regression")` (see its
help; the classifiers of the Classification window are the
`"classification"` entries of the same catalogue, with the same fields). A descriptor names the class (`patworks.regression.X`), the
main tuning parameter (constructor option, axis label, `"integer"` or
`"log"` scale, start value, limits and a default grid computed from the
number of training rows and variables), optionally a second tuning
parameter for 2-D tuning (`Tuning2`, with the setting value it needs to act,
`Requires`), the other settings the window shows
(in the `SettingsForm` format: name, kind, default, limits, choices) and the
aids that apply (`"vanDerVoet"` only where smaller values are simpler
models). The window builds the estimator, its `Pipeline`, the CV runs and the
generated constructor call from these fields alone, so adding a regressor is
one `regressor(...)` line. A descriptor also says what a diagnostics view
can show for a fitted model of that kind (`Diagnostics`: residuals for
every regressor; leverage, Q residuals and Cook's distance for PLS and PCR;
contributions and the LV path for PLS); the test suite cross-validates every descriptor and
checks `result(app)` against `eval(generateCode(app))`.

## Compare

`patworks.app.Compare(d)` answers the question that usually decides a NIR
or PAT calibration: *which preprocessing?* Instead of one recipe and one
model at a time (Preprocessing, then Model, and back), it cross-validates
every **candidate**, a recipe combined with a model, on the same splits and
ranks them. It takes the data (a `SpectralData`, or `X` and `y`), the
recipes (`Recipes=`, a cell array of unfitted `Pipeline` objects, `[]` for
none; named by `RecipeNames=`), the models (`Estimators=`, catalogue names,
default `"PLS"`; `patworks.app.Compare.catalogue()`) and optional splits
(`Splits=`; by default the [shared design](#default-cross-validation)).
Without `Recipes=` it compares five
(`patworks.app.Compare.defaultRecipes()`): none, SNV, MSC, a Savitzky-Golay
first derivative (window 15, order 2) and SNV followed by that derivative.
Each model keeps its default settings; tune them further in the Model
window.

- **Run cross-validation** (R, `runCrossValidation(app)`) runs
  `patworks.modelSelection.crossValidate` of every candidate `Pipeline` at
  every value of its model's grid, the recipe refitted in each training
  fold, and fits it on all calibration rows for the RMSEC. The grid of a
  model is shared by every recipe (`setGrid(app, "PLS", 1, 8)`). The status
  bar shows the progress; Esc (or **Cancel**) stops after the current value
  and keeps what was computed; each value is computed once, so a second run
  only adds what is missing. A candidate whose fit or CV fails (a derivative
  window longer than the spectra) is marked *failed* in coral with the
  error in the table's tooltip, and the run goes on.
- The **leaderboard** ranks the candidates whose grid is complete by
  RMSECV at the value the **rule** chooses for each (`setRule(app,
  "lowest")`, the default, or `"vanDerVoet"`: the fewest components whose
  CV errors are not significantly larger, as in the Model window, by
  SampleID when the SampleIDs repeat; models without component counts use
  the lowest RMSECV). It lists the recipe, the model, the value, RMSECV,
  RMSEC, R²CV and bias of the CV predictions at that value, RPDCV
  (SD/RMSE, from the same CV pairs as RMSECV) and the status (*not run*,
  *3 of 8* after a cancel, *failed*, *done (min)* where the van der Voet
  rule does not apply and the lowest RMSECV is used). A component count is
  written as "4 LV". All candidates share the splits, so they are scored
  on the same rows: their RPDCV are comparable and rank as RMSECV does.
- **Nothing is chosen for you.** Click a run row (`selectRow(app, k)`,
  `selectCandidate(app, "SNV", "PLS")`, ↑ ↓) to select a candidate; **Use
  candidate** hands it back. The selection, the rule, the models and the
  grids are changes you can undo.
- The **CV curves** tile overlays the RMSECV curve of every recipe for the
  selected candidate's model (before a selection, the first model), one
  tab10 colour per recipe, the chosen value of each marked with a diamond;
  the selected curve is thick, ringed at its value, with its RMSEC dashed.
- **Predicted vs reference** shows the selected candidate's cross-validated
  predictions of the calibration rows and the other rows predicted by it
  fitted on the calibration rows, with the 1:1 line; click a point to name
  the sample. The sidebar lists its RMSEC, RMSECV, R²CV, bias and RMSEP,
  with RPDC, RPDCV and RPDP (SD/RMSE) beside the errors.

`result(app)` holds `Recipe` (the selected recipe, `[]` for none),
`RecipeName`, `Model` (the unfitted `Pipeline`: recipe steps and the model
at its value, as the Model window returns it), `Fitted`, `CV`, `Curve` (the
selected candidate's CV curve, as the Model window's), `TestPredicted`,
`Leaderboard` (with `ReferenceSD` and `RPDCV`), `Response`, `Splits`,
`CVOptions` and `Restore`; before a
selection the first six are empty and **Use candidate** refuses
(`patworks:app:NoCandidate`). The recipe and model fit the workflow state:
`ws = setRecipe(ws, r.Recipe); ws = accept(ws, "Model", r)`. Copy as code
writes the recipes, the candidate loop with its ranking and the selected
candidate; `eval` of it gives the same values (`isequal`).
`patworks.modelSelection.screenPLS` screens hundreds of combinations
without a window.

```matlab
d = patworks.datasets.load("beer");
app = patworks.app.Compare(d, Estimators=["PLS" "PCR"], Visible="off");
setGrid(app, "PLS", 1, 6);
setGrid(app, "PCR", 1, 6);
runCrossValidation(app);   % 5 recipes x 2 models
disp(app.Leaderboard(:, ["Rank" "Recipe" "Model" "Value" "RMSECV" "RPDCV"]))
selectRow(app, 1);         % the best-ranked candidate
r = result(app);           % Recipe, Model, Fitted, CV, Curve, Leaderboard, ...
close(app)

ws = patworks.app.WorkflowState(d);
ws = useDefaultSplits(ws);
ws = setRecipe(ws, r.Recipe);
ws = accept(ws, "Model", r);
```

## Experiment

`patworks.app.Experiment(factors)` answers the questions before you go to the
laboratory: *which runs, how many, and what will they be able to show?* You
name the factors and say what you want to learn. The window suggests a plan and
says why, and it shows what that plan can and cannot do before a single run is
made. Afterwards the results go into the same window. `factors` is a
`patworks.doe.FactorSchema`; without input the window opens an example with
temperature, pH and time, to change into your own. The guide
[Design of experiments](DOE.md) explains the plans themselves.

![The Experiment window with a plan of 24 runs beside a held plan of 17: where the runs are, how precisely each plan predicts, which effects it can detect, and the run sheet.](figures/apps/experiment.png)

First use:

1. **Factors** (key 1). Select a factor in the table and type its name, its low
   and high value and its unit. A factor can also be a category or a part of a
   mixture. Tick **Hard to change** when it is costly to reset; the plan then
   sets it once per group of runs. If some combinations cannot be run, type a
   limit such as `Temperature + 10*pH <= 140`.
2. **Plan** (key 2). Say what you want to learn: **Screen** (which factors
   matter), **Predict** (how the response changes over the whole region) or
   **Optimize** (where it is best). The window fills in the type of plan, the
   model and the number of runs. The reason stands below the three buttons.
3. **Read the line between the plots.** It says what to know about this plan,
   what to watch first and in color. The example opens with *A main effect of
   2 × scatter would be missed in about 30 of 100 experiments*.
4. **Try another plan.** Press **Hold this plan** (H) and add a run (→). The
   held plan stays in the plots beside the new one, and the line says how much
   the prediction error changes. In the example one run more lifts the chance for
   every main effect above 80 %. **Use suggestion** drops the settings you chose
   yourself.
5. **Results** (key 3). Name what you measure and press **Save run sheet…**.
   Make the runs in the order of the sheet, fill in the results and press
   **Read results…**, or type them into the run sheet in the window, which takes
   the full width on this page. Rows are matched by `RunID`, so their order does
   not matter.
6. **Analyze results** opens [Response surface](#response-surface).

What the plots say:

- **Where the runs are** shows two factors at a time (T: the next two; or choose
  them under **Show**). The number in a circle is the number of runs at that
  point, also of runs that differ only in the other factors.
- **How precisely it predicts** shows the standard error of the *predicted mean*
  and the share of the region in which it is not exceeded. Lower and flatter is
  better. It is not the scatter of a run: a single new run scatters around the
  mean as well, by the **Scatter of one run**.
- **What it can detect** shows for every term the chance to find the **Effect
  worth finding**. The dashed line marks 80 %. Both numbers under **Assumed (you
  decide)** are yours. The window cannot know the scatter before the runs are
  done, and the chances are as good as your assumption. Left at 1, the scatter
  is the unit of everything.

Good to know:

- **A long search waits for you.** Optimal plans are searched. A search that
  would take several seconds, for example a quadratic model with eight factors,
  starts when you press **Search** (R). Until then there is no plan. **Stop**
  (Esc) ends a search and changes nothing; undo (Ctrl+Z) brings back the plan you
  had before the change.
- **An unfinished entry is kept.** While factors or limits do not make a plan
  yet, there is no plan, and the line says what is missing. A design setting
  that cannot give a plan is refused, and the plan stays.
- **With results the plan is fixed.** **Remove results** frees it again.

You can open an existing plan with `patworks.app.Experiment(plan)`. It is shown
as it is, and results can be added to it. The first change of a factor, a limit
or a design setting makes a *new* plan, which takes over the settings the window
has a control for. **It does not keep** what the window has no control for:

- your own list of model terms, and possible extra terms (`PotentialTerms`)
- runs given in advance (`ForcedRuns`)
- the settings the plan was to predict (`PredictionRuns`)
- groups of runs made with `HardToChange` alone, without `NumWholePlots` or
  `WholePlots`: they only order the runs
- blocks that are not part of the model, unless the plan is an optimal one that
  is not repeated
- a fixed order of runs (`Randomize=false`)
- special forms of a family: the inscribed composite, the fold-over, the maximin
  hypercube, another number of fake factors, your own choice of blends
- runs that were added later (`patworks.doe.addRuns`)

The page Plan names what applies to your plan before you change anything, and
Ctrl+Z brings the opened plan back. A constraint function of your script stays
in force until you type a limit. It cannot be saved: to use `Restore=` later,
open the window with the same plan.

A plan with rounds opens with all its runs, and the run sheet has a column
`Round`. Read the sheets of the rounds one after the other: the results that are
there stay. The column `State` of a sheet says which runs failed, were withdrawn
or skipped; their results are not used, and `result(app).Plan` keeps the states
and the settings that were really used. A plan that began with runs of your own
(`patworks.doe.addRuns(factors, runs)`) has no family. The page Plan then shows
*Given runs*, and its settings are off, because no single one of them can change.
**Use suggestion** starts a new plan with the same factors.

`result(app)` holds `Factors`, `Plan`, `RunSheet`, `Suggestion`, `Precision`,
`Power`, `Assumed`, `Held`, `Results`, `ResponseUnits` and `Restore`. **Use
plan** hands it back. **Copy as code** writes a script with the public calls:
`factors`, `suggestion`, `plan`, `runSheet`, `precision` and `power`, the same
for a held plan, and `results`. Results from a file are read from that file
again; results with a typed change are written out in the script.

```matlab
factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
    Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
app = patworks.app.Experiment(factors, Goal="optimize", Visible="off");
disp(app.Suggestion.Reason)            % why this plan: 17 runs
disp(app.Check)                        % what it can and cannot show
holdPlan(app);                         % H
setDesign(app, NumRuns=18);            % one run more
disp(app.Check)
setResponses(app, ["Yield" "Impurity"], ["%" "%"]);
saveRunSheet(app, fullfile(pwd, "run-sheet.csv"));
% After the runs: readResults(app, file); surface = analyse(app);
r = commit(app);                       % Use plan
head(r.RunSheet)
close(app)
```

## Response surface

`patworks.app.ResponseSurface(plan, results)` answers the questions after the
runs: *which setting is best, how much room is there around it, and does it hold
in new runs?* It fits one model per response, so that a missing assay costs a run
for that response only. `results` is the table of `patworks.doe.joinResults`, or
a matrix with one column per response in the standard order of the plan. For an
experiment that was not planned here, pass the factors, the settings and the
results: `patworks.app.ResponseSurface(factors, runs, y)`. Without input the
window opens a simulated example with yield and impurity.

![The Response surface window with the simulated example: the part of the map where both responses keep their limits, what drives the yield, measured against predicted, and the best setting with its 95 % ranges.](figures/apps/response-surface.png)

First use:

1. **Goals** (key 1). The window does not guess what you want. It first shows
   the middle of the region and asks for a goal. Select a response and choose
   *As high as possible*, *As low as possible*, *Close to* a value or *Only the
   limits*, and type its limits (at least, at most).
2. **Look at the map.** Full colour means that the predictions meet the limits.
   Choose its factors in the side bar, and set the others with the sliders. **Best
   setting found** gives the setting and, per response, the prediction and the
   95 % range of a new run. The map goes through that setting until you move a
   slider; **Show best** (B) brings it back. With five or more factors the map
   opens in the middle and does not move by itself: a thin ring shows where the
   best setting lies, and **Show best** moves the map there.
3. **Is the setting safe?** The best setting often lies on a limit, and about
   every second run there misses it. The table then warns that the range crosses
   the limit. Press **Keep the range inside** to ask that the whole range of a
   new run meets the limits. In the example the yield goes from 89.3 to 87.8 %
   and the predicted impurity from 1.30 to 1.07 %.
4. **Model** (key 2). Check the model of each response before you believe the map.
   The table lists the terms: untick **Keep** to leave one out. The analysis of
   variance has the test for lack of fit. The residuals should show no pattern.
   **Notes** say what is unusual, for example that a smaller model is used
   because some runs are not measured yet.
5. **Confirm** (key 3). Press **Plan these runs**, make a few new runs at the
   setting and type or read their results. The verdict compares their mean with
   the range that the model gives for a mean of that many runs, and with your
   limits. **Add these runs to the data** then makes them part of the experiment
   (see [Added runs](#added-runs)).
6. **Next runs** (key 4). Not sure yet? Ask which runs to make next, or whether it
   is time to stop (see [Next runs](#next-runs)).

What it does not promise:

- A best setting, a map and a range are statements about the fitted model. A
  setting that was chosen for its prediction tends to look too good, which is
  why the page Confirm exists.
- Every range holds for one response by itself. For all limits together, colour
  the map by **Chance to meet every limit**: the share of simulated new runs
  that keep them all. It needs a limit, a map of two factors, runs to spare and
  runs that were not made in groups.
- *Confirmed* means that the new runs do not contradict the model at this
  setting. It says nothing about other settings. Runs that you add to the data
  cannot confirm the models any more, because the models are then fitted with
  them.
- To try a setting of your own, click or tap the map and press **Use my setting**. The
  goals do not change, and **Show best** goes back.

`result(app)` holds `Models`, `ResponseNames`, `Analysis`, `Goals`, `Best` (`[]`
without goals), `Region`, `Chance`, `Setting`, `SettingPrediction`,
`Confirmation`, `Next` (the suggested runs, `[]` without), `Restore` and, once
runs were added, `Plan` and `Results` with all runs. **Use model** hands it back.
**Copy as code** writes a script that starts from your variables and makes `models`, `analysis`,
`limits`, `region`, `best`, `setting`, the prediction with its range and, when
the window has them, `chance`, `confirmation` and `next`.

```matlab
app = patworks.app.ResponseSurface(Visible="off");   % the simulated example
r = result(app);
r.Goals                                % yield high and at least 85 %, impurity at most 1.3 %
r.Best.Predicted                       % the best yield lies on the impurity limit
setRequire(app, "interval");           % Keep the range inside
showBest(app);                         % B
r = result(app);
r.Setting
startConfirmation(app, 3);             % Plan these runs
setConfirmation(app, [87.4 1.02; 88.3 1.11; 87.9 1.06]);   % invented results
r = commit(app);                       % Use model
r.Confirmation
close(app)
```

#### Next runs

![The page Next runs with three suggested runs for the simulated example: what to do now in bold on top, the yield along each factor with the range of a new run, the progress of the best result, and the table of the runs to make.](figures/apps/next-runs.png)

The page Next runs is for experiments that go on in small rounds: a few runs,
their results, and the question what to do now. The bold sentence on top always
answers it. The page asks `patworks.doe.suggestRuns`, with the goals and limits of
the page Goals.

1. **Suggest runs** (R). Choose how many runs a round has (3 at first) and press
   the button. This takes from a few seconds to a minute; **Stop** or Esc ends it,
   and nothing is changed then. Nothing is computed before you press the button,
   also not when you open the page or add runs.
2. **Read the answer.** The table lists the runs to make with the 95 % range that
   is expected for the response shown. Select a run to read why it was chosen.
   In a round of three or more, with one response to be high or low and no limits,
   the last run fills the largest gap between all runs (*fill gap*), in case there is
   a second peak.
   It often looks poor. Make it all the same: it makes a wrong advice to stop
   rarer. If your laboratory needs another setting, type it into the table.
3. **Make the runs.** Type their results into the table, or press **Save sheet...**
   and later **Read results...**. In the column State choose *failed* when nothing
   usable came out, *withdrawn* when you know that a result is wrong, such as a
   mixed-up sample, and *skipped* when the run will not be made. Do not withdraw a
   result only because it surprises you; repeat the run. If the sheet names another
   setting, that one counts.
4. **Add to the data.** All pages then use the new runs. Untick **This round is
   another day** when they were made together with the last runs. A run without a
   result stays in the plan as waiting. Its result can come in later with **Read
   results...**; while no other runs are suggested, **Save sheet...** writes a
   sheet of the waiting runs.
5. **Ask again**, until the answer is that stopping is reasonable, or until you
   have made all the runs that you can afford. **Confirm the best setting** then
   takes the recommended setting to the page Confirm.

**A gain worth a run** is the smallest improvement that is worth more runs to you.
There is advice to stop only when you type it, and then only when two rounds in a
row leave little chance of such a gain ([how often it was wrong in
simulations](DOE.md#when-to-stop)). The grey number in the empty field is the
scatter of one run: with a smaller gain the advice hardly ever comes. With several
goals, for a target and in some other cases there is no advice to stop, because
none has been tested; the text says so. The advice is a judgement of the model. A
narrow second peak that no run came near can be missed.

The curves on the left show one factor each, the others at the best setting found
here, all with the same scale. The band is the range of one new run. The curves of
a mixture change one part and keep the proportions of the others. **Progress of
the best result** shows the results in the order made. Filled circles keep every
limit, open ones miss a limit or have no result for it; the line is the best run so
far by all goals; the grey bars are the ranges that were expected before the runs
were made.

Good to know:

- The page uses a smooth model of its own (`patworks.doe.GaussianProcessModel`).
  Its best setting can differ from that of the page Goals. Under the title of the
  curves stands how well it predicts runs that were left out, beside the quadratic
  model. When the quadratic model does at least as well for every response with a goal
  or limit, and explains the runs well (R² above 0.9 on left-out runs), the advice
  says that the pages Goals, Model and Confirm serve as well.
- Confirmation runs planned with **Confirm the best setting** are compared with
  this smooth model, and the verdict says so.
- When you change a goal, the suggested runs stay, because you may be making them
  already. The sentence on top turns amber and says that something has changed since
  they were suggested. The same happens when a late result comes in, and when you
  open a saved window with another condition (`ConstraintFcn`). In the last two
  cases the copied script writes the runs out, because `suggestRuns` can give others
  now.
- The keys R, ← and → work after a click or tap on a plot. While the number of runs
  or the table has the focus, the keys belong to it.
- The page does not start an experiment from nothing. For the first runs use
  `suggestRuns` in a script, or plan them in Experiment.
- To go on another day, keep `result(app).Restore`: it holds the suggested runs and
  what was typed. Experiments with whole plots cannot be continued here.

```matlab
app = patworks.app.ResponseSurface(Visible="off");   % the simulated example
setWorthRun(app, 1);                   % A gain worth a run: 1 % of yield
suggestRuns(app, 1);                   % R; some seconds
r = result(app);
r.Next.Advice
r.Next.Settings
setNextResults(app, [88.9 1.21]);      % invented results
addRuns(app);                          % Add to the data
r = result(app);
height(r.Results)                      % 18 runs
close(app)
```

#### Added runs

**Add these runs to the data** on the page Confirm (`addConfirmation(app)`)
makes the confirmation runs a new round of the experiment. All pages use them
from then on, and the counts say *17 + 3 runs*. It is one change that Ctrl+Z
takes back, and it is kept in `Restore`.

- **The settings used count.** If the filled sheet names another setting than
  the planned one, the comparison on Confirm stays at the planned setting, but
  the run enters the data at the setting of the sheet. A run outside the range
  of a factor is kept in the plan and left out of the models; more than a tenth
  of the range outside is refused.
- **Runs without a result are left out**, except those that the sheet marks as
  `failed`, `withdrawn` or `skipped` in a column `State`.
- **Another day.** Runs of one day can all lie a little higher or lower than
  those of another. **Made on another day** is ticked, and the new runs become a
  block of their own in the plan. Untick it when they were made together with
  the last runs.
- **The models do not change how they treat days.** Whether they allow for a
  shift between blocks is your choice on the page Model, **Account for groups of
  runs**. The notes there say when added runs were made on another day and the
  model ignores it.
- **Confirm is empty afterwards.** New runs are needed to confirm the new model.
  Reading the old sheet again is noticed, also in a window that you open with
  the extended plan and its results.
- **A condition says what can be suggested, not what was made.** Added runs stay
  when you open the saved window with another `ConstraintFcn`. This condition
  stands in place of the one in the plan.

`result(app).Plan` is the plan with all runs and `result(app).Results` their
results; save them with `patworks.doe.exportPlan` and `writetable`. The copied
script writes the added runs out and makes the same two tables, `allPlan` and
`allResults`. Runs cannot be added to an experiment with whole plots.

A plan that has rounds already (from `patworks.doe.addRuns`) opens like any
other plan. The window takes the settings that were really used, where the plan
knows them, and no result of a run that failed, was withdrawn or skipped. Give
it the results of `patworks.doe.joinResults` or the filled run sheet. Its rounds
are blocks of the plan, so the models allow for them from the start where the
runs are enough for that.

### From the plan to the answer

The two windows are independent. **Analyze results** (`surface =
analyse(app)`) needs at least one response with as many results as the model has
terms. It gives Response surface a copy of the plan and the results. When you
correct a result in Experiment later, its page Results says that the results
changed since; press **Analyze results** again for a new window. Each window is
closed by itself.

Their scripts use the same variable names, so one can follow the other in one
file: the first makes `plan` and `results`, and the second starts from them.

`demoExperimentWindows` goes the whole way on a simulated process, from the
factors to a suggested next run and three confirmation runs, and compares the
scripts with the windows.
`demoExperimentWindows(Visible="on", KeepOpen=true)` leaves both windows open to
try. The [experimental design
lesson](../examples/learn/experimentalDesignPlanning.m) explains each step with
its reasons.

## Explore

<!-- not run -->
```matlab
d = patworks.datasets.load("beer");
r = patworks.app.Explore.pick(d);   % waits until you press Use
r.Samples                           % Row, SampleID and Occurrence of the samples you selected
```

`patworks.app.Explore(d)` opens a `SpectralData` (or `patworks.app.Explore(X,
y, Axis=wl, Samples=T)` a matrix with an optional sample table, for example
class labels; with no input the bundled beer data) for a first exploratory
look. Three linked views:

- **Map**: the scores of two chosen components (*PC1 (52.3 %)* on the
  axes) with the Hotelling T² ellipse (95 % unless **Limits (%)** says
  otherwise)
  ([`patworks.outliers.scoreEllipse`](DIAGNOSTICS.md#flag-samples-in-code))
  of a PCA, a rotated PCA or a sparse PCA (see below), or a UMAP or t-SNE
  map. The map's subtitle gives its
  `patworks.metrics.trustworthiness` (how well it keeps each calibration
  sample's five nearest neighbours; 1 is perfect, about 0.5 random). Read a
  UMAP or t-SNE map for neighbourhoods only: cluster sizes and the distances
  between clusters have no meaning.
- **Influence**: Hotelling T² against Q residuals with both limits
  (`HotellingT2.PredictionLimit`, the Jackson-Mudholkar Q limit), as
  `patworks.plot.outlierMap` draws them.
- **Lower plot**: the **loadings** of the two chosen components over the
  spectral axis, the **explained variance** per component with its
  cumulative sum, or, for the selected sample, its **Q contributions**,
  its **T² contributions** or its **Q and T² by number of components**
  (see below).

**Limits (%)** (`Confidence=`, `setConfidence(app, 0.99)`) sets the
confidence of the T² ellipse, both limit lines, the count beyond a limit
and the component path, from 0 to 100 % exclusive (95 by default, the
limits every earlier version drew). Only `HotellingT2` and `QResiduals`
are fitted again, at the new level on the calibration rows; the model is
not refitted. It is an edit: undo takes it back, and the generated code
(`HotellingT2(pcaFitted, Confidence=0.99)`) and `result(app).Restore`
carry it. A Restore from before it was a setting opens at 95 %.

**Contributions.** With a sample selected (the first, when several are),
*Q contributions* draws its residual at each model-input variable and
*T² contributions* its normalised scores on the orthonormal polar factor of
the loadings, both from
[`patworks.diagnostics.modelContributions`](DIAGNOSTICS.md), the function
the Diagnostics window uses for PLS: the squares sum to the sample's Q and
T² in the influence plot. The grey band is the largest absolute amplitude
of the calibration rows at each variable, so a sample that leaves it is
unusual there. The units are those of the model input (after the recipe or
the pipeline's preprocessing).

**Q and T² by number of components** draws the selected sample's Q and T²
with the first 1, 2, ..., A components (no refit:
[`patworks.diagnostics.latentDiagnostics`](DIAGNOSTICS.md)), each divided
by the limit at that count, so the dashed line at 1 is the limit
throughout. The limits are those `HotellingT2` and `QResiduals` set with
a components: the F-based T² limit for a new sample,
a(n²−1)/(n(n−a))·F⁻¹(C; a, n−a) with n the rows the model was fitted on
(as `HotellingT2`; with `Model=` they need not be the calibration rows
shown), and the Jackson-Mudholkar Q limit of the eigenvalues of the
calibration residuals after a components. At A
they are the influence plot's limits. A Q that stays above 1 as components
are added is variation no component describes; a T² that crosses 1 only
at high counts is driven by a minor component. The path is defined for
PCA: the components of a rotated or sparse PCA change with their number,
so for them the plot says so.

**A fitted model.** `patworks.app.Explore(d, Model=fitted)` shows a PCA,
RotatedPCA or SparsePCA fitted before, or a fitted `Pipeline` ending in
one, as it is: its scores, loadings, explained variance and ellipse are
the model's own (`result(app).Fitted` is the model given), and only the T²
and Q limits are fitted, on the calibration rows of `d`. The method,
component count, settings and recipe controls are off, and the methods
that would refit (`setNumComponents`, `setMethod`, `setOption`,
`useRecipe`) error with `patworks:app:GivenModel`; the limits, colours,
selection and every lower plot work as usual. The model's width must be
that of `d` after any `Curation=`; `Recipe=` is refused (a pipeline
carries its own preprocessing). The code reads the model as an input,
`pcaFitted = model;`, before it assigns anything else, so `ModelName=`
may be any valid variable name except one the code reads the data by
(`patworks:app:ModelName`); `pca` is `[]`. A whitened PCA
(`Whiten=true`) is drawn with its raw scores, the scale of its `XScores`,
the ellipse and T².

**Method** picks the model behind every view. Besides PCA there are two
latent models made to be read, each fitted on the calibration rows and
refitted on every change, like PCA; with UMAP or t-SNE the map is the
embedding and the other views show the PCA.

| View | PCA | Rotated PCA (`"rotatedpca"`) | Sparse PCA (`"sparsepca"`) |
| --- | --- | --- | --- |
| Map | scores, *PC1 (52.3 %)* | rotated scores, *RC1 (30.1 %)*; the ellipse is tilted (the rotated scores correlate) | least-squares scores on the sparse loadings, *SPC1 (adj. 40.2 %)* |
| Loadings | `Components` | rotated `XLoadings` (orthonormal) | sparse `XLoadings`, with the nonzero count of each |
| T² vs Q | T² over the eigenvalues, Jackson-Mudholkar Q limit | T² on the full covariance of the rotated scores and Q: both the PCA's, since a rotation spans the same subspace | T² on the full score covariance (Mahalanobis); Q of the projection on the span of the loadings |
| Explained variance | eigenvalue shares | variance of each rotated score over the total (largest first; a model made by `RotatedPCA.fromPCA` or saved by an earlier version keeps its own order); the cumulative sum is the PCA's | adjusted variance: what each component adds to the projection on the earlier loadings (Shen & Huang 2008); sparse loadings are not orthogonal, so plain score variances would count shared variance twice |

Every number is the class's own: `XScores`, `XLoadings`,
`ExplainedVarianceRatio`, `HotellingT2` and `QResiduals` of the fitted
`RotatedPCA` or `SparsePCA` (all views are defined for both). The settings
under **Method** are the class options: for rotated PCA **Rotation**
(varimax, quartimax, equamax, parsimax, or `gamma` for an orthomax weight
**Gamma**, Kaiser 1958; Gamma can be edited only with that rotation) and
**Normalize** (Kaiser normalisation of the loading rows); for sparse PCA
**L1Bound**, from 1 (one variable per component) to √p (no sparsity),
starting at √p/2 (Witten, Tibshirani & Hastie 2009). Here p is the number
of variables the model is fitted on: after the recipe when it is on (a
range or index selector narrows it). A bound that no longer fits, because
the recipe was switched on or a Restore was opened on narrower data, is
used as √p and the status bar says so. In code, `setOption(app, "Rotation", "quartimax")`,
`setOption(app, "Normalize", true)` and `setOption(app, "L1Bound", 4)`.

**Colour by** cohort, a response or a column of the sample table: classes
take tab10 colours named in the legend, numbers a viridis scale with a
horizontal colour bar above the two scatter views (so it takes no width from
them or from the loadings); the marker always shows the cohort (calibration circles, test squares,
validation triangles). **Click** a sample in any view to select it in every
view (its name appears beside it and in the status bar with its T², Q and
y); Shift+click adds or removes one, Shift+drag adds a box, a click on empty
space or Esc clears, ↑ ↓ step through the samples. **Copy IDs**
(`copySelection(app)`) puts the SampleIDs on the clipboard as a string array.
Selecting never excludes anything: leave samples out in the
[Data](#data) window, which records why. In code, `ColorBy=` and
`colorBy(app, name)` take the name of a sample-table column (for example
`ColorBy="Origin"`), a response (`"y"` is the first) or `"cohort"`.

PCA, RotatedPCA and SparsePCA centre on the calibration mean, and UMAP and t-SNE centre too
(`Standardize=false`), so there is no separate centring step; the map
subtitle reads, for example, *PC1 vs PC2 · mean-centred · fitted on 40
calibration · 20 projected · after SNV → SavGol*. The map and the influence
plot sit side by side (about 250 px each in a 1024 px window), so no line
of their info is longer than 36 characters: it breaks at its " · "
separators, inside a part at " → " and at spaces, into up to three lines,
the same at every window size. Text that needs more ends in "…" (in
practice a long recipe, which **Apply the recipe** shows whole, in its
label and tooltip); their y axes write values in
full (no ×10⁻³ above the axis, where it would sit on the info line).

**Leak-free.** Every model is fitted on the calibration rows only (`Role`
"calibration", or every row without a `Role`), after the rows and ranges a
`Curation=` leaves out are removed. Test and validation rows are projected:
the PCA and UMAP models transform them. t-SNE cannot place new samples, so
its map shows the calibration rows only and says so in its subtitle. A
`Recipe=` (an unfitted `Pipeline` of preprocessing steps, for example from
the Preprocessing window) is fitted on the calibration rows inside each
model's `Pipeline`; **Apply the recipe** switches it off and on.

**Speed.** The PCA (or rotated or sparse PCA) is refitted on every change
of its components, its settings or the recipe, and every fit is kept; switching components, colours or views redraws only what changed.
UMAP and t-SNE run only when you press **Compute** (R, `compute(app)`), with
the time in the status bar; every map is kept, keyed by its method, settings
and recipe, so switching back, undo and redo are instant. No sample is ever
left out of a view.

`result(app)` returns `PCA` (the unfitted PCA, RotatedPCA or SparsePCA,
or `Pipeline` with the recipe; `[]` with `Model=`), `Fitted` (it fitted
on the calibration rows, or the model given), `T2` and `Q` (fitted
`HotellingT2` and `QResiduals` at the window's confidence), `Map` (the
fitted UMAP or TSNE, `[]` for latent scores), `Samples` (a table of `Row`, `SampleID` and `Occurrence`, the
scan of that SampleID counted over the data as given, before `Curation=`,
as `patworks.Curation` counts it, so replicate scans are named apart and a
key names the same scan in every window) and `Restore`;
`generateCode(app)` writes the same with the public API
(and, commented out, the `patworks.plot` calls that draw the views as
figures). `patworks.app.Explore.maps()` lists the maps and the settings the
window edits.

```matlab
d = patworks.datasets.load("beer");
app = patworks.app.Explore(d, NumComponents=3, Visible="off");
showComponents(app, [1 3]);
selectSamples(app, [5 41]);
r = result(app);
t2 = fit(patworks.outliers.HotellingT2(r.Fitted), d.role("calibration"));
isequal(r.T2, t2)                   % true: the window calls the same API
disp(r.Samples)
close(app)

% A PCA fitted before, shown as it is, with 99 % limits and the
% contributions of a test sample
pca = fit(patworks.decomposition.PCA(NumComponents=4), d.role("calibration"));
app = patworks.app.Explore(d, Model=pca, Confidence=0.99, Visible="off");
selectSamples(app, 45);
showLower(app, "qcontrib");
r = result(app);
isequal(r.Fitted, pca)              % true: nothing refitted
r.Q.CriticalValue                   % the 99 % Jackson-Mudholkar limit
close(app)
```
## Classification

`patworks.app.Classification(d)` chooses a classifier and the value of its
main tuning parameter by cross-validation, for a `SpectralData` with a class
column (`d.classLabels()`: `Samples.Class`, or the column named by
`ClassColumn`) or a matrix `X` with its classes
(`patworks.app.Classification(X, labels)`). It is fitted on the calibration
rows; rows with another `Role` (or `Test=` and `TestLabels=` with a matrix)
are predicted by the calibration model only. `Recipe=` takes an unfitted
preprocessing `Pipeline` (from the Preprocessing window), refitted in every
training fold; `Splits=` a `makeSplits` design. Without one the folds are the
[shared design](#default-cross-validation), venetian blinds within each class
(`makeSplits(numel(y), Method="venetian", NumFolds=5, Labels=y)`, fewer folds
when a class has fewer than five samples; `Groups=cal.SampleID` added for
replicate scans), and the code says so.

```matlab
d = patworks.datasets.load("iris");
app = patworks.app.Classification(d, Estimator="SIMCA", Visible="off");
runCrossValidation(app);
r = result(app);          % Model, Fitted, CV, Curve, Report, TestPredicted, TestReport, Response, Splits, CVOptions, Restore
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
  yet run, with progress in the status bar and Cancel (Esc); each value is kept,
  so choosing another value, undo and redo are instant. The curve shows the
  CV error, 1 − balanced accuracy (or 1 − accuracy, **CV error**,
  `setErrorMetric(app, "accuracy")`), with the range over the folds and the
  error of the fit to all calibration rows. The lowest CV error (the first
  of ties: the fewest components) is marked, as `plsdaPathSearch` chooses;
  nothing is applied until you press **Use** or pick a value.
- **2-D tuning** works as in the [Model window](#model): SVM-DA with the
  rbf kernel tunes `KernelScale` beside the box constraint C
  (`setTuning2D(app, true)`, **2-D: also tune KernelScale**). The heatmap
  shows the CV error of the metric chosen under **CV error** for every
  pair; a click on a cell chooses it, and the confusion matrix, the report
  and the model plot follow the chosen pair. The lowest CV error is the
  first of ties in the curve's order (the first value varying fastest,
  then the second).
- **Confusion matrix and report.** The confusion matrix of the
  cross-validated predictions (before a run: of the fit, and its title says
  so), or of the test rows (**Confusion of**, `showReport(app, "test")`),
  with the per-class figures of merit of
  `patworks.metrics.classificationReport` under it: support, sensitivity,
  specificity, precision, F1, MCC (the class against all others) and how
  many were assigned to no class. The title adds the overall accuracy,
  balanced accuracy, macro F1 and Matthews correlation coefficient (MCC;
  "–" when it is undefined because every sample was assigned to one class).
  Click a cell to list its samples. When the splits do not test every row exactly
  once (repeated or partial), the matrix counts held-out predictions, so a sample
  can count several times. A cell reads "<1 %" or ">99 %" when its share only
  rounds to 0 or 100 %.
- **SIMCA** accepts or rejects every sample for every class model, so a
  sample may be accepted by several classes or by none; the window never
  forces it into one. The report judges each class model on its own (its
  sensitivity: own members accepted; its specificity: all other samples
  rejected) from the memberships the folds' models give the held-out rows
  (`crossValidate(..., ReturnModels=true)` and `diagnostics(...).Membership`,
  written in the code), and the confusion counts acceptances (a row can
  count in several columns) with a **Not assigned** column. Its heading
  gives the **mean class-model sensitivity** (each class model's acceptance
  of its own members, averaged), not the balanced accuracy of the curve:
  the curve scores SIMCA's strict label, where a row accepted by several
  classes counts as wrong, so the two differ when class models overlap.
- **The model plot** depends on the classifier: SIMCA the Coomans plot of
  two classes (`patworks.plot.classScores`: reduced distances with the class
  limits at 1); PLS-DA the scores of the first two components; SVM-DA the
  votes and k-NN the vote shares of two classes (**Classes … vs …**,
  `setClassPair(app, a, b)`). Points are coloured by true class and drawn
  with their cohort's marker (test rows squares). The plot shows the calibration
  model on every row: calibration rows there are fitted, not
  cross-validated. Click a point to name the sample, its true class and its
  predicted class, or the classes that accept it (`highlightSample(app, k)`).
- **Use classifier** hands back `result(app)`; **Copy as code** gives the
  script (data, splits, `makeModel`, the curve loop, `model`, `fitted`,
  `cv`, `report`, `testPredicted`, `testReport`) that reproduces it exactly
  (`isequal`).

## Workflow state

`patworks.app.WorkflowState(d)` holds the decisions of a whole workflow
without any window: the untouched original and its `Curation` (`Data` is
always `apply(Curation, Original)`), the splits and the `makeSplits` options
that make them, the preprocessing recipe, the variable selection (kept apart
from the recipe), the task and the model with its fit and CV. It fits
nothing: `accept(ws, "Model", result(app))` and the other `accept` calls
store what a window handed back (the `Restore` of the result that set a
stage is kept in `ws.Restores`, to reopen the window as it was, and never
compared), and `setRecipe`, `setSplits`, `setSelection`, `setModel` do the
same for your own objects (and empty that stage's `Restore`, so the window
does not bring back the result they replaced). A Data result must be
`apply(Curation, ws.Original)`. While its inputs are current, a result made
on other inputs is refused: a VariableSelection or model result whose
`Splits` are not `ws.Splits` (`patworks:app:CVSplits`), a selection whose
`Recipe` is not `ws.Recipe` with its step, or a model that does not start
with `modelRecipe(ws)` (`patworks:app:OtherRecipe`), and a classifier fitted
on another class column than that of `ws.Original` (`patworks:app:Response`).
A model's CV must have scored the rows of `ws.Splits`: its training,
validation and gap rows (`CV.Splits`, `TrainIndices`, `TestIndices`,
`PooledSampleIndices`) are compared fold by fold, in order
(`patworks:app:CVSplits`; a CV that keeps none of its validation rows,
`patworks:app:CVUnverified`), and its `PooledTruth` must be `responses(ws)`
(`patworks:app:CVResponse`). Its sample weights must be those of
`CVOptions` (`patworks:app:CVOptions`); with `CVOptions=[]` they are read
from `PooledWeights` in calibration-row order (a row never validated is
written with weight 0: it enters no score). A new `Fitted` is checked by
fitting the model once more on the calibration rows and `responses(ws)`:
it must predict them alike (`patworks:app:FittedModel`). `setSplits` checks
the splits as `crossValidate` does (no overlap of training, validation and
gap rows, no repeated row, rows from 1) before anything changes
(`patworks:app:Splits`) and keeps a logical mask as its row numbers. A
regression `Response` that is not a column of `Y` is an error where y is
first read (`responses`, `setModel`, the script: `patworks:app:Response`,
or `patworks:app:NoResponse` without `Y`); the stages without y work.
A refused call leaves the state as it was.
A VariableSelection result with `Decision` "none" (nothing accepted or
dismissed) sets no stage; dismissing the proposal records "none".
`useDefaultSplits(ws)` sets the [default design](#default-cross-validation)
of the windows. `patworks.app.WorkflowState.fromFile(file, ...)` starts a
workflow on a file read by `patworks.io` (`readTable` or `importSpectra`;
`ws.Source` records the call) and its script begins by reading the file
again. A model accepted from the Model or Classification window keeps the
CV curve the window showed in `ws.ModelCurve` (for the Workbench Summary;
not in the script). When you open Validation for a model accepted after
its test rows were shown (`ws.TestSeenAt`), name the cohort that was seen in
`TestSeen=` (`TestSeen="Test"`, or `true` for the test rows), so that only
those rows are marked as seen.

Every stage has a stamp. A stage is **stale** when one of its inputs changed
after it was set (`isStale(ws, "model")`, `staleStages(ws)`): excluding a
scan makes the splits stale but not the recipe, cutting an axis range the
recipe but not the splits, another response or task the selection and the
model, and everything after a stale stage is stale.
Nothing is recomputed; set the stage again. With several windows open at
once, take `t = inputStamps(ws, "model")` when a window opens and pass
`InputStamps=t` when its result is accepted: if an input changed in the
meantime, the stage is stale at once. A stamp is never handed out twice in
a MATLAB session (they only increase, start from the clock and stay above
those of a loaded state), so going back to an older state, as the
Workbench's undo does, and changing a stage after it gives that stage a
stamp no window took before: a window opened on the undone branch hands
back a stale result.

`generateCode(ws)` is one script with fixed names (`curated`, `cal`, `y`,
`pca`, `pcaFitted`, `t2`, `q`, `exploreSamples`, `splits`, `recipe`,
`selector`, `model`, `fitted`, `cv`) that makes every current stage from
Data to the model again, each `isequal` to its property of `ws` (an
Explore map from UMAP or t-SNE is not written), seeds and the
`crossValidate` options written out; stale stages are comments. The
Diagnostics and Validation stages are recorded in `ws` but not rebuilt:
the script notes them as comments (their windows' **Copy as code** makes
their tables). Stamps, `Restores` and `TestSeenAt` are bookkeeping of the
state, not part of what the script makes. The model
is `Pipeline([recipe.Steps, {selector}, {...}])`, so the recipe the model
windows got is `Pipeline([recipe.Steps, {selector}])`
(`modelRecipe(ws)`). `save(ws, file)` and `patworks.app.WorkflowState.load(file)` keep
it in a MAT file.

```matlab
d = patworks.datasets.load("beer");
ws = patworks.app.WorkflowState(d);
ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air"));
ws = useDefaultSplits(ws);
ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
model = patworks.Pipeline([ws.Recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
staleStages(setCuration(ws, patworks.Curation()))   % "splits" and "model"
code = generateCode(ws);
```

### Exporting a study

`exportStudy(ws, folder)` (for a Workbench, `exportStudy(wb.Workflow,
folder)`) makes the whole workflow portable and auditable: it writes a new
folder with the script `study.m` (a header that reads the data, then
`generateCode(ws)`), `manifest.json`, the original data
(`data/original.mat`), a record of every row and axis value
(`data/rows.csv`, `data/axis.csv`), the values of the current stages
(`study.mat`: curation, splits, recipe, selection, model, fitted model, CV)
and the CV predictions, fold scores and Diagnostics and Validation tables as
CSV (`tables/`). The manifest records the MATLAB and PATworks versions, the
time, SHA-256 fingerprints of the spectra, axis, responses, SampleIDs and
roles (also row by row), axis name and units, the curation with its
reasons, the status of every stage, the split memberships (training,
validation and gap rows of every fold, in order), the seeds, the resolved
`crossValidate` options with their sample weights, the code of recipe,
selection and model, the CV score, the predictions of a few calibration
rows as the reference (`ReferenceRows=`, default 5) and the SHA-256 of every
file. A stale stage is marked stale, written as comments and neither
exported nor replayed as if it were current; what is deliberately left out
(figures, window layouts, the stale values, an Explore map) is listed under
`Omitted`.

`CopyData=false` keeps sensitive data where it is: only its fingerprints go
into the bundle, with the location and SHA-256 of the input files named in
`Sources=` (derived values such as the fitted model and the CV predictions
are still in it). A folder that already holds anything is refused
(`patworks:app:StudyExists`), and the bundle is written into a temporary
folder and renamed, manifest last, so a failed export leaves nothing.

`patworks.app.replayStudy(folder)` runs the study again in a fresh session,
also after the folder was moved, and checks it step by step against the
manifest: the data (`patworks:app:StudySourceRows` names the rows whose
spectra differ, `patworks:app:StudyAxis` the axis value,
`patworks:app:StudySamples` the IDs or roles, `patworks:app:StudyResponse`
the responses), the script (`patworks:app:StudyScript`), the splits it makes
(`patworks:app:StudySplits` names the fold and rows), the reference
predictions of the replayed and the stored fitted model
(`patworks:app:StudyPrediction`), the CV score and fold scores
(`patworks:app:StudyScore`) and every other file
(`patworks:app:StudyFileChanged`), each within a relative 1e-8. Every
message says how to recover; the replay never writes into the folder. Replaying runs the bundled `study.m` like any MATLAB script, and the
fingerprints detect accidental changes, not deliberate ones (whoever edits
the script can also edit the manifest): replay only studies from a source
you trust. A
study exported with `CopyData=false` needs `Data=`
(`patworks:app:StudyNeedsData`); a recorded source file that has changed
gives the warning `patworks:app:StudySourceChanged`. The result holds the
script's variables, the replayed predictions and score and a `Checks` table.

<!-- not run -->
```matlab
folder = exportStudy(ws, fullfile(pwd, "beer-study"));     % refuses an existing study
r = patworks.app.replayStudy(folder);                      % in a fresh session, or after a move
disp(r.Checks)                                             % data, script, splits, prediction, score, files
sensitive = exportStudy(ws, fullfile(pwd, "beer-study-ref"), CopyData=false, ...
    Sources=fullfile(pwd, "beer.mat"));                    % fingerprints only
r = patworks.app.replayStudy(sensitive, Data=d);
```

## Validation

`patworks.app.Validation(fitted, d)` reports on a model you have already
fitted, a regression model or a classifier (for example `result(...).Fitted`
of the Model or Classification window), and the `SpectralData` it belongs
to. It fits nothing: every number comes from
`predict(fitted, ...)` and `patworks.metrics` or `patworks.validation`, and it
has no tuning control and cannot exclude a row. The rows with `Role`
"calibration" are the rows the model was fitted on; every other role (test,
validation, ...) is a cohort of its own. `Cohort=` (`setCohort(app, name)`)
picks the cohort the comparison and the method performance use: by default
the test rows. A matrix `X` and `y` with `Test=` and `TestY=` work too.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = patworks.Pipeline({patworks.regression.PLS(NumComponents=4)});
fitted = fit(model, cal);
splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
cv = patworks.modelSelection.crossValidate(model, cal, cal.Y(:, 1), Splits=splits, Scoring="rmse", NJobs=1);
app = patworks.app.Validation(fitted, d, CV=cv, ErrorLimit=1, NumSimulations=0, Visible="off");
r = result(app);            % Statistics, Predictions, TestPredicted, Comparison, Assessment, Reports
disp(r.Statistics)          % calibration fit, CV and test rows
showView(app, "methodPerformance");   % point estimates (NumSimulations=0): assessed at once
writeReport(app, "methodPerformance", fullfile(tempname, "performance"));
code = generateCode(app);   % statistics, predictions, testPredicted, assessment, reports
close(app)
```

- **Prediction** (1) shows predicted against reference per cohort with the
  1:1 line (the calibration rows with their cross-validated predictions when
  `CV=` is given, else the fit, and the legend says which) and the residuals
  against the reference value or the row. Under the plots is the statistics
  table of `patworks.metrics.regressionStatistics`: one row for the
  calibration fit (RMSEC), the cross-validation (RMSECV, from the held-out
  predictions of `CV=`) and each other cohort (RMSEP), with N, bias, SEP, R²,
  slope, intercept and Syx. Click a point to name the sample and ring it in
  every plot; ↑ ↓ move the mark, Esc clears it. **Residuals vs** is in the
  sidebar with this view only (**Reset view** also with Compare).
- **Compare** (2) pairs this model with `Baseline=` (another fitted model)
  on the cohort's rows with `patworks.metrics.pairedModelComparison`: the
  absolute error of the baseline against this model with the equal-error
  line (below it this model is closer) and the RMSE, MAE and bias of both
  with their differences.
- **Hold this model** (H, `holdModel(app)`) makes the model the window
  validates the baseline, in place of `Baseline=`; **Release**
  (`releaseModel(app)`) drops it. Both are changes you can undo, and
  nothing is computed until Compare is shown. The held model is part of
  the window's state, so `result(app).Restore` carries it: open the window
  on another model of the same data with that Restore and Compare pairs
  the two on the same cohort rows (for a classifier, the held model's CV
  with `CV=` as well, McNemar's test on the same folds). The held model
  must come from a window on the same rows, references, response and
  cohorts, and be the same kind of model; otherwise the window refuses to
  open (`patworks:app:HeldData`, `patworks:app:HeldModel`) and says why. A
  regression comparison uses no CV, so `CV=` may be any. A classifier's
  held CV on other splits than `CV=` does not stop the window either: the
  cohort rows are still compared with McNemar's test, and only the test of
  the two cross-validations is refused, with its reason in the note and in
  `Comparison.CVMessage`. The generated code reads the held model as an
  input, as it reads `fitted`: under the name it had where it was held, or
  `heldModel` when the script already reads that name, or `HeldName=`. A
  classifier's held CV is read as `heldCV` (or `HeldCVName=`) unless it is
  `CV=` itself (this model held in this window). Nothing is refitted: the window fits nothing, and a
  refit would not be the model you held. The plot title and the tables say
  *held model* instead of *baseline*.

  ```matlab
  first = patworks.app.Validation(fitted, d, NumSimulations=0, Visible="off");
  holdModel(first);                               % H: the PLS(4) model is the baseline
  pls6 = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=6)}), cal);
  second = patworks.app.Validation(pls6, d, NumSimulations=0, Restore=result(first).Restore, Visible="off");
  showView(second, "compare");                    % PLS(4) against PLS(6) on the same test rows
  code = generateCode(second);                    % reads pls6, and the held model as fitted
  close(first); close(second)
  ```
- **Method performance** (3) assesses the cohort's predictions as a method
  performance study with `patworks.validation.assessMethodPerformance`:
  `Result` is the prediction, `Reference` the reference value and
  `ReportID` the SampleID (replicate scans of one sample are averaged into
  one reported result); `StudyColumns=struct('Day', "Day", ...)` adds
  Samples columns as precision factors (Preparation, Day, Analyst,
  Instrument, Lab), `Condition` or `Level`. Its settings (scope, scans per
  result, independent unit, confidence, coverage, simulations) are in the
  sidebar while this view is shown (built when first shown; an option set
  from code before shows its value) and its criteria (bias, error, precision and linearity limits,
  slope and intercept ranges; blank for none) in the table under the plots;
  each edit is a change you can undo (`setStudyOption(app, name, value)`).
  With `NumSimulations=0` (point estimates) the view assesses when shown
  and with each edit. The simulated precision intervals (`NumSimulations`,
  200 by default, as `assessMethodPerformance` has it) run only when you
  press **Assess** (A, `assess(app)`): the window shows it is busy until
  they finish, and an edit never starts them. **Stop** in the status bar,
  Esc or Ctrl+. (`cancelRun(app)`) interrupt them between bootstrap draws
  (`InterruptFcn=` of `assessMethodPerformance`): nothing of a stopped
  assessment is kept, the status bar says *Stopped*, and Assess runs it
  again from the start. While it runs, a change (an edit, undo, hold) is
  refused. The precision plot shows the SD of four scopes: *Scan*,
  *Repeat.* (repeatability), *Interm.* (intermediate precision) and
  *Reprod.* (reproducibility); *N/E* marks a scope without
  enough evidence. Every assessment is kept, so
  going back (undo) to settings that were assessed is instant; `result` and
  the code hold the assessment of the settings shown once it was made
  (`[]` before). For PATworks models, use this view;
  `patworks.validation.methodPerformanceApp` remains supported for study
  tables from any method.
- **Reports** are written only when you ask: **CV report**
  (`writeValidationReport` of `CV=`), **Model report** (`writeModelReport`
  with the cohort as test set; for a PLS with one response, so the button is
  off with a tooltip for other models), **Comparison report**
  (`writePairedModelReport`) and **Method report**
  (`writeMethodPerformanceReport`). A button asks for a parent folder and
  writes into a new folder in it; `writeReport(app, kind, folder)` writes
  into a new or empty `folder`, and a folder with files in it is never
  overwritten. A report that is off says why in its tooltip, and a line
  under the buttons names what turns each one on (*Reports off · CV: open
  with CV= · Comparison: Baseline= or Hold (H)*). `result(app).Reports` lists them with what each was written
  from: Kind, Folder, Cohort and Settings (the `assessMethodPerformance`
  options of a method report). The generated code writes the same reports
  under `outputRoot`, defined at the top of the script (point it at a new
  folder to write them again), each computed from its own cohort and
  settings under names of its own (`report1Study`, `report1Assessment`,
  `report2Comparison`, ...): a cohort or setting changed after a report was
  written changes neither that report nor the script that writes it.
- **Seen test rows.** When rows of a cohort were looked at before the
  model was chosen, name that cohort: `TestSeen="Test"` (or several,
  `TestSeen=["Test" "Validation"]`; `true` means the default cohort, the
  test rows). Their rows of the statistics table are marked (*Test · seen*,
  in coral), and the window and the generated code say that their
  statistics are not an independent estimate, whichever cohort is
  selected; cohorts not named are not marked. Nothing is blocked.
- **Scan names.** Given the curated data, pass the curation that made it as
  `Curation=` (as for Model and Classification): the sample labels then
  count replicate scans over the original data ("S1 · row 1 · scan 2"), as
  `patworks.Curation` does. It only names the scans; the result and the
  code are the same.
- **Opening** predicts every row and computes the statistics, nothing
  more: the baseline is predicted and compared when the Compare view is
  first shown, and the method performance is assessed in its own view.
- **Use results** hands back `result(app)`; **Copy as code** gives the
  script that reproduces every field but `Restore` exactly (`isequal`).

**Classifiers.** For a fitted classifier (PLS-DA, SIMCA, SVM-DA, k-NN, or
a `Pipeline` ending in one) the class column of the data (`d.classLabels()`)
is the reference, and the views are for classes:

- **Prediction** draws the class-score plot the Classification window draws
  for that kind of model (LV scores of PLS-DA, the Coomans plot of SIMCA
  with the class limits, the votes or vote shares of SVM-DA and k-NN; the
  two classes from the drop-downs, `setClassPair(app, a, b)`), coloured by
  true class with each cohort's marker, and the confusion matrix and
  per-class report (`patworks.metrics.classificationReport`: support,
  sensitivity, specificity, precision, F1, MCC, no class) of the cohort
  chosen (**Confusion of**, `showReport(app, "Test")`). `Statistics` has one
  row per cohort: the calibration fit, the CV (the pooled held-out
  predictions of `CV=`), test and validation rows with a known class, with
  N, accuracy, balanced accuracy, macro F1, MCC (Matthews correlation: 1
  perfect, 0 chance; "–" where it is undefined, i.e. all assignments in one
  class, and for SIMCA's membership) and the rows given no class;
  `result(app).ClassReports` holds each row's full report (the MCC
  included; `result(app).Statistics` keeps its columns). SIMCA is judged
  per class model, from its membership (`diagnostics(...).Membership`), as
  in the Classification window; its CV row comes from the pooled strict
  labels.
- **Compare** shows the baseline's and this model's confusion matrices on
  the same cohort rows, side by side, with the accuracy, balanced accuracy,
  macro F1 and MCC of both, and tests them with McNemar's paired test
  (`patworks.metrics.pairedClassifierComparison`, run when the view is
  computed, as the comparison is): b (rows only the baseline classifies
  correctly) and c (only this model), the exact two-sided p-value and the
  mid-p (Fagerland et al. 2013), and the accuracy, balanced accuracy and MCC
  of both with their differences. When replicate scans share a SampleID the
  specimen is the unit (majority vote per specimen; the note says *unit:
  specimen*). With `BaselineCV=` (the baseline's `crossValidate` result on
  the same splits as `CV=`) the two cross-validations are tested as well; a
  repeated cross-validation, in which a row is held out more than once, is
  refused (its predictions are not independent) and the note says why. The
  cross-validations are tested even when no cohort row can be compared
  (calibration-only data, or a cohort with no known class): the note then
  says why the cohort was not compared, and `Baseline` and `Candidate` are
  `[]`.
  `Comparison` holds the two reports, `Test` ("McNemar", or "none" when the
  test was refused), `Paired` (the full `pairedClassifierComparison`
  result), `Message` (why it was refused) and `CVPaired`, `CVMessage` for
  the cross-validations; the generated code makes the same calls.
- **Method performance** is for continuous results and is off. Of the
  reports, the CV report takes a classifier; the model, comparison and
  method reports are off, with a tooltip that says why.

**Known limitations.** A model is held for a comparison with another
model in a second window opened with the first window's Restore; the
window does not swap its model in place. The Workbench clears the
Validation stage when the model changes, so it does not carry a held
model to the next model's window.

**Moving from `methodPerformanceApp` to Validation.** For PATworks models,
use `patworks.app.Validation`: the study table you would pass
`patworks.validation.methodPerformanceApp` is what its Method performance
view builds from a fitted model and its test rows. `methodPerformanceApp`
remains supported for study tables (or files) from any method, which
Validation does not take. The same steps side by side:

| `methodPerformanceApp` | `patworks.app.Validation` |
| --- | --- |
| `methodPerformanceApp(study, Units=u, BiasLimit=b)` | `Validation(fitted, d, Units=u, BiasLimit=b, StudyColumns=...)`, then `showView(app, "methodPerformance")` |
| Scope, scans per result, Apply | the settings in the sidebar, `setStudyOption(app, "Scope", "intermediate")` (applied at once, undoable) |
| Study settings tab | the criteria table, `setStudyOption(app, "ErrorLimit", 1)` |
| Evidence tab | the table under the plots, `showEvidence(app, "Levels")` |
| Export report | **Method report**, `writeReport(app, "methodPerformance", folder)` |
| `app.Figure.UserData.Assessment` | `result(app).Assessment` |

## Diagnostics

<!-- not run -->
```matlab
d = patworks.datasets.load("beer");
m = patworks.app.Model.pick(d);                 % choose a model
r = patworks.app.Diagnostics.pick(m.Fitted, d); % look inside it, flag samples
r.Flags                                         % Row, SampleID, Occurrence, Cohort, Reason
```

`patworks.app.Diagnostics(fitted, d)` opens one fitted model (a `Pipeline` or
an estimator, for example `result(...).Fitted` of the Model or
Classification window) with the `SpectralData` it was fitted on: its
calibration rows (`Role` "calibration", or every row without a `Role`), and
the other rows projected. With no input it opens the bundled beer data with
a PLS model of 4 components. Explore is the unsupervised look *before*
modelling (PCA); Diagnostics is *one supervised model*, so its latent space
is labelled with the model (*PLS · 4 LV T²*, *PCR · 5 PC T²*), never as a
PCA.

The two upper tiles each keep their legend inside their own plot, where
the points leave room, with short entries (*95 % limits*, and dotted
*T² 95 % (new rows)* when there are new rows); the values of
the limits are in the line under the tile title (*T² 8.82 calibration,
11.7 new rows · Q 0.235 (95 %)*; the new rows' limit is the prediction
limit). What does not fit under a tile title is in the tooltip of its
drop-down. The sample text in the sidebar wraps over five lines (its
tooltip has all of it), and the sidebar scrolls when the window is too
short for it.

The sidebar shows the settings of what is shown, nothing more: the score
components with the *Scores* map, the free scatter's x, y and colour with
that map, **Against** with the residuals (or class scores), the component
with the plots of one component (inner relation, loadings, X weights and
rotations) and **Inner y scores** with the inner relation. The settings of
the explanations are hidden until you press **Settings** next to the
Compute buttons (`showExplainSettings(app, true)`), and shown by themselves
when the lower plot turns to importance, Shapley, partial dependence or
ALE; they are built when first shown, sit two per row and, with an
explanation in the lower plot, are only those it uses (importance: groups,
Repeats, Seed, MaxEvaluations; Shapley: groups, Background, Permutations,
Seed, MaxEvaluations; partial dependence and ALE: groups, Interval,
GridPoints, Bins, MaxEvaluations). `Restore` keeps whether they are
shown. A setting changed from code while
hidden (`setExplain`, `showComponents`, ...) is shown when its row is. The
lists use short names (*Leverage vs residual*); the tooltip has the full
name, and a control that is off says why.

The window shows what the model can show, in three tiers. A view the model
does not have stays in the lists and says why in one line (`app.Available`),
nothing is hidden:

- **Any model.** Predicted against reference and residuals (against the
  reference, the row or a numeric sample column), or for a classifier the
  score of one class (**Class**, `setClass(app, "virginica")`; the
  `PredictionGateway` score: the PLS-DA margin or centroid distance, the
  k-NN vote share, the negative SIMCA reduced distance
  −√((Q/Q_lim)² + (T²/T²_lim)²)). **CV** (R, `runCrossValidation(app)`) cross-validates the
  unfitted model on the calibration rows: `Model=`, or `Recipe=` plus an
  unfitted estimator with every setting of the fitted one (when a setting in
  `Recipe=` differs from the fitted step, **CV** is off and the window names the
  step and the setting; a `Recipe=` with other steps stops with
  `patworks:app:RecipeMismatch`; a fitted Pipeline with preprocessing steps needs
  `Recipe=` or `Model=` for **CV**), on `Splits=` (default: the
  [shared design](#default-cross-validation)), refitted on every response
  the model was fitted on (a PLS2 as a PLS2); its predictions can then be
  shown for a regression model (a classifier's out-of-fold labels are no
  class scores, so its CV toggle stays off and says so). **Importance** (I) runs
  `patworks.explain.permutationImportance` on the rows that are not
  calibration rows and have a reference or label (labels and accuracy for
  a classifier); without such rows it runs on the calibration rows and
  says so: `result(app).ImportanceOn` and the plot read *40 calibration
  rows (training data: optimistic)*. **Shapley**
  (S) `patworks.explain.permutationShapley` for the selected samples (or the
  first 8 rows of the table), drawn as steps over the axis with the mean
  |SHAP| of every explained row. Both group the variables into contiguous
  axis intervals named in axis units (*1100–1150 nm*): **Intervals** (24 by
  default, at most 32), or **GroupBy** "ranges" when the model has a
  `RangeSelector`. The Shapley background is at most **Background** (32,
  at most 64) calibration rows drawn with **Seed**; **Permutations**,
  **Repeats** and **MaxEvaluations** are in the form (under **Settings**). **Effects** (E,
  `computeEffects(app)`) runs `patworks.explain.partialDependence` (with
  the ICE curves) and `accumulatedLocalEffects` of one column, the middle
  column of the group **Interval** of the form, over the calibration rows
  only, with **GridPoints** and **Bins** (a classifier: the score of its
  class); `result(app)` holds them as `PartialDependence` and `ALE`.
  Nothing of this runs before you press it (the five buttons CV,
  Importance, Shapley, Effects and Reset view sit in two rows). **Stop** in
  the status bar (or Esc, Ctrl+.) stops Shapley between
  samples and importance between groups (one `permutationImportance` call
  per group; the shuffles come from the seed before any group, so the
  groups together equal the one call the code writes, and pressing I again
  resumes).
- **Latent-variable models.** For PLS, PCR, PLS-DA, RobustPLS and
  KernelPLS the sample triage of [`sampleDiagnostics`](DIAGNOSTICS.md),
  with the views each model defines
  (`patworks.diagnostics.sampleDiagnosticsSupport`): the Williams plot
  (leverage against studentized residual, |2| lines; PLS, PCR, KernelPLS),
  T² against Q with their limits (PLS, PCR, PLS-DA, and the squared robust
  distances of RobustPLS) and Cook's distance (PLS, PCR; `"conditional"`,
  or `setMethod(app, "refit")`, one deleted row at a time so that Esc stops
  it, with a table identical to `sampleDiagnostics(..., Method="refit")`).
  RobustPLS has the robust outlier map of Hubert & Vanden Branden (2003)
  instead of the Williams plot: score distance against standardized
  residual with their cutoffs, the points coloured by region (regular,
  vertical outlier, good and bad leverage point) and its T² and Q named as
  the squared score and orthogonal distances. On T² vs Q each cohort is
  held to its own T² limit (T2 / ReducedT2): when the prediction limit of
  new rows differs from the calibration limit both are drawn and named.
  Cook's distance is a statistic of the calibration rows only: new rows
  have none (NaN; they are triaged on the prediction-form |studentized
  residual| > 2), stay on the map in grey on the axis, keyed *not
  applicable*, and the info line says how many. A view a model lacks keeps its one-line reason. PLS-DA is diagnosed for
  the class indicator of the selected **Class**. For a selected sample: its
  Q and T² contributions over the axis against the calibration range (PLS,
  PLS-DA; for SIMCA those of the selected class model,
  `modelContributions(..., Class=)`), its Q and T² for 1 to A components
  (PLS, PCR, RobustPLS) and the inner relation of a component (PLS). Every
  latent model shows the scores and loadings of the fitted object.
  **Q and T² by components** (lower plot, no refit:
  `patworks.diagnostics.latentDiagnostics`) divides each value by its limit
  at that count, so the dashed line at 1 is the limit throughout. PLS and
  PCR: the limits `HotellingT2` and `QResiduals` set with a components,
  the T² limit for a new sample a(n²−1)/(n(n−a))·F⁻¹(C; a, n−a) with n the
  rows the model was fitted on, and the Jackson-Mudholkar Q limit of the
  covariance eigenvalues of the calibration residuals after a components;
  at A they are the influence plot's `T2PredictionLimit` and `QCritical`
  (a calibration row is held there to its calibration T² limit, so its
  T²/limit at A can differ from the influence plot's ReducedT2).
  RobustPLS: its robust distances have no parametric limit by count, so
  the limits are the C-percentiles of the calibration rows, and the legend
  (*95 % calibration percentile*) and the info line say so. The other
  models (PLS-DA, KernelPLS, SIMCA, models without latent variables) have
  no such plot and give the reason.
- **Scores of any component pair, with their T² ellipses.** Map
  *Scores*, **Score components** x and y in the sidebar (X and Shift+X,
  Y and Shift+Y step them; `showComponents(app, [1 3])`). The ellipses are
  the Hotelling T² limits of that 2-D pair around the mean and covariance
  (N−1 divisor) of the calibration scores of the pair,
  (t − m)'S⁻¹(t − m) = limit, the limits of `sampleDiagnostics` with
  A = 2: dashed the **calibration limit** (N−1)²/N·Beta⁻¹(C; 1, (N−3)/2)
  for the calibration rows, dotted the **prediction limit**
  2(N²−1)/(N(N−2))·F⁻¹(C; 2, N−2) for new rows (Tracy, Young & Mason
  1992), each named in the legend; with calibration rows only, only the
  first. These are the T² limits of `sampleDiagnostics` with A = 2 for
  PLS, PCR and PLS-DA. RobustPLS defines its T² robustly, so it gets one
  robust ellipse for every row: its `ScoreCenter` and `ScoreCovariance` of
  the pair with the cutoff χ²⁻¹(C; 2) (Hubert & Vanden Branden 2003).
  KernelPLS has no T², so no ellipse (the info line says why). The axis
  labels give the X variance of each component. A rank-deficient PLS is
  labelled with its stable components (*PLS · 3 LV (2 stable)*,
  `Limits.StableComponents`), and the pair, the ellipses and the variance
  view offer only those: the others have zero scores.
- **Explained variance per latent variable** (lower plot *Explained
  variance per LV*, `app.Variance`): the percentage of the calibration
  X and Y sum of squares each component removes,
  (‖E(a−1)‖² − ‖E(a)‖²)/‖E(0)‖² with E(a) = X0 − T(:,1:a)P(:,1:a)' (and
  Y0 − T(:,1:a)Q(:,1:a)'), X0 and Y0 the centred (with `Scale=true` also
  scaled) model input and responses of the calibration rows, and the
  running sums. PLS and PLS-DA: the fitted `ExplainedXVarianceRatio` and
  `ExplainedYVarianceRatio`, as PLSInspector shows them (PLS-DA: Y is the
  0/1 class indicators; a PLS2 all its responses). PCR: its
  `ExplainedVarianceRatio` for X and ‖t_a‖²‖b_a‖²/‖Y − Ȳ‖² for Y (its scores
  are orthogonal; b the `ScoreCoefficients`). Other models say why not
  (no latent variables: SVM, k-NN, LS-SVM; no such ratio: RobustPLS,
  KernelPLS; a rotated model, `RotatedPredictor`, whose ratios are the
  unrotated ones weighted by R² and are no share a rotated component
  removes: open its `BaseModel`).
- **Residual Q-Q plot** (lower plot *Residual Q-Q plot*; regression models
  with a studentized residual: PLS, PCR, KernelPLS). The studentized
  residuals e/(s√(1−h)) of the calibration rows (the `sampleDiagnostics`
  column; s² = SSE/(N−A−1)), sorted, against the standard normal quantiles
  Φ⁻¹(p_i) at the Blom plotting positions p_i = (i − 3/8)/(n + 1/4), with
  a reference line through the quartiles, (Φ⁻¹(0.25), Q1) and
  (Φ⁻¹(0.75), Q3), Q1 and Q3 the sorted residuals interpolated at p = 0.25
  and 0.75. The selected calibration rows are ringed. New rows are not
  plotted (their form is e/(s√(1+h))). A classifier has no residual, and
  a model without leverage no studentized residual: both say so.
- **The views of PLSInspector** that the window did not have before:
  - **Inner relation of every cohort** (lower plot *Inner relation*, PLS):
    t against u of the component (**Component**) for the calibration rows
    and, projected into the fitted model (nothing is fitted on them), the
    test and validation rows with a reference, each cohort in its marker;
    the line is the least-squares fit of u on t of the calibration rows
    only. **Inner y scores** (`setYScoreMode(app, "projection")`) chooses
    the `YScoreMode` of `plsInnerRelations`: "deflated" (default),
    "unit-direction", "direct-scores" or "projection", the Y scores of
    `transform(estimator, X, Y)` (PLSInspector's `getYScores`).
  - **X weights** and **X rotations** (lower plots; PLS and PLS-DA, and
    the rotations of RobustPLS): the
    `XWeights` and `XRotations` of the component over the model input; the
    scores are the centred model input (with `Scale=true` also divided by
    `XStd`) times the rotations. KernelPLS is refused: its rotations map
    kernel rows, one per calibration row, not variables.
  - **Q vs y residual** (sample map, regression models with Q): the Q of
    `sampleDiagnostics` against Reference − Predicted, with the Q limit;
    rows without a reference are left out and counted.
  - **Cook's distance by components** (lower plot, PLS and PCR): the
    selected calibration row's Cook's distance for 1 to A components
    (`regressionInfluence`, `Method="conditional"`: the fitted components
    fixed), with the 4/N screening line. A new row has none and says so.
  - **Residual distribution** (lower plot, any regression model): a
    density histogram of the fitted residuals of the calibration rows
    (`histcounts`' automatic bins), the rows with a reference that are not
    calibration rows on the same bins (extended with the same width to
    cover them, at most 3 calibration ranges beyond the calibration
    residuals: a residual further out, a wrong unit or a −999 sentinel, is
    counted in the end bin on its side, and the legend and the info line
    say how many), and the normal curve of the calibration mean and SD
    (N−1 divisor), sampled at SD/20 over ±4 SD.
  - **Model-input spectra (every row)** (lower plot): every spectrum as the
    model sees it, one legend entry per cohort (calibration solid, test
    dashed, validation dash-dot), the selected rows highlighted.
  - **Free diagnostic scatter** (sample map, the three x/y/colour lists
    under the score components; `showDiagnostic(app, "Leverage", "Q",
    "Residual")`): any two numeric columns of the table or of `d.Samples`
    (`app.DiagnosticColumns`), coloured by cohort or by a third column
    (viridis, low to high, with three keys). Rows without a value are left
    out and counted; no limits are drawn (the Reduced columns are over
    their limits: 1 is at the limit).
  - **Summary** (`summary(app)`): the model label, its steps (named with
    `StepNames=`, default the class), the variance per LV and its totals,
    the limits and `patworks.diagnostics.summarizeWorkflow` of the
    calibration rows with the other rows with a reference as its test
    rows (and the CV once run). Computed on request; not part of
    `result(app)`.

  These are views: `result(app)` and `generateCode(app)` are unchanged,
  and the `Restore` keeps the free scatter's columns and the y score mode.
- **Parameters of the fitted object**, only where they exist: coefficients
  over the axis (MLR, PCR, PLS), dual coefficients with the support
  vectors (LS-SVM, SVR; for SVM-DA in how many binary machines a row is a
  support vector), the k-NN neighbours of the selected sample, robust
  weights, tree importance and boosting loss, ARD length scales, SIMCA
  class distances with the class limits, and in the sidebar every fitted
  hyperparameter that is a single value.

**Select several.** A click selects one sample; **Shift+click** adds one
or takes a selected one out, **Shift+drag** adds the samples in a box (a
trackpad drag with Shift held), **A** and **Shift+A** add the next or
previous sample of the table, and Ctrl- or Shift-click selects several
rows of the table (`selectSamples(app, rows, add)`, `app.Selection`). The
selection is ringed in every plot, the table and the Q-Q plot; the last
sample picked is the current one (named on the plots, shown in the lower
plot and the sidebar). Esc clears it. Selecting excludes nothing.
The selection is a view: it is not in `result(app)`, but the `Restore`
keeps it (by row on the same inputs, by `SampleID` and scan on others).

**Flag.** Select a sample (click, a table row, ↑ ↓; the table lists the
most atypical first), and the reason box fills with its statistics at that
moment (*Q/Qlim 2.31; T2/T2lim 0.84; Cook's 0.41*); edit it and press
**Flag** (F, `flag(app, rows, reason)`). With several selected, **Flag**
(F) flags them all at once: the reason box is empty, so each new flag gets
its own statistics and a sample already flagged keeps its reason, unless
you type one reason for all (a reason typed before you added samples to
the selection stays in the box); **Unflag** (U, Delete) takes their flags
back. **Shapley** (S) explains every selected sample too, at most 32 rows
in all (the status bar says how many were left out). A row that is not a calibration row
gets *seen in test* added. Nothing is flagged for you; the limits are aids.
`result(app).Curation` is the `Curation=` you passed (or an empty one) with
the flagged scans excluded by `excludeRows` on the original data (each
scan named by its `SampleID` and its `Occurrence` counted over the original
rows, also when the curation removed an earlier scan): a **proposal** that this window
never applies. Hand it to the [Data](#data) window (`Curation=`), which
decides.

A model fitted on one response of data with several is diagnosed on that
response only (`sampleDiagnostics(fitted, d.response(k), ...)` in the
code), so a PLS1 on corn opens like one on beer. A model with another
number of outputs than the data has responses is refused
(`patworks:app:ResponseMismatch`): give the data with the model's
responses only (`d.response(...)`), never paired by position. The table
lists the most atypical rows first: T² and Q over their limits, Cook's
distance over 4/N, and for a row without Cook's distance (a new row) its
prediction-form |studentized residual| / 2 (RobustPLS: its |standardized
residual| over the cutoff). With a matrix `X`, class labels `Y` may be
numbers.

`result(app)` returns `Table`, `Limits`, `CV`, `Importance`, `ImportanceOn`, `Shapley` (one
result per row of `ShapleyRows`), `PartialDependence`, `ALE`, `Flags`,
`Curation` and `Restore`;
`generateCode(app)` writes the same calls (`sampleDiagnostics`, or `predict`
and the table; the groups and the background explicitly) and reproduces
them exactly (`isequaln`: Cook's distance is NaN for new rows). On 500 × 2000 spectra a PLS model opens within the
3 s budget: the table and the maps are the only work done on opening.

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
fitted = fit(patworks.regression.PLS(NumComponents=4), cal);
app = patworks.app.Diagnostics(fitted, d, Visible="off");
flag(app, 3, "check the cuvette");
r = result(app);
isequaln(r.Table, patworks.diagnostics.sampleDiagnostics(fitted, d, NJobs=1))   % true (NaN where a statistic is not defined)
close(app)
```

## Predict

<!-- not run -->
```matlab
r = patworks.app.Predict.pick(fitted, newData, Calibration=cal);   % waits until you press Use predictions
r.Predictions(r.Predictions.Flagged, ["Row" "SampleID" "Predicted" "Reason"])
```

`patworks.app.Predict(fitted, newData, Calibration=cal)` applies a fitted
regression model (a `Pipeline` or an estimator, for example
`result(...).Fitted` of the Model window) to new spectra and shows, for
every new sample, whether its prediction can be trusted. It is what comes
after Validation: the calibration is fixed, new process data arrive. It
fits nothing: the predictions come from `predict(fitted, newData)` and the
checks from `patworks.diagnostics.sampleDiagnostics`,
`patworks.monitoring.ResidualControlChart` and
`patworks.metrics.regressionStatistics`, with limits set on the
calibration rows only and applied unchanged, as
[Monitoring](MONITORING.md) recommends. `newData` is a `SpectralData` or
a matrix; `cal` the rows the model was fitted on (a `SpectralData`, or a
matrix with `CalibrationY=`). A classifier is refused
(`patworks:app:Task`): validate it in [Validation](#validation).

Each new sample is checked, and every check that fails is named in its
**Reason** (*Q 0.407 > 0.097; prediction 41.3 outside the calibration
range 4.23 to 18.8*):

- **Axis.** New spectra on other variables than the calibration (another
  number of variables, or for two `SpectralData` another axis or unit)
  are refused before anything is predicted (`patworks:app:AxisMismatch`);
  resample them first (`resample(newData, cal)`).
- **T² and Q.** Hotelling T² against the limit of a new row and the Q
  residual against its Jackson-Mudholkar limit, at **Confidence** (0.95;
  `setConfidence(app, 0.99)`), from `sampleDiagnostics` with the
  calibration rows as training rows: for the models it supports (PLS, PCR,
  RobustPLS). For another model, or without `Calibration=`, the check is
  skipped and `Limits.Skipped` says why.
- **Range.** A prediction outside the range of the calibration reference
  values (extrapolation).
- **Chart.** With `Reference=` (reference values of the new rows, NaN
  where there is none), **Monitoring rule** EWMA or CUSUM
  (`Chart="ewma"`, `setChart(app, "cusum")`) runs `ResidualControlChart`
  on the residuals in order, with target 0 and the spread of the
  calibration residuals: the out-of-fold residuals of `CV=` when given,
  else the fit residuals (narrower, so the chart alarms sooner). Its
  limits assume independent checks.

The window shows the predictions over **Order** (`Order=`: `"row"`, a
`Samples` column such as `Time`, or one number or datetime per row; by
default the `Time` column when there is one; datetimes are drawn in hours
from the first sample) with the calibration range as a band and the
flagged samples in coral; T² against Q (log axes) of the calibration and
the new rows with the limits; and the table of the new rows (row,
SampleID, order, prediction, reference and residual when given, T², Q,
flags and reason, flagged rows in coral). The residual column is headed
**Pred − ref**; the sample table of Diagnostics shows **Ref − pred**, the
opposite sign. With `Reference=` the sidebar
shows RMSEP, bias, SEP, R², RPDP (SD/RMSE) and the reference SD of the
rows with a reference. Click a point or
a table row to mark the sample in every view and read its reason in the
sidebar; **Next flagged** (F) steps through the flagged samples, ↑ ↓
through all of them, Esc clears the mark. **Use predictions** hands back
`result(app)`.

`result(app)` returns `Predictions` (the table), `Flags` (`Row`,
`SampleID` and one logical column per check: `T2`, `Q`, `Range`, `Chart`,
and `Flagged`), `Limits` (`Confidence`, `T2`, `Q`, `YRange`, `Chart`,
`Skipped`; NaN for a check that did not run), `Statistics` (the
`regressionStatistics` row of the new rows with a reference, with
`ReferenceSD` and `RPD` as SD/RMSE, `[]` without) and `Restore`. **Copy as code** writes the same calls and
reproduces every field but `Restore` exactly (`isequaln`: T² and Q are
NaN where they were not checked).

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
newData = d.role("test");
fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)}), cal);
app = patworks.app.Predict(fitted, newData, Calibration=cal, Reference=newData.Y(:, 1), Visible="off");
setChart(app, "ewma");                       % EWMA of the residuals (target 0)
r = result(app);
r.Limits                                     % T² and Q limits, calibration range, what was skipped
r.Statistics(:, ["N" "RMSE" "Bias" "SEP" "ReferenceSD" "RPD"])   % RMSEP and RPDP of the new rows
code = generateCode(app);                    % eval(code) makes predictions, flags, limits, statistics
close(app)
```

## Workbench

`patworks.app.Workbench(d)` runs a whole workflow on the `SpectralData` `d`;
`patworks.app.Workbench(Workflow=ws)` opens a `WorkflowState`, for example
one saved before (`save(wb, file)`, `load(wb, file)`, or **Save…** and
**Open…** in the sidebar). The sidebar lists the stages in order: Data,
Explore, CV scheme, Preprocessing, Variable selection, Model /
Classification, Diagnostics and Validation. Each shows its status (*not
started*, *done*, *stale* in coral, *skipped* when a later stage is set
without it), a one-line summary ("1 excluded · 1 cut", "PLS 3 LV · RMSECV
0.4137") and **Open** and **Clear** (the Model / Classification row has
**Model**, **Classify** and **Compare**). The main area has two tabs.
**Summary** (shown first; `summary(wb)` is the same as a table) starts
with one line of key figures (the model and its tuning value, RMSEC,
RMSECV, RMSEP and the flagged scans; coral when the model stage is
stale) and gives each stage's key outputs as stored in the workflow: the data (spectra and
variables kept of the original, axis range, the response, the excluded
scans with their reasons and the cut ranges, and the file it was read
from), the splits design and the rows validated per split, the recipe
steps, the variable selection, the model with its chosen tuning value
and RMSEC, RMSECV and RMSEP (from the CV curve the Model window handed
back, the CV and a current Validation stage) with RPDC, RPDCV and RPDP
(SD/RMSE), the scans Diagnostics flagged and the Validation statistics
table with the reference SD and RPD of each cohort under it. With a model it also draws
a small CV curve (the chosen value marked) and the CV predictions against
the reference (test rows from Validation as orange squares), one over the
other beside the text (so at 1280 × 800 they are in view without
scrolling), just after the window shows so the first frame stays quick. A stale stage is in
coral there too ("stale: its inputs changed, reopen it to update"; the
plots' titles say "(stale)"). **Script** is the assembled script,
read-only: `generateCode(wb)`, the script of the
[workflow state](#workflow-state). `showView(wb, "script")` and
`showView(wb, "summary")` switch the tabs. The Summary reads what is
stored and fits and predicts nothing; without a Validation stage it forms
RPDCV from the stored CV pairs (`regressionStatistics`). A workflow or
`Restore` saved before RPD was added opens as before; Validation
statistics stored without it show none.

**Starting from a file.** `patworks.app.Workbench()` with no data opens an
empty workbench: every stage waits, and **Import…** in the sidebar picks a
file (CSV, TSV, TXT, Excel, JCAMP-DX, SPC, OPUS or MRSpectra). For a tidy
table with numeric columns besides the spectra (named by their axis
values) it asks whether those are the responses (Y). `importData(wb,
file, ResponseColumns=..., AxisName=..., AxisUnits=..., Method=...)` does
the same from code, without a dialog (`ResponseColumns="auto"`: every
numeric column that is neither a spectrum nor `SampleID`). It reads the
file with `patworks.io.readTable` (when a table option is given) or
`patworks.io.importSpectra`, and starts a new workflow on it, undoably;
close the stage windows first. A window opened after the import that undo
then takes back across it cannot hand back to the workflow undo brought
back (`patworks:app:OtherWorkflow`, or `patworks:app:NoData` before any
data); its status bar says why, and redo makes it current again. The data is named after the file
(`DataName=` to choose), and the script begins with the same reader call
(`WorkflowState.Source` records it), so `eval(generateCode(wb))` reads
the file again and makes every stage isequal to the workflow, with no
variable in the workspace. `patworks.app.WorkflowState.fromFile(file,
...)` starts such a workflow without a window. A study exported from it
(`exportStudy`) still reads its own copy of the data and records the file
among its sources.

```matlab
file = fullfile(pwd, "lab-spectra.csv");         % a small tidy table: SampleID, Moisture, spectra
T = [table("s" + (1:12).', (1:12).' / 4, VariableNames=["SampleID" "Moisture"]), ...
    array2table((1:12).' / 10 + sin((1:6) / 2), VariableNames=string(1100:2:1110))];
writetable(T, file);
wb = patworks.app.Workbench(Visible="off");      % empty: Import… reads a file
importData(wb, file, ResponseColumns="Moisture", AxisUnits="nm");
disp(generateCode(wb))                           % begins with lab_spectra = patworks.io.readTable(...)
close(wb)
```

**Open** launches the stage's window on the current state: the curated data
(Data gets the original and `Curation=`), `Recipe=` and `Splits=` from the
earlier stages, and `Restore=` when that window set the stage before. When
you press the window's primary button, the result is stored in the stage,
an undoable step of the workbench (Ctrl+Z in the workbench takes a hand-off
back). Several windows can be open at once, one per stage: **Open** on a
stage whose window is open brings that window to the front. Each window
keeps the stamps of its inputs from when it opened (`inputStamps`), so a
result handed back after an upstream stage changed (Data cut a range while
Preprocessing was open) is stored and shown stale at once. The windows open
beside the sidebar, over the main area, so the stages stay in reach with a
trackpad or keyboard (↑ ↓ or 1-8 choose a stage, Enter opens it, Delete
clears it); ↑ ↓ and 1-8 also work while the read-only script has focus
(Enter and Delete there are the script's; Ctrl+C copies the selected
text). A second hand-off from the same window is accepted as
current: the splits it set for its first one count as its input. A
hand-off the workflow cannot store (for example a model made on other
splits than the splits stage) is shown in the status bar of both windows,
and the window keeps its changes as not handed back. Closing the workbench
closes its windows, and asks first when one holds changes that were not
handed back; after **Close all** it asks about the workbench's own changes
(**Use workflow and close**) as when no window holds any.

**Compare** on the Model / Classification row opens
[Compare](#compare) on the curated data and the workflow's splits (its
default design when there is no splits stage yet). The candidate you hand
back sets two stages in one undoable step: its recipe becomes the
Preprocessing stage, then its model, fit and CV the model stage, as a
Model result (`setRecipe`, then `accept(ws, "Model", r)`). The model was
made with that very recipe, so it is current; an upstream change while
Compare was open makes it stale, as for every window. Compare's `Restore`
is kept with the model stage: **Compare** reopens as it was (its CV
results kept), **Model** opens fresh, and Preprocessing reopens on the
recipe alone (`setRecipe` keeps no Restore). Compare puts each recipe
straight before the model, so it is off (its tooltip says why, and
`open(wb, "model", Window="Compare")` raises `patworks:app:NotAvailable`)
for a classification task and when the Variable selection stage holds a
selector; a decision against a selection keeps it on (and holds for the
recipe Compare sets, so neither it nor the model goes stale). Clear that
stage first to compare recipes.

**Predict new data…** (`openPredict(wb, newData)`) opens
[Predict](#predict) on the fitted regression model of the model stage,
with the calibration rows it was fitted on (`wb.Workflow.Calibration`),
its response and its CV, so the T², Q, range and chart checks use the
workflow's own calibration. `newData` is a `SpectralData` or a file name;
the button picks a file and reads it as **Import…** does
(`WorkflowState.fromFile`: `patworks.io`, the numeric table columns
besides the spectra as responses; a file of the imported file's type with
its `Method`, `AxisName` and `AxisUnits`). The axis ranges cut in the Data
stage are cut from the new data too, since the model was fitted without
them; the excluded samples are calibration rows and are not. The new
data's response of the same name as the modelled one, if it has it, is
the reference (RMSEP, bias, SEP, RPDP; `Reference=` to give one or `[]` for
none). Only when the responses have no names (the defaults `y`, `y1`, ...)
is the same column taken; another named column, a temperature say, is no
reference, and the status line says so. `Order=` is passed on.
The button is off, with the reason in its tooltip, until the model stage
holds a current regression model (`openPredict` raises
`patworks:app:NoModel`, `patworks:app:NotAvailable` when it is stale, and
`patworks:app:Task` for a classifier). Predict is not a stage: nothing it
shows is stored in the workflow or written in its script (Predict's own
**Copy as code** reproduces it, with the cut new data as
`newDataCurated`), one Predict window is open at a time, it closes when
the model it applies changes or goes stale, and closing the workbench
closes it without asking.

```matlab
d = patworks.datasets.load("beer");
ws = useDefaultSplits(patworks.app.WorkflowState(d.role("calibration"), DataName="cal"));
model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)});
ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
wb = patworks.app.Workbench(Workflow=ws, Visible="off");
app = openPredict(wb, d.role("test"));   % the test rows' references give RMSEP, bias, SEP and RPDP
r = result(app);                         % Predictions, Flags, Limits, Statistics
close(wb)                                % closes Predict too
```

The workbench decides nothing: it fits, transforms, predicts and scores
nothing, never opens the next stage by itself and never reruns a stale stage
(reopen it). When Variable selection, Model, Classification or Compare hands
back before a CV scheme was chosen, the splits that window showed and used
become the splits stage, unless the calibration rows changed while it was open:
its result is then stored stale, and the reopened window makes splits on the current rows.
**Review flags in Data** (`reviewFlags(wb, c)`) opens Data with the current
curation merged with a proposal `c`, a `patworks.Curation` of scans with
their reasons, keyed like every `Curation` by SampleID and Occurrence
counted over the original data, also after rows were removed (a scan
excluded already keeps its reason): every proposed scan is shown excluded,
and nothing changes until Data hands back, so Data stays the only place
that curates. `c` stays `wb.Proposal` until Data hands back. Without one,
`wb.Proposal` is the scans the Diagnostics stage flagged, with their
reasons, and nothing else: not the exclusions the curation already had
when Diagnostics opened, so a scan you have taken back since is never
proposed again. The status line and the button count them ("2 flagged
scan(s)", as the Diagnostics stage summary). When the Diagnostics stage is
stale (the data or the model changed after it flagged, also by applying
its flags), its flags are not offered: the button is off and
`reviewFlags(wb)` raises `patworks:app:StaleProposal`; reopen Diagnostics. A model chosen after its predictions of
the test rows were seen gets a comment in the script; nothing is blocked.
Diagnostics and Validation open on the fitted model of the Model /
Classification stage: Diagnostics on the original data with `Curation=`,
`Splits=`, `Model=` (the workflow's unfitted model, so its
cross-validation refits that model, whatever its estimator and settings)
and `Recipe=` (that model's steps before the estimator; its flags keyed
over the original data, proposed only through **Review flags in Data**),
Validation on the curated data with `CV=`, `TestSeen=` (the cohorts seen
before the model was chosen) and `Curation=` (its scan labels counted over
the original data, as in every other window) from the workflow (accepting
it records that the test rows were seen). Undoing that hand-off takes the
record back too; this loses nothing, because the Model and Classification
windows show their predictions of the same test rows, so any model handed
back after it is marked as chosen after the test rows were seen. Their
results are kept in the workflow and noted in the script as comments, not
rebuilt by it; their own **Copy as code** writes their tables.

```matlab
d = patworks.datasets.load("beer");
wb = patworks.app.Workbench(d, Visible="off");
app = open(wb, "recipe");          % Preprocessing on the current state
addStep(app, "SNV");
commit(app);                       % the recipe stage is set (undo(wb) takes it back)
overview(wb)                       % the sidebar as a table
code = generateCode(wb);           % eval(code) makes recipe again (isequal); Diagnostics and Validation are comments
close(wb)                          % closes the Preprocessing window too
```

## Checking the windows on a tablet

`examples/ipadCheck.m` is a manual check of every window with a trackpad
and keyboard, for example in MATLAB Online on an iPad. It opens Data,
Preprocessing, CV scheme, Variable selection, Model, Compare, Explore,
Classification, Diagnostics, Validation, Predict, Experiment, Response surface
and the Workbench in turn on the bundled beer data (iris for Classification, and
the built-in examples of the two windows for experiments), times the call to the first
drawn window with `tic`/`toc` against the 3 s open budget, and prints a
checklist of the keys and gestures above for that window. Work through
it, type a note if something is off and press Return for the next window.
It returns a table, one row per window (`Window`, `Data`, `OpenSeconds`,
`StartupSeconds`, `OpenedMs`, `Budget`, `WithinBudget`, `Note`), and at
the end prints it to paste back, unless the step mode is off
(`PATWORKS_DEMO_STEPS=off` or `PauseBetweenSteps=false`): then only the
checklists are printed. Every window is closed again.

<!-- not run -->
```matlab
patworks.setup
root = fileparts(fileparts(which('patworks.setup'))); addpath(fullfile(root,'examples'))
report = ipadCheck(Windows="Keys");                  % what the keyboard and trackpad send
report = ipadCheck;                                  % one window at a time
report = ipadCheck(Windows=["Diagnostics" "Model"]); % only these
```

The `addpath` line works from any folder (`examples` is not on the path
that `patworks.setup` adds).

With `PATWORKS_DEMO_STEPS=echo` (or `PauseBetweenSteps="echo"`) it prints
the checklists and the table without waiting. It is a development check
and is not part of the packaged toolbox.

## See also

- [Preprocessing](PREPROCESSING.md), [Plotting](PLOTTING.md),
  [Visual style](VISUAL_STYLE.md).

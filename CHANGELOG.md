# Changelog

All notable changes to **PATworks** are documented in this file.

## [1.4.0] - 2026-12-28

### Highlights
- **Which run next?** `patworks.doe.suggestRuns` looks at the results so far and
  says what to do now: make these runs, add results, stop, or confirm the best
  setting. It works for one or several goals and with limits, for factors,
  categories and mixtures, and it allows for shifts between days.
- **The same without code.** The Response surface window has a page Next runs. It
  suggests the runs, takes their results and adds them to the data.
- **Experiments in rounds.** Runs can be added to a plan, one sheet can hold only
  the new runs, and a run can be marked as failed, withdrawn or skipped.
- **Honest about its limits.** In our simulations a plan made for a second-order
  model was as good on simple surfaces, and one round after another was better on
  ridges and surfaces with two peaks. Advice to stop can be wrong, and the texts
  say how often it was.

### Upgrading from 1.3.0
No public function, option or property was removed or renamed, and no model gives
other numbers. Columns named `RoundNumber`, `State` or `Note` in a results file now
have a meaning of their own; rename a column that you use for something else. See
"Changed".

### Added
- `patworks.doe.suggestRuns` suggests which run to make next from the results so
  far, for one or several goals and with limits, and says in words what to do
  now: make runs, add results, stop, or confirm. It takes waiting, failed,
  withdrawn and skipped runs, shifts between days, held factors and declared
  levels into account. Advice to stop needs a `WorthwhileGain`, and it can be
  wrong, most often because of a missed second peak. A plan made for a
  second-order model is often as good; the help says when.
- In rounds of 3 or more runs `suggestRuns` keeps the last one for the largest
  gap between all runs, in case there is a second peak (`GapRun`, default true;
  one response to maximize or minimize, no limits). In simulations this made
  wrong advice to stop rarer on some kinds of surface and made no difference on
  others, for one or two runs more per experiment. The plan
  remembers the run in `History.GapRun`.
- `patworks.app.ResponseSurface`: page Next runs. It suggests the next runs for
  your goals, says in one sentence what to do now, takes their results and
  states, adds them to the data and says when stopping is reasonable. One curve
  per factor shows the best setting with the range of a new run, another plot
  the progress of the best result. Confirmation runs at that setting are
  compared with the same smooth model.
- `patworks.app.ResponseSurface`: "Add these runs to the data" on the page
  Confirm (`addConfirmation`) makes the confirmation runs part of the
  experiment. The runs count at the settings that were used and become a block
  of their own unless you say that they were made on the same day. Undo, saved
  sessions and the copied code include them; `result(app)` has the extended
  `Plan` and `Results`.
- Both experiment windows open plans with rounds of runs. They use the settings
  that were really used and no result of a run that failed, was withdrawn or
  skipped. `patworks.app.Experiment` shows runs that no family planned as "Given
  runs" and reads the sheets of several rounds one after the other.
- Guide "Which run next?" in `docs/DOE.md`: a plan or one round after another,
  the loop with run sheets, states of a run, days, limits, when to stop, and
  what is not offered. The glossary has a section on experiments in rounds.
- Lesson `experimentalOptimization` (simulated coffee) and `demoNextRuns`, both
  with a case where a classical plan serves as well. `demoExperimentWindows` has
  a step on the page Next runs.
- The skill `patworks-matlab` covers choosing the next runs.
- `patworks.doe.GaussianProcessModel`: a smooth model of an experiment without a
  stated formula, for responses with ridges, plateaus or several peaks. It
  allows for shifts between days (`Blocks`), missing results, categories and
  mixtures, and gives leave-one-out errors. `findBestSetting`, `goalRegion`,
  `confirmRuns` and `optimizeCandidates` accept it.
- `findBestSetting` and `goalRegion` have the option `Plan`: the condition that
  the plan stores then counts, together with `ConstraintFcn`.
- `patworks.doe.addRuns` adds a round of runs to a plan, or begins a plan from
  given runs. Run IDs, order and settings of the old runs stay as they are.
- `planRunSheet` and `exportPlan`: `Rounds="last"` lists the new runs only. The
  sheet of a plan with rounds has the columns `RoundNumber`, `State` and `Note`;
  its .json record has `FormatVersion` "2.1" and names the condition that new
  runs must keep. The factor columns hold the setting that was used, where the
  plan knows it.
- `joinResults` reads several files and tables together (`Conflicts` says what
  happens when they differ), takes the state of a run (failed, withdrawn,
  skipped) from the column `State`, and returns the plan with `RunStates` and
  `MadeRuns`, the settings really used, as third output.
- `patworks.doctor` finds empty files among the few core files it checks: the
  new field `DamagedFiles` names them,
  and `Status` is then "incomplete".
- CI: a push with `[gallery]` also takes pictures of every app window on
  Windows (four jobs, artifacts `app-gallery-windows-1` to `-4`).

### Changed
- `joinResults` reads the words NaN, NaT and <undefined> as empty cells in every
  column, not only in results.
- A results column named `RoundNumber`, `State` or `Note` is no longer read as a
  response by `joinResults`, and `exportPlan` does not take these names, nor
  `WholePlot`, as `ResponseNames`.
- A column `State` in a results file may hold only made, failed, withdrawn or
  skipped, or be empty, also when `ResponseNames` is given. Other text is the
  error `patworks:doe:RunState`, and results of failed, withdrawn and skipped
  runs are not used. Before, `joinResults` ignored such a column.
- In comma-separated files `joinResults` also refuses a row with too few cells
  when its `Note` ends in a digit and a whole number follows: a decimal comma
  cannot be told from a missing cell there. Put the note in quotation marks or
  add the missing commas.
- `patworks.app.ResponseSurface` refuses a sheet of confirmation runs with a
  factor cell that is no setting ("about 62"), and says which. The setting used
  counts when the runs are added to the data.
- The text of the warning `patworks:doe:SettingsDiffer`.
- The two experiment windows no longer read columns named `RoundNumber`, `State`
  or `Note` as responses, and `Experiment` does not take these names for new
  factors or responses.
- `patworks.version` warns once per session (`patworks:version:Unreadable`)
  when it cannot read its version. The value is still "unknown".

### Fixed
- `VIPSelector` and `SRSelector` accept a model whose last pipeline step is
  itself a pipeline.
- In MATLAB Online and on Linux, legend entries below the plots of
  `patworks.app.ResponseSurface` and `Classification` no longer run into each
  other after entries are added or get longer.
- MATLAB no longer stops responding when the timer of an app window is due while
  another window, a script or a legend is being drawn. We saw this on Linux, in
  about 2 of 100 cases in which one window opened while the timer of another was
  due. The timer that draws every line again after an edit now waits until no code
  runs, so a script that keeps a window open and pauses shows the density view
  until it ends, or until it calls `settle(app)`. This also ends a warning
  ("Matrix dimensions must agree") when the spectra were coloured by y in
  `patworks.app.Preprocessing`.
- `patworks.app.Workbench` draws the plots of its Summary page as part of opening,
  just after the window shows, and no longer from a timer.
- With more values than `LineBudget`, undoing the only step in
  `patworks.app.Preprocessing` no longer leaves a timer running until the window
  is closed.

## [1.3.0] - 2026-12-27

### Highlights
- **Plan an experiment, analyse it and confirm the best setting.**
  `patworks.doe` suggests a plan for your factors, shows before the first run
  how precisely it will predict and which effects it can detect, reads the
  results back, gives the analysis of variance, finds the best setting within
  your limits and compares it with new runs.
- **The same in two windows.** `patworks.app.Experiment` plans the runs and
  holds the results. `patworks.app.ResponseSurface` shows where your limits are
  met, how well the model fits, and whether new runs agree with it. Both write
  the script of what you did.
- **New types of plan:** definitive screening, Plackett-Burman and I-optimal.
  Mixtures with bounds can use the corners, edges and faces of the allowed
  region. For factors that are hard to change and for blocks, a D- or
  I-optimal plan can now choose its runs for that structure, and the analysis
  allows for it.
- **Experiments in base MATLAB.** No type of plan needs the Statistics and
  Machine Learning Toolbox any more.
- **Faster.** `RobustPLS` on 2000 channels takes 0.2 s instead of 16 s.
  `bayesianCLS`, stepwise `CLS` with a small library, `VSN` with automatic
  tolerance, `OPLEC`, `alignMeasurements(Causal=true)` and `screenPLS` with
  `BEADS` are about 4 to more than 30 times faster in the cases we timed.
- **Corrected numbers.** `OPLSFilter` with several responses, `SavGol` with
  long windows and high orders, and the order of rotated components. See
  "Upgrading from 1.2.0" and "Numbers that change".
- **`SpectralData` and labels work everywhere.** The diagnostics of a
  `Pipeline` accept them for every final model, and a `Pipeline` can be the
  last step of another one.
- **Clearer plots.** Limit lines, legends and labels keep clear of the data and
  of the frame, in plots, inspectors and windows.

### Upgrading from 1.2.0
No public function, option or property was removed or renamed. Details are in
the sections below.

**Refit or analyse again:**
- Models with `OPLSFilter` that were fitted to several responses.
- Models with a `SavGol` step of order 5 or more and a window of about 100
  points or more.
- Experiments planned with `HardToChange` or `Blocks` and analysed with
  `fitResponseSurface`. The fit took all runs as independent, and the intervals
  of a hard-to-change factor are usually far too narrow. For a plan with blocks
  pass `Blocks=plan.Blocks`. For hard-to-change factors pass `WholePlots` with
  one label per run: runs share a label only when these factors were not set
  again between them. If each of their settings was made only once, no
  analysis can give valid intervals for these factors, and the fit with
  `WholePlots` stops and says so. Add runs in which the settings are set again,
  and analyse old and new runs together.
- Response surface models saved by 1.2.0 still predict. Fit them again before
  you call `analyze`.

**Check your recipes.** This concerns data with the axis 1:p. A Range step that
was meant to run to the end was saved by the 1.2.0 Preprocessing window with
`End` = p and leaves out the last variable. Set `End` to p+1 in such a step.
Leave a step with a smaller `End` as it is.

**Keep the stored plan** of a D-optimal experiment that is under way. The same
call now returns other runs.

**Change your code:**
- `bayesianCLS` gives other draws for the same `Seed`.
- The run sheet of a plan with `HardToChange` has a new column `WholePlot`
  after `Block`. Read the sheet by column name.
- `CreatedUTC` in `report.json` has another format.
- `Generators` of a fractional factorial must use the first small letters:
  write `"a b ab"`, not `"A B AB"` or `"a c ac"`.
- `OutputFile=` of `patworks.report.calibration` and `classification` needs a
  name that ends in .html, .json, .md or .pdf. For a folder use
  `OutputFolder=`.
- Plots have other legend texts in some cases ("Batch 1" instead of "1").

**Cases that were silent now stop:** `SpectralSpaceTransform` and
`OSC(Method="fearn")` with more components than the data support, `SavGol` with
an order that double precision cannot fit (some above 22), and
`fitResponseSurface` for a narrow factor range on a plan that cannot estimate
the model.

### Added

#### Designed experiments
- **`patworks.app.Experiment`** plans an experiment in a window. Name the
  factors, type limits such as `Temperature + 10*pH <= 140`, and say what you
  want to learn: which factors matter, how the response changes, or where it is
  best. The window suggests a plan and says why. It shows where the runs are,
  how precisely the plan predicts and what size of effect it can detect, and it
  compares the plan with one you hold. Save the run sheet, then read or type
  the results in the same window. **Copy as code** gives the script.
- **`patworks.app.ResponseSurface`** analyses an experiment in a window. Set a
  goal and limits for each response. A map shows where the limits are met, and
  a table gives the best setting with the 95 % range of a new run. The page
  Model shows the terms, the analysis of variance and the residuals. The page
  Confirm compares new runs at the setting with the prediction. The window
  opens from Experiment (**Analyze results**), from a plan and its results, or
  from the settings and results of an experiment that was planned elsewhere. A
  missing result costs a run for that response only.
- **`patworks.doe.suggestDesign`** suggests the type of plan, the model and the
  number of runs for your factors and your aim (`Goal="screen"`, `"predict"` or
  `"optimize"`), and says why. It keeps what you have already decided, such as
  `NumRuns`, blocks, a hard-to-change factor or a constraint, and returns the
  options for `patworks.doe.design`. A second output says for every type of
  plan whether it suits your factors, and why not. Two-level fractions for 3 to
  11 factors need no `Generators` here.
- **Screening plans.** `Family="definitive-screening"` in `patworks.doe.design`
  finds main effects and curvature for 3 to 48 factors (50 with
  `FakeFactors=0`); six factors take 17 runs. `Family="plackett-burman"` finds
  main effects of up to 47 factors in 8, 12, ..., 48 runs. `FoldOver=true`
  doubles such a plan and clears its main effects of two-factor interactions.
  Both take continuous factors and categories with two labels, and so do
  fractional factorials now.
- **I-optimal plans.** `Family="i-optimal"` chooses the runs that predict best
  on average over the whole allowed region. `PredictionRuns` lists the settings
  that matter to you instead of the region. Take it to find a good setting;
  `"d-optimal"` estimates the coefficients best.
- **Factors that are hard to change (split-plot).** Name them in `HardToChange`
  and give `NumWholePlots`, the number of times you will set them. A D- or
  I-optimal plan then chooses its runs for that structure.
  `BlockEffects="fixed"` or `"random"` does the same for the days or lots in
  `Blocks`. The plan warns when it leaves nothing to estimate one of the
  variances from.
- **Analysis with whole plots and blocks.** `patworks.doe.fitResponseSurface`
  takes `WholePlots`, `Blocks` and `BlockEffects`, so that its standard errors
  and intervals hold for such experiments: least squares for fixed blocks, REML
  with the method of Kenward and Roger for whole plots and random blocks. The
  model holds the variance components, the block effects, and the standard
  error and degrees of freedom of every coefficient. `designSpaceMC` does not
  take models with whole plots or random blocks.
- **`model.analyze()`** gives the analysis of a fitted response surface: the
  coefficients with standard errors, p-values and VIF, the analysis of variance
  with a test for lack of fit, and R², adjusted and predicted R² and PRESS. For
  mixtures it also lists one blending coefficient per part and, for models with
  products, per pair of parts. It allows for blocks and whole plots. With fixed
  blocks, settings repeated in different blocks count as repeats. With whole
  plots or random blocks it tests the terms, but gives no lack of fit, R²,
  PRESS or VIF. Notes say what to mind in the tables.
- **`patworks.doe.designPower`** gives, before the experiment, the chance that
  a plan detects an effect of a given size, and the smallest effect it finds
  with 80 % probability, for every term of the model. It works for mixtures,
  blocks and split-plot plans too.
- **`patworks.doe.predictionError`** shows how precisely a plan will predict:
  the standard error of the predicted mean against the share of the region
  where it is not exceeded, with its average and its largest value.
- **More in `patworks.doe.diagnostics`** and `plan.Diagnostics`: the average
  and the largest prediction variance, D- and G-efficiency, the relative
  standard error of every term, and the degrees of freedom left between whole
  plots, blocks and runs.
- **`patworks.doe.aliasMatrix`** shows how interactions or squares that your
  model leaves out would shift the estimated effects. `PotentialTerms` in a
  D-optimal plan names terms that are only possible, for example
  `PotentialTerms="interactions"`. The plan keeps them out of the way of your
  model terms as far as the runs allow, and `plan.Diagnostics.PotentialTerms`
  says which of them the runs can estimate.
- **More options in `patworks.doe.design`:**
  - `MixturePoints` uses the corners, edges and faces of a mixture with bounds,
    or the simplex-centroid plan.
  - `CompositeType="inscribed"` gives the rotatable central composite inside
    the bounds. With 2 or 4 factors, add at least one center point for a
    quadratic model.
  - `HypercubeCriterion="maximin"` spreads a Latin hypercube of up to 300 runs.
  - `Model="purequadratic"` has linear terms and squares without products;
    `fitResponseSurface` and `modelMatrix` take it too.
  - `ProgressFcn` follows or stops a long search.
- **`patworks.doe.modelMatrix`** takes `CategoryCoding="effect"`, so that the
  effects of all labels of a category add up to zero. The default is unchanged.
- **From the run sheet to the results.** `patworks.doe.exportPlan` can add
  empty columns for the results to the CSV run sheet (`ResponseNames`).
  `patworks.doe.joinResults` reads the filled sheet (CSV, Excel or a table)
  back by run ID, with decimal points or commas. It refuses a number it could
  read in two ways, such as `1,234`, and names the run and column.
- **`patworks.doe.linearConstraint`** turns a written limit such as
  `"Temperature + 10*pH <= 140"` into a constraint for a plan.
- **`patworks.doe.findBestSetting`** searches the whole factor space, including
  mixtures, categories and constraints, for the setting that meets the goals
  and limits of all responses best, and rounds it to values you can set.
  **`patworks.doe.goalRegion`** maps where all limits are met and gives the
  share of the settings that do. `Require="interval"` asks that the whole range
  of a new run stays inside the limits. `optimizeCandidates` still ranks a list
  of your own.
- **`patworks.doe.confirmRuns`** compares the average of new runs at a setting
  with the range the model expects for an average of that many runs. `predict`
  of a response surface model gives this range with
  `Interval="prediction", NumNewRuns=M`, and its details now hold the standard
  error.
- **Demo, lesson and skill.** `demoExperimentWindows` takes one simulated
  experiment through both windows. The skill `patworks-matlab` has a module
  `experiments`.

#### Other additions
- **Precision by level without reference values.** With
  `PrecisionByLevel=true`, `assessMethodPerformance` also estimates precision
  for each `Level` label of rows that have no reference value. The table
  `PrecisionByLevel` has a new column `Level`.
- **`estimateDetectorNoise`** says in `Fit.LevelNoiseBiasBound` how much the
  noise of the group means can bias the gain and the read variance. It warns
  when this exceeds one standard error.
- **`save(report, target, TargetKind="folder")`** or `"file"` says what the
  target is; `"auto"` (default) decides by the name.
- **`InfluenceExplorer` works with `linkSelections`**, so a sample selected in
  another plot is marked there too. It has `getSampleMap` and `selectSamples`.
- **`ResponseUnits` of `PLSInspector`.** The prediction and residual axes show
  the unit of the response.

### Changed

#### Designed experiments
- **`patworks.doe.design` runs in base MATLAB.** Fractional factorial, central
  composite and Box-Behnken plans have the same runs, run IDs and run order as
  in 1.2.0 for the same call. The error `patworks:doe:MissingStatisticsToolbox`
  no longer exists. A fractional factorial also reports its defining relation
  and resolution in `plan.Provenance`.
- **`Generators` of a fractional factorial** must use the first letters of the
  alphabet with none skipped, one word per factor. Write `"a b ab"` instead of
  `"a c ac"` or `"A B AB"`; other words raise `patworks:doe:Generators`.
  Capital letters now stand for base factors 27 to 52.
- **`ConstraintFcn`** is also called on sampled settings, to describe the
  allowed region: tables of at most 20000 rows, fewer than 260000 rows in all.
  A slow function makes planning slower; `PredictionRuns` avoids these calls.

#### Models, reports and plots
- **`SpectralSpaceTransform` stops** with
  `patworks:adaptation:TooManyComponents` when `NumComponents` exceeds what the
  paired standards support (at most n-1 with `WithMean=true`). In 1.2.0 the
  extra components had an arbitrary direction. Use fewer components or more
  standards.
- **`OSC` with `Method="fearn"` stops** with `patworks:preprocessing:ZeroNorm`
  when you ask for more components than the spectra have orthogonal to the
  response. In 1.2.0 the extra components were rounding noise.
- **Preparation labels may be reused** in another material that was measured on
  other days or in other laboratories. `assessSpectralPrecision` raises
  `patworks:validation:NestedIdentity` only for a label that is inconsistent
  within one material, and for a `Day` under several laboratories.
- **Report targets.** `OutputFolder=` always writes a folder, also for names
  such as "beer-1.2.0" or "out.html". `OutputFile=` without .html, .json, .md
  or .pdf stops with `patworks:report:Format`. An existing target without
  `Overwrite=true` is refused before the report is computed.
- **The residual column of the windows says its sign.** It is headed "Ref −
  pred" in Diagnostics and "Pred − ref" in Predict. The axes of variable
  importance and Shapley values show their unit. The returned tables are
  unchanged.
- **The colour bar of `PreprocessingInspector`** takes its name and unit from
  `Metadata.ResponseNames` and `ResponseUnits`; without a response it says
  "Sample index".
- **Text in the plots of the windows on Windows** now has the size of the
  controls beside it. It was a third larger, so titles, info lines and axis
  names could be cut off in a small window.
- **Plainer words in the windows.** Predict says "Not checked" instead of
  "Trusted" for spectra that were not compared with a calibration. A setting
  that is refused is named with its value. Two models that differ only in the
  number of components are told apart in Validation. The name of a selected
  sample stands where it covers as few other samples, limits and rings as
  possible, and never under the legend.
- **`PLSInspector`** says "Reference − predicted" on every axis of residuals
  and "(percentile)" at the leverage limit, which is a percentile of the
  calibration set.
- **`ResidualDistributionPlot`** calls the kurtosis on its card "Excess
  kurtosis" (0 for a normal distribution). The number is unchanged.
- **Shorter texts.** The precision plot uses the names Scan, Repeat., Interm.
  and Reprod. The metrics card writes RPD without "(SD/RMSE)" and the unit
  once.
- **Many samples or folds.** `plot.cvSchemes` with more than 350 samples draws
  one lane per fold (`H.Info.SamplesPerColumn`). With ten or more folds the
  subtitle says that colours repeat. `plot.splits` asks you to zoom in when the
  columns are too narrow to see.

### Numbers that change

#### Preprocessing and models
- **`OPLSFilter` with several responses** removes only variation that is
  orthogonal to every response, as published (Trygg and Wold 2002). In 1.2.0 it
  could also remove variation correlated with the responses. Every result with
  several responses changes: refit those models. With one response nothing
  changes.
- **`SavGol` with long windows and high orders** is accurate. In 1.2.0 the
  coefficients were wrong by up to 100 % from 115 points with order 8 and from
  400 points with order 6; windows of about 100 points or more with orders
  above 4 were affected. Usual settings change by less than 1e-11 relative. An
  order that double precision cannot fit (some above 22) stops with
  `patworks:preprocessing:InvalidPolynomialOrder`.
- **Order of rotated components.** `RotatedPCA`, and `orthomax` of a fitted PCA
  or PCR, order the rotated components by the variance they explain, largest
  first. In 1.2.0 the order was in effect arbitrary, so most such fits change
  their column order once: scores, loadings, `RotationMatrix` and variance per
  component move together. Reconstruction, Q, T² and predictions do not change,
  and neither do rotated PLS and PLS-DA models. A saved model, and one made
  with `RotatedPCA.fromPCA`, keeps its order. `orthomax` of a loading matrix
  keeps the given order when the sums of squares are equal to 10 digits.
- **`bayesianCLS`** gives other draws for the same `Seed`, because the noise
  variance is drawn differently. The differences are within Monte Carlo error
  and no model needs refitting. `MAP` with "unconstrained" is unchanged.
  `NoiseSigmaMean` has less Monte Carlo error; with "simplex" or "nonnegative"
  and fewer than about 20 channels it is slightly higher, because a downward
  bias is gone.
- **`IndexShift` with `PaddingMode="mirror"`** reflects about the end variable
  at both ends, as `FractionalShift` does. Positive shifts no longer repeat the
  first value, so seeded results with a positive shift change; negative shifts
  do not. A shift as long as the spectrum no longer stops with an error.
- **`score` of a PLS** returns NaN with a warning, not 0 or 1, when only one
  sample has a positive weight.
- **Changes at rounding level.** `screenPLS` and `plsPathSearch` with the
  baseline and smoothing steps listed under Faster agree with 1.2.0 to about
  1e-12, and `Work.PreprocessingFitCalls` is lower.
  `Execution.Candidates.TaskCount` of `VSN` counts the values of
  `NumParameters` that were tried (1 by default, 5 with "auto"); its weights
  are identical.

#### Designed experiments
- **D-optimal plans.** The same call with the same `Seed` returns other runs
  than 1.2.0. On 12 test problems the new search reached 99.9 % to 101.5 % of
  the D-efficiency of the earlier one.
- **D-optimal plans for mixtures with bounds** now choose from the corners of
  the allowed region, the centers of its edges and faces, and the center of the
  whole region. In 1.2.0 they chose from
  blends in steps of one third that lie inside the bounds.
  `MixturePoints="lattice"` or an explicit `MixtureDegree` brings the earlier
  candidates back. Mixtures without bounds, and `Family="mixture"`, keep their
  blends.
- **Narrow factor ranges.** `diagnostics`, `fitResponseSurface` and `design`
  now recognise a plan that cannot estimate its model when the factor range is
  narrow against its distance from zero, for example 300 to 310 K. A
  Box-Behnken plan without center points and a quadratic model is such a plan.
  In 1.2.0 it could pass as sound, and the coefficients were meaningless; now
  `IsFullRank` is false and the fit stops with `patworks:doe:RankDeficient`.
  Plans that can estimate their model keep their numbers.
- **`H.Data.Replicates` of `patworks.plot.designSpace`** counts the runs with
  the same setting of every factor. In 1.2.0 it compared only the two plotted
  factors, so an unreplicated plan with three two-level factors reported 2
  where it is 1. The new column `RunsAtPoint` holds the runs drawn as one
  marker.
- **Run sheet of plans with `HardToChange`.** It has a new column `WholePlot`
  after `Block`, so the columns behind it move one place. Set the factor anew
  at the start of every whole plot.
- **`plan.Provenance`.** `Confounding` of a fractional factorial is now a table
  with your factor names, not a cell array. `Engine` has new names, such as
  `native:box-behnken` instead of `Statistics:bbdesign`. The JSON file of
  `exportPlan` changes in the same way, and it also holds the prediction runs,
  the assumed variances and the new diagnostics; its `FormatVersion` is now
  "2.0". This matters only to scripts
  that read these fields or this file.
- **`patworks.doe.designSpaceMC`:** `MeanPredictions` and `PredictionSD` agree
  with 1.2.0 to rounding. The probabilities are identical for the same `Seed`.

#### Validation, uncertainty and import
- **Preparation labels reused in several materials.** `assessSpectralPrecision`
  and `assessMethodPerformance` count a `Preparation` label that occurs in
  several materials (levels) as one preparation per material. Studies with
  reused labels get narrower intervals and a higher count of preparations. The
  estimates do not change, and studies with unique labels keep every number.
- **`BaselineSlopeSD` of `propagateSpectralUncertainty` on an uneven axis.**
  The tilt is linear over the axis; in 1.2.0 it was linear in the variable
  number. Results with a tilt change for unevenly spaced axes, and slightly for
  axes that were rounded in their file. Even axes and runs without
  `BaselineSlopeSD` are unchanged.
- **`estimateDetectorNoise` with `Method="photonTransfer"` and few acquisitions
  per group** leaves out points whose fitted variance is not positive. Fits
  that gave a gain of zero, or stopped, now give a usable gain. Other data
  change only if such points occurred. With two acquisitions and a read noise
  near the quantization step the fit can still stop.
- **`diagnostics` of a Pipeline that ends in k-NN, a forest or a network
  classifier** no longer reports residuals and regression metrics of numeric
  class codes; both are empty.
- **`modelContributions` without an axis** returns 1:p in `Axis` and `XAxis`
  (was 0:p-1), also in the panels of `InfluenceExplorer`. The contributions are
  unchanged.
- **`ExcludedVariables` of `importSpectra` and `readMRSpectra`** is empty when
  no variable was removed. With `MissingVariables="keep"` it listed the
  incomplete variables although they were kept.
- **`CreatedUTC` in the `report.json` of `writeModelReport`** is an ISO 8601
  time, for example 2026-12-26T10:11:12Z. Change scripts that read the old
  format.

#### Windows
- **A Range step to the end keeps the last variable.** When the axis of the
  data is 1:p, a new Range step in the Preprocessing window, or a
  `RangeSelector` without End given as `Recipe=`, keeps every variable; 1.2.0
  dropped the last one. Such a step saved by the 1.2.0 window holds End = p and
  still keeps p-1 variables: set End to p+1. A step with a smaller End is
  unchanged.
- **A one-sided range on a descending axis.** A `RangeSelector` with only Start
  or only End keeps the same variables in the Preprocessing window as in the
  Pipeline. In 1.2.0 the window kept the other part of the spectrum.
- **Cross-validation in the Diagnostics window uses every setting of the fitted
  model** when no `Model=` is given. In 1.2.0, settings that the window does
  not show went back to their defaults: a numeric `KernelScale` of LS-SVM or
  SVM-DA, `Degree`, `Coef0`, `Nu`, `ClassWeights`, `Regularization` of k-NN,
  `FitIntercept` of PCR, `PredictionRule` of SIMCA and `Algorithm` of PLS.
  Cross-validated values change for models that use such a setting. SIMCA with
  its own number of components per class can now be cross-validated.
- **Cook's distance by refitting** in the Diagnostics window: for a PLS that
  has fewer stable components than you asked for, it is that of the stable
  components; 1.2.0 showed blanks.
- **Splits made in a stage window** are adopted by the Workbench only when the
  calibration rows are still those the window was opened on. Otherwise the
  result is kept as out of date, and the reopened window makes new splits, so
  its cross-validated values then differ from 1.2.0.
- **The mean residual of a fit** shows as 0, not 1e-16. Only the display
  changes.
- **A `Restore` saved by 1.2.0** brings your choices back, but not the computed
  results: VariableSelection runs again by itself, in the other windows you
  start cross-validation, maps and intervals once more. Compare opens as usual
  when a candidate was selected. The Apps guide says what to press.

#### Plots
- **Count of models in the box of `plot.screening` and `ScreeningRatioPlot`.**
  It counts the models inside the limits that are drawn. In
  `ScreeningRatioPlot` the count differs from 1.2.0 when you set `MaxRatio` or
  `RMSECVLimit` in the plot; its `getData` adds the column `SweetSpot`. In
  `plot.screening` it differs when no model is inside both limits: the box then
  reads "none within both limits", where 1.2.0 showed the number of Pareto
  models within the RMSECV limit. `InSweetSpot` of the screen keeps its meaning.
- **`IsBest` of `plot.tuning`** marks the drawn setting that holds the chosen
  candidate, also after a search with `ScoreTolerance`. `H.Info.ChosenIsDrawn`
  says whether the chosen candidate is in the plot. A parameter that spans
  exactly two decades is drawn on a log axis (was: more than two).
- **Labels.** Groups that are only numbers carry the name of their column
  ("Batch 1"). Different settings with the same short name are numbered ("EMSC
  (2)"). A group keeps its colour when another group has no rows.
  `plot.trajectory` with reference values is labelled by the response, not
  "Predicted ...". Confusion shares read "<1 %" or ">99 %" when they are not
  exactly 0 or 100 %, and 12.5 % is rounded up to 13 %. Scripts that look for a
  legend text may need a change.

### Fixed

#### Models, diagnostics and reports
- **`diagnostics` of a Pipeline** accepts `SpectralData` and `Metadata`, with
  and without responses, for every final model. It failed for MLR, PCR,
  RobustPLS, SBC, NPLS, PCA, RotatedPCA, SparsePCA, RobustPCA, MCR and VSN, for
  rotated PLS, PCR and PLS-DA, and for PLS-DA and SIMCA with labels. Stored
  responses that do not match the number of responses of the model are left
  out.
- **Your own models in a Pipeline.** `predict`, `predictProba` and
  `decisionFunction` accept `SpectralData` when your own final model does not
  take `Metadata`.
- **A Pipeline inside a Pipeline.** A model whose last step is itself a
  Pipeline gives the same diagnostics, plots, inspectors, reports and windows
  as the same steps in one Pipeline. `StepNames=` of the Diagnostics window and
  of `PreprocessingInspector` then needs a name for each step of the inner
  Pipeline, instead of one name for the inner Pipeline.
- **`summary` of a pipeline that is not fitted** works when a `RangeSelector`
  has only Start, only End or neither. The step reads "Range 1100:end", "Range
  start:1700" or "Range all".
- **Text labels in cell arrays** work in the diagnostics of SIMCA, SVM-DA,
  discriminant analysis and PLS-DA, in `predict` and `score` of SIMCA, as
  `Groups` in `screenPLS` and `screenPLSDA`, as `FoldIDs` in
  `intervalPLSSearch` and `multiIntervalPLSSearch`, and as `Blocks` in
  `patworks.doe.design`. Sample IDs with decimals work in the linked
  diagnostics plots and in `MultiBlockRegressor`.
- **Cook's distance with `Method="refit"`** accepts `SpectralData`.
- **Error messages.** `summarizeWorkflow`, `challengeModel`,
  `propagateSpectralUncertainty` and the diagnostics of a Pipeline show the
  error of the model itself; a second one hid it. A `HardToChange` or `Terms`
  value of the wrong kind in `patworks.doe.design` gives a clear message.
  `summarizeWorkflow` also accepts a result that was scored with a function
  handle.
- **`BEADS(Solver="pcg")` on spectra in counts** no longer stops, and neither
  does its exported Python and Java code. The checks of `exportBundle` need a
  larger tolerance for such spectra. For a model that ends with `BEADS`, give
  `exportBundle` the option `AbsTol`: 1e-8 times the largest spectral value up
  to 2e4 counts, 1e-7 times it from there to 1e6 counts. For any model you can
  instead divide the spectra (new ones too) and `Lambdas` by one constant
  before the fit, so that peaks are about 1 high.
- **`BandNormalizer` with `Aggregation="area"` and limits given as indices**
  uses the axis of the data; it stopped with
  `patworks:preprocessing:AreaRequiresAxis`.
- **Reports say how a cross-validation was used.** `report.calibration` states
  how the folds of a repeated or partial cross-validation treated the groups,
  and says when a supplied result cannot be used. `report.classification` says
  when and why it does not use one. A flagged probability no longer prints as
  the 0.01 it is compared with.
- **`writeModelReport`** does not support a rotated PLS, and now refuses it
  with `patworks:validation:InvalidModel` before any file is written.

#### Plots and inspectors
- **Limit lines stay clear of the frame.** Control limits, cutoffs and
  thresholds beyond the data no longer lie on the edge of the plot, in plots,
  inspectors, validation plots and windows. Plots that share axes show all
  samples of a cohort added later. `DistancesPlot` draws each limit once.
- **Layout.** Long subtitles and y labels take a second line, labels stay
  inside the frame, legends and metrics cards keep clear of the data, and
  residual bars stand on the axis. Subtitles say how many samples have a
  reference value.
- **Colours and digits.** The palettes "tableau10", "vega10" and
  "tab10_classic" give consecutive colours. From the eleventh category on,
  markers differ in the predicted-versus-actual and distance plots. Confidence
  levels and required probabilities keep their digits (99.9 %, 97.5 %). Summary
  boxes show one item per line, and data tips of a single point show their
  text.
- **Spectra plots with more than 16 spectra** have a clean legend (no "data1"),
  data tips name the right spectrum, and one colour such as `Color="k"` works
  for any number of spectra.
- **`plot.tuning`, `plot.candidates` and `plot.searchPath`** no longer merge
  candidates whose settings only read alike. `Compare` matches candidates by
  the values of their settings. The axis of an MSE shows squared units.
- **`plot.contributions`** keeps the name of the axis when a window starts at
  the first variable.
- **Method performance plot.** Names of the precision scopes are not cut, the
  legend is off the bias line, and a text replaces the empty axes when no scope
  can be estimated.
- **Inspectors.** `ScreeningInspector` without `Axis=` refits with the axis of
  the screen. `PreprocessingInspector` accepts axis labels as cell arrays and
  categories. `PLSInspector` opens for a PLS with fewer components than asked.
  A model fitted with a `FeatureSchema` can be inspected from `SpectralData`.
  Spectral axes show name and unit, the residual plot says "Predicted" instead
  of "X Values", and leverage axes say that 1/n is left out.

#### Windows
- **All windows.** "Use ... and close" keeps the window open when the hand-off
  is refused. A marked sample is not carried over to other data. An edit that
  changes nothing is not recorded. **Copy as code** works when your variables
  are called, for example, `cut`, `excluded` or `ids`. Missing values draw no
  line in the density view.
- **Data and Explore.** The order by atypical spectra is ranked again after an
  exclusion. The lower legend of Explore is off the data.
- **Data and Preprocessing windows** no longer leave extra room above the
  spectra until the first resize, which happened in some openings.
- **MATLAB no longer stops responding** when a script takes a picture of a
  window (`exportapp`) while the window still has drawing to do, for example
  just after an edit of many spectra. In a test of exactly that moment it
  happened for about 2 of 100 new windows, also with the code of 1.2.0. The
  windows now wait until the picture is taken.
- **Model and Classification.** The pooled RMSECV is shown for splits that do
  not test every row exactly once. A click on a cell of the confusion matrix
  lists the held-out predictions that the cell counts. With two tuned
  parameters, both values of the lowest error are shown.
- **Diagnostics.** Flags in a `Restore` are found again by sample ID and scan
  when the rows have changed, or dropped with a message. The window works with
  a `FeatureSchema` and with axis units. The Shapley plot follows Background
  and Permutations, and the reason box follows the method of Cook's distance.
  When `Recipe=` has other settings than the fitted model, cross-validation is
  off and the window names the step and the setting.
- **Predict** opens for a model of one response when the calibration data has
  several.
- **Validation** assesses classifiers fitted on labels in a cell array. **Model
  report** works with axis units, and is off with a reason for several
  responses. Holding a classifier again after a change of the cross-validation
  uses the new one.
- **Workbench.** The list of windows has no empty entry after a hand-off while
  Predict is open. The plots of the Summary follow the stored result. A project
  is no longer shown as changed after undo when it contains missing values. Key
  figures that are out of date are coral. Cut ranges and Summary plots show
  units, and a PCR counts PCs.

### Faster
Measured against 1.2.0 on one machine with one thread; your times will differ.

- **`RobustPLS` on wide spectra:** 200 × 2000 with 10 components takes 0.2 s
  instead of 16 s, about 75 times faster (over 100 times with `Alpha=1`).
- **`alignMeasurements(Causal=true)`:** more than 30 times (5000 scans, 40
  assays).
- **`bayesianCLS`:** about 8 times with "unconstrained" and 15 to 20 times with
  the other constraints (20 spectra × 2000 channels).
- **`OPLEC`:** about 15 times for a fit of 5000 samples.
- **Stepwise `CLS`:** with 6 library spectra about 10 times ("stepwise") and 4
  to 5 times ("stepwisennls"); with 30 library spectra about 1.2 times.
- **`screenPLS`, `plsPathSearch` and resampling of PLS with one response**
  apply steps that treat each spectrum by itself once instead of once per fold:
  about 6 times faster with BEADS and 5 folds. This holds for `BEADS`,
  `IModPolyBaseline`, `LOWESSSmoother`, `GaussianSmoother`, `BackgroundFit`,
  `SNIPBaseline`, `TopHatBaseline`, `WaveletDenoiser`, `ReferenceBaseline`, and
  `WhittakerFilter` and `PSplineSmoother` with a fixed `Lambda` above 0.
- **`VSN` with automatic tolerance:** about 4 times, with identical weights.
- **Interval searches without preprocessing** are about 1.2 times faster and
  use less memory (2 GiB less for leave-one-out on 655 × 650).
- **`patworks.doe.designSpaceMC`** uses less memory, most of all with one
  response. Two responses are about 1.5 times faster; one response takes the
  same time. The help says how much memory a call takes.
- **Windows and plots.** Explore computes Q and T² for all numbers of
  components at once, Model keeps its test predictions, SIMCA is
  cross-validated once instead of repeatedly, Diagnostics redraws only the
  selected spectrum, and zooming in the density view is quicker.
  `plotPairedModelComparison` draws faster with many splits.

### Documentation
- **The guide on planned experiments** (`docs/DOE.md`) is rewritten. It starts
  from your situation (screening, best setting, mixture, hard-to-change factor,
  blocks, few runs), gives an example for each, and explains how to judge a
  plan, read the analysis, extend an experiment and choose and confirm a
  setting. All examples run in base MATLAB.
- **The Apps guide** explains the windows Experiment and Response surface: the
  first use in a few steps, what the plots say and what they do not promise,
  and what a new plan does not keep of a plan you opened.
- **The lesson `experimentalDesignPlanning`** runs completely in base MATLAB.
  It also judges a plan before the runs, shows the analysis of variance,
  compares a D-optimal with an I-optimal plan of 12 runs, finds and confirms
  the best setting, and repeats the work in the two windows.
- **Corrected lessons.** In the lessons on influence and on robust calibration,
  a calibration sample lies beyond the 95 % T² limit by chance about 1 time in
  100, not 1 in 20. The chance depends on the numbers of samples and
  components. The coffee lessons state the positions 10 to 1350, and the tablets
  lesson explains the two names of a range step.
- **Guides on plots, models and windows** describe the metrics card, when a
  legend is shown, the order of rotated components, and the opposite signs of
  the residual columns in Diagnostics and Predict. The guide on uncertainty
  explains how to label preparations.
- **Help text** says when LW-PLS and KernelPLS equal PLS, which sizes the
  outputs of PCA have, which settings `plotCVSplits`, `YResidualsPlot`,
  `LatentDiagnosticsPlot` and `RegressionInfluencePlot` use by default, that
  RMSE and R² of `PLSInspector` are means over the responses, and what stacking
  `SpectralData` keeps from each input. The same `Seed` gives the same `UMAP`
  or `TSNE` map only on the same computer and MATLAB release.

## [1.2.0] - 2026-12-25

### Highlights
- **Run a model without MATLAB.** `patworks.io.exportModel` and
  `exportBundle` write a fitted pipeline (preprocessing, variable selection,
  PLS, PCR, PCA, MLR or a support vector model) as plain Python and Java. The
  code can check the wavelength axis and flag new spectra with the T² and Q
  limits MATLAB uses, and a bundle includes programs that compare it with
  MATLAB.
- **Compare recipes and models, then predict.** `patworks.app.Compare`
  cross-validates preprocessing × model combinations on the same splits and
  ranks them; `patworks.app.Predict` applies a model to new spectra and says
  which predictions need review, and why.
- **Workbench from a file.** Open it empty, import spectra, and read the key
  figures of every stage in the new Summary.
- **Missing data.** `PCAImputer` fills gaps in calibration and new spectra
  inside a pipeline, model selection rejects imputations that did not
  converge, and a guide with two lessons helps you choose.
- **RPD**, always with its definition: SD/RMSE, or SD/SEP on request.
- **Sound numbers for constant channels and flat spectra.** A dead or clipped
  channel no longer becomes a predictor when you autoscale.
- **Glucose study by real batch.** 37 batches instead of five sets, each
  spectrum once.
- **Faster.** `gridSearch` fits PLS once per fold for all numbers of
  components in a serial search, and the app windows open sooner.

### Upgrading from 1.1.0
No public function, option or property was removed or renamed. Models and
workflows saved by 1.1.0 still load. Details are in the sections below.

**Refit these models** (a saved copy keeps its old scaling and coefficients):
- Models with `Scale=true` (the default of `SVR`, `LSSVM`, `SVMDA`,
  `GaussianProcess`, `OneClassSVM`, `MLP` and `Autoencoder`) or a
  `VastScaler`, `BlockScaler` or `ParetoScaler` step, if the spectra contain
  a constant channel, for example a dead or clipped one. The same holds for
  `GroupCenter(PooledScale=true)`, `FeatureModeScaler(Scaling="sample-std")`,
  `SpectralSpaceTransform(WithStd=true)`, and `UMAP` and `TSNE` with
  `Standardize=true`. `StandardScaler` already recognised constant channels;
  `PLS` and `PLSDA` did unless the constant value was far above 1.
- Autoscaled models after a derivative or baseline step that makes end or
  anchor channels exactly zero: `SavGol` or `NorrisWilliamsDerivative` with
  mirrored or reflected padding, `LinearBaseline`, `SplineBaseline`,
  `SNIPBaseline`.
- `MLR` and `PCR` with a constant channel. `PCR` now stops with
  `patworks:regression:TooManyComponents` if you ask for more components than
  there are varying channels.
- `SIMCA(Scale=true)` and `BatchMonitor` with constant channels: their limits
  change.
- `RobustPCA` and `RobustPLS` on spectra of exact low rank with a large
  constant offset: distances and flags can change.
- Models on data with gaps that raised `patworks:missing:IllConditioned`.

An app study exported by 1.1.0 with such a model can stop at
`patworks.app.replayStudy`, because its numbers no longer match. Export it
again.

**Change your code:**
- `load("glucose")`: the labels 1-5 moved from `Batch` to `Set`, so
  `where("Batch", [1 2 3])` becomes `where("Set", [1 2 3])`. `Batch` is now
  the real batch as text ("bio8018"); group cross-validation by it. There are
  728 rows instead of 786, and RMSECV and RMSEP on this study change.
  `loadStudy("glucose")` is unchanged.
- Tables have new columns: `ReferenceSD` and `RPD` in the `Summary`,
  `ByBatch` and `SpecimenSummary` tables of `regressionStatistics` and in the
  statistics of `patworks.app.Validation`, an `RPD` row per response in
  `Intervals`, and RPD columns in `plot.predicted` and
  `report.calibration`. Read them by name, not by position.
- `patworks.app.Workbench()` without data opens an empty window instead of
  raising `patworks:app:NoData`. The Workbench opens on the Summary tab;
  `showView(wb, "script")` shows the script.

**Cases that were silent now warn, stop or give NaN:**
- `MSC` and `EMSC` warn (`patworks:preprocessing:FlatSpectrum`) and return NaN
  for a flat spectrum. `SNV` and the related normalizers now also treat a
  spectrum that is constant up to rounding as flat.
- `predict` of `QResiduals`, `DModX`, `HotellingT2` and
  `StudentizedResiduals` warns (`patworks:outliers:UndefinedDecision`) when a
  limit is undefined. The label 1 then does not mean "inside".
- `report.calibration` stops (`patworks:report:CrossValidation`) when
  repeated or partial CV predictions do not match the calibration rows; it
  left RMSECV out before.

**Model selection is stricter with gaps.** `gridSearch` and `randomSearch`,
also inside `nestedValidate`, no longer rank a candidate whose
`MissingX="em"` imputation did not converge in every fold
(`patworks:modelSelection:EMNotConverged`), so another model can win.
`AllowNonconvergedEM=true` restores the old ranking. `fit` and
`crossValidate` still return their result and warn.

**RPD is SD/RMSE of the same rows.** Some packages use SD/SEP, which is higher
when predictions are biased: use `rpd(..., Denominator="sep")` to compare with
them. An exact fit gives Inf, which `Scoring="rpd"` cannot rank.

### Added
- **Standalone Python and Java export of fitted models**
  (`patworks.io.exportModel`, `patworks.io.exportBundle`): every
  preprocessing class except `PCAImputer`, the variable selectors, PLS, PCR,
  MLR, PCA, SVR, nu-SVR, LS-SVM and SVM-DA, with a leading `FeatureSchema`
  for header and wavelength identity. Some settings are refused, such as
  `BEADS` with its default solver, interpolating imputers and filters across
  samples (docs/HANDOFF_EXPANSION.md lists them). With `CalibrationX`, PLS,
  PCA and PCR also export `assess` with T², Q and leverage limits and review flags.
  `LimitMethod="parametric"` (default) writes the T² prediction limit and
  the Jackson-Mudholkar Q limit that `sampleDiagnostics` and the Predict and
  Diagnostics windows apply to new samples; `"percentile"` takes both from
  the calibration distances. An undefined parametric limit stops
  the export (`patworks:io:ExportLimit`), and the source, the report and
  `manifest.json` name the rule of every limit. A bundle adds a
  manifest, the probe rows with their MATLAB outputs and generated
  verifiers (`verify.py`, `Verify.java`). Exports that would embed
  individual training rows (nonlinear SVR, SVM-DA, LS-SVM) need
  `AllowTrainingData=true` (`patworks:io:TrainingDataExport`); the help and
  docs/HANDOFF_EXPANSION.md say what an export discloses. PATworks needs
  neither Python nor Java. `PortableExportRuntimeTest` runs the generated
  Python and Java verifiers of one case per exportable class on CI (the
  validate jobs now install Python 3.12 and a Temurin 17 JDK), and
  `ExportCoverageTest` fails when a preprocessing class or variable
  selector has no exporter or a row operation lacks a Python or Java
  implementation. Overflow in the generated Python (for example `10^-v`)
  raises the same `ValueError` as any nonfinite input, as Java raises
  `IllegalArgumentException`. The validate jobs also run the verifier
  driver's own tests (`tools/test_verifyExportBundles.py`).
- **Export of models fitted to data with gaps.** A `MissingX="em"` PLS or PCA
  stage whose imputation stopped at `MaxIterations` (also one loaded from a
  1.1.0 file) is refused with `patworks:io:NonconvergedEM`, unless
  `AllowNonconvergedEM=true`; the report, `info.EM` and `manifest.json` list
  every EM stage (`Converged`, `TerminationReason`, `NumIterations`,
  `LastRelativeChange`). `CalibrationX` may keep the NaN of the raw training
  rows for a pipeline that starts with a `FittedImputer` (after an optional
  `FeatureSchema`) and for a bare EM model (completed from `ImputedValues`);
  other NaN raise `patworks:io:ExportCalibrationMissing`. The generated code
  of such an imputer pipeline fills NaN and refuses +Inf and -Inf, and its
  bundle holds rows with NaN and Inf for the verifiers. Exported code has no
  TSR or PMP.
- **`patworks.app.Compare`: compare preprocessing recipes × models.** A new app
  window cross-validates every candidate (a recipe of a small default set —
  none, SNV, MSC, a Savitzky-Golay first derivative, SNV followed by it — or
  `Recipes=`, combined with each catalogue regressor of `Estimators=`) over its
  tuning grid on the same splits, every recipe refitted in each training fold.
  A leaderboard ranks the candidates by RMSECV at the value a rule chooses
  (lowest RMSECV or van der Voet), the CV curves of every recipe are overlaid
  and the selected candidate's predicted vs reference is shown. The
  `Leaderboard` also has `ReferenceSD` and `RPDCV` (SD/RMSE) from each
  candidate's own CV pairs, and the sidebar RPDC, RPDCV and RPDP. Nothing is
  chosen for you: select a row and press **Use candidate** to hand back
  `Recipe`, `Model`, `Fitted`, `CV`, `Curve` and the `Leaderboard`, shaped as
  the Model window's result so `WorkflowState` accepts them (`setRecipe`, then
  `accept(ws, "Model", r)`). Runs are cached, cancellable (Esc) and reused by
  `Restore=`; `generateCode` reproduces the result (`isequal`). In the
  Workbench, **Compare** on the Model / Classification row sets the recipe and
  model stages in one undoable step (its Restore kept with the model stage); it
  is off, with the reason in its tooltip, for classification and when the
  workflow holds a variable selector.
- **`patworks.app.Predict`: apply a fitted regression model to new data and
  show which predictions can be trusted.** Each new sample is checked for axis
  compatibility (`patworks:app:AxisMismatch`), Hotelling T² and Q against the
  calibration limits (`diagnostics.sampleDiagnostics`), a prediction outside
  the calibration range and, with reference values, an EWMA or CUSUM rule on
  the residuals (`monitoring.ResidualControlChart`), each with its reason.
  Predictions over order or time with the calibration range as a band, T² vs Q,
  the table of new rows and RMSEP, bias, SEP, reference SD and RPDP (SD/RMSE)
  with references; `result(app)` holds `Predictions`, `Flags`, `Limits`,
  `Statistics` and `Restore`, and **Copy as code** reproduces them
  (`isequaln`). `examples/ipadCheck` opens it too. In the Workbench, **Predict
  new data…** (`openPredict(wb, newData)`, new data from a file read with
  `patworks.io` or a `SpectralData`) opens it on the workflow's fitted
  regression model with its calibration rows and CV; nothing is stored in the
  workflow. The axis ranges cut in the Data stage are cut from the new data
  too, a new file of the imported file's type is read with its reader options,
  the reference is the new data's response of the modelled name (by column only
  when the responses have no names), and Predict closes when the model it
  applies changes or goes stale. A stage window whose workflow undo or redo
  took back (across an import or an opened workflow) is refused its hand-off
  (`patworks:app:OtherWorkflow`, `patworks:app:NoData`), and Compare keeps a
  decision against a variable selection current.
- **Workbench Summary.** The Workbench main area has two tabs: *Summary* (shown
  first) gives each stage's key outputs as stored in the workflow (data size,
  exclusions and cuts, splits, recipe, the model with its chosen tuning value
  and RMSEC, RMSECV and RMSEP, a small CV curve and predicted-vs-reference plot
  drawn from the stored CV, the Diagnostics flags and the Validation
  statistics), with stale stages in coral; *Script* is the assembled script as
  before. `summary(wb)` returns the same as a table and `showView(wb,
  "summary"|"script")` switches tabs. Nothing is fitted or predicted; the plots
  are drawn just after the window shows, so the first frame is not slower. A
  line of key figures (model, tuning value, RMSEC, RMSECV and RMSEP with their
  RPD, flagged scans; coral when stale) heads the Summary, and the two plots
  sit beside the text, so at 1280 × 800 they are in view without scrolling. The
  sidebar no longer makes a grid per stage.
- **Start the Workbench from a file.** `patworks.app.Workbench()` opens empty
  (stage actions raise `patworks:app:NoData` until data is imported; in 1.1.0
  the call itself raised it); **Import…** (`importData(wb, file,
  ResponseColumns=..., ...)`) reads spectra with `patworks.io`
  (`importSpectra`, or `readTable` for a tidy table with response columns;
  `ResponseColumns="auto"` takes the numeric columns besides the spectra) and
  starts the workflow on them, undoably. `patworks.app.WorkflowState.fromFile`
  does the same without a window and records the call in
  `WorkflowState.Source`; the generated script begins with that reader call, so
  `eval(generateCode(...))` makes every stage from the file again.
  `exportStudy` records the file among its sources and keeps reading its own
  data copy.
- `WorkflowState.ModelCurve` keeps the CV curve the Model or
  Classification window handed back (shown in the Summary, not in the
  script).
- **`patworks.preprocessing.PCAImputer`**: a first Pipeline step that fills
  gaps in calibration spectra by iterative PCA and gaps in new spectra by
  trimmed score regression, keeping observed values and channels. Each fold
  learns its own fill. `crossValidate` records its convergence and
  `gridSearch`/`randomSearch` reject a candidate that does not converge.
  Python and Java export refuses it. No default changes. docs/MISSING_DATA.md
  compares it with interpolation, mean filling and `PLS(MissingX="em")` on
  four public studies.
- **RPD** (`patworks.metrics.rpd`, and `Metric="rpd"`/`"rpdsep"` in
  `evaluate`, `crossValidate` and the searches): the sample SD of the
  references over the RMSE of the same rows (**SD/RMSE**, the default) or,
  with `Denominator="sep"`, over SEP (**SD/SEP**). The SD uses divisor
  n - 1 (weighted: `1 - sum(w.^2)` for normalised weights, as SEP); both
  terms come from the shared metrics kernel (`agreementMoments`), so RPD is
  unit- and offset-stable. `"rpdc"`, `"rpdcv"` and `"rpdp"` label the set
  (calibration, pooled out-of-fold, test). Every table, report and window
  that shows RPD says SD/RMSE (docs/VALIDATION.md). An exact fit gives RPD
  Inf; `Scoring="rpd"` then stops with `InvalidScore`, since an infinite
  score cannot be ranked. `writeValidationReport` names the rule it scored
  by (`RPDCV (SD/RMSE)`), and the CSV files of the report and of a saved
  study head the column `RPD (SD/RMSE)`. Only `patworks.report.calibration`
  rounds a near-zero RMSE to an exact fit (RPD Inf); elsewhere the ratio is
  large and finite.
- `patworks.doctor`: which copy of PATworks MATLAB resolves (current folder,
  several roots, mixed providers), without changing the path, folder or
  preferences (docs/INSTALLATION.md).
- `BEADS(Solver="pcg")`: an optional solver in signal coordinates with a
  preconditioned conjugate gradient and a verified residual, the only BEADS
  that exports. The default stays `Solver="original"`, so existing fits and
  their results are unchanged.
- **Missing data in Learn and the guides.** Two Learn lessons on the 40
  calibration beers (the published test beers stay untouched):
  `beerMissingBands` compares TSR and PMP prediction and PCA reconstruction
  for eight scattered against eight adjacent hidden channels, and
  `beerImputationCheck` compares training-only column means with PCA-EM
  fills inside five folds against a complete-spectrum control (PCA
  reconstructs the hidden absorbances about 21 times better; the pooled
  out-of-fold extract RMSEs, 0.891 mean fill, 0.931 PCA fill and 0.935
  complete °Plato, show no measurable cost of the gaps). `beerMissingBands`
  reports its ten validation beers next to the training fit and the error
  rotated over all four groups of ten, and compares the gaps as ratios to
  the complete-spectrum error on the same rows. `LearnMissingDataTest` pins
  the quoted numbers and recomputes each lesson's predictions and errors
  from the same splits with its own fits. New
  guide `docs/MISSING_DATA.md` (gaps in new spectra, in calibration X and in
  Y; convergence checks; identifiers) and a Learn finder `docs/LEARN.md`,
  generated from the curriculum and the lesson table by
  `tools/learnCatalogue.py`.
- **Companion usage skills** (shipped, stand-alone):
  `skills/patworks-grouped-validation` (nested PLS validation with replicate
  scans, specimens, batches or time order: group separation at both levels via
  `InnerSplitsOriginal`, forward `"group-time"` folds with `InnerDesign`,
  coverage of warm-up batches), `skills/patworks-normalization-qc` (scan
  divisors and review flags from `normalizationReport`, for a normalizer alone
  or a pipeline step) and `skills/patworks-paired-comparison` (matched held-out
  predictions with `pairedModelComparison`, row-order invariance, specimen
  bootstrap). `SkillExamplesTest` runs their examples and checks their names,
  options, front matter and size. The contributor skill `patworks-dev` gains a
  reference on independent numerical tests and speed claims.
- Tests: `IndependentGridTest` compares filters (Savitzky–Golay in every
  padding mode, Norris–Williams), SNV, MSC, linear detrending,
  autoscaling, PCA, PCR, PLS (all four algorithms), RobustPCA and RobustPLS
  at `Alpha=1`, the T² and Q limits of `sampleDiagnostics`, weighted
  regression and classification metrics and the raw MCD support with
  references computed from first principles by
  `tests/fixtures/make_independent_grid_fixture.py` (Python standard
  library only) on synthetic data in six regimes, including 1e-9 and 1e9
  scale. Each output is compared relative to its own reference (1e-12 for
  direct calculations, 1e-10 for latent models and quantiles).
- Tests: `MCDObjectiveTest` enumerates all 1,287 eight-row subsets of the
  contaminated set and requires FAST-MCD to return the unique minimum
  determinant support, with its consistency factors, reweighting and
  distances against two-dimensional closed forms. `LatentGeometryTest`
  checks three-component, two-response PLS against each solver's own
  definition (SIMPLS: covariance maximized under orthogonal scores; IKPLS
  1 and 2 and DSPLS: NIPALS PLS2) on every grid regime, and RobustPCA and
  RobustPLS at `Alpha=0.75` against a known exact plane with off-plane
  anomalies. The fixture generator gains optional `--libraries` (NumPy,
  SciPy, scikit-learn) and `--statsmodels` cross-checks; no test needs
  Python.
- CI (developer tooling, not shipped): opt-in layout tracing.
  `tools/probeAppLayout(..., Trace=FOLDER)` keeps every settle frame, a
  per-attempt export log, a settle summary, the compared layouts and late
  captures of a differing open; `Show=true` makes the window visible.
  `tools/exportAppRetrying` takes `AttemptLog=FILE`. Without these options the
  tools behave as before.

### Changed
- **Model selection rejects non-converged EM fits (results can change).** In
  `gridSearch` and `randomSearch` (also when they run inside `nestedValidate`),
  a candidate with any cross-validation fold whose `MissingX="em"` imputation
  (`PCA`, `PLS` or `PLSDA`, as the model or any `Pipeline` step, the final
  estimator included) or `PCAImputer` fill stopped at `MaxIterations` is a
  failed candidate (`patworks:modelSelection:EMNotConverged`, the message names
  the folds): recorded and left out of the ranking with `ErrorAction="record"`,
  raised with `"error"`. `AllowNonconvergedEM=true` restores the old ranking.
  Candidates on the shared PLS component path carry the same `EMConverged` and
  `EMConvergence` fields as `crossValidate`. A passing CV-equivalence check
  could hide such folds: on a noisy test fixture one PLS fold imputed values up
  to 103 where no true value exceeded 29.3, and more iterations made it worse.
  Plain `fit` and `crossValidate` still return their results and warn.
- `PCA`, `PLS` and `PLSDA` report EM convergence after fit: `Converged`
  (derived from `TerminationReason`: false when unfitted or stopped at
  `MaxIterations`), `LastRelativeChange`, `MaxAbsImputed` (from
  `ImputedValues`) and `MaxAbsObserved` (largest absolute observed value of
  the variables with gaps). A model saved by 1.1.0 loads with the right
  `Converged` and `MaxAbsImputed`; if it imputed gaps, `LastRelativeChange`
  and `MaxAbsObserved` read `NaN` (never stored). The
  `patworks:missing:NotConverged` warning (same identifier) now states the
  last relative update and these magnitudes and no longer advises raising
  `MaxIterations` or `Tolerance`; inside `crossValidate` it names the fold.
- `crossValidate` (and `imputedCrossValidate`) results add `EMConverged`
  (one logical per fold) and `EMConvergence` (one row per fold and
  `MissingX="em"` stage).
- `gridSearch` and `randomSearch` accept `NaN` in X and check every
  candidate on its own, as `crossValidate` does: a candidate that cannot
  fit with gaps fails (`MATLAB:validators:mustBeFinite`) and is recorded or
  raised as `ErrorAction` says; no candidate shares a PLS component
  path and no factory is probed. `nestedValidate` passes gapped X to its
  search function and to an `InnerSplitsFcn`.
- NaN passes a leading `FeatureSchema` unchanged, so an imputer may follow it:
  a `Pipeline` decides by the step after the schema whether NaN may enter.
  `latentDiagnostics` accepts NaN for a pipeline that starts with a
  `FittedImputer`.
- **Visible table and display changes (RPD).** The Model and Validation
  windows show RPD (SD/RMSE) with each error. `regressionStatistics`
  `Summary`, `ByBatch` and `SpecimenSummary` gain `RPD` (SD/RMSE, stated in
  the variable description) and `ReferenceSD` columns, and `Intervals` an
  `RPD` row per response (9 metrics instead of 8);
  `patworks.report.calibration` adds RPDC/RPDCV/RPDP tiles labelled
  "(SD/RMSE)" to the summary card and `RPDLabel`, `ReferenceSD` and `RPD`
  columns to the per-set table; the full card of `patworks.plot.predicted`
  shows "RPDP (SD/RMSE)" and `H.Info.Metrics` gains the same three columns;
  `PredictedVsActualPlot` shows the RPD (SD/RMSE) of the cohort and labels
  a cross-validation cohort RMSECV; `summarizeWorkflow` regression entries
  gain `RPDLabel`, `RPDDenominator`, `ReferenceSD`, `RPDPerOutput` and
  `NumSamples` (and the CV entry `RMSE` and `RPD` from the pooled
  out-of-fold pairs).
- `patworks.report.calibration` reports RMSECV and RPDCV from the pooled
  out-of-fold pairs of a cross-validation result whose splits do not test
  every row exactly once (repeated or partial CV), with a note on the pair
  and distinct-row counts; it no longer omits them. Pooled pairs that do
  not match the calibration rows raise `patworks:report:CrossValidation`.
- **Faster PLS component tuning (performance only).** `gridSearch` and
  `randomSearch` (also inside `nestedValidate`), and the Model window's
  **Run cross-validation**, fit candidates that are the same `PLS`, or the
  same `Pipeline` ending in a `PLS`, apart from `NumComponents` once per
  fold at the largest count; each count's predictions use exactly the
  arithmetic of its own fit (the IKPLS coefficients of A components do not
  depend on the fitted count), and the earlier pipeline steps are still
  fitted inside each training fold. Scores, fold scores, out-of-fold
  predictions, ranks, errors, ties, factory call counts and the chosen
  candidate are unchanged; candidates without such a partner run as before.
  Shared candidates may call their factory in a different order, so
  factories should be pure; factories that may hold state (nested
  functions, handle-holding anonymous functions, `persistent` variables)
  are never shared. It applies to serial searches (`NJobs=1`, or no Parallel
  Computing Toolbox) with `ErrorAction="record"`, `Algorithm` 1 or 2,
  double precision, `MissingX="error"`, complete numeric data and any
  scoring except `"model"`; `Results.Seconds` of shared candidates splits
  the shared fit time across them (docs/MODEL_SELECTION.md). In the Model
  window the status shows the fold, and a cancel stops after the current
  fold and still finishes the first value. When X contains `NaN` no
  candidate is shared.
- App windows open faster: the help overlay is built the first time it is
  shown, MATLAB's axes toolbar and interactions are put on the plots at the
  first idle moment after the first frame instead of while the window is
  built, and the Model and Classification curve legends swap their entries
  in place instead of being rebuilt on the first draw. Nothing a window
  shows, returns or generates changes. `tools/benchmarkAppStartup` times
  every window's cold and warm open.
- Diagnostics and Validation windows: the sidebar shows only the settings
  of what is shown. Diagnostics shows the score pair, the free scatter's
  columns, Against, the component and Inner y scores with their views,
  and the explanation settings under **Settings** (new
  `showExplainSettings(app, tf)`; shown by themselves with an
  explanation plot, built when first shown); its lists use short names
  with the full name in the tooltip, and controls that are off say why.
  Validation shows the method performance settings with their view only
  (built when first shown) and the residual axis with Prediction only, and
  a line under the reports names what turns each one that is off on.
  The explanation settings sit two per row, are only those the
  explanation in the lower plot uses, and `Restore` keeps whether they
  are shown. Results, generated code and shortcuts are unchanged.
- Guides and help say what the uncertainty and monitoring rates mean, with
  simulated examples and their design: the independent unit and approximate
  intervals (`UNCERTAINTY.md`), when the detection limit holds, the chance
  of a false alarm per check and per run, and the PSI expected without any
  shift (`MONITORING.md`), and the joint acceptance under separate T² and Q
  limits, also for SIMCA (`DIAGNOSTICS.md`). The SIMCA help said about 5 %
  of members are rejected at 95 %; with both limits it is about 10 %. The
  corn monitoring lesson explains why its unshifted control is flagged.
- **Usage skill.** The `patworks-matlab` router is about 3,700 characters
  instead of 6,100: it states that it is for analysis scripts (source
  maintenance is `patworks-dev`), routes to every module, separates export
  from report and save requests, names the three companion skills and shows a
  short runnable PLS script. It triggers when the user asks for PATworks or
  the project uses `patworks.*`, not on any PLS or PCA task in MATLAB. New
  modules: `exporting` (Python and Java export, what is refused, gaps,
  confidentiality, checking a bundle and calling the code) and
  `missing-data` (which `Pipeline` first steps pass NaN).
  `readable-scripts` carries an example script that follows every rule, the
  validation module separates exchangeable from future-batch designs
  (`"group-time"` at both nested levels), and the app modules cover the
  Compare and Predict windows and a Workbench started from a file.
  `SkillExamplesTest` checks the size per file and of the router with two
  modules, and the routing of the trial requests in `tasks.json` (`modules`,
  `notModules`); `tools/skillContext.py` prints what a task reads.
- `PCA` and `PLS` help describe a non-converged `MissingX="em"` fit and its
  diagnostics. `tools/buildDocs.py --check` also checks local links and heading
  anchors and that the Learn finder is current. The unused internal
  `CandidateFutures` class and `mustBeNJobs` validator are removed
  (`mustBeParallelJobs` remains).

### Fixed
- `predict` of the model-based detectors (`QResiduals`, `DModX`,
  `HotellingT2`, `StudentizedResiduals`) warns with
  `patworks:outliers:UndefinedDecision` when the limit or a distance is
  undefined, for example when the model leaves no residual variation. It
  labelled every sample 1 (inside) without a word; the labels are unchanged.
- `plot.tuning`, `plot.candidates` and `plot.searchPath` no longer fail when
  every candidate has a single parameter field (an empty set difference stacked
  as a row); `plot.confusion` and `report.classification` no longer fail when
  the samples contain one class only, and classes absent from a test set stay
  in the per-class table with N = 0 and an undefined (NaN) sensitivity.
- The Validation window draws its residual and class-score legends inside
  the plots with fixed headers, as the Model window does, so the selected
  sample no longer leaves an occasional two-row legend band when the
  window opens at its size; `AppLayoutStabilityTest` now covers the
  Validation prediction and classifier states.
- Workbench study export and replay fingerprint their data much faster on
  Windows: `app.internal.studyHash` uses the .NET SHA-256 provider there,
  as `internal.handoffFileHash` already does, and falls back to Java and
  then the portable implementation when a runtime is unavailable. Digests
  are unchanged, so existing studies replay as before (`StudyDigestTest`).
- `tools/verifyInstalledLearn.m` compared six lesson helpers against seven
  expected input counts, so it always failed with
  `patworks:installedLearn:HelperSignature`; each count now sits with its
  helper and a mismatch names the helper. The Python tool tests create
  `artifacts/` themselves and pass on a clean checkout. Three glossary links
  to the Q and T² section of the diagnostics guide pointed to a missing
  anchor.
- Test hygiene: `ConformalExpansionTest` saves into a temporary folder instead
  of a possibly missing `artifacts` folder; `DocumentationBrowserTest` skips
  the generation check with `assumeTrue` when no Python 3 is found.
- Tests run on a clean checkout and leave no files behind: persistence, report,
  import and entry-point tests that wrote scratch files under `artifacts/`
  (some assuming that folder already existed, such as
  `MissingDataExpansionTest`, `MultiwayCPExpansionTest`,
  `IntervalSelectionExpansionTest` and `RegistrationHandoffExpansionTest`) now
  use a `TemporaryFolderFixture`. Deliberate CI outputs (layout captures, app
  timings, help-contract and review reports) still go to `artifacts/`.

### Fixed: numerical results change
- **Glucose study: real batches, each spectrum once.**
  `patworks.datasets.load("glucose")` called the labels 1–5 batches. They are
  sets of batches: the code that starts each `SampleID` is the batch, there are
  37, and sets 1 and 2 hold the same 22. `Batch` now holds that code
  ("bio8018"; text, one spelling) and the new `Set` the label 1–5, so
  `where("Batch", [1 2 3])` becomes `where("Set", [1 2 3])`. The file also
  stores 58 spectra twice, 54 of them with two different references (up to 7.9
  g/L apart); `load` returns 728 rows instead of 786, each spectrum once with
  the mean of its references. `Samples.NumReferences` and
  `Info.AveragedReferences` say which rows were averaged and from what; a
  spectrum stored in sets 1 and 2 keeps set 1. `glucose.mat` and the arrays of
  `loadStudy("glucose")` are unchanged. Models, RMSECV and RMSEP on this study
  differ from earlier versions, and an RMSECV grouped by the old label was too
  low. The lessons `glucoseMonitoring` and `glucoseValidationDesign` hold out
  whole batches; the second also shows what grouping by set hides, and uses all
  spectra. The guides, help and usage skill group by batch as well.
- **Channels that are zero by construction are exactly zero.** An odd
  derivative at the ends that padding reflects (`SavGol` and
  `NorrisWilliamsDerivative` with `PaddingMode="mirror"`, the last channel with
  `"reflect"` and an even filter), any derivative of a constant spectrum
  (except with zero padding or `NorrisWilliamsDerivative` with `GapSize=1`,
  whose weights do not sum to zero), `LinearBaseline` at both ends,
  `SplineBaseline` at its anchors and `SNIPBaseline(Transform="lls")` where
  nothing was clipped returned rounding noise of about 1e-17. A following model
  or scaler that divides by the channel SD turned it into a predictor. Refit
  pipelines that autoscale after one of these steps: on the beer data
  predictions move by at most 0.05 °Plato and RMSEP by at most 0.007. Without
  scaling, values change by rounding only.
- **Spectra that are constant up to rounding count as flat.** `SNV`,
  `SubsetSNV`, `CenteredVectorNormalizer` and `RangeNormalizer(UseMin=true)`
  compared the spread with exactly zero, so a constant spectrum with noise
  in the last digit gave values around ±1; it is now treated as flat.
- `MSC` and `EMSC` give a NaN row and the warning
  `patworks:preprocessing:FlatSpectrum` for a flat spectrum, as `SNV` does
  (before: silent NaN for zeros, amplified rounding noise for other
  constants). Exported models refuse such a spectrum.
- `VectorNormalizer` with a high `LNorm` no longer returns zeros, `Inf` or
  NaN when the powers overflow or vanish (`LNorm=100` with intensities near
  1e4 or 1e-5). Other rows are unchanged.
- **Autoscaling and constant channels.** A channel that repeats one decimal
  value (a clipped or dead channel at 0.1, say) has a computed SD of about
  eps times the value instead of 0, because its mean is rounded. Only an SD
  of exactly 0 counted as constant, so the channel was divided by about
  1e-17. Constant columns are now recognised by comparing their values and
  keep the divisor 1. Affected with `Scale=true` (the default of `SVMDA`,
  `SVR`, `LSSVM`, `GaussianProcess`, `OneClassSVM`, `MLP` and
  `Autoencoder`; optional in `SIMCA`, `KNN`, `KernelPLS`, `KernelPCA`,
  `SparsePCA`, `LocallyWeightedPLS`, `PCR`, `MLR`, `SBC`, `PLS`, `PLSDA`,
  UMAP and t-SNE with `Standardize`), `BatchMonitor`, `VastScaler` (`"sample-std"`,
  `"iqr"`, `"vast"`), `BlockScaler` for a block of constant channels,
  `ParetoScaler` for constants far above 1, `GroupCenter(PooledScale=true)`,
  `FeatureModeScaler(Scaling="sample-std")` and
  `SpectralSpaceTransform(WithStd=true)`; data without a constant channel
  give the same numbers as before. NumPy emulations of the old and new rule:
  - RBF `LSSVM`, 24 samples, one dead channel at 0.1: new samples that read
    0.1001 there were all predicted near the calibration mean (-0.06; now
    2.36, 2.03, -2.56, as without the channel).
  - `SIMCA` on a class with five dead channels: they produced a component of
    their own (eigenvalue 4.0 in a list that is now 14.3, 1.42, 1.28), Q of
    the first training sample goes from 8.5 to 4.3, and a change of 1e-6 in
    those channels gave Q = 9e20, so the sample was rejected. With
    `Scale=false` only a class of identical rows changes: it now has rank 0.
  - `PLS` was protected by its rule that an SD up to eps counts as constant,
    except for values far above 1, e.g. 1234.1. There a constant *response*
    next to a varying one stopped the fit at 0 components (now all of
    them); a constant channel only had a spurious coefficient near 1e-7.
    That rule stays, because columns that hold only the rounding of an
    earlier step (the ends of a mirrored derivative) must not be scaled up.
- **`MLR` and `PCR` with a constant channel**, also with `Scale=false`: the
  channel is centred with its own value. The rounded mean left a column of
  about 1e-14, which counted towards `Rank` and got a coefficient. With three
  varying channels and one at 37.7 (30 rows) the rank was 4 (now 3) and the
  coefficient of the constant channel about 0.2 (now 0), so a later reading
  of 40 there moved the prediction by about 0.5. Predictions of samples with
  the calibration value are unchanged to rounding. `PCR` can no longer be
  fitted with more components than there are varying channels.
- `KernelPLS` with several responses takes the leading direction from the
  eigenvector of Y'KY instead of iterating from the response with the most
  variance. Responses exactly orthogonal over the design kept the iteration
  in the wrong direction (X = [u 2v], Y = [1.25u v] with orthogonal u and v:
  the component described u, covariance² 25, instead of v, 64), and two
  nearly equal directions ran into its silent limit of 500 steps. In 1,200
  simulated data sets 31 hit that limit; the largest change of a prediction
  was 3e-6 (responses of unit SD), the median about 1e-12 or less. One response:
  unchanged.
- `KNN` and `LocallyWeightedPLS` (Euclidean or Mahalanobis): squared
  distances lost to cancellation are recomputed from the row differences. A
  sample identical to a calibration row is now at distance 0 (Euclidean on
  the spectra) or about 1e-15 (whitened or score coordinates; was up to
  about 1e-7), so with `DistanceWeight="inverse"` it takes that row's value
  to about rounding instead of to about 1e-7. The order of neighbours was wrong only
  beside a row about 1e8 or more SDs away.
- `PLSDA` and `screenPLSDA` distances to the class centroids are formed from
  score differences. Ordinary probabilities change by rounding (1e-15);
  labels were wrong only when classes lie about 1e8 times their spread from
  the overall mean.
- `PLS(Algorithm="simpls", DType="single")` with predictors of about 1e-8
  skipped its deflation (an absolute threshold) and repeated the first
  component; the threshold is now relative. In double precision this needs
  predictors of about 1e-16.
- `diagnostics` of `multiway.PARAFAC` and `multiway.Tucker`:
  `RelativeReconstructionError` no longer depends on the units of the array.
  The sum of squares of the data had an absolute floor of 2.2e-16, so an
  array whose total norm is below about 1.5e-8 (for example currents in
  ampere) looked better reconstructed than it was: a true ratio of 0.8 was
  reported as 0.27 at a norm of 5e-9 and as 0.00027 at 5e-12. Larger arrays
  give the same values as before. A nonzero residual against an all-zero
  array now gives `Inf` (it was a large finite number); an exact fit gives 0.
- `SplitConformalRegressor`, the JaB+ limits of `bootstrapPLS` and the
  limits of `BatchMonitor` take the exact rank when the coverage is an
  attainable fraction. Coverage 0.55 with 99 calibration residuals used the
  56th smallest instead of the 55th (0.55·100 rounds to just above 55), and
  `Confidence=0.9975` with 399 samples gave infinite JaB+ limits instead of
  ranks 1 and 399. The usual levels 0.90, 0.95, 0.975, 0.99, 0.995 and 0.999
  are not affected at any tested sample count (up to 2,000).
- `limitOfDetection` with `Multiplier=[]` computes the normal quantiles from
  `Alpha` and `Beta` directly instead of from 1 − `Alpha`. At 0.05 the
  multiplier changes at most in its last digit (3.2897); at 1e-12 it is
  14.068968 instead of 14.068974, and at 1e-20 it is 18.5247 instead of an
  error. The default `Multiplier=3.3` is unaffected.
- The parametric Q limits stay defined for extreme residual variances
  (they were NaN, so nothing was flagged): Jackson-Mudholkar below about
  1e-80 or above 1e77, the scaled chi-square below about 1e-162 or above
  1e154. Residual variances between 2^-200 and 2^200 give
  identical results.
- `randomizationTest` returns the right p-value when squared errors leave
  the double range: six equal differences of 1e154 gave p = 0 and of 1e-200
  p = 1; both are now 2/64. Other results are identical.
- `summarizeWorkflow` RPD uses the shared kernel: an exact fit (RMSE 0)
  now gives `Inf` instead of a huge finite ratio from dividing by `realmin`;
  other values agree with `std(y)/RMSE` to rounding.
- Regression metrics no longer depend on the units or on a large common
  offset. These now form their sums of squares per response after an
  exact power-of-two rescale and about a local origin (the first counted
  value), in one kernel:
  - `metrics.evaluate` and `rmse`, `mse`, `mae`, `r2`, `sep`, `slope`,
    `syx`, with and without `SampleWeights`;
  - `metrics.regressionStatistics`: Summary, ByBatch, bootstrap intervals,
    SpecimenSummary and the pooled repeatability SD;
  - the component-path scorer of `plsPathSearch` and `crossValidate`;
  - the per-response statistics stored with fitted regression models and
    shown by `plot.predicted`, the inspectors and the model reports, and
    `BiasCorrectedRegressor`'s calibration RMSE before and after;
  - the RMSE, bias and ±2 SD limits of `plot.residuals`, and the cohort
    RMSE and bias of `plotting.plotRegressionResiduals`;
  - `validation.assessMethodPerformance`: overall and per-level bias, RMSE,
    SD, RSD, the future-error interval and the least-squares agreement
    line;
  - `screenPLS`: RMSEC, RMSECV, SEP, R², slope and Syx, the unweighted
    bias, the fold RMSEs and their standard error (`RMSECVTolerance="1se"`).

  The agreement line is fitted per response in the frame with the smaller
  rounding bound: through the errors (slope = 1 + slope of e on y, no
  cancellation when the predictions track the reference) where
  max|e| ≤ max|P − P₀|, otherwise on the predictions directly (shrunk
  predictions, much smaller units, or a bias large against their spread,
  where e = P − Y is rounded at the bias's scale). Slope, intercept and
  Syx of a response come from the same frame. A standard deviation
  with no degrees of freedom left (weighted, nEff ≤ 1 or ≤ 2) is NaN,
  never complex. Each response keeps its own scale and its own valid
  pairs; missing pairs, zero weights, the effective count, the n − 1 and
  n − 2 divisors and the constant-reference conventions are unchanged.
  - Extremes: on the seven-row agreement fixture (reference −3…3, errors
    1 −1 0 2 0 −1 1) the report RMSE was 0 at a unit multiplier of 1e-170
    and Inf at 1e160, SEP 0 or Inf, and R², slope and Syx NaN (also from
    `r2`, `slope`, `syx`); they now equal the closed forms to rounding. With
    a common offset of 1e15, Syx was 1.21963109177 instead of
    √(52/35) = 1.21889880044 (2e-9 off at 1e12); it is now exact to
    rounding, as is the intercept on this fixture. An MSE that itself lies
    outside the double range still overflows or underflows.
  - Ordinary scale: bias is unchanged (identical bits) and RMSE, MSE, MAE
    and SEP change in the last digit (relative change at most 4.4e-16 in a
    NumPy emulation over 2,000 random cases). Slope changes by at most
    1e-15; R² by up to 2e-13 relative, only where R² is near 0; Syx by up
    to 4e-12 relative on tight fits (predictions that track the
    reference closely), where the old formula lost digits: against exact
    rational arithmetic the new Syx error is at most 6e-14, the old one up
    to 4e-12. A near-zero intercept can change by about 1e-15 of the
    response scale.
  - Biased predictions: with P = 10¹² + 0.8·x + e on irregular 0.01-scale
    data, a slope through the errors would be 0.71250340539 instead of
    0.71257362496 (0.78712 instead of 0.71522 at 10¹⁵); the direct frame
    matches exact rational arithmetic to the last digit.
  - `screenPLS` now treats an exactly constant reference as constant when
    averaging R², slope and Syx over responses (one ulp of rounding in the
    mean used to make it look variable).
  - Not changed: the Deming line, cluster-robust intervals and lack-of-fit
    test of `assessMethodPerformance`, the pseudo-univariate line of
    `metrics.limitOfDetection`, the squared-error losses of
    `pairedModelComparison` and `randomizationTest`, the score-relation
    statistics of `plotting.InnerRelationsPlot`, the spectral RMS of
    `plot.transfer`, and internal selection criteria (CARS, random-forest
    OOB error, MCCV outlier map).
- Trimmed score regression (`MissingX="tsr"` of `PCA` and `PLS`, and the
  EM default for gapped input) in the deficient case, when the observed
  variables cannot determine all A scores. The minimum-norm estimate came
  from `pinv` of the Gram matrix Z'Z (Z = F(O,:)'·R*), which squares the
  condition number and dropped measurable directions with singular-value
  ratios below about 1e-8. It is now `pinv(Z')` applied directly, and, with
  fewer observed variables than components and both R* and F(O,:) of full
  rank |O| (`rcond > 1e-12`), the equivalent observed-space solve by thin
  QR of F(O,:)'. Same result in exact arithmetic; the full-rank path is
  unchanged (bit for bit) and `patworks:missing:IllConditioned` is raised
  exactly as before. Example (`TrimmedScoreRankTest`): orthogonal Hadamard
  contrasts with a 1e-4 copy of the second, observing columns 1 and 4 of a
  three-component model: PLS prediction 0.25 → 2.25 (the conditional
  response), PCA reconstruction [3 0 0 0] → [3 2 0 2e-4]. Results change
  only for warned (deficient) patterns whose trimmed map has a singular
  value ratio between about 1e-15 and 3e-8, or, in the QR case, below that.
- `RobustPCA` and the internal ROBPCA kernel on data of exact rank
  `NumComponents` on a constant baseline (`Alpha < 1`, `UseMCD=true`, k ≤ 20, k
  < n/5). The initial rank reduction counted the rounding of entries stored on
  the baseline (of size eps(baseline)) as extra dimensions, and FAST-MCD
  standardised their scatter, so score distances, flags and `Rank` changed with
  the offset. The rank is now lowered to k when σₖ₊₁ and every centred column's
  discarded part are within the entries' rounding (8·√n·eps(max|X(:,j)|) per
  column). In an external review (40 × 50, rank 2, variation 0.01, three seeds)
  the old rule gave ranks up to 8 at offsets 1 to 10 with up to 167 FAST-MCD
  near-singular warnings per fit, score-distance changes up to 1.19 and up to
  two flipped flags; the new rule gives rank 2, no warnings and changes ≤
  2.4e-14. The route can change too: where the old spurious rank was above 20
  or at least n/5 (e.g. 33 to 39 at offset 100 in that review), the fit moves
  from projection pursuit to FAST-MCD (`Metadata.Route` "projection-pursuit" →
  "mcd"), and with it h (`RobustSubsetSize`), `NumDirections` and the refined
  subset. Data of higher genuine rank, noisy data, `Alpha=1` and `UseMCD=false`
  are unaffected. `RobustPLS` runs ROBPCA on [X Y] with k = max(A,
  min(jointRank, max(A+q, 10), floor(n/2))), jointRank counted by the old rule;
  it is affected only when jointRank > max(A+q, 10) or jointRank > floor(n/2)
  (so k < jointRank) and [X Y] is of rank k up to rounding, e.g. [X Y] of
  genuine rank 10 on an offset with n = 60, A = 9, q = 1 (old jointRank 11 at
  offsets 1 and 10, 31 at offset 100). The decision is made per stored column,
  so it is not invariant under rotation of the variables. Known limitation
  (documented in `docs/MODELS.md`): subtracting a reference row after storing a
  large offset still changes flags under both rules.

## [1.1.0] - 2026-12-16

### Highlights
- **Spectral repeatability and reproducibility.**
  `validation.assessSpectralPrecision` estimates scan, preparation, day,
  analyst, instrument and laboratory components at every wavelength and,
  through a fixed model, for the reported result. It plans scans and
  preparations per result (floor, cost-optimal allocation, a decision
  against `TargetSD`), checks the 1/m averaging assumption, contrasts
  conditions such as static and moving presentation, and adds per-material
  estimates, per-wavelength intervals and an HTML/CSV report
  (`plotSpectralPrecision`, `writeSpectralPrecisionReport`,
  `demoSpectralPrecision`).
- **Raman cosmic-ray removal and detector noise.**
  `preprocessing.removeCosmicRays` compares acquisitions of the same
  material (two: robust pair method; three or more: replicate peers; the
  owner's UBS rule kept as a reference) under one noise model,
  var = Gain*counts + ReadVariance, and sends what it cannot resolve to
  review. `preprocessing.estimateDetectorNoise` estimates the read
  variance from repeated darks and the gain from replicate spectra
  (photon transfer) with flicker checks (`demoCosmicRayRemoval`).
- **Model challenge studies.** `validation.challengeModel` applies shift,
  gain, baseline, broadening, noise or combined disturbances to the raw
  spectra of a fitted procedure in both directions, reports the
  contiguous passing range and the failures its T² and Q diagnostics miss;
  `compareChallenges` disqualifies a procedure that fails a mandatory
  range before ranking by nominal RMSEP; `plotChallenge` draws it.
- **Process data.** `monitoring.kalmanFilter` (with `kalmanModel` for
  irregular sampling) and `monitoring.alignMeasurements` (lag, window,
  overlap weights, audit trail and causal availability of assays)
  (`demoKalmanFilter`).
- **Reproducible Workbench studies.** Replay checks the validation rows,
  sample weights and options of an accepted CV, splits and supplied fitted
  models; `exportStudy` writes a portable bundle and
  `app.replayStudy` re-runs and verifies it.
- Also since 1.0.0: inspector parity in Explore and Diagnostics, 2-D tuning
  in the Model and Classification windows, held models and interruptible
  method performance in Validation, RotatedPCA and SparsePCA in Explore.
- Upgrading: nothing was removed. `assessMethodPerformance` warns
  (`patworks:validation:NestedIdentity`) when a Preparation label is reused
  across days or labs; its numbers are unchanged.

### Added
- `assessSpectralPrecision` options `ByMaterial` (the estimator run on each
  material alone within each condition: `ByMaterial.Components`,
  `.Precision` and `.Response` with a `Material` column, and a
  `Homogeneity` summary of the largest/smallest material variance per
  source with an interval check for responses; the pooled tables are
  unchanged) and `SpectralIntervals` (parametric bootstrap `Lower`/`Upper`
  SD spectra for every source and scope, vectorised over blocks of
  channels bounded by `MaxMemoryMB`, using the response bootstrap's draws
  scaled per channel, so a channel equal to the response reproduces its
  interval and the result does not depend on the block size; pointwise,
  not simultaneous). `Components` and `Precision` gain `Lower`/`Upper`
  columns, NaN unless requested.
- `patworks.validation.writeSpectralPrecisionReport(R, FOLDER)`: HTML
  report with CSV tables (design, components, precision, SD spectra,
  planning, recommendation, averaging check, contrasts, exclusions,
  responses and per-material tables), the `plotSpectralPrecision` figures,
  settings and the MATLAB result, written into a new or empty folder only.
- Portable, verifiable study export from the app workflow:
  `exportStudy(ws, folder)` of `patworks.app.WorkflowState` writes the
  script (`generateCode`), the original data or, with `CopyData=false`, only
  its SHA-256 fingerprints (spectra, axis, responses, SampleIDs and roles,
  also per row) and the location and hash of the `Sources=` files, the
  values of the current stages, the CV predictions and fold scores, the
  Diagnostics and Validation tables, and a manifest (MATLAB and PATworks
  versions, curation with reasons, stage status, ordered split memberships
  with gap rows, seeds, resolved `crossValidate` options with sample
  weights, recipe, selection and model code, CV score, reference predictions
  and the hash of every file). Stale stages are marked and not exported as
  current; an occupied folder is refused (`patworks:app:StudyExists`) and
  the bundle is written to a temporary folder, manifest last.
  `patworks.app.replayStudy(folder)` runs it again (also after a move) and
  stops at the first mismatch with a named error that says what differs and
  how to recover (`StudySourceRows`, `StudyAxis`, `StudySamples`,
  `StudyResponse`, `StudyScript`, `StudySplits`, `StudyPrediction`,
  `StudyScore`, `StudyFileChanged`). Design note:
  docs/design/WORKBENCH_EXPORT.md.
- Demos `demoKalmanFilter` (a simulated in-line API trace with a step and a
  measurement gap: the filter against raw values, persistence and a moving
  average, with Q chosen on a development run and judged on a separate run,
  and misspecified Q or R) and `demoCosmicRayRemoval` (simulated Raman
  acquisitions in counts: `Method="pair"` repairs and reviews,
  `Method="replicates"` on a triple, `HampelFilter` clipping a narrow band and
  `Method="ubs"` after a gain change, with SigNu the read-out noise variance).
- `patworks.validation.assessSpectralPrecision`: repeatability and
  reproducibility of spectra at every wavelength and of the results a
  fixed model predicts from them. It reuses the pair-contrast estimator of
  `assessMethodPerformance` (the shared `contrastDesign` moved to its own
  internal file; scalar results are unchanged), vectorised over channels,
  and reports signed (unconstrained) and nonnegative components side by
  side, a design audit (aliased and unsupported effects, projected scan
  counts), traced exclusions, a planning grid over scans and preparations
  per result with the floor, cost-optimal allocation and a decision
  against `TargetSD`, an averaging check for correlated rescans, and
  signed condition contrasts on matched materials. Projecting every scan
  through the model keeps the cross-wavelength covariance (`b'Σb` for a
  linear model). `plotSpectralPrecision` draws it; `demoSpectralPrecision`
  walks a static versus moving powder study. Checked against closed forms,
  `assessMethodPerformance` and an independent NumPy port
  (`tests/fixtures/make_spectral_precision_fixture.py`). Design note:
  `docs/design/SPECTRAL_PRECISION.md`.
- `patworks.monitoring.kalmanFilter(Z, F, H, Q, R, x0, P0)`: a discrete
  linear Kalman filter for supplied model matrices at a fixed sampling
  interval, in base MATLAB. `x0` and `P0` are the estimate before the first
  row (each step predicts, then corrects). NaN marks a missing value: a row
  with nothing observed only predicts, a partially missing row is corrected
  with its observed channels (rows of `H`, rows and columns of `R`). Returns
  prior and posterior states and covariances, innovations and their
  covariances, gains, an `Updated` flag per step and `FinalState`, which
  continues the filter exactly (a split run equals one run bitwise). Joseph
  form covariance update, Cholesky solves, symmetrised covariances; errors
  `patworks:monitoring:KalmanDimensions`, `KalmanCovariance`,
  `KalmanObservations`, `KalmanSingularInnovation`, `KalmanNonFinite`.
  No smoothing, noise estimation or nonlinear filters. Checked against the
  hand calculation of a scalar filter and an independent NumPy filter
  (`tests/fixtures/make_kalman_fixture.py`); design in
  `docs/design/KALMAN_FILTER.md`, guide section in `docs/MONITORING.md`.
- Irregular sampling in `patworks.monitoring.kalmanFilter`: options `Times`
  (numbers in seconds, durations or datetimes; finite, strictly increasing)
  and `InitialTime` (the time of `x0` and `P0`, required with `Times`), with
  `F` and `Q` as function handles of the interval (`F = @(dt) ...`,
  `Q = @(dt) ...`), evaluated once per step with `dt = t(k) - t(k-1)`
  (`t(1) - InitialTime` for the first row) and checked every step (size,
  finite, `Q(dt)` symmetric positive semidefinite). Handles without `Times`
  and `Times` with constant `F` and `Q` are errors. With `Times`,
  `FinalState.Time` continues the run exactly. New
  `patworks.monitoring.kalmanModel("randomWalk" | "constantVelocity", q)`
  returns `F` and `Q` of the exact discretisation of a random walk
  (`Q = q*dt`) and a constant-velocity model
  (`Q = q*[dt^3/3 dt^2/2; dt^2/2 dt]`). New errors
  `patworks:monitoring:KalmanTimes`, `KalmanTimeOrder`,
  `KalmanInitialTime`, `KalmanModel`. Delayed or out-of-sequence assays
  remain out of scope. Without `Times` every result is unchanged. Checked
  against a step-by-step NumPy recursion on irregular times
  (`tests/fixtures/make_kalman_irregular_fixture.py`).
- `patworks.preprocessing.estimateDetectorNoise` measures the detector noise
  model `var(counts) = Gain*L + ReadVariance` for exported counts.
  `Method="darks"`: from k >= 2 repeated darks, the per-channel variance
  across repeats (fixed-pattern offsets cancel), cosmic-ray hits flagged
  against the median of the other repeats from a robust chi-square-calibrated
  start (consistency constant (k-1)/median(chi2(k-1))), `ReadVariance` (read
  noise plus dark-current shot noise at that exposure) as the mean over clean
  channels with its standard error, degrees of freedom and per-channel
  spread, and the mean dark. `Method="photonTransfer"`: from repeat
  acquisitions of a stable material at one or more levels (`Groups`, `Dark`),
  a gamma-GLM fit of the per-channel variance on the mean level by
  iteratively reweighted least squares (slope `Gain` in counts per
  photoelectron, intercept `ReadVariance`, or `ReadVariance=` fixed from
  darks), excluding cosmic-ray channels by their chi-square tail
  (`Threshold`) and saturated ones (`SaturationLevel`), with approximate
  standard errors and two checks for multiplicative noise (source flicker,
  drift) reported as warnings: a quadratic curvature term and a chi-square
  test of each acquisition's scale against its group mean. The result goes
  to `removeCosmicRays(..., NoiseModel=n)`. Errors
  `patworks:preprocessing:DetectorNoise*`. Checked against an independent
  NumPy implementation and simulated detectors with known gain and read
  variance (`tests/fixtures/make_detector_noise_fixture.py`); design in
  `docs/design/COSMIC_RAY_REMOVAL.md`, section 8.
- `patworks.preprocessing.removeCosmicRays(X, Groups)` repairs Raman
  cosmic-ray spikes by comparing repeat acquisitions of the same material,
  channel by channel and only within explicit acquisition groups (a matrix or
  a `SpectralData`, whose `Samples` column can name the groups). Pairs
  (`Method="pair"`, the default for two rows): a symmetric robust gain and
  offset, a Poisson-plus-read-noise model with the noise of both rows
  (`Gain` in counts per photoelectron and one read-noise variance in
  counts^2, given as `ReadVariance`, as `ReadNoise` (its square root) or as
  `SigNu`, or both from `NoiseModel=`), a global compatibility check (`MaxNoiseRatio`,
  `MaxFlagFraction`) that refuses broad mismatches, replacement of narrow
  positive excursions (`Threshold`, `Width`, `MaxEventWidth`) from an
  unflagged, unsaturated donor (`SaturationLevel`), and review flags with the
  original kept for anything ambiguous (a band in one acquisition only, a
  flagged or saturated donor). Three or more rows (`Method="replicates"`):
  each row against the median of its peers with a model noise floor, repaired
  per row from the clean peers; a median aggregate is reported separately.
  `Method="ubs"` reproduces the owner's upper-bound-spectrum rule with an
  exact, deterministic search of its scale (no Global Optimization Toolbox),
  including its documented limitations (a clean gain change flags every
  channel); `SigNu` is the detector read-noise variance in counts^2, and the
  bound takes the detector gain, `cB + 3.5*sqrt(Gain*min(A, cB) + SigNu)`
  (with the default `Gain=1` exactly the original rule). Rows of a group are
  ordered by row number with the default `ScanIDs`, by value for numeric IDs
  and as text otherwise; the first row of a pair is A. Returns the original, masks, donors, scales, limits, events,
  changes and per-scan dispositions; `DetectOnly=true` changes nothing.
  Errors `patworks:preprocessing:CosmicRay*`. Design:
  `docs/design/COSMIC_RAY_REMOVAL.md`; tests against an independent NumPy
  reference (`tests/fixtures/make_cosmic_ray_fixture.py`).
- `patworks.monitoring.alignMeasurements` pairs samples and assays with the
  scans that represent them, from ordinary tables (`RunID`, `ScanID`,
  `ScanTime`, optional exposure intervals; `RunID`, `SampleID`,
  `SampleTime`, optional `AvailableTime`, `Role`, `Value`). Matching stays
  within a run; `CorrectedTime = SampleTime - Lag` and the window
  `[CorrectedTime - W/2, CorrectedTime + W/2)` includes its start and
  excludes its end (35 s lag, 10 s window: a sample at 100 s uses [60, 70)
  s). `Aggregation="mean"` (equal weights) or `"overlap"` (exposure overlap),
  coverage, `MinScans` and `MinCoverage`; matches with inadequate support and
  unmatched samples are kept with a reason. Returns `Matched`, an `Audit` of
  every contributing or excluded scan, the weight matrix and, with
  `Values=`, the weighted mean per sample. `Causal=true` adds `UsableFrom`
  (later of result availability and the last contributing scan; usable by a
  prediction only strictly after it, as in `replayReferenceRun`) and an
  `Availability` table per prediction time. Numeric (`TimeUnit`), duration
  or datetime clocks; mixed clocks, duplicate scan times and times that do
  not increase with `Sequence` are errors (`patworks:monitoring:AlignClock`,
  `AlignDuplicateTime`, `AlignReversedClock`). Design:
  `docs/design/MEASUREMENT_ALIGNMENT.md`.
- docs/MONITORING.md states that `movingBlockSD` blocks count scans, not
  time (a block can span a gap; time stamps are not checked). Behaviour
  unchanged.
- `patworks.validation.challengeModel`: challenge study of one fitted
  procedure on a declared held-out set. A shift (in axis units, linear
  interpolation, lost edge channels reported, never extrapolated or
  wrapped), gain, baseline offset or tilt is applied to the raw spectra
  before the unchanged pipeline and swept in both directions; size 0
  reproduces the original predictions exactly. Per size: predictions,
  change from nominal, bias, RMSEP, worst sample, failed samples against a
  prespecified `MaxAbsChange` or `MaxRMSEP` limit, T² and Q alarms of the
  fitted model (`CalibrationX=`), silent failures, abstentions and coverage
  with their denominators; the contiguous passing range on each side of
  nominal (a later pass never bridges a failure; no failure = unresolved).
  A NaN or Inf prediction is a failed scan that is not covered
  (`NumNonFinite`) and fails its size whatever `MinCoverage`.
  `patworks.validation.compareChallenges` disqualifies a procedure that
  fails any size in `MandatoryRange` before ordering by nominal RMSEP.
  Guide: docs/UNCERTAINTY.md; design: docs/design/MODEL_CHALLENGE.md.
- `challengeModel` adds `"broadening"` (Gaussian line shape of FWHM `s` in
  axis units, kernel truncated at 8 SD and renormalised at the axis ends,
  no wrap or extrapolation; edge channels with more than 0.1 % of the
  kernel outside the axis reported in `EdgeChannelIndex` and
  `Summary.EdgeChannels`), `"noise"` (Gaussian noise of SD `s`, one draw
  per repeat from the local seeded stream shared by every size) and
  `"combined"` (`Combination=struct(...)`: components on one severity scale,
  applied as broadening, shift, gain, offset, tilt, noise). `NumRepeats`
  repeats the noise draws; each size is judged on the `RepeatQuantile`
  quantile of its per-repeat criterion (`RepeatCriterion`,
  `Summary.CriterionMean`, `CriterionUpper`), counts are pooled over the
  repeats (`NumEvaluations`), and repeat 1 equals the single-repeat study,
  so every existing result is unchanged. `Summary` also gives the failure
  and T²/Q alarm rates. `patworks.validation.plotChallenge` draws the
  response curve (limit, contiguous passing range per side, failures by
  detection, abstentions) and the failure and alarm rates.
- `patworks.app.Explore` closes the PCAInspector gaps of
  `docs/design/INSPECTOR_PARITY.md` (18-21):
  - `Model=` shows a PCA, RotatedPCA or SparsePCA fitted before (or a
    fitted Pipeline ending in one) as it is: no refit, its own scores,
    loadings, explained variance and ellipse; only `HotellingT2` and
    `QResiduals` are fitted, on the calibration rows. The controls and
    methods that would refit are off (`patworks:app:GivenModel`); a model
    of another kind, unfitted, of another width or with one component is
    refused (`patworks:app:ModelType`, `NotFitted`, `FeatureMismatch`,
    `ComponentCount`). The code reads it as an input first (`pcaFitted =
    model;`; `ModelName=` must be a valid name other than the data's,
    `patworks:app:ModelName`), `result(app).PCA` is `[]`. A whitened PCA
    is drawn with its raw scores, on the scale of the ellipse and T².
  - Lower plots `"qcontrib"` and `"t2contrib"`: the Q and T²
    contributions of the selected sample from
    `patworks.diagnostics.modelContributions` (as the Diagnostics window),
    whose squares sum to its Q and T², against the largest calibration
    amplitude.
  - Lower plot `"lvpath"`: the selected sample's Q and T² with 1 to A
    components (`patworks.diagnostics.latentDiagnostics`), each over the
    limit `HotellingT2` and `QResiduals` set with that many components (T²
    for a new sample on the model's training rows, Jackson-Mudholkar Q of
    the calibration residuals); at A the influence plot's limits. PCA only (rotated and sparse components
    are not nested; the plot says so).
  - `Confidence=` and **Limits (%)** (`setConfidence`, validated in (0,1),
    `patworks:app:Confidence`): the T² ellipse, both limits, the count
    beyond a limit and the component path at that level, as an undoable
    edit carried by the code (`HotellingT2(pcaFitted, Confidence=0.99)`,
    also in the commented figure lines), the Workbench script and
    `result(app).Restore`; a Restore without it opens at 95 %. At the
    default 95 % every number and the code are as before.
  The gallery gains `explore-fitted-contributions` and
  `explore-component-path`. Internally, `QResiduals` takes the residual
  eigenvalues of its parametric limits from
  `outliers.internal.residualEigenvalues` (the same operations; no number
  changes), which the component path also uses.
- Diagnostics window: the PLSInspector views not picked for v1.0
  (`docs/design/INSPECTOR_PARITY.md`). The inner relation shows the test
  and validation rows with a reference, projected into the fitted model,
  and the least-squares line of the calibration rows; **Inner y scores**
  (`setYScoreMode`) picks the `YScoreMode` of `plsInnerRelations`
  ("projection" is the inspector's `getYScores`). New lower plots: X
  weights and X rotations, the residual distribution (density histograms
  on one set of bins, the normal curve of the calibration mean and SD),
  Cook's distance of the selected calibration row for every number of
  components (`regressionInfluence`, conditional) and every model-input
  spectrum by cohort. New sample maps: Q against the y residual with the
  Q limit, and a free scatter of any two numeric columns of the table or
  the samples, coloured by a third (`showDiagnostic`,
  `DiagnosticColumns`, `DiagnosticAxes`). `summary(app)` returns the
  model, its steps (`StepNames=`), the variance per LV and its totals,
  the limits and `summarizeWorkflow`. All are views: `result(app)` and
  `generateCode(app)` are unchanged. Left out, with their reasons in the
  parity table: the 3-D triage, the several-component inner-relation
  grid, statistics by batch with bootstrap intervals (a Validation window
  feature) and the one-call figure export.
- 2-D tuning in the Model and Classification windows: a model with a
  second tuning parameter (LS-SVM and SVM-DA with the rbf kernel:
  `KernelScale` beside `Gamma` or the box constraint C) cross-validates
  every pair of two grids (`setTuning2D(app, true)`, **2-D: also tune …**;
  `setGrid2`, `setValue(app, value, value2)`, `stepValue2`, ↓ ↑) and shows
  the CV score as a heatmap with a colour bar, the lowest pair marked and
  the chosen pair framed; a click on a cell (on release, so a drag still
  pans) chooses the pair, a double-click only resets the view (the pick of
  its first click is withdrawn, undo history and unsaved mark included),
  and the info line notes a lowest pair on the edge of a grid. Every cell is `crossValidate` of the whole
  `Pipeline`, refitted in each training fold; `result(app).Curve` has one
  row per pair and the generated code loops over `ndgrid(grid, grid2)`
  (`isequal` to the result). A setting that leaves the second parameter
  without effect (a linear kernel) turns it off as an undoable change.
  New properties `Tuning2D`, `Grid2`, `Value2`, `TuningName2`; the error
  `patworks:app:NoTuning2D`. The default window (one parameter,
  `KernelScale="auto"`), its result and its code are unchanged. New
  gallery states `model-lssvm-2d` and `class-svmda-2d`, also in the
  layout stability test.
- Validation window: **Hold this model** (H, `holdModel(app)`,
  `releaseModel(app)`) makes the model validated the baseline of Compare,
  as an undoable change carried by `result(app).Restore`; reopen the
  window on another model of the same data with that Restore to compare
  the two on the same cohort rows (and, for classifiers, McNemar's test of
  the two CVs on the same splits; a held CV on other splits only refuses
  that test, with its reason). A held model from other data, or of another
  kind, is refused (`patworks:app:HeldData`, `patworks:app:HeldModel`).
  The generated code reads it as an input (`HeldName=`, `HeldCVName=`).
- Validation window: **Stop**, Esc and Ctrl+. interrupt a running
  assessment (`cancelRun(app)`) between bootstrap draws; nothing of it is
  kept and the status bar says it stopped.
- `validation.assessMethodPerformance(..., InterruptFcn=fcn)`: an optional
  hook, asked before each condition and after every bootstrap draw, that
  stops the call (`patworks:validation:Interrupted`). Without it, or with
  one that never stops, the results are identical.
- `patworks.app.Explore` offers RotatedPCA and SparsePCA next to PCA, UMAP
  and t-SNE (`Method="rotatedpca"` or `"sparsepca"`, `setMethod`). The
  chosen latent model drives every view: its scores with the 95 % T²
  ellipse, its loadings (sparse loadings name their nonzero count), T² vs Q
  (`HotellingT2` on the full covariance of the correlated scores; for a
  rotation T² and Q equal the PCA's, the subspace is the same) and the
  explained variance: per rotated component the variance of its scores
  (the cumulative sum is the PCA's), for sparse PCA the adjusted variance
  of Shen & Huang (2008) that `SparsePCA.ExplainedVarianceRatio` gives.
  The settings form edits the rotation (`Rotation`: varimax, quartimax,
  equamax, parsimax or an orthomax `Gamma`; Kaiser `Normalize`) and the
  sparsity (`L1Bound`, 1 to √p of the variables the model is fitted on,
  after the recipe; a bound too large for a narrower recipe or Restore is
  clamped with a note in the status bar); `Gamma` is editable only with
  `Rotation="gamma"`; `setOption` takes text and true/false for them. The
  Workbench's Explore stage and its script name the rotated or sparse PCA.
  `result(app).PCA` and `Fitted` hold the RotatedPCA or SparsePCA, and
  `generateCode` writes it. `Explore.maps()` gains a `Latent` column.
  Explore's plot titles and info lines are now TileHeader text and its
  scatter legends sit inside the plots, in the corner the points leave
  clearest (it follows zoom and pan), so a title that follows the
  method never moves the layout; `AppLayoutStabilityTest` checks the
  `explore-sparse-pca` gallery state, and the gallery gains
  `explore-rotated-pca`.
- `decomposition.RobustPCA`: `OrthogonalSpan` and `OrthogonalRoundingLevel`
  properties; `regression.RobustPLS`: `OrthogonalSpan` (see Fixed). Models
  saved by 1.0.0 load with an empty span (and, for RobustPCA, a level of
  0).

### Changed
- `assessSpectralPrecision` rejects reused labels of nested factors with
  `patworks:validation:NestedIdentity`: a Preparation ID under more than
  one Day or Lab, or a Day ID under more than one Lab (labels
  1..3 reused on every day merged distinct preparations and corrupted
  every component; use compound IDs such as "Day1-P1"). Analyst and
  Instrument are not checked (a preparation scanned on two instruments is
  a crossed design). `assessMethodPerformance` warns with the same
  identifier and its results are unchanged. Without a Model the planning
  quantity is named `"RMS over channels"` (was `"Mean over channels"`): it
  is the root-mean-square SD over channels.
- CI (developer tooling, not shipped): `tools/probeAppLayout` and
  `tools/renderAppGallery` capture app windows with the new
  `tools/exportAppRetrying`, which retries `exportapp` at most twice
  (drawnow, 0.5 s pause, a line in the log) when it throws
  `MATLAB:ui:figure:ExportUnsuccessful`, an intermittent failure of the
  Windows runner. The image comparisons and layout checks are not retried.
- CI (developer tooling, not shipped): the full suite runs in three shards per
  OS (`ciValidate(Shard=K,ShardCount=N)`, partitioned by `tools/ciShards.m`
  from measured class times). Code Analyzer runs once per OS, and a final job
  merges the shards' coverage and enforces the coverage floors
  (`tools/mergeCoverage.py`). `HelpContractTest` reads the help contract once
  per class instead of once per case (it re-parsed every public file 783
  times, a third of the suite's time).
- Packaging: `docs/history` (release records and retired plans) no longer
  ships in the `.mltbx`, like `docs/design`. The shipped guides that linked
  to it link to its GitHub copy instead (the demo-plan link in
  `examples/README.md` is gone; `SKILLS.md` points to `CHANGELOG.md`), and
  `PackagingManifestTest` and `smokePackagedToolbox` refuse it in the
  package.
- Tests (not shipped): `DemoNumbersTest` checks the numbers five registered
  demos report (cross-validation designs, experimental design, scaling,
  resampling metadata, intensity units) against NumPy references, closed
  forms and stated statistical bounds; `DemoSmokeTest` still only checks that
  every demo runs. `AppWorkflowScriptLinesTest` covers the Explore lines of
  `WorkflowState.generateCode` (PCA settings, calibration fit, T² and Q
  limits, selected scans counted in the curated data, stale Explore) and
  the comment-only Diagnostics and Validation notes. The three slow
  conformance recipes now state why in `slowReason`. `runScreen` names the
  loop indices of its classification branch apart from the regression
  loops (Code Analyzer warned of shared loop indices; the two branches never
  both run, so rankings were not affected).

### Fixed: numerical results change
Numbers below are from NumPy emulations of the algorithms (classical or
simplified robust centres and loadings), not from MATLAB runs; the
regression tests in `RobustCoreTest`, `NativeRobustModelsTest` and
`SampleDiagnosticsTest` check the same cases in MATLAB.

- Orthogonal distances (OD) of `RobustPCA`, the internal ROBPCA kernel and
  `RobustPLS` on rank-deficient data. When the rows that define the model
  (all rows for `Alpha=1`, else the MCD reweighted rows or the refined
  subset; for RobustPLS those of the joint ROBPCA) have rank exactly A, the
  model's projector is the identity on their span in exact arithmetic. The
  model now stores that span (`OrthogonalSpan`), puts its centre on it (a
  change at rounding level) and reports as OD the distance to it,
  ‖d − (dB)B'‖, which equals the model's OD in exact arithmetic. An OD at
  most 64·eps·(√p·m + s·Σⱼ|cⱼ|/σⱼ) is rounding and counts as 0, then is
  compared with the cutoff, in the fit's `OrthogonalCutoff`, `InlierMask`,
  `diagnostics`, `sampleDiagnostics` and ROBPCA's refinement. Here m is
  the largest entry touched, c = dB, σ the singular values of the defining
  rows and s their SVD backward error (docs/MODELS.md). Without a span (data
  of rank above A) the OD is the model's and its rounding level
  64·√p·eps(m)·(1 + ‖RP'‖₂), and nothing changes beyond that.
  - `RobustPCA`: the tolerance was 64·eps(max|x − x̄|)·√p, and a row was an
    orthogonal inlier when OD ≤ cutoff + tolerance. On exact rank-A data
    with an offset or a poorly conditioned span the rounding of training
    rows exceeded it. In emulations of the test design (40 rows, 6
    variables, rank 2, magnitudes 1e-3, 1 and 1e3, offsets up to 6 times the
    magnitude, score SDs 2 and 0.01) training ODs reached 500 times the old
    tolerance and up to 4 of 40 training rows were flagged as orthogonal
    outliers. Now the largest in-span OD is 0.011 of its rounding level,
    `OrthogonalCutoff` is 0, no training row is flagged, and a row off the
    span by more than its rounding level is flagged with its full
    distance.
  - Gross outliers: the robust centre starts from the mean over every row.
    With 92 rows of exact rank 2 and 8 outliers of size 1e6, its rounding
    off the span put every clean OD (92 of 92, all 20 emulated fits) above
    the rounding level of the intermediate rule; with outliers of size 1e4,
    0 to 92. The centre on the defining rows' span gives at most 0.009 of
    the level.
  - Offset spectra (offset 1, variation 0.01, 50 variables): the rank test
    of the defining rows counted the entries' rounding as rank (3 or 4
    instead of 2 in 19 of 20 emulated sets), so no span was found. The
    threshold now also covers 8·√(Np)·eps(max|x|), the rounding of the
    entries, of the centring and of the centre, which is a corrected
    two-pass mean, m + mean(X − m), so its rounding does not grow with the
    number of rows whatever the summation order. A one-pass mean summed
    sequentially made exact rank-2 data with 5e4 rows and offset 1e8 count
    rank 3; with the two-pass mean the third singular value is below 0.05
    of the threshold. The span is found, the cutoff is 0 and no row is
    flagged.
  - A span is used only when the model's loadings and centre agree with it
    up to rounding (otherwise the model's own OD). With FAST-MCD keeping
    its raw h-subset estimate, the reweighted rows (70 planar rows of 75,
    5 off-plane rows dropped) gave a span 0.014 off the loadings and moved
    the centre by 0.029, so in-span rows with a model residual of up to
    0.11 were reported at OD 0; the defining rows are now the raw subset
    in that case, and the agreement check catches any other mismatch.
  - ROBPCA projection-pursuit refinement: the initial subspace now comes
    from the singular vectors of the centred initial subset, not the
    eigenvectors of its covariance (accurate only to eps·cond² in a weak
    direction), and its rounding level is sized from the original rows,
    not from the centred scores. With 30 clean rows of exact rank 3 in 6
    variables, third direction at 1e-9 to 1e-10 relative scale, and 5 rows
    1% off their span, the 1.0.0 rule dropped up to 2 clean rows; now no
    clean row is dropped and no outlier is taken in.
  - `RobustPLS` (fixes 1.0.0): the OD was the model's ‖d − dRP'‖ with
    tolerance 64·√p·eps(max|x − x̄|) + 2·ρ·‖d‖, ρ = `OrthogonalRoundingLevel`
    the model's worst-case error on the span of a rank-A X. SIMPLS weights
    are accurate only to eps·cond² in a weak direction, so on rank-A X
    with a small last component ρ reaches 1 or more and rows far off the
    span counted as OD 0: not flagged in `InlierMask`/`diagnostics`, not
    "spectral-residual" in `sampleDiagnostics` (`ReducedQ` 0). In
    emulations of `RobustPLS(Alpha=1)` on rank-2 X (40 rows, 6 variables,
    score SDs 2 and s), ρ was at most 2.2e-13 at s = 1, up to 3e-6 at s =
    0.01, 0.01 to 8 at s = 1e-4 and 1e4 to 2e6 at s = 1e-6. A new row 1% of
    the typical row norm off the span (OD 2.1e-2) had tolerance 7.6e-2 at
    s = 1e-4 and up to 1e5 at s = 1e-6. Its OD is now the distance to the
    span and it is flagged. At conditioning 1e5 (score SDs 1 and 1e-5) an
    in-span row with a large weak coordinate had a model OD of 2.6e-3 to 9
    (typical row norm about 2) in 3 emulated fits and now has an OD below
    5e-16; a row 1e-3 off the span is flagged in 20 of 20. The span comes
    from the rows the robust fit keeps, so one off-span calibration row no
    longer removes it. Training rows of a rank-A X were never orthogonal
    outliers. Models saved by 1.0.0 keep their rule until refitted.
  - Data of rank above A (any real spectra): no span, so ODs, cutoffs and
    `InlierMask` are unchanged (the rounding level, far below these ODs, is
    multiplied by 1 + ‖RP'‖₂). ROBPCA's refined subset and loadings, and
    the RobustPLS fits that use ROBPCA, change only at rounding level
    (singular instead of eigen vectors for the initial subspace).
- Diagnostics window, lower plot *Q and T² by components* (`"lvpath"`):
  for PLS and PCR each Q and T² is now divided by the parametric limit of
  that count, as in Explore: the T² limit for a new sample
  a(n²−1)/(n(n−a))·F⁻¹(C; a, n−a) on the n rows the model was fitted on
  (`HotellingT2` `PredictionLimit`) and the Jackson-Mudholkar Q limit of
  the calibration residuals after a components (`QResiduals`), instead of
  the 95 % calibration percentiles of `latentDiagnostics`. At A they equal
  the influence plot's `T2PredictionLimit` and `QCritical`. Legend
  *95 % limit*; the info line names both limits. RobustPLS keeps the
  calibration percentiles (its robust distances have no parametric limit
  by count), named *95 % calibration percentile* in the legend and the
  info line. Beer, PLS of the 40 calibration rows (NumPy emulation),
  a = 1..4: Q limit 1.495, 0.431, 0.235, 0.204 before and 1.629, 0.434,
  0.272, 0.236 now; T² limit 6.45, 6.54, 9.34, 13.03 before and 4.19,
  6.83, 9.27, 11.70 now.

### Fixed
- `removeCosmicRays`: `Method="ubs"` no longer uses a saturated donor
  channel (the event goes to review, `DonorSaturated`); Threshold, Width and
  MaxEventWidth are documented as not applying to it. The replicates
  method's global-mismatch fraction now counts |z|, so a partly occluded
  row is not used as a donor.
- `alignMeasurements`: unmatched samples and those with inadequate support
  are no longer listed as pending in `Availability`.
- `assessSpectralPrecision` planning: with one scan per preparation the
  scan and preparation terms are aliased and the nonnegative fit put
  their sum on one of them, so `FloorSD` was 0, `ScanShare` 1 and the
  `Decision` asked for a few more scans. `FloorSD`, `ScanShare`,
  `RequiredScans` and `OptimalScansPerPreparation` are now NaN unless
  the terms they need are estimable, and the `Decision` asks for rescans
  of a preparation. Designs with rescans are unchanged.
- Explore: the map's and the influence plot's info lines no longer run into
  each other at 1024x768 (each plot is about 250 px wide there). No line
  of their info is longer than 36 characters: it breaks into the fewest
  lines, up to three, at its " · " separators, inside a part at " → " and
  then at spaces (`TileHeader` `InfoLines`/`InfoWidth`, decided by the
  text alone, so the same at every window size). Text that needs more
  ends in "…" (a long recipe; the Apply the recipe label and tooltip give
  it whole). The bold title stays inside the room the layout reserves,
  and both y axes write values in full instead of a ×10⁻³ exponent that
  sat on the info line. The
  influence info line reads "limits from 40 calibration" (was "... 40
  calibration spectra").
- Diagnostics: the sample table is inside the window at 1024x768 and
  1280x800. The hidden help overlay sat in a `'fit'` row that the plots
  spanned, so its wrapped text made the plots taller than the window. The
  overlay now lies over the right of the plots at their height, scrolls
  when the list is long, and sets no row's size in any window. Diagnostics
  and Variable selection keep a plot area at least 640 px high, which the
  default window on a 768 px screen (1280x698) and a 1024x768 window
  still exceed. A shorter window, such as 900x650, scrolls the plot area
  rather than shrinking the tiles until they cannot be read.
- Diagnostics legends are placed by MATLAB. The upper plots' legends used
  MATLAB's `"best"`, which the browser placed while the window was being
  sized. They now go in the corner that the points and curves leave
  clearest, worked out in MATLAB from the data each time they change and
  again after a zoom or pan. The lower plot's legend is made once and gets
  its entries and corner on each draw and after a zoom or pan. Before, it was rebuilt with default sizes by a `legend` call
  on every draw. Its Q and T² contribution axis label is shortened to
  "Q amplitude" / "T² amplitude", because the long label was cut off; the
  info line now says that the squares sum to the table's Q or T².
- Diagnostics and Explore: the model text and the selection text wrap in
  rows of a fixed height that fits their lines, set with the text, rather
  than rows sized by the browser's measurement of the wrapped text.
- `patworks.app.WorkflowState`: the generated script now remakes the stored
  model stage, or it is refused when it would not:
  - `setModel` (and `accept` of a Model or Classification result) compared
    only the training rows of a CV with `ws.Splits`. A CV that scored other
    validation rows was stored, and the script scored the workflow's rows:
    on beer (2-component PLS, train rows 1-24) a CV of rows 33-40 stored
    RMSE 2.29626 while the script replayed 1.61886 (rows 25-32). The
    training, validation and gap rows of `CV.Splits`, its `TrainIndices`,
    `TestIndices` and `PooledSampleIndices`, the fold count and the rows of
    each fold's predictions are now compared fold by fold with `ws.Splits`
    (`patworks:app:CVSplits`, also with `Splits=` naming the workflow's
    splits); a CV that keeps none of its validation rows is refused
    (`patworks:app:CVUnverified`), as is a CV of other responses
    (`patworks:app:CVResponse`).
  - With the CV options read from the CV (`CVOptions=[]`), the script
    dropped its sample weights: five venetian folds with weights 1..40
    replayed the unweighted RMSE 2.54646 instead of 2.30858. The weights
    are now read from `PooledWeights` in calibration-row order (a row
    never validated is written with weight 0, which enters no score;
    weights that cannot be placed are refused, `patworks:app:CVOptions`),
    and `Groups` are written too. Explicit `CVOptions` must hold the
    weights and the `Seed` the CV used (`patworks:app:CVOptions`).
  - A fitted model that is not `fit(model, Calibration, responses(ws))` was
    stored (a fit on y + 10 predicted 10 higher than the script's fit). The
    model is now fitted once more when a new fit is set with current inputs
    and must predict the calibration rows alike (`patworks:app:FittedModel`).
  - `setSplits` stored splits that `crossValidate` refuses (training and
    validation overlapping, a repeated row, row 0, gap rows in training).
    They are now checked by the same rules before anything changes
    (`patworks:app:Splits`); a logical mask is stored as its row numbers,
    numeric indices as given.
  - A regression response that is not a column of `Y` (Response 2 on
    one-response beer) failed with `MATLAB:badsubscript` when y was read.
    `responses` and `setModel` now raise `patworks:app:Response` (or
    `patworks:app:NoResponse` without `Y`); the stages without y still work.

## [1.0.0] - 2026-12-12

### Highlights
- **Numbers change.** Two numerical audits of the core and a final review
  corrected statistics in PLS, OSC, Whittaker baselines, DModX,
  studentized residuals, sample diagnostics, BatchMonitor limits,
  bayesianCLS, limit of detection, design-space Monte Carlo and more.
  Results computed with 0.20 can differ: read "Fixed: numerical results
  change" below before comparing old and new numbers.
- Nine app windows plus the Workbench. One window for each step of a
  calibration: Data, Explore, CV scheme, Preprocessing, Variable selection,
  Model, Classification, Diagnostics and Validation. Every window writes a
  MATLAB script that reproduces its result, and has keys and on-screen
  controls for a tablet with a trackpad and keyboard (MATLAB Online on an
  iPad).
- `patworks.app.Workbench` joins the windows into one
  workflow, marks stages made stale by an upstream change, and assembles one
  script that rebuilds the whole analysis (`generateCode`).
- Sample diagnostics: `diagnostics.sampleDiagnostics` gives the leverage,
  residuals, T², Q and Cook's distance of every sample, with their limits,
  for PLS, PCR, PLS-DA, RobustPLS and KernelPLS (only the statistics
  defined for each); `sampleDiagnosticsSupport` says which and why.
- Classifier validation: the Matthews correlation coefficient
  (`metrics.matthewsCorrelation`, `Scoring="mcc"`) and McNemar's test of two
  classifiers on the same held-out samples
  (`metrics.pairedClassifierComparison`), also in the Validation window.
- Leak-free `monitoring.BatchMonitor`: Q and T² limits are cross-validated
  by default, and the preprocessing is refitted inside each held-out fit.
  Limits are higher than in 0.20; `LimitMethod="resubstitution"` gives the
  old rule.
- Packaging: the `.mltbx` ships the MATLAB documentation browser pages, the
  method catalogue, the plot gallery and the usage skill, and no longer
  ships contributor design notes. Each GitHub release has the toolbox
  attached.
- Upgrading: no option or property was removed since 0.20, and the names
  deprecated in 0.20 still work and warn once per session. The diagnostic
  functions moved from `patworks.inspector` to `patworks.diagnostics` (the
  old names still work), and code that catches their errors must use the
  new `patworks:diagnostics:<Reason>` identifiers (see Changed).

### Added
- `CITATION.cff` (Citation File Format 1.2.0) gives the title, version,
  release date, licence and repository for citing PATworks; it ships in the
  toolbox next to `LICENSE`.
- `patworks.metrics.matthewsCorrelation`: the Matthews correlation
  coefficient of class predictions, (TP·TN − FP·FN) /
  √((TP+FP)(TP+FN)(TN+FP)(TN+FN)) for two classes (Matthews 1975) and
  Gorodkin's R_K, (c·s − Σ p_k t_k) / √((s² − Σ p_k²)(s² − Σ t_k²)), for
  more (Gorodkin 2004); `ClassMCC` gives each class against the rest.
  Undefined cases (all predictions, or all true labels, in one class) are
  NaN, not scikit-learn's 0. `"mcc"` is a metric name of
  `metrics.evaluate`/`definition` (maximised), so `Scoring="mcc"` works in
  `crossValidate`, `gridSearch`, `randomSearch`, `nestedValidate` and
  `plsdaPathSearch`; a candidate whose MCC is
  undefined is recorded as failed. `classificationReport` adds a per-class
  `MCC` column and an overall `MCC` (NaN for a SIMCA membership matrix;
  "not assigned" counts as a predicted class without members), and the
  report table of `patworks.app.Classification` shows both.
- `patworks.metrics.pairedClassifierComparison`: McNemar's test of two
  classifiers on the same held-out samples (two `crossValidate` results on
  the same splits, or two tables with `SampleID`, `Observed`, `Predicted`).
  It reports the discordant counts b and c, the exact two-sided binomial
  p-value, the mid-p value (Fagerland, Lydersen & Laake 2013) and the
  continuity-corrected chi-square for reference, with the accuracy,
  balanced accuracy and MCC of both models and their differences. A sample
  held out more than once is refused (`patworks:metrics:RepeatedAppearances`)
  because its predictions are not independent; with `SpecimenID` the unit
  is the specimen (majority vote of its scans). See
  `docs/PAIRED_MODEL_COMPARISON.md`.
- `patworks.app.Validation` (classifiers): the Statistics table and the
  per-class report show the MCC ("–" where undefined, and for SIMCA's
  membership overall). The Compare view runs McNemar's test of the
  baseline and this model on the cohort rows with
  `pairedClassifierComparison` when the view is computed: b and c, exact p,
  mid-p, and the accuracy, balanced accuracy and MCC of both with their
  differences; the unit is the specimen when replicate scans share a
  SampleID. `BaselineCV=` (and `BaselineCVName=`) tests the two
  cross-validations as well; a repeated cross-validation is refused with
  its message. `result(app).Comparison` gains `Test` "McNemar", `Paired`,
  `Message`, `CVPaired` and `CVMessage`, and the generated code makes the
  same calls. The confusion plots' headings use `TileHeader`.
- `patworks.diagnostics.sampleDiagnostics` now also takes PCR, PLS-DA,
  RobustPLS and KernelPLS (alone or ending a `Pipeline`), with only the
  statistics that are defined for each: PCR has every column (T² and Q of
  its PCA part, N−1 score variances; residuals, leverage and Cook's distance
  of the regression on the scores; `FitIntercept=false` is refused);
  PLS-DA has T², Q, leverage and the residual of the 0/1 indicator of class
  `Response` plus `Class` and `PredictedClass` (no studentized residual, no
  Cook's distance: no published definition applies); RobustPLS has the
  robust score and orthogonal distances, their cutoffs (Hubert & Vanden
  Branden 2003; recomputed at `Confidence` from the training rows) and a
  standardized residual, also as `T2`/`Q` (squared distances); KernelPLS has
  the exact feature-space leverage and studentized residual. Unavailable
  columns are `NaN`; the limits gain `ModelKind`, `Unavailable` (column and
  reason), `TrainingOnly` (columns defined for training rows only) and
  `References`, and `T2CalibrationLimit` and `T2PredictionLimit` (see the
  numerical changes; `T2Critical` is kept and equals `T2CalibrationLimit`). RobustPLS archetypes
  follow the robust outlier maps ("vertical-outlier", "bad-leverage",
  "good-leverage", "spectral-residual", "inlier"). Spectra with `NaN` or
  `Inf` raise `patworks:diagnostics:MissingValues` (also for a PLS fitted
  with `MissingX="em"`, which is supported on complete data). New `Labels=` gives the class labels of a
  numeric matrix for PLS-DA. A Pipeline whose prefix is not deterministic
  and row-preserving now raises `patworks:diagnostics:UnsupportedModel`
  (was `patworks:diagnostics:InfluencePrefix`). PCR and PLS-DA are pinned
  to independent NumPy references in
  `tests/fixtures/sample_diagnostics_reference.json` (the PLS numbers are
  unchanged). `OutlierTriagePlot` accepts PCR through the same kernel.
- `patworks.diagnostics.sampleDiagnosticsSupport(model)`: whether
  `sampleDiagnostics` accepts a model (fitted or not), which columns it
  fills, and the reason for each column it leaves empty, without computing
  anything or raising an error; for the Diagnostics window. See
  `docs/DIAGNOSTICS.md`.
- `patworks.app.Workbench`: one workflow across the app
  windows. The sidebar lists the stages (Data, Explore, CV scheme,
  Preprocessing, Variable selection, Model / Classification, Diagnostics
  and Validation) with their status (not started, done,
  stale in coral, skipped), a one-line summary, Open and Clear; the main
  area is the assembled script (`generateCode(wb)`, read-only). Each window
  opens on the current state (`Curation=`, `Recipe=`, `Splits=`,
  `Restore=`), several at once but one per stage (Open again brings it to
  the front); its hand-off is accepted with the input stamps taken when it
  opened, inside an undoable step, so a result made before an upstream
  change is stored and stale. `reviewFlags(wb, c)` opens Data with the
  current curation merged with a proposal (scans keyed over the original
  data, as `patworks.Curation` keys them). Closing the workbench closes its
  windows (asking about changes not handed back). The workbench fits and
  decides nothing. `WorkflowState/generateCode` now also writes Explore's
  `t2`, `q` and `exploreSamples` (scans keyed over the original data), and
  `WorkflowState` gains the stages `diagnostics` and `validation`
  (`accept(ws, "Diagnostics", r)`, `accept(ws, "Validation", r)`; noted in
  the script as comments; Validation's test predictions record that the
  test rows were seen); Diagnostics' proposal feeds Review flags in Data,
  and Validation gets `TestSeen=` from the workflow. `patworks.app.Model`
  and `patworks.app.Classification` take an optional `Curation=` that only
  names scans (their "scan 2" counts over the original data, as in Data);
  the Workbench passes it. See `docs/APPS.md`.
- `recipeOf(inspector, ID)` on `patworks.inspector.ScreeningInspector`
  returns the unfitted preprocessing `Pipeline` of screened model `ID`
  (default the selected model). It holds the screen's steps in the order
  they were applied, without the final PLS, or is `[]` for a raw model.
  Pass it to `patworks.app.Model(cal, Recipe=recipe)` to continue from a
  screen in the Model window. Refitted on the calibration rows, it gives
  exactly the preprocessed spectra of `fitModel(inspector, ID)`.
- `docs/DIAGNOSTICS.md` has a new section, "Classic inspectors and the app
  windows". It says which window (Explore, Diagnostics, Validation) or
  `patworks.diagnostics` and `patworks.metrics` function covers which task of
  `PLSInspector`, `PCAInspector` and
  `patworks.validation.methodPerformanceApp`. Nothing is deprecated: every
  classic inspector keeps working unchanged and none of them warns.
- `patworks.app.WorkflowState`: the graphics-free record of an app
  workflow, the state behind the Workbench. It keeps the original data and
  its `Curation` (`Data` derived, never stored twice), the splits and their
  `makeSplits` options, the preprocessing recipe and the variable selection
  separately, the task and the model with its fit and CV, stores window
  results with `accept`, and tracks stale stages by input stamps, also with
  several windows open at once (`inputStamps`, `InputStamps=`). It fits
  nothing. `generateCode` writes one script that reproduces every current
  stage (`isequal`), with seeds written out; `save` and `load` use a MAT
  file. See `docs/APPS.md`.
- `patworks.app.Diagnostics`: a window on one fitted model
  and its data that shows what the model can show and says why a view is
  missing. Any model: predicted vs reference and residuals (classifiers: the
  score of one class), cross-validation on request (`Model=`, or `Recipe=`
  plus the catalogue estimator; `Splits=`), and on Compute only
  `permutationImportance` and grouped `permutationShapley` over contiguous
  axis intervals named in axis units (background: at most 64 calibration
  rows drawn with a seed). PLS regression: the `sampleDiagnostics` triage
  (Williams plot, T² vs Q, Cook's distance), Q and T² contributions, the
  LV path and inner relations; other latent models: scores and loadings
  of the fitted object; parameter views read from the fitted object
  (coefficients, dual coefficients and support vectors, k-NN neighbours,
  robust weights, tree importance, boosting loss, ARD length scales, SIMCA
  class distances). Flags with a reason give a `patworks.Curation`
  proposal that is never applied. `Curation=`, `Estimator=`, `Restore=`;
  `result(app)` equals `eval(generateCode(app))`. See `docs/APPS.md`.
- `patworks.app.Diagnostics` closes its gaps: the sample triage for PCR,
  PLS-DA, RobustPLS and KernelPLS with the views each model defines
  (`sampleDiagnosticsSupport`; Williams plot, T² vs Q, Cook's distance) and
  the one-line reason for the others, the latent space labelled by model
  (*PCR · 5 PC T²*), PLS-DA diagnosed for the selected class; SIMCA Q and
  T² contributions of the selected class model; a real class score for
  SIMCA and k-NN, so importance and Shapley values run on it; partial
  dependence and ALE of a picked axis interval on the calibration rows
  (Effects, E; `computeEffects`, `result(app).PartialDependence` and
  `.ALE`, settings Interval, GridPoints, Bins); Esc stops permutation
  importance between groups and a refit Cook's distance between deleted
  rows, and pressing again resumes. Both run in chunks whose combined
  result is identical to the single call the generated code makes.
  A single-response model on data with several responses
  opens (the triage gets the model's own response, `d.response(k)`);
  cross-validation refits on every response the model was fitted on (a
  PLS2 as a PLS2); a classifier's CV toggle is off and says why (no
  out-of-fold class scores); permutation importance says which rows it
  uses (`result(app).ImportanceOn`, *training data: optimistic* without
  held-out rows) and leaves out held-out rows without a class label.
  A model whose outputs do not match the data's responses
  is refused (`patworks:app:ResponseMismatch`) instead of pairing them by
  position; the table order counts the prediction-form |studentized| / 2
  of rows without Cook's distance and RobustPLS's standardized residual;
  a Restore with a refit Cook's distance it cannot reuse opens with
  "conditional" (nothing computed on opening); R is ignored during a run;
  importance of classifiers with numeric or categorical labels compares
  the labels in the type `predict` returns; the T² contributions sum to
  the table's (N−1) T²; a matrix with numeric class labels opens.
- `patworks.app.Diagnostics` gains four PLSInspector features. **Explained
  variance per LV** (lower plot `"variance"`, `app.Variance`): percent of
  the calibration X and Y sum of squares each latent variable removes, and
  cumulative; PLS and PLS-DA the fitted `ExplainedX/YVarianceRatio`, PCR
  its PCA for X and ‖t_a‖²‖b_a‖²/‖Y − Ȳ‖² for Y; other models say why not
  (also a `RotatedPredictor`, whose ratios are R²-weighted unrotated ones).
  **Any score pair with its T² ellipses** (`showComponents(app, [I J])`,
  the Score components spinners, X/Y and Shift+X/Shift+Y): the
  2-component Hotelling ellipses of the calibration scores of the pair,
  dashed the calibration limit (N−1)²/N·Beta⁻¹(C; 1, (N−3)/2) for
  calibration rows, dotted the prediction limit 2(N²−1)/(N(N−2))·F⁻¹(C; 2,
  N−2) for new rows, both named in the legend; RobustPLS one robust
  ellipse (its `ScoreCenter`/`ScoreCovariance` of the pair, χ²(C; 2)),
  KernelPLS none (no T²). `setComponent` no longer moves the scores map; a
  Restore saved before reopens the pair it showed. A rank-deficient PLS
  is labelled *PLS · 3 LV (2 stable)* and its pair and variance view offer
  the stable components only. The Restore's `InputStamp` carries the
  numerics version, so a Restore saved before the stable-component and
  robust-cutoff fixes reopens with its view and decisions but computes
  its tables again. **Multi-select** (`selectSamples(app, rows,
  add)`, `app.Selection`; Shift+click, Shift+drag, A/Shift+A, several
  table rows): ringed in every plot and the table; F flags (U unflags)
  and S explains (at most 32 rows, saying how many were left out) every
  selected sample at once; with an empty reason each new flag gets its own
  statistics and an existing reason is never replaced, and a reason typed
  before the selection grew is kept; the selection is kept by `Restore` (by SampleID and scan
  on other inputs) and is not part of the result. **Residual Q-Q plot**
  (lower plot `"qq"`): the studentized residuals e/(s√(1−h)) of the
  calibration rows against normal quantiles at the Blom positions
  (i−3/8)/(n+1/4), with the line through the quartiles and the selection
  ringed; regression models with a studentized residual (PLS, PCR,
  KernelPLS), a reason for the others. `ScatterView.setSecondCurve` draws
  a second, dotted limit curve with its own legend entry.
- `patworks.diagnostics.sampleDiagnostics`: a rank-deficient PLS (fewer
  stable components than `NumComponents`) is diagnosed with the closed-form
  studentized residual on its stable components (`limits.StableComponents`)
  instead of raising `patworks:outliers:SingularScores`; RobustPLS
  orthogonal distances at rounding level are 0 (as RobustPLS counts them),
  so a rank-A X has no orthogonal outliers and a readable `ReducedQ`.
- `patworks.diagnostics.modelContributions(simca, X, Class=label)`: the Q
  and T² contributions of one class model of a fitted SIMCA (its PCA in
  class-centred, or autoscaled, units); new errors
  `patworks:diagnostics:ClassRequired`, `UnknownClass`, `ClassOption`.
- `patworks.diagnostics.regressionInfluence(..., Method="refit",
  RefitRows=rows)`: refit only those calibration rows (others NaN, status
  `"not-requested"`), each value equal to the one of a full refit.
- `patworks.explain.PredictionGateway` scores SIMCA (the negative reduced
  distance −√((Q/Q_lim)² + (T²/T²_lim)²) to the class model, the distance
  of its `Rule="combined"` and `NearestClass`) and k-NN classifiers (the
  weighted vote share, `predictProba`) with `ClassLabel=`; both raised
  `patworks:explain:Prediction` or `ClassScoresUnavailable` before. Other
  models are unchanged.
- App catalogue: the `Diagnostics` field of an estimator descriptor also
  takes `"innerRelations"`, `"scores"`, `"loadings"`, `"coefficients"`,
  `"alphas"`, `"neighbors"`, `"importance"` and `"shapley"`; the four
  regressors list them where they apply.
- `patworks.diagnostics.sampleDiagnostics(model, data)`: one table row per
  sample of a fitted PLS model (alone or ending a `Pipeline`), in data order:
  `Row`, `SampleID`, `Occurrence`, `Cohort`, `Training`, reference,
  prediction, residual, leverage, signed studentized residual, T², Q and
  Cook's distance (`Method="conditional"` by default, `"refit"` on request),
  the same scaled by their limits, and the triage archetype; a second output
  holds the limits. Only the training rows (default `Role` "calibration")
  set the limits, centring and residual variance; other rows are projected.
  The numbers are those of `OutlierTriagePlot` and `summarizeWorkflow`
  (unchanged). Other models raise `patworks:diagnostics:UnsupportedModel`.
  Pinned against an independent NumPy computation
  (`tests/fixtures/sample_diagnostics_reference.json`). See
  `docs/DIAGNOSTICS.md`.
- `patworks.preprocessing.RangeSelector(Ranges=[a b; c d])`: keep the
  variables whose axis value lies in any of several closed axis ranges.
  Without an axis the fit raises `patworks:preprocessing:NoAxis`; a range
  that holds no variable raises `patworks:preprocessing:EmptyRange`.
- `patworks.validation.writeModelReport` checks the model before writing
  anything: any model other than continuous PLS (alone or ending a Pipeline)
  raises `patworks:validation:InvalidModel` naming its class (MLR, LS-SVM
  and others used to fail inside the writer with
  `patworks:outliers:InvalidModel`). The triage kernel behind
  `OutlierTriagePlot` and `summarizeWorkflow` now reports a `YTest` of the
  wrong size as `patworks:diagnostics:ResponseSize` (was
  `patworks:regression:ResponseSize`); its numbers are unchanged.
- Usage skill: a module `references/apps.md` (routed from `SKILL.md`) on
  when to open the Data and Preprocessing windows, how they hand back
  results (`pick`, `result`, Use), that `generateCode` reproduces the
  result exactly, and headless use with `Visible="off"`.
- Usage skill: a module `references/apps-modelling.md` on the CVScheme,
  VariableSelection, Model, Explore and Classification windows: what each
  returns, the shared default folds, and the `Splits=` / `Recipe=` hand-off
  between windows, with a headless example checked against
  `generateCode`.
- `patworks.app.CVScheme`: a small window to choose and
  inspect a cross-validation scheme before it is used. It opens a
  `SpectralData` (its calibration rows, or `Rows="all"`; excluded scans of a
  `Curation=` are in no split) or a vector of responses with optional
  `Groups`, `SampleIDs` and `Time`, or an existing split struct
  (`Splits=`). It shows a sample-by-split map (training, test, unused, gap;
  sorted by row, y, group, time or test fold), an integrity panel that names
  groups and replicate SampleIDs in training and test of one split in coral
  (and marks their rows beside the map), test sizes and coverage, the
  spread of y in every test set against all rows, cohort counts per test
  set, and a second scheme held for comparison. Every scheme is made by
  `makeSplits`; `result(app)` is the split struct and `generateCode(app)`
  the `makeSplits` call (supplied splits as `Method="predefined"` with
  `FoldIDs`, or written out). Settings show per method, edits are undoable
  and cached. A strip of stacked bars above the map and a "Held out per
  split" line show the share of rows each split holds out (*25 % (10 of 40
  rows) · training 75 %*). See `docs/APPS.md`.
- `patworks.app.VariableSelection`: a window that runs
  variable selectors (VIP, iPLS, CARS, MC-UVE; SPA, CovSel and recursive PLS
  under More) inside the cross-validation folds after an optional recipe,
  and shows the selection frequency over the mean spectrum, one strip per
  run, and the CV error with and without the selection on the same folds
  (every fold and the pooled RMSECV). Regions selected in at least a
  threshold share of the folds are proposed, never applied: accept them as a
  selector step of the recipe (refitted per fold) or as fixed ranges (an
  `IndexSelector`, marked in the code as chosen from a selection run with
  the leakage caveat), or dismiss them. Runs are explicit, show their fold
  and time, can be cancelled between folds and are cached, so undo and redo
  are instant. The numbers come from `crossValidate` and
  `selectionStability`; `generateCode` reproduces `result`.
- `patworks.app.Model`: choose a regressor and the value of
  its main tuning parameter by cross-validation. Any catalogue model (PLS,
  PCR, LS-SVM and k-NN to start; one descriptor each in
  `patworks.app.internal.EstimatorCatalogue`, shared with Classification)
  is cross-validated with `crossValidate` over its grid, the recipe refitted in every fold; the CV
  curve (RMSECV, RMSEC, fold range) marks the lowest RMSECV and, for
  component counts, van der Voet's randomisation-test value, and nothing is
  applied until you press Use. Predicted vs reference with cohorts (test
  rows predicted by the calibration model), residuals, statistics from
  `patworks.metrics`, click to name a sample, cached runs with cancel, undo,
  `result` identical to `eval(generateCode())`. See `docs/APPS.md`.
- `patworks.app.Explore`: a window for a first exploratory
  look at a data set. A PCA model of the calibration rows (test and
  validation rows projected) drives three linked views: the scores of two
  chosen components with the 95 % Hotelling T² ellipse (or a UMAP or t-SNE
  map, computed on demand with Compute and cached by method, settings and
  recipe; t-SNE shows the calibration rows only and says so; the subtitle
  gives the map's trustworthiness), T² against Q
  with both limits, and the loadings over the axis or the explained
  variance. Colour by cohort, a response or a sample-table column, by name
  (`ColorBy="Origin"`; classes in tab10, numbers on viridis with a colour
  bar; the marker shows the cohort). The map subtitle says the models
  are mean-centred (PCA, UMAP and t-SNE centre themselves). Click, Shift+click or Shift+drag selects samples in every view;
  "Copy IDs" and `result()` hand them back with the fitted PCA, its
  `HotellingT2` and `QResiduals` and the map; `generateCode()` reproduces
  them (isequal). Takes a `Curation` and an unfitted `Recipe`. New shared
  `patworks.app.internal.ScatterView` (sample scatter with cohort markers,
  colour keys, limits, linked selection and gestures).
- `patworks.outliers.scoreEllipse`: the Hotelling T² confidence ellipse of
  one or two score components (limit, centre, covariance, radii, boundary
  curve, which points lie outside). `patworks.plot.scores` now draws its
  ellipse from it; its numbers are unchanged.
- `patworks.app.Classification`: choose a classifier and
  the value of its main tuning parameter by cross-validation. PLS-DA,
  SIMCA, SVM-DA and k-NN to start, one descriptor each in
  `patworks.app.internal.EstimatorCatalogue` (the same descriptor fields as
  the regressors, including `Diagnostics`: what a diagnostics view can show
  for that kind of model); `crossValidate` with
  `Scoring="balancedAccuracy"` over the grid (default folds: venetian
  blinds within each class), the recipe refitted in every fold; CV error curve (1 − balanced
  accuracy or 1 − accuracy, fold range, fit error) with the lowest CV error
  marked and nothing applied until you press Use; confusion matrix of the
  CV or test predictions with the per-class report beside it; the Coomans
  plot for SIMCA (samples accepted by several classes or none shown so),
  scores for PLS-DA, class votes for SVM-DA and vote shares for k-NN; click
  a sample or a cell, cached runs with cancel, undo, `result` identical to
  `eval(generateCode())`. See `docs/APPS.md`.
- App windows: one default cross-validation design when no `Splits=` are
  given (`patworks.app.internal.defaultSplits`), used by VariableSelection,
  Model and Classification, and the design `CVScheme` opens on: venetian
  blinds with 5 splits; when SampleIDs repeat (replicate scans), the scans
  of one SampleID stay in one split (`Groups=`); for classification the
  blinds run within each class (`Labels=`). The generated code shows the
  `makeSplits` call. Model previously defaulted to shuffled 5-fold, which
  put replicate scans of one specimen in training and test.
- `patworks.featureSelection.FoldPLSSelector`: `SupportModel=` takes the
  unfitted supporting model as a value (for example
  `SupportModel=patworks.regression.PLS(NumComponents=3)`) instead of a
  `ModelFactory` function, so two selectors made with equal models are
  `isequal`. The VariableSelection window writes its VIP selector this way,
  and its `result` now equals `eval(generateCode())` exactly. `ModelFactory`
  is unchanged and still the default.
- `patworks.metrics.classificationReport`: support, sensitivity (recall),
  specificity, precision and F1 per class, with accuracy, balanced accuracy
  and macro F1, from predicted labels (unassigned `""` counted per class),
  or per SIMCA class model from its acceptance matrix
  (`diagnostics(model, X).Membership`, `Classes=model.Classes`): own
  members accepted, all other samples (unknown classes too) rejected, and
  the samples accepted by several classes or none. `SIMCA.diagnostics` now
  accepts (and ignores) `Metadata=`, so `diagnostics` of a `Pipeline`
  ending in SIMCA works on a `SpectralData` (it raised "too many inputs").
  F1 is 2TP/(2TP+FP+FN), so a class with members that is never assigned
  has F1 0 and a finite macro F1 (NaN only for a class with no members
  that is never assigned). A logical label vector with `Classes=[false
  true]` is read as labels, not as a membership matrix.
- `patworks.Curation`: a value record of curation decisions, excluded
  scans (each with a reason) and cut axis ranges, kept apart from the
  data. Exclusion is per scan: a scan is its `SampleID` and `Occurrence`
  (which replicate with that ID, in row order), so one bad replicate goes
  and the others stay (`excludeSamples(c, ids, Occurrence=, Reason=)`,
  `excludeRows(c, d, rows)`, `includeSamples`). `apply(c, d)` returns the curated `SpectralData`
  (the original is unchanged) and `generateCode(c, name, d)` writes script
  lines with `rows`/`select` (or `window`) whose result is identical to
  `apply`. Errors are `patworks:curation:*`. See `docs/DATA.md`.
- App base fixes: closing an app window (`close(app)` or its close button)
  keeps the app object, so `result(app)`, `generateCode(app)` and the
  read-only properties still work (`IsClosed`); changes raise
  `patworks:app:Closed`. The settings form is as tall as the form shown.
  The status-bar time is amber above its budget (edit 300 ms, selection
  150 ms) and coral above twice it (`AppWindow.timingColor`). The Data
  summary fits the sidebar at 1024 × 768 ("beer · 60 × 926 → 58 × 740",
  in full in its tooltip). Density edits set only what changed.
- App windows (Data and the shared base): excluded spectra are grey dashed
  lines on top of the others (#6B7280), counted in the subtitle ("58
  included · 2 excluded (dashed)") and the legend (cohorts count their
  included spectra, plus "Excluded · 2"); the legend sits in one row above
  the plot and names every mark: "Selected · T5", each cut range ("Cut ·
  1880–2250 nm", "Cuts · 3 ranges" beyond two), the guide ("Guide · 2.5")
  and, when the list is sorted most atypical first, "10 most atypical"
  (drawn dark). `SpectraView` gains `setGuide`, `markAtypical` and
  `setColorValues`; a cohort of more than 100 spectra is drawn light
  (alpha 0.25). The Undo and Redo tooltips name the change. In the Data
  window: view buttons "Raw | SNV | Autoscale | Centre" with the active one
  tinted and bold; "Colour by" cohort or y (`setColorBy`) when the data
  has a y; "Start the recipe with <view>"; SNV titled "per spectrum,
  display only"; excluded spectra marked ⊘ in italic grey in the sample
  list; picking in the Excluded list selects the spectrum; "Include
  again"; response values with three significant digits.
- `patworks.app.Data`: the autoscaled and mean-centred display views are
  fitted on the included calibration spectra only (all included spectra
  when the data has no `Role`), and the atypical sort ranks every spectrum
  against the calibration median, so test spectra never shape a display
  fit. Without an included calibration spectrum the window stays on the
  raw view and says so. `SpectraView.rankAtypical(X, REFERENCE)` takes the
  reference rows.
- `patworks.app.Data`: a window to look at spectra before
  modelling, cut axis ranges (typed, right-drag or **Brush to cut**; shaded
  and listed) and exclude exactly the spectra picked by click, Shift+click,
  Shift+drag or list, with a reason (excluded spectra stay visible, muted,
  and can be included back). Raw / SNV / autoscaled / mean-centred views
  change only the display and break the lines at a cut; **Use as first
  recipe step** returns the view's step. A guide
  line and an atypical-first sort are aids that select nothing.
  `result(app)` returns `Data`, `Curation`, `Original` and
  `SuggestedFirstStep`; `generateCode` reproduces it exactly; `pick`, undo,
  F1 help and scriptable methods as in every app.
- App base (`+patworks/+app/+internal`): `SpectraView` selects on click
  release (a pan no longer selects), adds to the selection with
  Shift+click and Shift+drag (`SpectraEventData.Additive`), brushes ranges
  in a range mode (`setRangeMode`), shades ranges (`shadeRanges`), draws
  excluded spectra muted behind the others and ranks spectra by
  atypicality (`rankAtypical`). `AppWindow` has a protected `onKey` hook
  for window-specific keys (called after the shared shortcuts, not while a
  text field has focus), and the F1 help overlay has a border and a close
  button.
- `patworks.diagnostics`: the diagnostic functions `latentDiagnostics`,
  `modelContributions`, `plsInnerRelations`, `regressionInfluence` and
  `summarizeWorkflow` moved here from `patworks.inspector`, so that code
  without a GUI no longer depends on the inspector namespace. Results are
  unchanged and the `patworks.inspector.*` names still work (they pass
  everything on to the new functions). `patworks.outliers` holds fitted
  detector objects with limits that flag samples (`fit`/`predict`);
  `patworks.diagnostics` holds functions that return diagnostic numbers for
  a fitted model. No function outside the GUI namespaces uses the
  inspectors, the apps or UI components, or creates a figure unasked.
- `SpectralData.response(names)` keeps the named responses (names or column
  numbers) with their units, for modelling one constituent of several:
  `corn.response("Moisture")`. Before, this took a full constructor call.
- `patworks.version` returns the toolbox version as a string (the "Version"
  line of `Contents.m`), to record in scripts and saved results.
- The transfer steps that take paired standards (`DirectStandardization`,
  `PiecewiseDirectStandardization`, `SpectralSpaceTransform`,
  `CanonicalCorrelationTransfer`, `TransferOrthogonalProjection`) raise
  `patworks:adaptation:SourceAsResponse` when the standards of the other
  instrument are passed as the third input, as in `fit(pds, std2, std1)`.
  Such a call used to warn and return a step that changed nothing, so a
  transfer could "run" with identical errors before and after. A fit without
  any source still warns and acts as identity, as documented.
- Clearer errors: `readTable` with `ResponseUnits` but no `ResponseColumns`
  says that the response is missing (`patworks:io:TableResponses`), and
  `role` on data without a `Role` column points to `makeSplits`.
- Usage skill rewritten for small models (`skills/patworks-matlab`):
  `SKILL.md` is now a short router with the rules, the script template and
  a table that sends a task to one stand-alone module in `references/`
  (data, import-files, plotting, preprocessing, calibration, validation,
  model-selection, diagnostics, exploration, reporting, advanced,
  readable-scripts). No module needs the source or `docs/`. Every example
  of the skill is run as a test, and every `patworks.*` name and option it
  mentions is checked.
- `patworks.app.Preprocessing`: a window to build a
  preprocessing recipe on calibration spectra. Add, reorder and remove steps
  from a catalogue of 15 and edit their settings; the raw and preprocessed
  spectra are redrawn after every change (only the edited step and the later
  ones are refitted), and the Code box holds the equivalent `Pipeline`
  script. Every action is also a method (`addStep`, `setOption`, `moveStep`,
  `removeStep`, `undo`, `redo`, `processed`, `result`, `generateCode`);
  `result` returns the recipe, `Pipeline/fit` of it and the processed data,
  identical (`isequal`) to running the generated code, and **Use recipe**
  fires the `Committed` event with it. Above `LineBudget` values (2e5) an
  edit shows a density image of every spectrum (grey when the lines show
  y, the vertical run between neighbouring points filled) with the 20 most
  atypical spectra as lines (ranked on every variable, so a one-point
  spike counts; spectra with NaN or Inf first, counted in the info line,
  and ±Inf in the top or bottom bin), and every line 0.7 s after the last edit
  (`IdleDelay`); only the plot whose spectra changed switches. The plots
  are the tiles of one tiled layout that follows the window size (x axes
  aligned, one colour bar beside the stack, `Position=` to open at a size),
  label the axes from the data (`Absorbance`, `Wavelength (nm)`) and name
  each cohort with its size in the legend (`Calibration · 40`). The Code
  box imports `patworks.preprocessing` and uses the name of the variable
  you passed (`VariableName`). `Axis=` goes with a matrix only: a
  `SpectralData` carries its own axis (`patworks:app:AxisWithData`).
  `patworks.app.Preprocessing.pick(cal)` opens
  the window, waits and returns the result (`[]` when closed). The
  window is built on a shared app base (status bar with compute and draw
  times, coral when over budget, and `Timings` with the update part of the
  draw time, `UpdateMs`, and a row for each idle settle, the last 500
  updates; undo and redo over 50 changes, with a •
  in the title while changes are not handed back; keyboard shortcuts and
  mouse actions in an F1 help overlay; one idle timer for every plot; Copy
  as code; a blocking pick; a clean close) and shared parts (a spectra view
  with cohorts, click and brush events and data tips by sample; a settings
  form built once per kind of step, with the reason for a rejected value
  under it) that later windows reuse. New guide [Apps](docs/APPS.md).
- `patworks.app.Preprocessing`: test and validation spectra are
  shown transformed by the recipe fitted on the calibration rows only (a
  `SpectralData` is split by `Samples.Role`; a matrix takes `Test=` and
  `TestY=`), as cohorts of their own, and `result(app).Test` holds them;
  the generated code splits the data and transforms them the same way.
  `bypassStep` (the **Bypass** button) switches a step off without removing
  it (named in a comment above the `Pipeline` in the code; the button reads
  **Restore** for a bypassed step); `previewBefore` (**Before | After**,
  the B key) shows the spectra before or after the selected step;
  `saveRecipe` and `loadRecipe` (**Save recipe…**, **Load recipe…**) write
  and read the unfitted `Pipeline` as `recipe` in a MAT-file; `Recipe=`
  starts from an unfitted `Pipeline` (`patworks:app:UnsupportedStep`,
  `patworks:app:FittedRecipe`); a click on a spectrum marks it in both plots
  and names it in the status bar (`highlightSpectrum`, Esc clears it). The
  settings forms of the starting recipe's steps are built after the first
  frame, so selecting a step only switches forms. The lower plot's y label
  is *Preprocessed (a.u.)*, and a two-step recipe is titled *After both
  steps*. **Colour by** (`colorBy`) switches between cohort colours (the
  start with several cohorts) and y; coloured by y the cohorts differ by
  line style (test dashed, validation dash-dot) instead of markers, which
  read as spikes. `RangeSelector` steps shade the cut-away variables in the
  raw plot; a very small or large scale goes into the lower y label
  (*Preprocessed (×10⁻³, a.u.)*); the Code box no longer wraps mid-call.
- `patworks.inspect(model, d)` opens a fitted PCA or PLS model on a
  `SpectralData` in its inspector, one window per view. `PCAInspector` and
  `PLSInspector` now also take a `SpectralData` (split by `Samples.Role`;
  responses, axis, sample IDs and sample table come with it), and `ColorBy`
  takes a response name or a sample-table column.
- Inspector `diagnostics()`: one row per sample with the scores, T², Q,
  measured, predicted, residual, leverage, studentized residual, Cook's
  distance (the last three for calibration rows only) and the sample table.
  `showDiagnostic` plots any two of these columns against each other, with
  menus for the axes and the colour and the model's limits as coral lines;
  `inspect` opens it as the `diagnostics` figure.
- Shared selection in the inspectors: a click on a point or a spectrum marks
  that sample in every open view (Shift-click adds or removes it).
  `select`, `clearSelection`, `Selection` and the `SelectionChanged` event do
  the same from code.
- The code examples of every guide in `docs/` are run as tests, as the
  concept pages already were, so a renamed option or changed output is
  caught before release. Two broken examples were fixed (DIAGNOSTICS
  contributions by SampleID; the OPLEC example, which now uses path-length
  data instead of the beer spectra). Every public class and function is
  mentioned in at least one guide.
- Guides now mention the public names they lacked: simple per-call
  corrections (`subtractReference`, `divideByReference`, `addOffset`,
  `scaleByFactor`, `checkMetadataFunction`), `LinearBaseline`,
  `SplineBaseline`, `IntensityConverter`, `NonNegativeClip`, `orthomax`,
  `PredictorEnvelope`, `PairedBarlowRegressor`, `bayesianCLS`,
  `confusionMatrix`, `designSpaceMC`, `selectAssayBatch`,
  `propagateSpectralUncertainty`, `loadBjerringGranules`, the lower-level
  plotting classes and helpers, `InspectorPlotConfig`, `Augmenter` and the
  `utils` listings.
- `patworks.metrics.trustworthiness` scores a low-dimensional map (UMAP,
  t-SNE, PCA scores) without labels: whether each sample's neighbours in the
  map are its neighbours in the data (Venna and Kaski 2001), with continuity
  (torn neighbourhoods) as a second output. Accepts map coordinates or a
  fitted `UMAP`/`TSNE`, which it scores in the space the map was fitted in.
- Concept page [Maps keep neighbours, not distances](docs/concepts/EMBEDDINGS.md):
  when to use UMAP or t-SNE, how to choose their settings, how to check a
  map, and what not to read from it.
- The `exploringWithEmbeddings` Learn lesson now says when a map is worth
  making, shows preprocessing (SNV) before UMAP, sweeps UMAP's
  `NumNeighbors` and `MinDist` and t-SNE's `Perplexity`, and scores every map
  by trustworthiness and continuity as well as purity.
- Plot gallery (`docs/methods/plot-gallery.md`): every `patworks.plot`
  function with the example from its help text and its picture.
- Method catalogue (`docs/methods/`): every public class and function, by
  namespace, with its one-line summary, its options and a link to its source;
  preprocessing, regression and model selection are grouped by purpose.
  Generated from the help text, so it lists every public file once.
- Every Learn lesson ends with a Recap section before "Try this", with
  one outline (title, introduction, outline, numbered sections, Recap, Try
  this). Try this is
  now text only in every lesson: the `learnResult` code of 13 lessons moved
  above the Recap.
- Concept pages (`docs/concepts/`): spectra and their axis, pipelines and
  fitted steps, leakage, the optimism of choosing the best of many, reading a
  latent-variable model, and why orthogonal filters (OPLS) reorganise a model
  rather than improve its predictions. Each has a runnable example, run
  as a test that checks what the page claims.
- `docs/README.md` opens with a workflow map (`docs/figures/workflow-map.svg`),
  three entry points and a stage-by-stage table of guides and concepts;
  `PREPROCESSING.md` opens with a flowchart from five questions to a short
  list for `screenPLS`.
- The guides are also MATLAB documentation browser pages (`doc`, then
  **Supplemental Software > PATworks**; desktop MATLAB only), shipped in
  the toolbox with a search index, so the documentation browser's search
  finds them in the installed toolbox.
- `modelSelection.screenPLSDA` screens preprocessing pipelines for PLS-DA with
  the same stages, plans, `Exclude`, `Labels` and `Choose` as `screenPLS`. It
  ranks by the cross-validated balanced error rate (`ErrorTolerance`, absolute
  or `"1se"`), uses RMSECV/RMSEC of the class indicators as the overfit ratio,
  and reproduces `crossValidate` of `Pipeline({steps, PLSDA})` exactly.
  `plot.screening`, `plot.searchPath` and `reconstructScreenedPipeline` accept
  its result.
- `screenPLS` takes named stages: a struct with one field per stage, in the
  order the steps are applied (`stages.Scatter = {[], SNV(), MSC()}`). Each
  stage becomes a categorical column of `Models` with the label of the option
  used, so `groupsummary(result.Models, "Scatter", "min", "RMSECV")` and
  `plot.screening(result, ColorBy="Scatter")` work directly. Cell stages still
  work (named `Stage1`, `Stage2`, ...).
- `modelSelection.screeningPlan` lists the pipelines of a screen as an editable
  table before anything is fitted: delete rows, add columns (copied to
  `Models`), or stack plans with different step orders (`orderfields`), then
  pass the table to `screenPLS`. `Exclude=@(c) ...` leaves combinations out by
  their labels (or steps) and `Labels` names the options; both also work in
  `screenPLS` directly.
- `screenPLS` options `Choose` (`"fewest-components"` or `"lowest-rmsecv"`),
  `RMSECVTolerance="1se"` (one standard error of the fold RMSEs of the
  lowest-RMSECV model) and `NumPipelines`; results `StageNames`,
  `StageLabels`, `StageOrder`, `Plan`, `Summary`, `Thresholds.Rule` and
  `Thresholds.RMSECVStandardError`.
- `featureSelection.IntervalPLSSelector` runs single, forward or backward
  interval PLS on the data it is fitted on, with its own inner folds, so
  interval selection can sit in a `Pipeline`, `crossValidate` or a screen
  stage without seeing the held-out samples.
- `ScreeningInspector(result, cal)` accepts `SpectralData` (responses, axis
  and metadata are taken from it; `XTest` may be `SpectralData` too).
- A `Transformer` subclass can declare that it treats each row on its own
  (Hidden method `isRowWise` returning true); `screenPLS` then applies it once
  to all rows instead of per fold.
- `patworks.app.Validation`: a window on a fitted
  regression model (`result(...).Fitted` of the Model window, or any fitted
  regressor or `Pipeline`) and its data with roles. It fits nothing. Three
  views: **Prediction** (predicted vs reference per cohort with the 1:1 line,
  residuals, and the statistics table of `regressionStatistics` with one row
  each for the calibration fit, the cross-validation of `CV=`, the test and
  the validation rows: N, RMSE, bias, SEP, R², slope, intercept, Syx);
  **Compare** (`pairedModelComparison` with `Baseline=` on the rows of the
  cohort chosen with `Cohort=`); **Method performance**
  (`assessMethodPerformance` of the cohort's predictions, ReportID =
  SampleID, extra precision factors from `StudyColumns=`; settings and
  criteria edited in the window, undoable; point estimates assessed with
  each edit, the simulated intervals on **Assess**). Classifiers (PLS-DA,
  SIMCA, SVM-DA, k-NN) get the class-score plot of the Classification
  window, the confusion matrix and `classificationReport` per cohort
  (calibration fit, CV, test, validation; SIMCA per class model), and the
  two models' confusion matrices side by side in Compare (no statistical
  test is run). Opening computes only the predictions and statistics. `writeReport(app, kind, folder)`
  writes the CV, model (PLS only; the button is off with a tooltip
  otherwise), comparison or method performance report on request and lists
  it in `result(app).Reports`; the generated code writes the same reports
  under `outputRoot`. `TestSeen=true` says in the window and the code that
  the cohort's statistics are not independent. `result` is `isequal` to
  `eval(generateCode)`; `Restore=` reopens it as it was. See
  `docs/APPS.md`.
- `docs/GLOSSARY.md`: one- to three-sentence definitions, with formulas, of
  the chemometric statistics (latent variable, scores, loadings, VIP, T²,
  Q/SPE, DModX, leverage, studentized residual, Cook's distance, calibration
  and prediction limits, RMSEC/RMSECV/RMSEP, SEP, bias, MCC, McNemar's test,
  venetian, contiguous and grouped CV) and the PATworks terms (cohort,
  curation, scan key, recipe, hand-off, stage, stale stage, input stamp,
  Restore, proposal, TestSeen), each linked to the guide that uses it.
  Linked from the guide index and Getting started.
- `docs/ARCHITECTURE.md` for contributors: the value-class contract of
  `Transformer`, `Pipeline` and the estimator bases (what a subclass
  implements, what `ConformanceTest` probes), the shared internal patterns
  (error identifiers, seeded substreams, `parallelPlan`/`executeTasks`/
  `serialExecutionScope`, the batched PLS1 engines), the app layer
  (`AppWindow`, `transact` and undo, `Restore`, the `generateCode`
  contract, `WorkflowState` and the Workbench), where tests and fixtures
  live, and an ordered "Adding a public method" checklist naming the test
  that fails for each missed gate. It ships as Markdown and is left out of
  the documentation browser, like `docs/CI.md`.
- Demos `demoWorkbench` (a beer calibration driven through every Workbench
  stage by the windows' public methods, then the assembled script checked
  to rebuild the same model) and `demoClassifierComparison` (why MCC is
  reported next to accuracy; two coffee PLS-DA recipes cross-validated with
  `Scoring="mcc"` and compared with `pairedClassifierComparison`). No new
  Learn Live Script: the plain-text Live Script format and its saved
  layout are authored and checked in MATLAB.
- `docs/APPS.md` opens with a "Which window do I use?" table (task, window,
  what it hands on) and a worked Workbench session on the beer data, step
  by step with the buttons and keys, that also runs headless.

### Changed
- Help references: the help of every public class and function that
  implements a published method now ends with a `References:` section
  (author, year, title, journal, volume and pages), and says in one sentence
  where the code deviates from the paper. New citations in preprocessing
  (`MSC`, `SubsetSNV`, `DirectOrthogonalization`, `HampelFilter`,
  `PoissonScaler`, `ParetoScaler`, `BlockScaler`, `SIMCADerivative`,
  `PolynomialBaseline`, `FeatureModeScaler`, `IntensityConverter`),
  regression (`PCR`, `HuberPLS`, `SplitConformalRegressor`, `bayesianCLS`,
  `MultiBlockRegressor`, `MLP`), classification (`MLP`), decomposition
  (`SparsePCA`: Witten, Tibshirani & Hastie 2009 PMD; `RotatedPCA`,
  `RotatedPredictor`), featureSelection (`VIPSelector`, `MCUVESelector`,
  `SPASelector`, `IntervalPLSSelector`, `RecursivePLSSelector`,
  `FoldPLSSelector`), outliers (`QResiduals`, `CooksDistance`, `Leverage`,
  `mccvOutlierMap`, `scoreEllipse`), detection (`StreamingRX`,
  `fitNetAnalyteSignal`, `spectralSimilarity`, `unmixSuccessiveProjection`),
  explain (`accumulatedLocalEffects`, `partialDependence`,
  `permutationImportance`, `permutationShapley`), augmentation
  (`Augmenter`, `ScatterShift`), multiway (`MultiwayPCA`), adaptation
  (`SpectralSpaceTransform`) and doe (`desirability`, `design`,
  `fitResponseSurface`, `ResponseSurfaceModel`).
- Help contract (`tools/helpContract`, gated by `HelpContractTest`): files in
  the method namespaces must have a `References:` section or a dated
  citation (elementary steps and wrappers are listed as exempt), and an
  option with a literal default (number, logical or quoted text) must state
  it on its own help entry.
- Error-ID reference page: `docs/ERROR_IDS.md` (and its doc/html page)
  lists every error and warning identifier PATworks raises, by area, with
  its message template and the functions that raise it. It is generated by
  `tools/errorIdReference.py` on every `python3 tools/buildDocs.py`, so it
  stays current; `buildDocs.py --check` fails when it is stale.
- Help text: limit formulas are written as quantiles (`F^-1(C; A, N-A)`,
  `Beta^-1(...)`, `chi2^-1(C; A)`) rather than in CDF notation; the
  `PLSInspector` interactive-view options list their values and defaults;
  version-history remarks ("up to 0.18 ...") are removed from help (the
  history is in this file); `NorrisWilliamsDerivative`, `AirPLS`, `MSC`,
  `EMSC`, `GLSW`, `IntensityConverter`, `RNV`, `VastScaler`,
  `PoissonScaler` and `ModifiedSincFilter` state their exact scaling,
  weighting, quantile and out-of-range conventions.
- Help and comments of the PLS engines, PLS-DA and the bootstrap core
  describe their algorithms and cite them. `regression.PLS` help: the
  `patworks:regression:UnstableComponents` warning and its relative
  stopping rule, `MaxStableComponents`, the score scale per `Algorithm`
  (unnormalised for IKPLS, orthonormal for SIMPLS and DSPLS; coefficients
  and predictions do not depend on it) and References (Dayal & MacGregor
  1997, de Jong 1993, Andersson 2009, Wold et al. 2001).
  `classification.PLSDA` help: the decision rule (Euclidean distance to
  class centroids in unwhitened score space) and its implications (Barker &
  Rayens 2003, Brereton & Lloyd 2014). The IKPLS and SIMPLS/DSPLS
  recurrences, the bootstrap intervals (BCa, basic, percentile, sup-t),
  resampling schemes (circular blocks, wild Rademacher/Mammen), alignment
  (signed matching, orthogonal Procrustes) and Jackknife+-after-bootstrap,
  and the Lawson-Hanson active-set solver with closure are commented
  against their papers. Also commented and cited: `SparsePCA` (Witten,
  Tibshirani & Hastie 2009), `SavGol` (Savitzky & Golay 1964; the
  short-spectrum `"interp"` fallback is now in the help), the refit Cook's
  distance, `PairedBarlowRegressor`, `PredictorEnvelope`, the synthetic
  pairs of `ConsistencyRegressor`, the agreement statistics of
  `assessMethodPerformance` and `limitOfDetection`. No behaviour changes.
- `docs/GETTING_STARTED.md` adds the window route (the Workbench) next to
  the script route, a "Hand over the model" section (`report.calibration`,
  `writeModelReport`, `writeValidationReport`) and rows for Apps, Reports,
  classifier comparison, handoff, concepts and the glossary under "Where to
  go next".
- `docs/HANDOFF_EXPANSION.md` follows the guide template: a user-facing
  opening, a "Which one do I use?" table, a runnable worked example
  (`FeatureSchema` refusing reversed and relabelled beer spectra, then
  `Alignment="reorder"`) and See also; the port history and the
  test-development notes are gone.
- `docs/INSTALLATION.md` no longer carries release history or build notes
  (the 0.16.1 installer, `release/<version>/`, the add-on identifier, the
  build gates); earlier installers are on the GitHub releases page.
- `docs/METHODS_COVERAGE.md` and `.json`, the generated audit of the
  original method port, are no longer shipped in the toolbox (the method
  catalogue replaces them for users); the five broken links in the page are
  replaced by the links `tools/auditMethods.py` now writes.
- `CONTRIBUTING.md` states both workflows (pull requests from contributors;
  the maintainer and agents on `main` after a full green run), the
  `[full-ci]` and `[package]` conventions and the GUI fast lane, that CI
  enforces per-namespace coverage floors (`tools/coverageFloors.json`) where
  `buildtool` only reports coverage, and the full help contract (Options,
  Example, References). `docs/CI.md` says the same about coverage.
- `io.readOPUS` internals (`opusParse`): the help documents the header and
  directory layout, the six type-word fields, the parameter records,
  status pairing, block priority and what is unsupported, citing the
  brukeropus format description; decoding is unchanged.
  `ConsistencyRegressor` help states both objectives with references.
- `regression.PLS` and `docs/MODELS.md` ("Predict a property") state the
  score scale of each `Algorithm`: orthonormal scores (T'T = I) for
  `"simpls"` and `"dspls"`, unnormalised scores (T'T diagonal, in X units)
  for `"ikpls1"`/`"ikpls2"`, and what depends on it: score plots, raw
  `XScores` and `XLoadings` compared across algorithms, and the
  nearest-centroid distances of PLS-DA (IKPLS only, so LVs with a large
  score spread dominate). Coefficients, predictions, Q, T² and VIP do not.
- `docs/UNCERTAINTY.md`: the default moving-block length is
  max(2, min(n−1, round(n^(1/3)))), as the code computes (it said
  max(2, ⌊n^(1/3)⌋)); `bootstrapPLS`/`bootstrapPCA` help add "at most n−1".
  The code is kept: Hall, Horowitz & Jing (1995) fix only the n^(1/3) rate
  of the optimal block length, not its constant or rounding (the constant
  depends on the autocorrelation; Politis & White 2004), so rounding is as
  justified as the floor, and L ≤ n−1 keeps a block shorter than the
  series. The JaB+ section states the ranks of the limits, the infinite
  limits for small n and the fixed number of draws (see Fixed).
- `docs/MODELS.md` documents `ConsistencyRegressor` (a "Which one do I
  use?" row and a Details paragraph), including its `ViewOffset` property.
- Hotelling T² limits are no longer called exact for latent scores: the
  help of `HotellingT2`, `sampleDiagnostics`, the plots and the
  calibration report, and `docs/DIAGNOSTICS.md` say that the Tracy, Young
  & Mason limits are exact for T² of fixed variables under normality and
  the standard approximation for PCA or PLS scores fitted on the same
  data (A < P). The report caption reads "the T² limit for calibration
  samples" (was "the T² limit that is exact for them"). The "Which limit
  each tool uses" table adds the Explore window (the prediction limit for
  every row). `plot.outlierMap` and `plot.distances` help write the limit
  as F⁻¹(Confidence; A, n − A) (outlierMap had `PredictionLimit` in place
  of the level).
- `regression.PLS` help and `docs/MODELS.md`: `XRotations` scale like the
  scores (T = X·R; the guide said inversely); `XWeights` are the same for
  the four algorithms for one response, while with several responses
  `"simpls"` fits a different model whose weights differ from the second
  LV on (the first is the same).
- VIP with several responses: `VIPSelector` pools the responses into one
  VIP per variable (Wold, Johansson & Cocchi 1993), `bootstrapPLS` gives
  one VIP per response (the single-response form, Chong & Jun 2005); both
  helps state their definition and point to the other
  (`PLSVIPAlgorithmTest/multiResponseVIPIsPooledInTheSelectorPerResponseInBootstrap`).
- `bootstrapPLS`/`bootstrapPCA` help and `docs/UNCERTAINTY.md`:
  `AllowReflection=false` matches components by signed correlation first
  (sign flips are always undone, so the overall alignment can reverse a
  component and `Diagnostics.Reflection` can be true) and keeps only the
  remaining Procrustes rotation proper.
- `docs/UNCERTAINTY.md`: level-bias intervals of `assessMethodPerformance`
  need two independent units at the level (t with m − 1 degrees of
  freedom), the slope and intercept intervals three, as the code computes
  (it said three for both).
- Help: quantile notation (`F^-1`, `Beta^-1`, `chi2^-1`) also in
  `HotellingT2`, `plot.outlierMap` and the inspector score ellipse, and
  `F⁻¹`, `Beta⁻¹`, `χ²⁻¹` in `docs/DIAGNOSTICS.md`, `docs/APPS.md` and
  `docs/PLOTTING.md`. Version-history remarks are removed from the help of
  `PLS`, `PLSDA`, `PLSInspector`, `HotellingT2` and the IKPLS/SIMPLS
  engines. `PLSDA` cites Ståhle & Wold (1987) and is no longer exempt from
  the help contract's References rule. The `patworks-dev` skill points
  contributors to `docs/ARCHITECTURE.md`.
- `README.md` rewritten for 1.0: what sets PATworks apart (leak-free
  validation, no vendor runtime, value classes, apps that write the exact
  script, independent reference tests), two quick starts (the Workbench on
  the beer data, and an SNV + PLS pipeline with `crossValidate`), a
  capability table by area linking each guide, the app windows,
  requirements and installation, documentation, testing, contributing,
  citing, and licence and provenance. The chemotools origin moves to the
  provenance section.
- Usage skill (`skills/patworks-matlab`): a module
  `references/apps-workflow.md` (routed from `SKILL.md`): data to a validated
  model in `patworks.app.Workbench`; the same chain by script with
  `WorkflowState` (`inputStamps`, then `accept`, `generateCode`, `save` and
  `load`); the Diagnostics window (T² limit per cohort, Cook's distance for
  calibration rows only, flags as a proposal Data applies); Validation
  statistics per cohort with `TestSeen=` cohort names.
  `references/diagnostics.md` teaches `sampleDiagnostics` and its limits:
  calibration and prediction T² limits, Cook's distance only for calibration
  rows, the two studentized-residual forms, the supported models. `apps.md`,
  `apps-modelling.md`, `diagnostics.md`, `validation.md` and `SKILL.md` were
  condensed (no facts dropped that a script needs); the Validation and
  Workbench paragraphs moved from `apps-modelling.md` to the new module.
- `patworks.app.CVScheme`: the replicate-leak message now reads "Replicate
  scans of N SampleIDs (...) are split across training and test, so
  cross-validation will look better than it is; group the folds by
  SampleID." (was "Replicates: N SampleIDs have replicate scans in training
  and test of the same split (...). Choose Groups SampleID.").
- `patworks.app.Model`: the van der Voet label reads its level from
  `VanDerVoetAlpha` (0.05) instead of a fixed "0.05".
- `patworks.validation.methodPerformanceApp`: its help and the guides point
  PATworks models to the Method performance view of `patworks.app.Validation`;
  `methodPerformanceApp` remains supported for study tables from any method
  (`docs/APPS.md`, "Moving from `methodPerformanceApp` to Validation").
- Apps: one hand-off contract across the windows, so the
  result of one is the input of the next (`docs/APPS.md`, "Handing results
  from one window to the next"). Breaking for scripts that read the old
  fields:
  - every window's `result(app)` has a `Restore` field, and reopening with
    `Restore=` on the same inputs computes nothing again: Data keeps the
    atypical order, Preprocessing its fitted steps (up to a million
    numbers of spectra), CVScheme every scheme and the held one,
    VariableSelection every run, Explore every PCA fit and UMAP or t-SNE
    map. In Data a `Curation=` given with a Restore replaces its curation;
  - `patworks.app.CVScheme`: `result(app)` is a struct of `Splits` (the
    split struct it returned before), `Checks`, `Scheme` (the `makeSplits`
    options that make the splits) and `Restore`;
  - `patworks.app.Data`: `result(app)` no longer repeats the input as
    `Original` (it is `app.Original`); the role rule of the other windows
    applies (some blank roles raise `patworks:app:MissingRole`);
  - `patworks.app.Preprocessing`: `Test` is `TestProcessed`;
  - `patworks.app.Model`, `patworks.app.Classification`: `Model=` (the
    catalogue name) is `Estimator=`; `Test` is `TestPredicted`;
  - `patworks.app.Explore`: `Model` (fitted) is `Fitted`, with the unfitted
    `PCA` beside it; `Selection` and `SelectedRows` are `Samples`, a table
    of `Row`, `SampleID` and `Occurrence` that names replicate scans
    apart; `Curation=` must be a `patworks.Curation` (MATLAB's `mustBeA`
    error, was `patworks:app:CurationType`); the code names the models
    `pca` and `pcaFitted`;
  - `patworks.app.VariableSelection`: the `Preprocessing` and `Ranges`
    fields are gone; `Selection` holds `Kind`, `Step` and `Ranges`, and
    `Recipe` is the recipe passed with `Step` appended (the recipe passed
    when nothing is accepted). Accepted ranges are a
    `patworks.preprocessing.RangeSelector(Ranges=...)` in axis units, not
    an `IndexSelector` column mask, so they keep the same variables when
    the axis is cut. A matrix opened without `Axis=` has no axis: its
    ranges are column numbers and the step an `IndexSelector`, so
    `Model(X, y, Recipe=r.Recipe)` fits it;
  - scan keys (`Occurrence`, the "scan 2" labels) count scans over the data
    as given, as `patworks.Curation` does, also in a window opened with
    `Curation=` (`SampleSelection(IDS, Kept=ROWS)`): a key Explore hands
    back names the same scan in the Curation. A Restore on other inputs
    finds Explore's selection again by SampleID and scan;
  - Data: an explicit `Curation=patworks.Curation()` given with a Restore
    replaces its curation; a restored atypical order is used only under
    the curation it was ranked with. CVScheme brings back the held scheme
    only for the same inputs;
  - Model, Classification: the default grid of components is capped by
    the variables after `Recipe=` (fitted once on the calibration rows to
    count them), not by the raw width.
- `patworks.plot.classScores` puts its legend outside the axes
  (`northeastoutside`): inside, it hid the samples far from both classes,
  which sit in the upper right corner of a Coomans plot.
- Apps: the predicted-vs-reference and residual plots of
  `patworks.app.Model` and the model plot of `patworks.app.Classification`
  are the shared sample scatter view of Explore
  (`patworks.app.internal.ScatterView`, which gains a 1:1 line with one
  range for both axes, a y = 0 line alone, fixed log axes and limits for
  the Coomans plot, and cohort labels such as *Calibration (CV)*). One
  click rule in every app plot: a click acts on release and only when the
  pointer moved at most 3 pixels, so a pan that starts on a point no longer
  marks it; a click on empty space clears the mark; the selected sample is
  named beside its ring. Classification draws test rows with their
  cohort's marker (squares) in their class colour instead of hollow or
  framed. Numbers, results and generated code are unchanged.
- Apps: Data, Explore, Model and Classification name a sample with one
  text (`patworks.app.internal.SampleSelection`): *S017 · row 17*, with
  *· scan 2* when replicate scans share the SampleID (the Occurrence of
  `patworks.Curation`). Model and Classification name a test row of a
  matrix input by its row of the data (*Test 3 · row 43 · Test*).
- Apps: one input rule for the windows
  (`patworks.app.internal.WindowInput`: the bundled data when there is no
  input, the role split of `calibrationRows`, the names and the load and
  `cal`/`test` lines of the generated code). Model and Classification
  opened with no input now write the line that loads the bundled data, so
  their script runs on its own.
- Apps: every window takes `Restore=` to reopen as it was
  (`restorePoint(app)`, a plain struct that can be saved in a MAT file).
  `result(app)` of Model and Classification has a `Restore` field: their
  settings, view and every fit and CV run, reused without running the
  cross-validation again when the inputs are the same (`InputStamp`); on
  other inputs only the decisions are taken back. The generated code
  reproduces every other field of `result(app)`.
- Error identifiers of the moved diagnostics: `latentDiagnostics`,
  `modelContributions`, `plsInnerRelations`, `regressionInfluence` and
  `summarizeWorkflow` raise `patworks:diagnostics:<Reason>` instead of
  `patworks:inspector:<Reason>`, also when called by their old
  `patworks.inspector` names; the outlier triage behind
  `summarizeWorkflow` and `OutlierTriagePlot` raises
  `patworks:diagnostics:InvalidTarget` and `MissingTestResponses` (were
  `patworks:plotting:*`), and `patworks.inspect` raises
  `patworks:estimator:UnsupportedModel` (was `patworks:inspector:UnsupportedModel`). The
  reasons are unchanged; the new identifiers are listed under "diagnostics"
  in [`docs/ERROR_IDS.md`](docs/ERROR_IDS.md#diagnostics).
- `validation.writeModelReport` no longer builds a hidden `PLSInspector`:
  it computes the same numbers directly. A model or input it cannot use now
  errors with `patworks:validation:InvalidModel`, `FeatureMismatch`,
  `MissingResponses`, `SampleMismatch` or `InvalidResponses` (were
  `patworks:inspector:*`). Its predicted-against-reference PNGs are drawn
  by `patworks.plot.predicted`, so their legend says "calibration" (was
  "train").
- Multi-response RMSE in `PLSInspector` is now the mean of per-response
  RMSEs (as `patworks.metrics.rmse` and `writeModelReport`), not the
  root mean square pooled over all responses. RMSE, R² and bias come from
  the same per-response metrics as the reports; single-response values are
  unchanged up to rounding, and R² and bias were already per-response
  means.
- Inspector legends name the cohorts Train, Test and Validation in every
  view (some said train/test, the diagnostic scatter Calibration).
- The PLS inspector's X-vs-Y score views are one window, `x_vs_y_scores`
  (was `x_vs_y_scores_1`, `_2`, ...), showing X-LVk against Y-LVk with a
  component menu and Previous/Next buttons; `setXYScoresComponent` does the
  same from code. The first view used to plot X-LV1 against Y-LV2.
- Inspectors draw one scores window by default (LV1/PC1 against the second
  component); its menus and Previous/Next buttons reach every pair. Pass
  `ComponentsScores={[1 2],[2 3]}` for more windows.
- Inspector views with several cohorts and no `ColorBy` keep the cohort
  styles everywhere (calibration blue circles, test orange squares,
  validation green triangles): T²/Q and Q/Y-residual distances, residual,
  Q-Q and histogram tiles now follow them, instead of colouring by y or by
  the axes colour order. Coloured by a value, the marker still shows the
  cohort.
- `plot.screening` draws on the wide canvas with its legend outside the axes,
  so the legend no longer covers the cloud or the metrics card. The subtitle
  is shorter and fits the figure; "the lowest RMSECV is optimistic" moved
  from the subtitle into the card.
- `plot.intervals`, `plot.blandAltman`, `plot.residuals`, `plot.embedding`
  and `plot.trajectory` place their legend in the clearest corner the metrics
  card does not use. The legend was placed after the card, at "best" or in a
  fixed corner, and could cover the card (`plot.intervals` put both in the
  north-west).
- The tablets walkthrough (section 10) explains how to read the Pareto-front
  table: it prints the RMSECV spread against the standard error of one
  RMSECV and of one RMSEP, and explains why CV cannot rank nearly equal models
  (the winner's curse) and what the test set should confirm instead.
- `bootstrapPLS` and `bootstrapPCA` raise
  `patworks:modelSelection:AllReplicatesFailed` (with the first failure) when
  every replicate fails, instead of returning NaN bands and a NaN OOB error.
  The usual cause is a step that selects variables from the data, such as
  `FoldPLSSelector`; the `FeatureIdentity` message now says so. The tablets
  walkthrough bootstraps the best-ranked model with a fixed variable set.
- `stepGrid` drops Savitzky-Golay steps whose filter is identical to another
  in the grid (degrees P and P + 1 when P − Derivative is even, except with
  `PaddingMode="interp"`). Screens with `PolyOrder=1:3` no longer fit about a
  third of their smoothing options twice or show twin rows in the ranking.
- A screened selector that keeps no variables in a training set now fails its
  pipelines with `patworks:modelSelection:NoVariablesSelected` instead of
  warning in every fold. The tablets walkthrough screens SR with `TopK=100`
  (selectivity ratios have no fixed scale, so SR > 1 can be empty after some
  preprocessings) and continues without a process pool where none exists
  (MATLAB Online).
- `screenPLS` ranks the sweet spot by fewest LVs, then lowest RMSECV
  (`Choose="fewest-components"`). Up to 0.20 it ranked by lowest RMSECV, then
  ratio, then LVs; pass `Choose="lowest-rmsecv"` for the old `BestModelID` and
  `Rank`.
- `screenPLS` `Models` has the stage columns (and any plan columns) after
  `PipelineID`.
- `Mode="random"` draws `NumPipelines` pipelines (default 500);
  `MaxPipelines` still sets the draw size when `NumPipelines` is not given.
- The same step listed twice in a stage is screened once; different steps with
  the same generated label get " #2", " #3", ...
- `reconstructScreenedPipeline(result)` rebuilds `BestModelID` when no ID is
  given.
- `plot.searchPath` uses the stage names and the option labels of the screen;
  `plot.screening` notes in its subtitle that the lowest RMSECV is optimistic.
- The tablets walkthrough no longer screens wavelength masks chosen on all
  calibration data (a leak): section 7 reports the optimistic and the
  fold-local RMSECV of each selection, and section 8 screens fold-local VIP/SR
  selectors and a fixed cut below the noisy region. The beer screening demo and
  learn page use named stages, one stacked plan for the step-order comparison
  and `BestModelID`.
- The packaged `.mltbx` is attached to the GitHub release of each version,
  once every test of that version has passed.

### Fixed
- Apps on a tablet (MATLAB Online on an iPad with a trackpad and keyboard;
  docs/APPS.md, "On a tablet"):
  - Cmd works as Ctrl in every shortcut (`command` and `meta`; undo, redo
    with Cmd+Shift+Z or Cmd+Y, copy), also in read-only script areas.
  - Esc has a second key, Ctrl+., and on-screen controls: a **Clear**
    button in the status bar of every window (what Esc does), a **Stop**
    button in windows with long runs (Model, Classification,
    VariableSelection, Diagnostics importance, Shapley and refit Cook's),
    on while a run is in progress; the help overlay keeps its × button.
    Not Cmd+.: MATLAB Online closes the figure on it, so PATworks gives it
    no meaning and the docs, the F1 help and the tooltips name Ctrl+.
  - Every data plot of every window uses MATLAB's own navigation: the
    default axes toolbar (zoom, pan, restore view, data tips; floating, so
    no tile resizes) and the default interactions (scroll or pinch to zoom,
    drag to pan), where plots used to turn them off or limit them to one
    axis. Click and Shift+click still select; Shift+drag still draws a
    selection box (the interactions are off from the Shift press to the
    release), and **Brush to cut** in Data turns them off while it is on.
    The view is not part of a window's state: `result`, `generateCode` and
    `Restore` are unchanged by a zoom. A redraw with new limits makes them
    the view Restore View and double-click return to, so the view stored
    before a zoom never brings back limits of the data shown before. In
    CVScheme a click on the map or the held-out strip acts on release, so
    a drag pans without naming a sample.
  - The F1 help of every window lists Cmd, Ctrl+., Clear, Stop and MATLAB's
    plot toolbar (VariableSelection also V and the heat-map rows); keys
    typed into an editable table (Validation's criteria) stay the table's.
  - `ipadCheck(Windows="Keys")` keeps what its probe window received
    outside the window, so it reports even when the window was closed.
  - `patworks.app.VariableSelection`: the selection frequency is half the
    upper stack with readable ticks and the threshold line; the per-run
    heat map moved to the lower plot (**Compare the runs by**: CV error or
    Selection per run, V, `showComparison`), at most seven rows of about
    16 px with a note naming the rows shown, its colour bar beside it; the
    proposed-regions panel is 280 px wide and fits a 1024 px window.
  - `patworks.app.Diagnostics`: each upper tile has its own legend inside
    its plot (`LegendLocation="best"`) with short entries; the T² and Q
    limit values moved to the info line; the Explain buttons are in two
    rows; the sample text wraps over four lines; the sidebar scrolls.
  - In MATLAB Online a window is centred left of the figure list (170 px
    kept free on its right; its right edge was cut off), 1024 px or wider
    when the screen allows, else as wide as fits with a note in the status
    bar (`AppTheme.windowPosition` returns it).
- Apps, metrics and docs:
  - `patworks.app.Validation` with `BaselineCV=` runs McNemar's test of
    the two cross-validations whenever both are given, also on
    calibration-only data and when the chosen cohort has no known class
    (it showed only "no test rows" and `result(app).Comparison` was
    `[]`). `Baseline` and `Candidate` are then `[]` and `Message`, the
    Compare note and the generated code say why the cohort was not
    compared.
  - Read-only script areas (CVScheme, Explore, Preprocessing, Workbench):
    while one has focus only Ctrl+Z/Ctrl+Shift+Z/Ctrl+Y, F1 and the
    window's own `scriptAreaKeys` keep their window meaning, so arrows,
    Esc, Delete or Enter pressed while reading the script no longer
    replace or clear the Explore selection (which has no undo) or remove
    a Preprocessing step. The Workbench stage keys (arrows, 1-8) still
    work from its script; Ctrl+C copies the text selected there.
  - `patworks.app.VariableSelection`: with a recipe that centres every
    variable (`MeanCenter`, `StandardScaler`, `ParetoScaler`, ...) the
    plotted calibration mean left the centring step out (the other steps
    refitted, same axis) and the title, info line, y label and legend say
    so; after centring the mean was round-off noise around 0.
  - The MCC tooltips of Classification and Validation name every reason
    for "–" (a class never assigned or never present, all assignments or
    all samples in one class), not only "all assignments in one class".
  - `metrics.pairedModelComparison` and `pairedClassifierComparison` take
    the task of a run's `Scoring` from `metrics.definition`, so every
    alias (`"matthewsCorrelation"`, `"balanced_accuracy"`, `"r_2"`, ...)
    is refused by the comparison of the other task; a PLS-DA run on
    numeric class codes scored with an alias was compared as a regression.
  - `monitoring.BatchMonitor`: the per-fold refit of `Preprocessing`
    slices per-row metadata (the `SampleIDs` of a `SpectralData`, any
    column with one entry per row) to each fold's rows, as `crossValidate`
    does. `GLSW(Mode="grouped")` on a `SpectralData` raised
    `patworks:preprocessing:SampleIDsSize` in the first held-out fit (the
    default `LimitMethod="crossvalidated"`), and an `EPO`/`GLSW` with an
    external block as tall as the calibration used the calibration IDs as
    external group labels in the folds only.
  - The skill's "Flag samples" recipe flags with `sampleDiagnostics`
    (`ReducedT2`, `ReducedQ`: each row against its own limit) and says
    that the outlier map's T² line is the new-sample limit; it held
    calibration rows to the prediction limit.
  - `functionSignatures.json` lists `patworks.app.Validation`'s
    `BaselineCV=` and `BaselineCVName=`.
  - Shipped guides (`docs/INSTALLATION.md`, `DIAGNOSTICS.md`,
    `PERFORMANCE.md`, `docs/README.md`, `README.md`, `CONTRIBUTING.md`,
    `SKILLS.md`, this changelog) link to files that do not ship in the
    toolbox (design notes, tools, CI) by their GitHub URL, so the links
    work in the installed toolbox.
- `patworks.app.Workbench` and `WorkflowState`: stamps are never handed out
  twice in a session (revisions start from the clock and only increase, also
  after an undo or a load), so a window opened before an undo and handed back
  after a new change is stale, not current. A second hand-off from a Model,
  Classification or Variable selection window that set the splits stage on its
  first is current. `wb.Proposal` is only the scans Diagnostics flagged (not
  the curation it was opened with), so Review flags in Data never excludes
  again a scan you have taken back; flags of a stale Diagnostics stage are not
  offered (`patworks:app:StaleProposal`); the counts say "N flagged", as the
  stage summary; `reviewFlags(wb, c)` keeps `c` as `wb.Proposal` until Data
  hands back. A hand-off the workflow refuses leaves the window dirty with the
  error in its status bar (`rejectHandOff`), not "Handed back". "Close all" in
  the close prompt still asks about the workbench's own changes. Diagnostics
  opens with `Model=` the workflow's model (its CV refits that model, also
  outside the app catalogue) and that model's own recipe. Validation gains
  `Curation=` (scan labels only, counted over the original data), which the
  workbench passes. The stage keys work while the read-only script has focus
  (in every window, a read-only text area no longer blocks the shortcuts;
  Ctrl+C there copies its selection). The help and docs state that the script
  rebuilds the stages up to the model and only notes Diagnostics and
  Validation.
- Packaging: the contributor design notes (`docs/design`) no longer ship;
  the plot gallery images that `docs/methods/plot-gallery.md` shows now do.
- App windows: `patworks.app.VariableSelection` shows the
  mean calibration spectrum after the recipe (fitted on the calibration
  rows) on the axis the selectors select on, and says so in its title, info
  line, y label and legend; a recipe that keeps the width but changes the
  axis (`XAxisInterpolator`) now also gives the masks and the regions that
  axis. `patworks.app.Explore` draws its colour bar horizontally above the
  two scatter views, so it no longer takes their width (and the loadings')
  at 1024 px. The `patworks.app.Preprocessing` data summary wraps (the name
  on its own line) in a row tall enough for it, never cut.
  `patworks.app.CVScheme(d, Rows="all")` opens data where only some rows
  have a `Role` (they are counted as *No role*; the calibration rows are
  still refused with `patworks:app:MissingRole`), and `patworks:app:ClassSize`
  names its remedy (docs/APPS.md, Default cross-validation).
- `patworks.app.WorkflowState`: `generateCode` writes a
  split scheme grouped or stratified by a `Samples` column (categorical,
  datetime, ...) as `cal.Samples.<name>` (it raised `patworks:app:NoCode`),
  and reads `y` only when the scheme is stratified by it, so spectra
  without responses work. The selection stage depends on the task and
  response. `accept` keeps the class column of a Classification result and
  refuses one fitted on another column, checks a VariableSelection result
  and a model's recipe against `ws.Splits` and `ws.Recipe` (refused while
  current, stale otherwise), and leaves the selection stage untouched when
  nothing was decided. The setters empty the `Restore` of the stage they
  replace.
- `patworks.app.Validation`: a report written before the cohort or the
  method-performance settings changed made the generated script fail with
  an undefined `comparison` or `assessment`, or write another report into
  its folder. Each report now keeps what it was written from:
  `result(app).Reports` has `Cohort` and `Settings`, and the script computes
  every report from its own cohort and settings (`report1Assessment`,
  `report2Comparison`, ...).
- `patworks.app.Validation`: `TestSeen=` names the cohorts whose rows were
  seen (`TestSeen="Test"`; `true` is the test rows). Their rows of the
  statistics table and the note in the window and the code name those
  cohorts, whichever is selected; before, the note named the selected
  cohort.
- `patworks.app.Validation`: with `CV=`, a clicked calibration point names
  its cross-validated prediction, as plotted (*(CV)*), not the fit.
- Model and Classification opened directly at a small size (1024×768)
  sometimes showed a band of about 30 px under a plot title that resizing
  removed (about one open in four). A hidden window's plot panel starts at a
  placeholder size, and a tile title or subtitle that changed while the window
  received its real size left the tiled layout with a stale measurement.
  Titles and info lines that change are now drawn by
  `patworks.app.internal.TileHeader` (text the layout does not measure; the
  axes keep one blank title and subtitle line), so changing them never changes
  the layout. The same holds for the title and info line of
  `patworks.app.VariableSelection`'s selection frequency, and the legend of
  the Model window's residual plot now sits inside the plot (its entries
  change with the selected sample).
- `PreprocessingInspector` labelled every axis "Wavenumber (cm⁻¹)", also
  the beer spectra (Vis-NIR, 400-2250 nm). It now names the axis from
  `Metadata.XAxisUnits` ("Wavelength (nm)", "Wavenumber (cm⁻¹)") and says
  "Axis value" when the units are not known.
- The inspector's raw and preprocessed spectra of several cohorts have a
  legend (one entry per cohort).
- Every `patworks.plot` function draws a visible figure before it returns
  (`drawnow`). MATLAB otherwise renders figures only when a script pauses or
  ends, so in a long walkthrough a figure could stay empty while later
  sections computed.
- App windows:
  - Model: the van der Voet suggestion passes `Groups=` the calibration
    SampleIDs to `randomizationTest` when they repeat, so replicate scans
    are one unit (as in the folds), not independent samples.
  - CVScheme opens on the shared default design (`defaultSplits`): fewer
    than 5 splits for fewer specimens or a smaller class (it failed to open
    before), and for a vector `y` with repeated `SampleIDs=` grouped by them
    (the code names them `sampleIDs`, a column offered under **Groups**).
  - Every window reads the calibration rows by one rule (no `Role` or all
    blank: every row; some blank: `patworks:app:MissingRole`), so splits
    handed between windows index the same rows; every window checks
    `Recipe=` alike (no model step: `patworks:app:RecipeHasModel`), and an
    unknown response is `patworks:app:Response` everywhere.
  - Classification: the SIMCA report heading says *mean class-model
    sensitivity* (not the curve's strict balanced accuracy); the Coomans
    plot shows every row: `patworks.plot.classScores` puts its legend
    outside the axes (inside, it hid the samples far from both classes,
    such as the 50 setosa rows against versicolor and virginica), takes its
    limits from every finite distance and the class limits, and draws an
    infinite distance on the edge (`Info.NumOffScale`); the data summary
    wraps; the
    report's numbers are right-aligned and the table is as tall as its rows.
  - VariableSelection: removing an earlier run keeps the shown run shown;
    undo and redo are refused (and disabled) during a run; the colour bar
    sits under the strips it keys, the frequency legend above its plot;
    "1806 nm · 1 variable" for a one-point region.
  - Explore: UMAP and t-SNE settings are written as literals that read
    back exactly (the cache keys too); R computes the map; with a
    continuous colour the cohort keys are grey (the colour bar keys the
    colours).
  - Model and Classification: Esc stops a run. `pick` keeps the name of
    the responses or labels (new `YName=` in Model and VariableSelection,
    `LabelName=` in Classification); a data variable named like a variable
    the script assigns is copied first, so `eval(generateCode(app))`
    reproduces `result(app)`.
  - The method catalogue lists options that share a help line and the
    CVScheme options.

- `validation.assessMethodPerformance`: `Version` of the result is
  `patworks.version` (it was the fixed text "0.15.0"). Its help now
  describes the precision estimator (within-level pair contrasts, method
  of moments), the parametric bootstrap intervals (`NumSimulations`,
  `Seed`), the Deming fit and the NaN default of every limit ("not
  assessed"), with references (ICH Q2(R2), ISO 5725-2, Linnet 1993).

### Fixed: numerical results change
Each of these changes numbers a careful user would call wrong before.

#### First audit of the core
- Per-sample triage (`sampleDiagnostics`, `OutlierTriagePlot`, the outlier
  triage of `summarizeWorkflow`), PLS models; every change is pinned in
  `tests/fixtures/sample_diagnostics_reference.json` against scipy/NumPy
  closed forms:
  - `T2`: score variances on an N−1 divisor, as for PCA and PCR (was N
    for PLS): every PLS T² value is multiplied by (N−1)/N (13/14 = 0.929 in
    the fixture).
  - `ReducedT2` and the T² limit: the single A(N−1)/(N−A)·F limit for every
    row (`T2Critical`, which now equals `T2CalibrationLimit`) is replaced by
    `T2CalibrationLimit`
    = (N−1)²/N·Beta⁻¹(C; A/2, (N−A−1)/2) for training rows and
    `T2PredictionLimit` = A(N²−1)/(N(N−A))·F⁻¹(C; A, N−A) for new rows
    (Tracy, Young & Mason 1992); `ReducedT2` divides each row by the limit
    of its cohort (fixture, N=14, A=2, C=0.95: 5.0697 and 9.0194 on the
    N−1 scale, was 8.4181 for every row against N-divisor T²), so the T²
    part of `Archetype` can change.
  - `CooksDistance` and `NormalizedCooksD` of non-training rows are `NaN`
    (was e²h/((A+1)s²(1−h)²) with h capped at 0.95, not a deletion
    statistic). The "influential-assay-suspect" class of a non-training row
    now needs a prediction-form |studentized residual| > 2 (was Cook's
    > 4/N and |studentized| > 2); the 3-D triage view draws test rows at
    Cook's = 0.
  - `Leverage` of non-training rows: 1/N + (t−t̄)(Tc'Tc)⁻¹(t−t̄)' from the
    calibration scores, not capped at 0.95 (was a least-squares
    leverage-per-T² fit, capped), the same h as `StudentizedResidual`;
    changes only rows with h > 0.95 (to rounding).
  - `StudentizedResidual` of non-training rows uses that uncapped h (via
    `StudentizedResiduals`); changes only rows with h > 0.95.
  Training-row leverage, studentized residual, Cook's distance, Q and its
  limit are unchanged.
- `PLSInspector.getRegressionStats` on a "train" split that is not the
  model's whole calibration set (for example a subset) now gives every row
  the prediction form e/(s√(1+h)); the calibration form e/(s√(1−h)) is kept
  for the model's own calibration rows only.
- Studentized residuals have one definition across the library, that of
  `patworks.outliers.StudentizedResiduals`: s² = SSE_cal/(N−A−1) and
  h = 1/N + (t−t̄)(Tc'Tc)⁻¹(t−t̄)' from the calibration scores; calibration
  rows e/(s√(1−h)), new rows e/(s√(1+h)). `PLSInspector.getRegressionStats`
  (and the inspector's studentized-versus-leverage view, its diagnostics
  table and their limit) now returns the detector's values; it used N−A,
  no 1/N and, for test and validation splits, that split's own SSE and
  T'T, which gave values too large by about √((N−A)/(N−A−1)) and NaN for a
  far new sample (h > 1). `sampleDiagnostics`, `OutlierTriagePlot` and
  `summarizeWorkflow` also take the values from the detector for PLS (they
  already used N−A−1 and 1/N, so only rows whose leverage was capped at
  0.95 change; see the triage entry above).
  `patworks.outliers.internal.leverage` is unchanged.
- `preprocessing.OSC(Method="wold")` (the default) follows Wold et al.
  (1998): from the first principal component score t it iterates t* = t
  orthogonalised to y, w from a generalised inverse of X (X*w = t*) and
  t = X*w, and that same t deflates the calibration and is used in
  `transform`. With centred data and more variables than samples X*w = t*
  exactly, so it stops after one pass at the y-orthogonalised PC1 score
  (Fearn 2000). Up to 0.20
  the fit deflated with the Y-orthogonal t* but `transform` removed X*w for a
  one-component weight, which is correlated with y: `transform(fit(X,y),X)`
  differed from the fit's correction (by 10-80% in tests) and removed up to
  two thirds of X'y, so `Pipeline({OSC, PLS})` lost predictive variation.
  Now transform repeats the fit's correction and, with more variables than
  samples, X'y is unchanged. `Weights`, `Scores`, `Loadings`,
  `RemovedVarianceRatio` and every transformed spectrum differ, and **no
  longer match chemotools** (which has the same mismatch); the two chemotools
  reference cases for Wold OSC now check the published property instead.
  `"sjoblom"` and `"fearn"` are unchanged.
- `regression.bayesianCLS(Constraint="nonnegative")`: proposals outside
  C >= 0 are rejected instead of reflected (`abs`). The reflected kernel of a
  correlated proposal is not symmetric, so the chain did not sample the
  stated posterior: components near zero had posterior means and upper
  limits biased upwards (about 30% on overlapping pure spectra). Posterior
  summaries and draws of this option change.
- `regression.bayesianCLS(PriorPrecision=λ > 0)` with
  `Constraint="unconstrained"` or `"nonnegative"`: the prior is the
  noise-scaled shrinkage C | σ ~ N(0, σ²/λ·I), and its K dimensions now enter
  the degrees of freedom (t posterior with P + 2 instead of P - K + 2 dof
  when unconstrained); the prior noise scale comes from the data residual
  without the λ‖C‖² term. Intervals with `PriorPrecision > 0` are narrower.
  `Constraint="simplex"` (the default) is unchanged: on the simplex the
  normaliser is not proportional to σ^−K, so the conjugate argument does not
  apply. `PriorPrecision=0` (default) is unchanged.
- `regression.PLS` (all algorithms): components stop when ‖X'Y‖ of the
  deflated data falls below eps times a reference (its initial value, and
  at least the size it has when the centred Y is only rounding, i.e. a
  constant response), instead of below an absolute eps. Data in small units
  (about 1e-5 with several responses, 1e-9 with one) no longer give zero
  stable components and `Coef = 0`; rescaling X and Y no longer changes the
  number of components. A response that earlier components already fit
  exactly now stops the model (`MaxStableComponents` smaller, with the
  `UnstableComponents` warning) instead of adding components made of
  rounding error. The batched PLS1 engines (`resamplePLS1`, `FoldGram`)
  use the same rule, including the constant-response floor, so a constant
  or near-constant response in a fold or resample gets the same component
  count as the exact fit (or is refitted exactly).
- `outliers.DModX`: the pooled residual SD and the F limit use the number of
  rows passed to `fit` (new property `CalibrationRows`), not the model's
  calibration count. Fitting on the model's calibration set is unchanged;
  fitting on another set (e.g. calibration + validation) used to shrink or
  inflate every DModX value. PATworks now departs from the chemotools
  reference cases that fit DModX on a different set than the model; those
  cases check the rescaled values.
- `RobustPLS`: `ResidualCovariance` divides by (kept rows − A − 1) instead of
  (kept rows − 1) and, with `Alpha < 1`, includes the consistency factor of
  the 0.975 trimming (Rousseeuw et al. 2004), so `ResponseDistance`, the
  response part of `InlierMask` and `diagnostics` flag about 1 − Confidence
  of clean samples (up to 0.20 about 3.9-5.5% at Confidence 0.975).
  Coefficients and predictions are unchanged.
- `augmentation.AddNoise(Distribution="poisson")` adds centred shot noise
  `Scale*(N - X)` with N ~ Poisson(X) (mean 0, SD `Scale*sqrt(X)`). It was
  `Scale*N` (as chemotools), which scaled every spectrum by 1 + `Scale` on
  average. Seeded Poisson-noise results differ.
- Whittaker smoothers (`WhittakerFilter`, `AsLS`, `ArPLS`, `AirPLS`) on a
  three-variable spectrum use the true second-difference penalty D'D with
  the default banded solver (an upstream special case put 5 instead of 4 at
  its centre, so banded and sparse solvers disagreed).
- Screening and the batched PLS1 engines (`screenPLS`, `plsPathSearch`,
  `permutationTest`, `MCUVESelector`, `CARSSelector`, `selectionStability`,
  `mccvOutlierMap`, `bootstrapPLS`) no longer apply `SavGol` or
  `ModifiedSincFilter` with `Dimension=1` (filtering across samples) once to
  all rows: held-out samples were smoothed into the training rows and the CV
  error was optimistic.
- `AsLS`, `ArPLS` and `AirPLS` correct every spectrum on its own from unit
  weights, for up to `MaxIterations` reweightings (Eilers and Boelens 2005;
  Baek et al. 2015; Zhang et al. 2010). Up to 0.20 (as chemotools)
  `transform` started every spectrum from the weights fitted on the first
  calibration spectrum and stopped after `MaxIterationsAfterWarmStart`
  iterations, so a corrected spectrum depended on which spectrum came first
  in the fit, and screening applied the step once to all rows although it
  was not row-wise. Corrected spectra differ (most for spectra unlike the
  first calibration spectrum and with small iteration caps), transform is
  slower, `MaxIterationsAfterWarmStart` is accepted but has no effect, and
  `InitialWeights_` is empty. The chemotools reference cases for these
  steps now check that each row depends only on itself.

#### Second audit of the core
- `monitoring.replayReferenceRun(SpectralMethod="centered-gradient")`: the
  library and the scans go through one operator on the library channels
  only. The measured difference is taken at `LibraryVariables`, then both
  are centred, LOESS-smoothed (`SpectralWindow`, in channels),
  differentiated with respect to the channel positions (true spacing),
  smoothed again and re-centred. Up to 0.20 the library was differentiated
  along its own columns and never smoothed while the scans were processed
  on the full grid and then cropped: with non-contiguous `LibraryVariables`
  (e.g. every second channel) every component score was half the true
  value, with `SpectralWindow > 1` a pure component leaked into the other
  scores, and bands with slope at a crop edge biased the scores. A scan that
  is c times a library row on the library channels now scores exactly c.
  Channels outside `LibraryVariables` are no longer read, so an invalid
  value there no longer marks a scan invalid. Component scores, raw
  predictions and refitted calibrations of this method change; `"direct"`
  is unchanged.
- `monitoring.BatchMonitor`: the Q and T² limits are, by default
  (`LimitMethod="crossvalidated"`), order statistics of cross-validated
  distances: each calibration row is scored by a standardisation and PCA
  fitted without it (leave-one-out up to 200 rows, else 20 interleaved
  folds), and the limit is the ceil(Confidence·(n+1))-th smallest: an
  empirical rank with approximate coverage that depends on the PCA being
  stable across the held-out fits, not a conformal guarantee (the
  jackknife/CV scheme has none; Barber et al. 2021). Rows of a held-out fit
  with a degenerate component are left out of the T² limit, with a warning
  and a note in `ThresholdMethod`. Up to 0.20 the limits were order statistics of the
  in-sample distances, which are smaller than a new spectrum's: in a
  simulation (n = 40, 60 variables, 3 PCs, Confidence 0.95) 27% (Q) and 11%
  (T²) of new in-control spectra exceeded them, against about 4% now. The
  old rule is `LimitMethod="resubstitution"`. New properties `LimitMethod`,
  `LimitQ`, `LimitT2`; `ThresholdMethod` is `"empirical-crossvalidated"`.
  `QLimit`, `T2Limit`, `QExceeded` and `T2Exceeded` change (limits are
  higher). With fewer than NumComponents + 2 rows the monitor falls back to
  resubstitution with the warning `patworks:monitoring:LimitFallback`.
- `monitoring.BatchMonitor` with cross-validated limits refits its
  `Preprocessing` on the training rows of every held-out fit, so the row
  being scored no longer shapes the preprocessing (MSC's reference
  spectrum, a scaler's statistics, a selector). Up to now the
  `Preprocessing` was fitted once on all calibration rows before the
  held-out fits. `LimitQ`, `LimitT2`, `QLimit` and `T2Limit` change for a
  learning preprocessing step (MSC on 14 synthetic spectra: held-out Q up
  to 0.3% apart); stateless steps (SNV, derivatives) and a mean centring
  that the monitor's own standardisation absorbs give the same limits.
  `compare` still uses the `Preprocessing` fitted on all calibration rows.
- `outliers.StudentizedResiduals`: values use the calibration statistics
  from `fit`: s² = SSE/(n − A − 1) (PLS spends one degree of freedom on the
  intercept) and h = 1/n + (t − t̄)(Tc'Tc)⁻¹(t − t̄)' with the centred
  calibration scores Tc. Calibration rows (`fitPredict`,
  `fitPredictResiduals`, or the new option `Workset=true`) get the
  internally studentized residual e/(s·√(1 − h)) (Cook & Weisberg 1982);
  new samples (the default for `predictResiduals` and `predict`) get the
  prediction form e/(s·√(1 + h)), as in the OLS prediction interval, which
  stays finite however far a sample lies. Up to 0.20 every batch used its
  own SD (n − A) and its own uncentred T'T without 1/n, so values depended on
  which samples were scored together. `CriticalValue` and all values change.
  `Leverage` and the PLS inspector's own studentized residuals
  (`getRegressionStats`, `sampleDiagnostics`) are unchanged.
- `metrics.limitOfDetection`: the default spectral noise variance (from the
  calibration residuals) divides the residual sum of squares by
  (n − 1 − A)·(p − A), the degrees of freedom left after the mean and the A
  latent variables (Wold 1978), instead of n·p. It was too small (about
  0.68 of the noise variance for n = 20, A = 5, p = 200), so `LODMin`,
  `LODMax`, `LOQMin`, `LOQMax` were too low and `AnalyticalSensitivity` too
  high. Values from `BlankSpectra` or `SpectralVariance` are unchanged.
- `outliers.DModX`: rows used to fit get the SIMCA workset correction
  sqrt(N/(N − A − A0)), so a typical calibration sample has DModX about 1.
  `fitPredict` and `fitPredictResiduals` apply it (they score the rows of
  XCAL); `predictResiduals`, `predict` and `scoreSamples` apply it only with
  the new option `Workset=true` and score new samples otherwise (unchanged).
- `doe.designSpaceMC`: the responses of one `ResponseSurfaceModel` are drawn
  jointly with their residual covariance (Peterson 2004): Σ from an inverse
  Wishart on the residual SSCP with DFE degrees of freedom, the coefficients
  from a matrix normal and, in predictive mode, a new run's error from
  N(0, Σ). Up to 0.20 each response was drawn independently, which made
  `JointProbability` about the product of the marginals for correlated
  responses (too low for positively correlated two-sided specs).
  `JointProbability`, `MarginalProbability` (multivariate t with
  DFE − q + 1 degrees of freedom), `InDesignSpace` and the summary change
  for models with several response columns; single-response models give
  identical draws. Responses in different models of a cell input are still
  independent; a singular residual covariance or DFE < q falls back to
  independent draws with the warning `patworks:doe:IndependentResponses`.
- `adaptation.XAxisInterpolator`: a fitted step (also first in a
  `Pipeline`) resamples spectra with any number of points, the width being
  checked against `Metadata.XAxis`; it used to raise
  `patworks:estimator:FeatureMismatch` for spectra from an instrument with
  a different grid, the case it exists for. No numbers change.

#### Final review
- `diagnostics.sampleDiagnostics`, `OutlierTriagePlot` and
  `summarizeWorkflow` on a PLS with fewer stable components than
  `NumComponents` (a rank-deficient X): T², its two limits, the leverage,
  the studentized residual and Cook's distance all use the stable
  components (`limits.StableComponents`). The T² limits were those of
  `NumComponents` while T² summed the stable scores, and Cook's distance
  was `NaN` for every row. SNV on three variables with `NumComponents=3`
  (2 stable), 14 calibration rows of the sample-diagnostics fixture
  (`tests/SampleDiagnosticsTest.m`): `T2CalibrationLimit` 6.357 -> 5.070,
  `T2PredictionLimit` 13.628 -> 9.019 (every `ReducedT2` grows by the same
  factor, 1.254 and 1.511); `CooksDistance` all `NaN` -> finite (largest
  0.122, none above 4/N). T² itself is unchanged.
- `RobustPLS` and `diagnostics.sampleDiagnostics` on a `RobustPLS`: one
  rounding level for orthogonal distances. An OD at most
  64·√p·eps(max(|x|, |x − x̄|, |x̄|)) + 2·ρ·‖x − x̄‖ counts as 0, in the
  fit's cutoff, `InlierMask`, `diagnostics` and `sampleDiagnostics`, for
  training and new rows alike; ρ is the new `OrthogonalRoundingLevel`, the
  model's projection error on the span of X when X has centred rank
  `NumComponentsFitted` (0 otherwise). The tolerance was
  64·eps(max|x − x̄|)·√p, which covers neither the rounding of a row far
  from the origin nor that projection error (it grows with the
  conditioning of the robust scatter): on exact rank-A data some training
  ODs exceeded it, by up to about 12x in simulations of the test case,
  differently on different machines, so `sampleDiagnostics` labelled
  rounding noise "spectral-residual". `InlierMask` now
  counts a row an orthogonal inlier when its OD, zeroed at that level, is
  at most `OrthogonalCutoff` (was OD ≤ cutoff + tolerance; rows differ
  only within the rounding level of the cutoff). `sampleDiagnostics` no
  longer raises the cutoff to the training rounding level: its
  `OrthogonalCutoff` equals the fitted one at the model's `Confidence`,
  `QCritical` is its square (at least `realmin`), and `ReducedQ > 1`, the
  "spectral-residual" archetype and `InlierMask` agree in every row. On
  rank-A training data `OrthogonalCutoff` is 0 (was the rounding level,
  about 1e-13 in the test case), `QCritical` `realmin`, every row in the
  model's span has OD and `ReducedQ` 0, and a row off the span by more
  than its rounding level has `ReducedQ` far above 1 (the Diagnostics
  app's OD/cutoff column shows √`ReducedQ`). Data of rank above A: ODs
  above the rounding level, cutoffs and flags are unchanged.
- `monitoring.BatchMonitor` with a row-aware `Preprocessing` (see Fixed):
  `GLSW(Mode="grouped")` on a `SpectralData` gives limits instead of an
  error; prefixes that read no per-row metadata are unchanged.
- One Hotelling T² definition and one pair of limits across the library,
  so the same PLS model flags the same samples in `outliers.HotellingT2`,
  `PLSInspector`/`PCAInspector`, `sampleDiagnostics`, `OutlierTriagePlot`,
  `summarizeWorkflow` and the Diagnostics window (table of tools and limits
  in docs/DIAGNOSTICS.md, "Which limit each tool uses"). Numbers on the PLS
  of `tests/fixtures/sample_diagnostics_reference.json` (N = 14, A = 2;
  `SampleDiagnosticsTest/plsT2AgreesAcrossTools`):
  - `HotellingT2` on PLS and PLS-DA divides the scores by their variances
    on an N−1 divisor, as for PCA (was N): every PLS T² is multiplied by
    (N−1)/N = 0.929 (first calibration row 3.434 -> 3.188, last test row
    10.317 -> 9.580). PCA T² is unchanged. `PredictionLimit` and
    `CalibrationLimit` of a PLS lose their N/(N−1) factor (C = 0.95:
    9.713 -> 9.019 and 5.460 -> 5.070); flags against them are unchanged.
  - `HotellingT2.CriticalValue` (and `Limit`, used by `predict` and
    `fitPredict`) is `PredictionLimit`, the new-row limit
    A(N²−1)/(N(N−A))·F⁻¹(C; A, N−A) of Tracy, Young & Mason (exact for
    fixed variables under normality, the standard approximation for
    fitted latent scores), for every model; it was the conventional
    A(N−1)/(N−A)·F, i.e. it grows by (N+1)/N (C = 0.95: 8.418 -> 9.019).
    New `predict(..., Cohort="calibration")` compares the model's own
    calibration rows with `CalibrationLimit`.
  - `PLSInspector` and `PCAInspector`: `HotellingT2Limit` is the new-row
    limit (8.418 -> 9.019 at C = 0.95, as `CriticalValue`); new
    `HotellingT2CalibrationLimit` (also in `latentSummary`); the distance
    figure and `showDiagnostic` draw one T² line per cohort kind
    (calibration rows: the calibration limit; test and validation rows:
    the new-row limit) instead of the conventional limit for every row.
    At C = 0.8 the inspector line was 4.000 for every row and flagged test
    rows 2-4; it now flags the same test rows (limit 4.285) and also
    calibration rows 1 and 14 (T² 3.188 and 3.297 against 3.062), as
    `sampleDiagnostics` always did.
  - `diagnostics.modelContributions`, `diagnostics.latentDiagnostics`
    and `RotatedPredictor` of a PLS or PLS-DA use the same N−1 variances
    (the Diagnostics window rescaled the contributions itself; its T²
    contribution view is unchanged):
    their PLS T² values are multiplied by (N−1)/N, `RotatedPredictor`
    `ScoreCovariance` and `ExplainedVariance` by N/(N−1).
    `latentDiagnostics` limits are percentiles, so its flags are
    unchanged. `sampleDiagnostics`, `OutlierTriagePlot`,
    `summarizeWorkflow` and the Diagnostics table are unchanged.
  - `plot.outlierMap` and `plot.distances` keep one T² line, the new-row
    limit, for every row; their help now says so and that calibration
    rows between the two limits are flagged by the other tools only.
- `plotting.QQPlot` (and `PLSInspector.createQQPlot`): the band drawn by
  `AddConfidenceBand` is a pointwise normal order-statistic band with the
  standard error of Fox (2016), the formula of `qqPlot` in R's car package:
  se_i = (b/φ(q_i))·√(p_i(1 − p_i)/n) around the reference line a + b·q,
  b its least-squares slope, p_i the Filliben positions. car evaluates the
  same formula at `ppoints(n)` around a quartile or robust line, so its
  band differs for the same residuals. The old band,
  std(r,1)·√(1/n + q²/Σq²), matched no recognised band. The legend says
  "95% Pointwise Normal Band" (was "95% Confidence Band"); the band is
  pointwise, not simultaneous. The 12 residuals of the plotting fixture at
  0.9: width at the ends 1.911 -> 2.121, in the middle (q = ±0.10)
  0.938 -> 1.308; lower end −2.531 -> −2.636.
- `regression.ConsistencyRegressor(Method="teacher")`: the view offset c
  applies to the second view only. The teacher's pseudo-labels carried
  the previous c, so it compounded over the rounds (towards w times the
  view bias) and bent the coefficients, and c was added to `Intercept`,
  shifting first-view predictions although the labelled loss gives the
  first view no offset. Now the pseudo-labels are the first-view
  predictions, c carries the ridge `Regularization` (was a fixed unit
  penalty that halved it at the default weight), `Intercept` stays the
  assayed mean and c is the new `ViewOffset` (add it to predictions of
  second-view spectra; 0 for "paired"). On the 32-row test example with
  every second row assayed and the second view shifted by [0.3 −0.2 0.5]
  (generating coefficients [2 −0.4 1]), defaults: `Coefficients`
  [1.373 0.371 0.666] -> [1.991 −0.360 0.981]; `Intercept` 1.259 -> 1.939;
  `ViewOffset` −1.160 (the view bias −shift·b is −1.160). The "paired"
  method is unchanged.
- `outliers.HotellingT2` on a rank-deficient model sets its limits with
  the components T² actually sums over (new property
  `NumInformativeComponents`: components with a calibration score
  variance below 1e-12 of the largest are left out of T² and of A), as
  `sampleDiagnostics` already did with the stable components. It used
  `NumComponents`, so a 2-degree-of-freedom T² was compared with a
  3-component limit and calibration rows between the two limits were
  flagged by `sampleDiagnostics` but not by `HotellingT2`,
  `PLSInspector`/`PCAInspector` (whose limits come from it), PLS-DA
  diagnostics or the Explore window. SNV on three variables with
  `PLS(NumComponents=3)` (two stable components), C = 0.95:
  `CalibrationLimit` 6.357 -> 5.070 and `PredictionLimit` 13.628 -> 9.019
  with the 14 calibration rows of `sample_diagnostics_reference.json`
  (`SampleDiagnosticsTest/rankDeficientPLSUsesItsStableComponentsThroughout`);
  with N = 20, 6.820 -> 5.361 and 11.255 -> 7.879. PCA with the default
  `NumComponents=[]` on N ≤ P data keeps N components, the last null: both
  limits were NaN (N − A = 0) and nothing was flagged; now A = N − 1, so
  `PredictionLimit` is finite (N = 6, C = 0.9: NaN -> 1669.5) and
  `CalibrationLimit` stays NaN (N − A − 1 = 0)
  (`SampleDiagnosticsTest/pcaWithANullComponentUsesItsRank`). Full-rank
  models are unchanged.
- `regression.PLS(Algorithm="simpls")`: `XWeights` are the NIPALS
  weights, which act on the deflated X, as for the other three algorithms:
  de Jong's directions r_a orthonormalised in order (exact, since
  span(r_1..r_a) = span(w_1..w_a); the r_a stay in `XRotations`). They
  were the unit r_a, which act on the undeflated X, so VIP, defined on the
  NIPALS weights (Wold et al. 1993; Chong & Jun 2005), depended on
  `Algorithm`. Now `featureSelection.VIPSelector` (and `FoldPLSSelector`
  with `Method="vip"`), the VIP of `bootstrapPLS`, the `"weights"` loading
  plots and the bootstrapped `Weights` of a SIMPLS model equal those of
  IKPLS and DSPLS for one response (`PLSVIPAlgorithmTest`). Other
  algorithms, coefficients, predictions, scores and loadings are
  unchanged. On `tests/fixtures/pls_vip_reference.json` (16 rows, 12
  variables, 3 LVs) the SIMPLS `XWeights` column 1 is unchanged, column 2
  moves by up to 0.037 and column 3 by up to 0.005; VIP of variables 6-9:
  0.8505 -> 0.8522, 0.4096 -> 0.4123, 0.3667 -> 0.3686, 0.3283 -> 0.3297
  (largest change 0.0027; the variables with VIP > 1 are the same).
- `bootstrapPLS` and `bootstrapPCA` with `Alignment="procrustes"`,
  `AllowReflection=false` and as many replicate as reference components
  (every PLS, and PCA with `ExtraComponents=0`): each replicate is first
  matched to the reference by signed correlation, then rotated by the
  proper Procrustes rotation. Without the matching a component whose sign
  merely flipped was a reflection the proper rotation could not undo, so
  the weakest direction was flipped instead and stayed reversed: with
  reference loadings of norms 3, 2 and 1 and component 2 negated in the
  replicate, the aligned loadings correlated [1 1 −1] with the reference;
  now [1 1 1] (`NativeBootstrapTest/properProcrustesUndoesASingleSignFlip`).
  Intervals of loadings and weights change for draws with an odd number
  of flipped components; `RotationDeterminant` stays positive. The
  alignment moved to `modelSelection.internal.alignLatentFactors`.
- `bootstrapPLS(..., QueryX=)`: the jackknife+-after-bootstrap limits are
  the ⌊α(n+1)⌋-th smallest lower and the ⌈(1−α)(n+1)⌉-th smallest upper
  candidate exactly (Kim, Xu & Barber 2020; α = 1 − `Confidence`, n the
  calibration samples with an out-of-bag prediction), and −Inf and +Inf
  when α(n+1) < 1. Two changes:
  - α(n+1) < 1 (n ≤ 18 at 95 %, n ≤ 8 at 90 %, n ≤ 98 at 99 %): the
    ranks were clamped to 1..n, so the limits were the smallest lower and
    largest upper candidate, finite but without the paper's guarantee; now
    −Inf and +Inf. The 18-row case of
    `NativeBootstrapTest/jackknifePlusLimitsAreInfiniteWhenTheRankDoesNotExist`
    at 95 % had finite limits and now has ±Inf.
  - α(n+1) an integer that 1 − `Confidence` rounds below in binary
    (1 − 0.9 = 0.09999999999999998): the plain floor gave a lower rank one
    too small, so the lower limit was one candidate further out. Ranks
    (lower, upper) before -> after: 90 %, n = 19: (1, 18) -> (2, 18);
    n = 29: (2, 27) -> (3, 27); n = 39: (3, 36) -> (4, 36); 80 %, n = 9:
    (1, 8) -> (2, 8); n = 14: (2, 12) -> (3, 12); n = 19: (3, 16) ->
    (4, 16); and so on for every n + 1 that is a multiple of 10 from 20
    (90 %) or of 5 from 10 (80 %). The upper ranks were right; 95 % and 99 % (where 1 − C rounds
    up) are unchanged for n ≥ 19 and n ≥ 99. The ranks are now computed by
    `modelSelection.internal.jackknifePlusRanks` with a 4·eps guard on the
    floor and the upper rank n + 1 − (lower rank)
    (`NativeBootstrapTest/jackknifePlusRanksAreTheExactOrderStatistics`).
  The number of draws stays fixed (`NumBootstraps`); the help and
  `docs/UNCERTAINTY.md` now say that the paper's coverage guarantee
  assumes a random (binomial) number of draws.

### Fixed: errors instead of silent wrong results
- `HotellingT2` `predict(..., Cohort="calibration")` raises
  `patworks:outliers:NoCalibrationLimit` when `CalibrationLimit` is
  undefined (N − A − 1 < 1, e.g. `PCA(NumComponents=4)` on 5 rows): every
  comparison with NaN was false, so it reported no outliers.
- `screenPLS` and `screeningPlan` with a `CovSelSelector` stage: the
  stage label reads `TopK` ("CovSel(5)"); it read a `NumVariables`
  property CovSel does not have, so the screen errored.
- `datasets.loadCoffee`/`loadFermentation*` internals: an unknown bundled
  data set raises `patworks:datasets:UnknownDataset` instead of an
  undefined-variable error; the shared padding kernel of the filters
  raises `patworks:preprocessing:PaddingMode` for an unknown mode, and the
  OPUS reader `patworks:io:OPUSDataType` for an unnamed data type.
- `gridSearch`, `randomSearch`, the PLS/PLS-DA path searches, interval
  searches and `explain.permutationImportance` raise
  `patworks:modelSelection:MissingDirection` (`patworks:explain:Direction`)
  for a metric without a better direction (`Scoring="slope"`, ideal 1)
  instead of keeping the first candidate (`gridSearch`) or picking the
  largest value (path searches). Rank by a callback such as
  `@(y, yp) abs(1 - patworks.metrics.slope(y, yp))` with `Direction="minimize"`.
- `validation.propagateSpectralUncertainty` tiles per-row `Metadata` (one
  value per spectrum) to the stacked perturbed copies; it used to pass the
  N-row metadata with N*m rows and, on the size error, silently predict
  again without metadata. Only a model whose `predict` rejects the
  `Metadata` option is retried without it; other errors surface.
- `HuberPLS` help: `Scale` defaults to false, as in `PLS` (it said PLS
  defaulted to true).

## [0.20.0] - 2026-12-07

### Highlights
- Neural networks in base MATLAB: MLP, 1-D CNN and two autoencoders.
- Native SVR, Gaussian process, LS-SVM, LW-PLS, k-NN, forests and boosting.
- PCA, PLS, PARAFAC and Tucker fit calibration data with gaps (EM imputation).
- PLS1 resampling in one batched run: about 2 to 20 times faster on bundled data.
- Reports for any model, also without a test set, names, units or an axis.
- Blend end point by moving-block SD, and the variogram of sampling theory.
- Preprocessing: background fit, more baselines and smoothers, LSS.
- Breaking: the aliases deprecated in 0.19 are removed (see Upgrading).

### Upgrading from 0.19
Code that uses a name removed in this release stops with an error; replace it
with the new name. Details are in the sections below.
- The aliases deprecated in 0.19 are removed: an old option name is rejected as
  an unknown name-value argument and an old property no longer exists. The old →
  new table is in
  [`docs/INSTALLATION.md`](docs/INSTALLATION.md#upgrading-from-019); see also
  Removed.
- `Axis` no longer means a dimension in `SavGol`, `ModifiedSincFilter` and
  `PoissonScaler`: use `Dimension`.
- `XAxis`, `XAxisUnits` and `XAxisLabel` options are now `Axis`, `AxisUnits` and
  `AxisLabel`; a few more options were renamed. These old names still work and
  warn `patworks:deprecated:<Old>` once per session (see Deprecated).
- Resampling of a PLS1 model is batched: results agree with 0.19 to about 1e-12
  relative, not bit for bit, and `NJobs` is not used there.
  `patworks.internal.fastPLS1("off")` restores the separate fits.
- `regression.PLS` raises `patworks:regression:InvalidResponses` for non-numeric
  responses (it was a MATLAB validation error), and some invalid inputs are now
  rejected (see Changed and Fixed).
- Numbers change where a defect was fixed (Q limits, `bayesianCLS` intervals,
  `screenPLS` with repeated CV, T² with null components): see Fixed.

### Added
- Neural networks, native in base MATLAB with an optional Deep Learning Toolbox
  backend ([`docs/MODELS.md`](docs/MODELS.md#neural-networks)):
  - `regression.MLP` and `classification.MLP`: multilayer perceptrons
    (`HiddenLayerSizes`, `Activation` relu/leakyrelu/elu/tanh/sigmoid/linear,
    `Dropout`, `BatchNorm`). Regression standardises the responses, fits several
    together and takes `Loss="mse"|"huber"`; classification has a softmax
    output, `predictProba` and `ClassWeights=[]|"balanced"|weights`.
  - `regression.CNN1D` and `classification.CNN1D`: 1-D convolutional networks
    for spectra (Cui & Fearn 2018; Acquarelli et al. 2017) with `ConvFilters`,
    `KernelSizes`, `PoolSizes`, `Pooling`, `GlobalPooling`, `DenseSizes`.
    Default: two blocks (8 and 16 filters of length 15, batch normalisation,
    relu, max pooling by 4), a 32-unit dense layer, dropout 0.2.
  - `decomposition.Autoencoder` (a Transformer): `EncoderSizes`, `DecoderSizes`
    (symmetric by default), `LatentDimension`, `Denoising` (denoising
    autoencoder, Vincent et al. 2008). `transform` returns the latent codes
    `latent1..`; `reconstruct`, `reconstructionError` (per sample, for anomaly
    limits), `CalibrationError`.
  - `decomposition.ConvAutoencoder`: 1-D convolutional autoencoder for spectra
    (a Transformer; Masci et al. 2011). The encoder is the convolution part of
    `CNN1D` (`ConvFilters`, `KernelSizes`, `PoolSizes`, `Pooling`, optional
    `DenseSizes`) ending in `LatentDimension` linear codes. The decoder mirrors
    it: each stage resizes the axis (`Upsampling="linear"` or `"nearest"`) and
    applies a stride-1 convolution (resize-convolution, Odena et al. 2016,
    instead of transposed convolutions).
  - `ConvAutoencoder` has the interface of `Autoencoder` (`transform`,
    `reconstruct`, `reconstructionError`, `CalibrationError`, `Denoising`) plus
    `inverseTransform(model, codes)`, which decodes codes, and `AxisLengths`,
    the axis length after each block. Any number of variables p ≥
    `prod(PoolSizes)` is reconstructed with p variables; fewer raise
    `patworks:decomposition:Architecture`. Inputs are centred and divided by one
    pooled SD. When it is worth it compared with PCA Q residuals and the dense
    autoencoder:
    [`docs/MODELS.md`](docs/MODELS.md#anomaly-detection-with-the-autoencoders).
  - Training options shared by all of them: `Optimizer="adam"|"adamw"|"sgdm"`,
    `LearningRate`, `LearningRateSchedule="constant"|"step"|"cosine"`
    (`LearningRateDropFactor`, `LearningRateDropPeriod`), `MaxEpochs`,
    `MiniBatchSize`, `WeightDecay`, early stopping on `ValidationFraction` with
    `Patience` (best weights restored), `Scale`, `Seed`, `Backend`, `Verbose`.
  - Fitted properties: `TrainingHistory` (Epoch, TrainingLoss, ValidationLoss,
    LearningRate), `NumEpochsTrained`, `BestEpoch`, `TerminationReason`,
    `ValidationRows`, `BackendUsed`. Training draws from seeded mrg32k3a
    substreams; the global random state is not touched.
  - `Backend="auto"` (default) uses Deep Learning Toolbox when it is installed
    and licensed: the same forward function runs on `dlarray` (`dlconv`,
    `dlgradient`, GPU when usable) and the native optimiser applies the update.
    Both backends train the same model up to rounding, and the stored network
    never needs the toolbox. `Backend="dlt"` without it raises
    `patworks:<namespace>:BackendUnavailable`.
  - The native backend has dense, 1-D convolution (stride, `"same"`/`"valid"`
    padding, dilation), max/average/global pooling, batch normalisation,
    inverted dropout and resize layers with hand-written gradients; MSE, Huber
    and cross-entropy losses; He/Glorot initialisation.
  - Errors `patworks:<namespace>:Architecture` (it also says when the inputs are
    named features without a spectral axis, such as PCA or PLS scores from an
    earlier pipeline step, which a convolutional network cannot use),
    `ValidationFraction`, `Patience`, `patworks:classification:TooFewClasses`,
    `patworks:decomposition:DecoderSizes`; warning
    `patworks:<namespace>:Diverged`.
- Support vector machines, Gaussian process and LS-SVM, base MATLAB only
  ([`docs/MODELS.md`](docs/MODELS.md#support-vector-machines)). One SMO solver
  with second-order working-set selection (Fan, Chen & Lin 2005; Chang & Lin
  2011) serves the SVM formulations:
  - `classification.SVMDA`: `Type="nu"` (nu-SVM, `Nu`), kernels `"polynomial"`
    and `"sigmoid"` (`Degree`, `Coef0`) and `Solver` (`"auto"`, `"platt"`,
    `"wss2"`). The default (`Type="c"`, linear or Gaussian kernel) still uses
    the Platt SMO solver and gives the same results as 0.19.
  - `SVMDA` `Probability=true` (`Seed`): Platt-scaled probabilities from
    internal CV with pairwise coupling, in `predictProba`,
    `ProbabilityA`/`ProbabilityB` and `diagnostics(...).Probabilities`.
    `predictProba` without it raises
    `patworks:classification:NoProbabilityModel`.
  - `regression.SVR`: epsilon- and nu-support vector regression, one model per
    response, linear-kernel `Coef`/`Intercept`.
  - `regression.GaussianProcess`: squared exponential and Matérn 3/2, 5/2
    kernels, optional ARD, hyperparameters by maximising the marginal likelihood
    (native projected L-BFGS, seeded restarts); `predict` returns the predictive
    SD, `predictInterval` normal intervals.
  - `regression.LSSVM`: least-squares SVM (kernel ridge with bias) with exact
    closed-form leave-one-out residuals (`LOOResiduals`, `RMSELOO`).
  - `outliers.OneClassSVM`: one-class SVM novelty detector (`Nu`), with the 1/-1
    `predict` and `scoreSamples` of the other detectors.
- Local, kernel and tree models, base MATLAB only, no Statistics Toolbox
  ([`docs/MODELS.md`](docs/MODELS.md#local-and-kernel-models)):
  - `regression.LocallyWeightedPLS` (LW-PLS; Kim et al. 2011/2013, Naes et al.
    1990): a weighted PLS model per new sample, weights
    `exp(-d/(std(d)*Localization))` on distances in global PLS scores
    (`DistanceSpace="scores"`, default) or spectra (`"x"`), Euclidean or
    Mahalanobis (`Distance`).
  - `LocallyWeightedPLS` options `NumNeighbors`, `NumGlobalComponents` and
    `NJobs` (over blocks of new samples); `[Y,DETAILS] = predict(...)` returns
    neighbours, weights and effective neighbour counts.
  - `regression.KernelPLS` (kernel NIPALS PLS, Rosipal & Trejo 2001) and
    `decomposition.KernelPCA` (Scholkopf, Smola & Muller 1998):
    `Kernel="rbf"|"polynomial"|"linear"`, `KernelScale="auto"` (median heuristic
    as in `SVMDA`), `Degree`, `Offset`, `Scale`; feature-space centring of new
    samples. A linear kernel reproduces PLS predictions and PCA scores.
  - `regression.RandomForest` and `classification.RandomForest` (Breiman 2001):
    bootstrap, `NumPredictorsToSample`, out-of-bag predictions and error,
    impurity and OOB permutation importance. Tree t uses substream t of `Seed`,
    so results do not depend on `NJobs`.
  - `regression.GradientBoosting`: least-squares boosting with `LearningRate`,
    `Subsample` for stochastic boosting, early stopping on `ValidationFraction`,
    `predictStages`, and `ImpurityImportance` over the trees kept after early
    stopping.
  - `classification.GradientBoosting`: gradient boosting for class labels
    (Friedman 2001, K-class TreeBoost on the multinomial deviance). Per stage
    one shallow regression tree per class is fitted to the class indicator minus
    the current probability, with one-step Newton leaf values; two classes use
    one tree per stage. See
    [`docs/MODELS.md`](docs/MODELS.md#gradient-boosting-for-classification).
  - `classification.GradientBoosting` has the options of
    `regression.GradientBoosting` (`NumTrees`, `LearningRate`, `MaxDepth`,
    `Subsample`, `NumBins`, `ValidationFraction` with `NumIterationsNoChange`,
    `Seed`); `predictProba`, `decisionFunction`, `predictStages`,
    `TrainLoss`/`ValidationLoss` (cross-entropy per stage) and
    `ImpurityImportance` over the kept trees.
  - All tree models share a native CART core (squared error, Gini or entropy)
    whose split search is vectorised over the sampled variables on
    quantile-binned predictors (`NumBins=256`; `Inf` = exact). The regression
    forest and boosting fit one response.
  - `classification.KNN` and `regression.KNN`: Euclidean, cosine or shrunk
    Mahalanobis distances, `DistanceWeight`, documented tie rule.
  - `classification.DiscriminantAnalysis`: LDA (`Type="linear"`), QDA
    (`"quadratic"`) and Friedman's regularised DA (`Pooling` = lambda,
    `Regularization` = gamma), `Priors`, `predictProba`; singular covariances
    are shrunk automatically (`AppliedRegularization`).
- Nonlinear models behind a compression step (PCA or PLS scores):
  - `Pipeline.predictProba` and `Pipeline.decisionFunction` send X through the
    fitted steps and call the final classifier, so a classifier behind `PCA` or
    `PLSDA` gives class probabilities and decision values;
    `patworks:pipeline:NoPredictor` when the final step has no such method.
  - Guide "Compress first: PCA or PLS scores in front of a nonlinear model" in
    [`docs/MODELS.md`](docs/MODELS.md#compress-first-pca-or-pls-scores-in-front-of-a-nonlinear-model):
    which step, why it belongs inside every fold, tuning the number of scores
    with the model, scaling of scores, and which models take spectra.
  - Learn lesson `tabletsNeuralNetworks`: PLS scores into an MLP and an SVR in
    one pipeline, the leak when scores are computed first, joint tuning of
    scores and network, PLS, PCA and autoencoder compression, a CNN on the
    spectra, training history, seed spread and one look at the test set.
- Calibration data with gaps in X
  ([`docs/MODELS.md`](docs/MODELS.md#gaps-in-the-calibration-data-em-imputation),
  [`docs/VALIDATION.md`](docs/VALIDATION.md#missing-predictor-values)):
  - `PCA`, `PLS` and `PLSDA` take the constructor option `MissingX="error"`
    (default, unchanged: `NaN` in the calibration X raises
    `MATLAB:validators:mustBeFinite`) or `"em"`: the model imputes the gaps
    itself (iterative/EM imputation; Walczak & Massart 2001).
  - The EM fit starts from column means, then alternates an A-component fit of
    the completed data (centring and scaling re-estimated) with replacing the
    gaps by its X reconstruction (`T·P'` for PCA and for the PLS X model), until
    the imputed values change by less than `Tolerance` (default `1e-8`,
    relative) or `MaxIterations` (default `500`; warning
    `patworks:missing:NotConverged`).
  - New properties `MissingX`, `MaxIterations`, `Tolerance`, `NumIterations`,
    `TerminationReason` (`"relative-change"`, `"maximum-iterations"`,
    `"complete-data"`), `NumMissing`, `MissingFraction`, `MissingIndices` and
    `ImputedValues` (only the imputed entries are stored, not the completed
    matrix).
  - The stored model is the fit to the converged completed data; data without
    `NaN` give exactly the `MissingX="error"` model. Such a model always keeps
    `CovarianceFactor`, and its `predict`/`transform`/`diagnostics`/... default
    to `MissingX="tsr"` for input with `NaN` (Q of gapped rows from the observed
    variables only, as in 0.19).
  - New errors: `patworks:missing:AllSamplesMissing` (a variable missing in
    every sample), `patworks:missing:TooManyComponents` (`min(n-1,p)` or more
    components cannot impute) and `patworks:missing:AllVariablesMissing` (a
    calibration sample with every variable missing).
  - `PARAFAC` and `Tucker` take `MissingX="error"` (default) or `"em"`: missing
    cells are imputed inside the ALS iterations (single imputation; Tomasi & Bro
    2005), and the objective and convergence use the observed cells only.
    Variables missing in every sample (e.g. a removed scatter region) are
    estimated from the multilinear model. Same `NumMissing`, `MissingFraction`,
    `MissingIndices`, `ImputedValues`. `NPLS` and `MultiwayPCA` still need
    complete arrays.
  - `crossValidate` accepts `NaN` in X when the template fits with missing
    values: `PLS`/`PLSDA` with `MissingX="em"`, or a `Pipeline` whose first step
    is such a model, a `PCA(MissingX="em")` or a `FittedImputer`. Imputation is
    learned on each training fold only; gapped test rows are predicted by TSR
    from the fold's model.
  - `Pipeline` `fit`/`predict` pass `NaN` under the same rule, so a `Pipeline`
    starting with a `FittedImputer` now fits data with `NaN` directly. Other
    templates and the searches still reject `NaN` X.
- Background and matrix-effect removal in `patworks.preprocessing`
  ([`docs/PREPROCESSING.md`](docs/PREPROCESSING.md)):
  - `BackgroundFit`: measured glass, container or solvent spectra fitted per
    spectrum with a polynomial or Whittaker baseline, asymmetric weights and
    non-negative amounts; `decompose` returns the amounts.
  - Baselines `SNIPBaseline`, `TopHatBaseline`, `IModPolyBaseline` and `BEADS`
    (baseline estimation and denoising with sparsity).
  - `EISC` (extended inverted signal correction) and `OPLEC` (optical
    path-length estimation and correction as a supervised step in front of PLS;
    `pathLengths` returns the factors).
- `EMSC` options `InterferentSamples` and `NumInterferentComponents`: the
  leading principal components of "bad" spectra (blanks, replicate differences)
  join the model as interferents (property `InterferentLoadings`). Without them
  results are unchanged.
- `WhittakerFilter` chooses `Lambda` by generalized cross-validation
  (`Lambda="gcv"`) or leave-one-out CV (`"cv"`) over `LambdaGrid`, per spectrum
  or once at fit (`LambdaScope`), with the hat-matrix diagonal from the banded
  Cholesky factor; `selectLambda` shows the choice. A numeric `Lambda` gives the
  earlier results bit for bit, and `FittedLambda` reports the lambda in use.
- New smoothers: `PSplineSmoother` (penalized B-splines on the axis, with
  GCV/CV), `WaveletDenoiser` (native Daubechies/symlet DWT, SureShrink or
  VisuShrink, soft or hard thresholds; no Wavelet Toolbox), `LOWESSSmoother`
  (with robustness iterations, `RobustIterations`) and `GaussianSmoother` (width
  in axis units or variables).
- `adaptation.LoadingSpaceStandardization`: loading space standardization (LSS;
  Chen, Morris and Martin 2005, Anal. Chem. 77, 1376–1384) converts a spectrum
  measured at a known temperature (or another measured continuous variable) into
  the spectrum at a reference temperature. It works as a `Pipeline` step and in
  `crossValidate`. See
  [`docs/CALIBRATION_TRANSFER.md`](docs/CALIBRATION_TRANSFER.md#standardise-to-a-reference-temperature-lss)
  and
  [`docs/PREPROCESSING.md`](docs/PREPROCESSING.md#matrix-and-path-length-effects).
  - It is fitted from a designed set of the same samples at several temperature
    levels, given as `Metadata.XExternal` with `ExternalSampleIDs` and
    `ExternalTemperature` (or as the fitted spectra with `SampleIDs` and
    `Temperature`); `transform` reads `Metadata.Temperature`, one value per
    spectrum. Metadata fields named `External...` now reach every fold whole.
  - Options `NumComponents`, `PolynomialOrder`, `ReferenceTemperature` (default:
    the median level), `TemperatureField`, `Extrapolation` (outside the designed
    range: `"error"` by default) and `LevelTolerance`.
  - The LSS note of the preprocessing guide now describes this step; its
    reference was corrected from Wülfert et al. (2000) to Chen, Morris and
    Martin (2005).
- `monitoring.movingBlockSD(X, BlockSize=B, Threshold=T, Consecutive=C)`:
  moving-block standard deviation of time-ordered blender scans (Sekulic et al.
  1996) with the end point (first scan after `C` blocks in a row below `T`);
  `Statistic` mean/pooled/max, per-variable SDs, `Relative=true` for the % RSD
  of predicted contents, numeric/datetime/duration `Time`. See
  [`docs/MONITORING.md`](docs/MONITORING.md#find-a-blend-end-point).
- `monitoring.variogram(series)`: process variogram of the theory of sampling
  (Gy; Esbensen) with the nugget `V(0)`, sill, range and the sampling-error
  variances of systematic, stratified-random and random selection per lag (exact
  integrals of the piecewise-linear variogram); relative or absolute units,
  increment `Mass`, `NumIncrements`, one variogram per column. See
  [`docs/MONITORING.md`](docs/MONITORING.md#characterise-a-process-with-a-variogram).
- `metrics.randomizationTest(y, predA, predB)`: paired randomisation test for
  the difference in prediction error of two models on the same held-out samples
  (van der Voet 1994). It sign-flips the per-sample differences in squared (or
  absolute) error, all scans of a `Groups` unit together; one- or two-sided, one
  test per response column. See
  [`docs/UNCERTAINTY.md`](docs/UNCERTAINTY.md#compare-two-models-fairly).
  - Few units: every sign pattern is enumerated (exact p-value). Otherwise
    `NumPermutations` random patterns are drawn from a seeded local stream.
- Batched PLS1 resampling: functions that refit one PLS1 model many times now
  solve all fits in one Lanczos (Krylov) run with exact per-resample centring
  and scaling. Selections are the same and results agree with the separate fits
  to about 1e-12 relative (measured). Guide:
  [`docs/PERFORMANCE.md`](docs/PERFORMANCE.md#batched-pls1-resampling); design:
  [`docs/design/FAST_PLS1_RESAMPLING.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/FAST_PLS1_RESAMPLING.md).
  - `MCUVESelector`, `outliers.mccvOutlierMap`, `bootstrapPLS` (coefficients,
    VIP, X weights and loadings, out-of-bag and query predictions; jackknife)
    and the fold loop of `plsPathSearch` (leave-one-out, repeated K-fold): 1.8
    to 13 times faster on the bundled studies.
  - `permutationTest` with the new
    `modelSelection.plsCVWorkflow(NumComponents=A, Splits=S)`: 2 to 24 times
    faster. The workflow is a cross-validation of a plain PLS (`Scale`,
    `Scoring` rmse/mse/r2, `Aggregation`) that works as any `@(X, Y)` workflow
    and is evaluated from per-fold Gram matrices (same row orders,
    `ExchangeabilityBlocks`, `Groups` and `Permutations`, same p-value).
  - `selectionStability` with the new `modelSelection.plsSelectionWorkflow`
    (`Method="vip"|"sr"|"coefficient"`, `NumComponents=A`, `Threshold=T` or
    `TopK=K`): the PLS variable selection of `FoldPLSSelector` as an `@(X, y)`
    selector, scored for all subsamples in one run (same subsamples, `Groups`,
    `Resamples` and `Seed`; same selections). See
    [`docs/MODEL_SELECTION.md`](docs/MODEL_SELECTION.md#check-selection-stability).
  - `intervalPLSSearch`, `multiIntervalPLSSearch` and the RMSECV of
    `CARSSelector` have a fold-Gram route that was not faster on the bundled
    studies (0.55 to 2.0 times), so it is off by default: a cost model takes it
    only where it predicts a clear win. A fold is refitted exactly when the
    estimated error of that route exceeds 1e-12. The cost-model constants ship
    as set from timings on the bundled studies in December 2026.
  - Conditions: one response, double data, `PLS` with `Algorithm=1` and no
    fitted preprocessing ahead of it (row-wise stateless steps are applied
    once). Resamples near a rank or stability limit are refitted exactly.
  - `patworks.internal.fastPLS1("off")` (or `PATWORKS_FAST_PLS1=off`) restores
    the per-resample fits; `tools/benchmarkFastPLS1.m` times both.
- Three loading views in `patworks.plot` for a fitted PCA, PLS, PLSDA or a
  pipeline ending in one; see the table "Loadings: line, heatmap, biplot or
  correlation loadings?" in [`docs/PLOTTING.md`](docs/PLOTTING.md):
  - `plot.biplot(model, d)`: scores and X loadings of two components in one view
    (Gabriel 1971); `Scaling="symmetric"` (α = 0.5), `"scores"` (row-principal,
    keeps sample distances) or `"loadings"` (column-principal, keeps variable
    SDs and correlations); `ColorBy`, `Labels`, `VariableLabels`, `MaxVariables`
    (30 largest loadings, or `"all"`), `ShowArrows`. Point · arrow reproduces
    the rank-2 approximation of the centred X.
  - `plot.correlationLoadings(model, d)`: correlation of every variable with two
    component scores inside the unit circle, with the 50 % (sqrt(0.5)) and 100 %
    circles (Martens & Martens 2001); `Highlight`, `VariableLabels`,
    `ColorBy="explained"|"none"`, `ShowResponses` (PLS responses, PLS-DA class
    indicators).
  - `plot.loadingsHeatmap(model, d)`: variables × components on a diverging
    scale centred at zero with symmetric limits; `Kind`, `Components` (all, up
    to 10), `Normalize="component"`.
- `report.calibration` and `report.classification` now produce a complete report
  from whatever the data and the model offer; see
  [Reports](docs/REPORTS.md#what-the-report-needs-and-what-it-does-without-it).
  - Without names, units, an axis or sample IDs they say "Response 1", no units,
    "Variable index" and the row numbers. Without a test set, reference values,
    cross-validation, `Search` or `Bootstrap` one sentence says what is missing
    and how to supply it. Unnamed calibration responses are matched to the test
    responses by position.
  - Models without T²/Q, a regression vector, VIP, loadings or scores (SVR,
    random forest, k-NN, MLP, Gaussian process, ...) get the largest prediction
    errors and permutation importance instead, and the reading hints describe
    only what is shown.
  - New option `GroupColumn` (default: `Samples.Batch`, `BatchID` or `Group`,
    else repeated sample IDs): the checks state how batches or replicate scans
    are spread over calibration, test and the cross-validation folds (flag when
    a fold splits a group), with samples and errors per group. `Samples.Time`
    adds residuals against time.
  - The classification report scores a test set only where it has true classes,
    flags test classes the model was not trained on and counts the samples a
    strict SIMCA model assigns to no class or to several.
  - A failing plot or table no longer stops a report: it is replaced by a line
    with the error identifier, listed in the new `Report.NotShown` table
    (`Expected` false) and reported by the warning
    `patworks:report:BlockFailed`. `Report.addNotShown` adds such a line to your
    own report.
  - Numbers that are not finite are written as "–" with a one-line explanation,
    never as `NaN`.
- `io.readMRSpectra` is back (removed in 0.19.0): MRSpectra Raman binaries with
  their JSON sidecar, and `.mrspectra` files in `importSpectra`
  (`Method="mrspectra"`).
- Demos:
  - New: `demoNeuralNetworks` (PLS against an MLP and a CNN, training history,
    autoencoder and convolutional autoencoder novelty scores),
    `demoKernelMethods` (SVR, LS-SVM, Gaussian process, SVM-DA probabilities,
    one-class SVM), `demoNonlinearModels` (PLS against LW-PLS, random forest and
    boosting) and `demoBlendMonitoring` (blend end point by moving-block SD of
    NIR scans, predicted content with block RSD, variograms with nugget and
    sill).
  - New steps: gradient-boosting classification with class probabilities
    (`demoCoffeePLSDA`), loading space standardization for temperature
    (`demoTransferMethods`), batched `plsSelectionWorkflow`/`plsCVWorkflow` with
    `selectionStability` and `permutationTest` (`demoSelectionStability`), and
    the randomisation test for two models (`demoPairedModelComparison`).
- Developer tooling: `tools/reference_gradient_boosting_classifier.py`,
  `tools/reference_loading_space_standardization.py` and
  `tools/reference_conv_autoencoder.py` are independent NumPy ports that
  reproduce the numbers pinned in the MATLAB tests;
  `tests/python/test_reference_scripts.py` compares them with the test sources.

### Changed
- `PLSInspector.inspect` and `PCAInspector.inspect` figures
  ([`docs/DIAGNOSTICS.md`](docs/DIAGNOSTICS.md#explore-interactively)):
  - Every figure has a title, and limit lines no longer appear in legends as
    "data1".
  - The scores ellipse is drawn as a line (its legend entry is the dashed curve,
    "95% Hotelling T² ellipse") at the Hotelling T² limit for a new sample,
    `2(n² − 1)/(n(n − 2)) · F(Confidence; 2, n − 2)`, as `patworks.plot.scores`.
    It was the χ² contour of the calibration scores, so the ellipse is slightly
    larger.
  - Scores figures get a menu per axis and Previous/Next buttons to step through
    the components (`ShowControls`, and
    `setScoreComponents(inspector, fig, [a b])` from code).
  - Weights, rotations and coefficients are labelled "X weight", "X rotation"
    and "Regression coefficient" instead of "Loading"
    (`LoadingsPlot(..., ValueLabel=...)`), and the coefficient legend names
    responses.
  - `x_vs_y_scores_k` is drawn by `InnerRelationsPlot` (all selected sets,
    calibration line, r and RMSE) with explained variance in its axis labels.
  - New figure `distances_cooks`: Cook's distance per calibration sample with
    the 4/N line; left out where `regressionInfluence` does not apply.
- When the batched PLS1 engine runs, `MCUVESelector`, `mccvOutlierMap`,
  `bootstrapPLS`, the path and interval searches and `permutationTest` run
  serially on the client (multithreaded matrix products) whatever `NJobs` says;
  `Execution.Reason` is `"batched-pls1"`. `plsPathSearch` counts a row-wise
  stateless recipe (e.g. SNV) once in `Work.PreprocessingFitCalls` instead of
  once per fold.
- Stricter option checks: `ScreeningInspector` (`XTest`, `YTest`, `Axis` size,
  `MaxRatio`, `RMSECVTolerance`), `ScreeningRatioPlot` (`MaxRatio`,
  `RMSECVLimit`, `SelectedModelID`), `bootstrapPLS`/`bootstrapPCA` `Quantities`,
  `summarizeWorkflow` `CrossValidation`, `screenPLS` `MaxPipelines` and
  `plot.searchPath` `Chosen` reject invalid values with a validation error
  instead of failing later (or silently using the first element).
- **One name for the spectral axis.** Options and properties that hold axis
  values, their units or their label are now `Axis`, `AxisUnits` and
  `AxisLabel`, as on `SpectralData`. Results are unchanged; the old names are
  deprecated (see Deprecated). See [`docs/DATA.md`](docs/DATA.md).
  - Preprocessing (option and property `Axis`): `RangeSelector`,
    `IndexSelector`, `PeakNormalizer`, `BandNormalizer`, `ConstantBaseline` and
    `ReferenceBaseline`.
  - Inspectors: `PLSInspector`, `PCAInspector`, `PreprocessingInspector` and
    `ScreeningInspector` (option and property `Axis`; `createInfluenceExplorer`
    `AxisLabel`); `InfluenceExplorer` (`Axis`, `AxisLabel`); `summarizeWorkflow`
    (`Axis`, `AxisUnits`).
  - Monitoring and explanation: `BatchMonitor` (property `Axis`; `compare` also
    returns `Axis`); `modelContributions` (`Axis`; the result also has `Axis`);
    `propagateSpectralUncertainty`, `plotBootstrapCI` and
    `explain.plotImportance` (`Axis`; `plotImportance` data also has `Axis`).
  - Detection: `DetectionPerformancePlot` (`Axis`, was `Wavelengths`);
    `iterativeTargetDetection`, `applyTargetDetection` and `scoreTargetTiles`
    (`Axis`, `AxisUnits`).
  - Unchanged: the metadata struct keeps its field names (`Metadata.XAxis`,
    `XAxisUnits`, `XAxisFromData`), and so do result fields that already carried
    them (`bootstrapPLS`/`bootstrapPCA`, `selectionStability`, `screenPLS`, the
    target detector's `Model.XAxis`, the readers). `plot.landscape` keeps
    `XAxis`/`YAxis` (the two axes of a map) and `XAxisInterpolator` keeps
    `CommonXAxis`.
- `plot.coefficients` and `plot.pipeline` take `Response` as a column number or
  a response name, like the other `plot.*` functions (`plot.designSpace` keeps
  the column number: a response surface has no response names).
- `iterativeTargetDetection` `QConfidence` → `Confidence` (default still 0.999)
  and `UMAP` `MaxEpochs` → `MaxIterations` (option and property). Results are
  unchanged; `iterativeTargetDetection` keeps `Settings.QConfidence` next to
  `Settings.Confidence`.
- The metrics-box switches of the legacy plotting views are `ShowMetrics`:
  `plotMCCVOutliers` and `plotDesignSpace` (was `ShowMetricsBox`),
  `ResidualDistributionPlot` (was `AddStats`, option and property) and
  `InnerRelationsPlot.show`/`render` (was `ShowStatistics`).
- `regression.PLS` rejects non-numeric responses at fit with
  `patworks:regression:InvalidResponses` and points to `classification.PLSDA`
  (it was a MATLAB validation error); `PLSDA` is the supervised compression step
  for class labels.
- [`docs/PERFORMANCE.md`](docs/PERFORMANCE.md) is now a user guide; the
  benchmark records moved to
  [`docs/history/PERFORMANCE_BENCHMARKS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/history/PERFORMANCE_BENCHMARKS.md).
- `demos.xml` lists every lesson. The usage skill (`skills/patworks-matlab`)
  names the capabilities added in this release.
- Tests and CI: a conformance suite (`tests/ConformanceTest.m`) checks every
  class with a public `fit`, generated tests check that every typed option in
  `functionSignatures.json` rejects invalid values, a weekly workflow runs the
  optional-toolbox profiles and a seed sweep, and CI enforces per-namespace
  coverage floors (see CONTRIBUTING.md). The CARS recovery test judges ten
  seeds: its sampling with replacement can lose a strong variable by chance.

### Deprecated
Each old name still works, warns `patworks:deprecated:<Old>` once per MATLAB
session and will be removed in a later release; both names with different values
raise `patworks:arguments:AliasConflict`. Old property names remain as hidden
read-only aliases (no warning).
- `XAxis` → `Axis` (options and properties listed under Changed), `XAxisUnits` →
  `AxisUnits`, `XAxisLabel` → `AxisLabel`, `DetectionPerformancePlot`
  `Wavelengths` → `Axis`.
- `iterativeTargetDetection` `QConfidence` → `Confidence`; `UMAP` `MaxEpochs` →
  `MaxIterations`; `ShowMetricsBox`, `AddStats` and `ShowStatistics` →
  `ShowMetrics`.

### Removed
- **`Axis` meaning a dimension (breaking).** The 0.19 alias `Axis` of
  `Dimension` in `SavGol`, `ModifiedSincFilter` and `PoissonScaler` (option and
  property) is gone, so `Axis` always means axis values. Migration:
  `SavGol(Axis=1)` → `SavGol(Dimension=1)`, `PoissonScaler(Axis="samples")` →
  `PoissonScaler(Dimension="samples")`, and read `obj.Dimension` instead of
  `obj.Axis`. The old name now raises MATLAB's unknown-argument error.
- The aliases deprecated in 0.19 are removed; the full old → new table is in
  [`docs/INSTALLATION.md`](docs/INSTALLATION.md#upgrading-from-019) (Upgrading
  from 0.19). Result-struct fields with the old names are kept.
  - Seeds: `RandomState` → `Seed`.
  - Responses: `TargetIndex`, `ResponseIndex`, `YColumns` → `Response`.
  - Validation and test sets: `XVal`/`YVal` → `XValidation`/`YValidation`;
    `InnerRelationsPlot` `XValScores`, `YValScores`, `ValColorBy`,
    `ValAnnotations`, `ValSampleIDs`, `ValOriginalRows` → `Validation…`;
    `TestSpectra`/`TestResponses` → `XTest`/`YTest`; `ValidationResult`,
    `CVResult` → `CrossValidation`.
  - Variable groups: `Groups` → `VariableGroups`; `GroupNames` →
    `VariableGroupNames`.
  - Scaling and regularisation: `SVMDA` `Standardize` → `Scale`; `Ridge` →
    `Regularization`.
  - Model settings: `SPORT` `Components` → `NumComponents`; `Cutoff` →
    `Confidence`; `RecursivePLSSelector` `Iterations` → `MaxIterations`;
    `MetadataFunctionTransformer` `Metadata` → `MetadataFields`; `PLS`/`PLSDA`
    `Copy` (no replacement); `permutationImportance` `Metric` → `Scoring`;
    `kernelTwoSampleTest` `Bandwidth` → `KernelScale`.
  - Preprocessing: `AsLS` `Penalty` → `Asymmetry`; `ArPLS` `Ratio` →
    `Tolerance`; `SolverType` → `Solver`; `MaxIterAfterWarmstart` →
    `MaxIterationsAfterWarmStart`; `PQN` `ReferenceSpectrum=` → `Reference=`;
    `VSN` `Tolerance` → `ResidualTolerance`.
  - Resampling and design: `mccvOutlierMap` `NumIterations`/`TrainFraction` →
    `NumResamples`/`SampleFraction`; `makeSplits` `Repeats` → `NumRepeats`;
    `doe.design` `NumTries` → `NumStarts`; `ResponseSurfaceModel.predict`
    `Alpha` → `Confidence` (= 1 − Alpha).
  - Plot targets: `Axes`, `Figure` → `Parent`.
  - Fitted properties: `NumTargets` → `NumResponses`; `Iterations` →
    `NumIterations`; `StopReason`, `ConvergenceStatus` → `TerminationReason`;
    `ComponentsFitted` → `NumComponentsFitted`; `QThreshold`/`T2Threshold` →
    `QLimit`/`T2Limit`.

### Fixed
- `plot.predicted` failed with `MATLAB:string:MissingNotSupported` when a
  statistic of a set was not defined: one or two samples (no SEP, R², slope or
  Syx) or a constant reference (no slope). Cards and labels now read "n/a" for
  such a value, without a unit (infinite values read "∞"), and a single sample
  predicted exactly still gets axis limits.
- A bias that is zero up to rounding reads 0 on the cards of `plot.predicted`
  and `plot.residuals`.
- Reports (`report.calibration`, `report.classification`):
  - captions, reading hints and checks name only the sets the report has (no
    "calibration and test samples" or "RMSEP on the test set" without a test
    set; no Bland-Altman sentence without test reference values);
  - counts agree with their nouns and verbs ("1 test sample has", "1 of 75 test
    samples has no true class"), and when no test sample is outside the T² or Q
    limits the sentence no longer gives a probability for "0 or more";
  - errors that are zero up to rounding (the calibration bias of a centred
    model, printed as `3.331e-16`) are 0 on the card, in the metrics table and
    in the checks: magnitude below 1e-12 times the largest reference value;
  - the two T² limits are linked: the Summary check and the caption of the table
    under Diagnostics each give both values and say which samples each limit is
    applied to;
  - Provenance lists the constructor options of every step with their values and
    nothing a fit produces (it listed every short public property, including
    `YMean`, `IsFitted` and `NumIterations`);
  - a SIMCA model, which has one PCA per class, gets a line that says so and
    points to the class distances instead of "must be a fitted latent-variable
    model with XScores";
  - a note that stands in for an item that is not shown never contains MATLAB's
    `<missing>` or `<undefined>` placeholder;
  - in the HTML a figure is shown at the width it has at 150 dpi whatever its
    capture resolution, in a frame as wide as the image, so a low-resolution
    capture is no longer a small picture in a wide frame.
- `Pipeline.summary` and `plot.pipeline` no longer error for a final step that
  records no `NumFeaturesOut` (`BiasCorrectedRegressor`,
  `SplitConformalRegressor`); the width is left empty.
- PCR components are labelled "PC" (not "LV") in model descriptions, scores and
  explained-variance labels, as in the pipeline diagram.
- `plot.preprocessing` labels the signal axis "Preprocessed signal" without the
  invented unit "(a.u.)".
- Demos showed no figures in MATLAB Online: `demoSupport.defaultVisibility`
  asked whether a local desktop was in use, which MATLAB Online does not have.
  Figures are now hidden only when MATLAB was started with `-batch`;
  `Visible="off"` still hides them on request.
- `preprocessing.SNV` and `preprocessing.RangeNormalizer` (with `UseMin=true`)
  reject a single variable at fit (`patworks:preprocessing:TooFewFeatures`)
  instead of returning `NaN` for every sample.
- `preprocessing.RangeNormalizer` warns `patworks:preprocessing:FlatSpectrum`
  for a spectrum with zero range (or zero maximum), as `SNV` does, instead of
  returning `NaN`/`Inf` silently.
- `preprocessing.OPLSFilter` raises `patworks:preprocessing:ZeroNorm` when no
  variation orthogonal to the response is left for a component (for example with
  one variable) instead of normalising a zero weight to `NaN`.
- `regression.PredictorEnvelope` and the paired regressors
  (`ConsistencyRegressor`, `PairedBarlowRegressor`): `getFeatureNamesOut` names
  the columns `transform` returns (`envelope0..`, `prediction`) instead of the
  input variables.
- `regression.BiasCorrectedRegressor` accepts a row vector of reference values,
  like the other regressors, and `score(model, X, y)` of the regressors accepts
  a row-vector `y`.
- `diagnostics` of a `Pipeline` ending in `classification.SVMDA` failed behind
  any step that hands on metadata (PCA, PLSDA, a selector) and whenever labels
  were passed, because `SVMDA.diagnostics` took neither labels nor `Metadata`;
  it accepts both and ignores them.
- Defects found in a code audit of every namespace (silently wrong results
  unless stated otherwise):
  - `outliers.QResiduals` (Jackson-Mudholkar): the limit fell below the mean of
    Q when the shape parameter `h0` is negative (one dominant residual direction
    plus a long noise tail), flagging in-control samples; the normal deviate now
    takes the sign of `h0`. The eigenvalue cutoff is relative to the variance of
    X, so small-amplitude spectra no longer give a NaN limit.
  - `regression.bayesianCLS`: the unconstrained sampler counted the noise
    variance twice, so `PosteriorSD` and credible intervals were off by about a
    factor of the noise SD.
  - `modelSelection.screenPLS`: repeated CV designs pooled only part of the
    out-of-fold predictions; multi-response RMSEC/RMSECV now average the
    per-response RMSE like the other metrics.
  - `decomposition.PCA`: Hotelling T2 and whitened scores ignore numerically
    null components (the default keeps `min(n, p)`, one more than `n` rows
    support), which gave values of 1e15 and beyond for new samples; the same in
    `outliers.HotellingT2`.
  - `preprocessing.EPO` removes only directions the external spectra support (no
    arbitrary null-space direction beyond their rank).
    `preprocessing.IndexSelector` reads a logical mask as a mask when `Axis` is
    set, and rejects values off the axis. `OSC` zero-norm checks are relative to
    the size of X.
  - `featureSelection.SRSelector` scores are scale-invariant.
  - `adaptation.SpectralRegistration` no longer fails with `NoSpectralStructure`
    from a rounding error at `-MaxShift`; `CanonicalCorrelationTransfer` handles
    unequal component counts. `augmentation.FractionalShift` evaluates "linear"
    padding at the fractional positions.
  - `io.readTable` reads decimal-comma column names ("1100,5") as 1100.5 instead
    of 11005.
  - `plot.scores` on a whitened PCA model, `plot.transfer` pairing of
    TRANSFERRED, `plot.cvCurve` for maximised metrics, `plot.predicted` with
    duplicate set names, grey for missing `ColorBy` values, Markdown image links
    with spaces in `report.Report`.
  - `inspector.summarizeWorkflow` RPD per response; inspector feature axes
    behind a width-changing step; `QQPlot` annotations follow the sorted points;
    titles for a negative `Response`; cellstr labels in `InnerRelationsPlot` and
    the inspectors; legends built by the caller are click-to-toggle again;
    `plotBootstrapCI` marks intervals that exclude zero when no threshold is
    given.
- Inputs that are now rejected with an error instead of giving a wrong or empty
  result: `NorrisWilliamsDerivative(Derivative=2)` with an even `GapSize` or one
  below 3 (`patworks:preprocessing:InvalidGapSize`), an empty index band in
  `BandNormalizer`, too few samples for the model in `outliers.mccvOutlierMap`
  (`patworks:outliers:TooFewSamples`).
- Selectors carry `Metadata.XExternal`/`XSource` to later pipeline steps.
  Integer-class options of `RobustPCA`, `UMAP`, `TSNE`, `SparsePCA` and
  `RotatedPCA` are stored as doubles.

## [0.19.0] - 2026-12-06

### Highlights
- **`SpectralData` everywhere.** Spectra, axis, responses and a sample table
  travel together through fitting, cross-validation, searches, plots and
  reports; `patworks.datasets.load` returns every bundled study this way.
- **One-call plots and reports.** `patworks.plot.*` reads axis, units,
  responses and metadata from the data and the fitted model;
  `plot.pipeline` shows how a model was built; `patworks.report.calibration`
  and `classification` write a complete calibration report (HTML, Markdown,
  JSON, PDF or a folder) from a fitted model without refitting it.
- **New methods from the literature:** calibration transfer by TOP, DOP and
  CCA, PDS with background correction, IOT in `CLS`, prediction-augmented
  CLS (`PACLS`), missing-data projection (TSR, PMP) in PCA and PLS, an
  interpolating imputer, and readers for JCAMP-DX and tidy tables.
- **Defaults that follow common chemometric practice:** mean-centred PLS
  and PLS-DA, pooled RMSECV, metric-aware scoring, axis-aware preprocessing.
- **Help and docs.** Every public help block follows one contract (when to
  use it, every option with its default, a runnable example); task guides
  in `docs/`; a rewritten Learn curriculum of 25 plain-text Live Scripts.

### Upgrading from 0.18
Results change for code that relied on these defaults; pass the earlier
value to reproduce 0.18 numbers. Details are in the sections below.
- `PLS`, `PLSDA`, `MCUVESelector` and `PiecewiseDirectStandardization`:
  `Scale=false` (was `true`). Searches build their PLS models the same way.
- `crossValidate` and the searches: `Scoring="auto"` (RMSE or accuracy;
  `crossValidate` used the model's own R²) and `Aggregation="pooled"`
  (was the mean of the fold scores).
- `SVMDA`: `KernelScale="auto"`; multiway models: `SampleMode=1`;
  `PARAFAC`: `Center=false`.
- `RangeSelector` and `BandNormalizer` keep the full spectrum by default;
  positions are axis values whenever the data carry an axis
  (`PositionUnits="index"` for indices).
- `SRSelector` centres X; `FoldPLSSelector(Method="sr"|"coefficient")` needs
  `Threshold` or `TopK`; `CARSSelector` returns its lowest-RMSECV round.
- `PLS.Intercept` is the true intercept (`YMean - XMean*Coef.'`).
- Error and warning identifiers use one area per namespace: code that
  catches identifiers should check the old-to-new table in
  [`docs/design/ERROR_IDS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/ERROR_IDS.md).
- About 60 options and properties have new names; the old names still work
  and warn `patworks:deprecated:<Old>` once per session (see Deprecated).
- Removed: `io.readMRSpectra`, the `wineregion` study and its examples.

### Added
- Missing data in PCA and PLS. **New samples with missing variables:** `PCA.transform`/`transformLatent`/`diagnostics` and `PLS.predict`/`predictAllComponents`/`transform`/`diagnostics` (and `PLSDA.predict`/`predictProba`/`decisionFunction`/`transform`/`diagnostics`) take `MissingX="error"` (default, unchanged) | `"tsr"` (trimmed score regression; Arteaga & Ferrer 2002) | `"pmp"` (projection to the model plane; Nelson, Taylor & MacGregor 1996). Rows without `NaN` give bit-identical results; an all-missing row raises `patworks:missing:AllVariablesMissing`; an underdetermined row warns `patworks:missing:IllConditioned` and gets the minimum-norm scores. TSR needs the calibration covariance of the observed variables, so `PCA` and `PLS` gain `StoreCovariance` (default `false`), which keeps `CovarianceFactor` (p-by-r, `F*F'` = calibration covariance, r ≤ min(n-1,p)); without it TSR raises `patworks:missing:CovarianceNotStored`. Q residuals of incomplete rows sum the observed variables only. New `PCA.diagnostics` (Scores, Reconstruction, Residuals, QResiduals, HotellingT2). **Interpolation imputer:** `FittedImputer(Strategy="interpolate")` fills each gap by linear interpolation along the spectral axis within its own spectrum (`Metadata.XAxis`, the SpectralData axis, the axis seen at fit, or the index; nearest value at the ends); it learns nothing from calibration data; new `Axis` property and `patworks:preprocessing:AllMissingRow`. **Missing responses:** `PLS(MissingY="omit")` drops calibration rows with a `NaN` in any response and records `NumOmittedRows`; the default `MissingY="error"` keeps the earlier error (`MATLAB:validators:mustBeFinite`). `crossValidate` accepts `NaN` responses for such a model (or a Pipeline ending in one): the rows are predicted out of fold but left out of fitting and scoring. See [`docs/MODELS.md`](docs/MODELS.md#missing-values) and `tests/MissingDataTest.m`.
- Consistent API names (docs/design/API_AUDIT.md). Searches and CV:
  `gridSearch`, `plsPathSearch`, `plsdaPathSearch` and `intervalPLSSearch`
  take `Seed` (default 2300, as `crossValidate`; fold *k* runs with the global
  stream seeded `Seed+k-1`; default results are unchanged); every CV and
  search result, and the bootstrap results, echo `Seed`. `screenPLS` returns
  `Results`, `BestIndex`, `BestScore`, `BestNumComponents`, `Scoring` and
  `Direction` like the other searches (`Models`/`BestModelID` stay).
  `bootstrapPLS`/`bootstrapPCA` add `Seconds`, `OutOfBagPredictions` and a
  top-level `Execution.Method/Backend/Concurrency/NJobsRequested`.
  `nestedValidate` accepts `Splits=` as well as `OuterSplits=`; `makeSplits`
  accepts `Classes=` for `Labels=`; `SpectralData` accepts `SampleIDs=` for
  `SampleID=`. Path and interval searches accept `Aggregation="auto"` and
  `Scoring="auto"` (now their spelled defaults; same results). Metric names
  accept `"balanced-accuracy"`. Every `Visible` option accepts `true`/`false`
  and `matlab.lang.OnOffSwitchState`. `plot.blandAltman`, `intervals`,
  `residuals`, `predicted`, `trajectory`, `distances` and `innerRelation`
  take `Response` as a name or a column. New non-deprecating aliases:
  `PLS`/`RobustPLS` `XScale` (= `XStd`), outlier detectors' `Limit`
  (= `CriticalValue`), `PredictorEnvelope.Coef`, `OSC`/`MultiwayPCA`/`MLPCA`
  `XLoadings`. Result structs that renamed a field keep the old field next
  to the new one (`permutationImportance` `Scoring`/`VariableGroups`,
  `limitOfDetection` `Response`, `mccvOutlierMap` `NumResamples`/
  `SampleFraction`, `BatchMonitor.compare` `QLimit`/`T2Limit`,
  `orthomax`/`iterativeTargetDetection` `TerminationReason`,
  `nestedValidate` `Splits`, `selectionStability` `Bands.NumVariables` next
  to `ChannelCount`). `functionSignatures.json` covers every
  `patworks.plot` function, `patworks.report`, the searches, CV, the io
  readers and `SpectralData`.
- `SpectralData` for everyday work: `d(rows)`, `d(rows, cols)`, `d(end)` and `d(rows) = []` index like `rows`/`select` (`numel(d)` and `size(d)` stay 1); `[d1; d2]` stacks samples on the same axis (`patworks:data:AxisMismatch` otherwise), matching responses and `Samples` columns by name and filling gaps with missing values; `join(d, tbl, Key="SampleID")` adds sample-metadata columns (left join; repeated keys are an error); `average(d, By="SampleID", Statistic="mean"|"median")` averages replicate spectra and responses and adds `NumReplicates`; `resample(d, newAxis, Method="linear"|"pchip"|"spline")` interpolates onto a new axis or another dataset's axis (ascending or descending; `Extrapolate=true` to go beyond the data); `hasReference`/`withReferences` select samples with finite responses; `toTable(d, WideSpectra=)` and `export(d, file)` write `.csv` (SampleID, metadata, responses, then one column per axis value) or `.mat`; `disp` shows the axis, each response with units and range, and a summary of each `Samples` column. See [`docs/DATA.md`](docs/DATA.md).
- Class labels in `SpectralData`: `ClassColumn` (default: a categorical or string `Samples.Class`), `classLabels`, `hasClassLabels`, `withClassColumn`. `PLSDA`, `SIMCA`, `SVMDA`, a classification `MatlabEstimator` and pipelines ending in one take their labels from it in `fit`, `fitTransform` and `score` when none are passed (`fit(patworks.classification.PLSDA(), d)`); the numeric responses are never used as labels (`patworks:data:NoClassLabels`). `plot.confusion`, `plot.classScores` and `report.classification` read the same column.
- `patworks.io.readJCAMP(files)`: JCAMP-DX 4.24/5.x reader written from the IUPAC specification (McDonald & Wilks 1988; Lampen et al. 1999). `##XYDATA=(X++(Y..Y))` in AFFN and compressed ASDF form (SQZ, DIF with Y checks, DUP, PAC), `##XYPOINTS=(XY..XY)`, `XFACTOR`/`YFACTOR`, compound (LINK) files with one row per spectral block, several files stacked as rows. `NPOINTS`, `FIRSTX`, `LASTX` and every line's X value are checked against the decoded data (`patworks:io:JCAMPNPoints`, `JCAMPFirstX`, `JCAMPLastX`, `JCAMPXCheck`, `JCAMPYCheck`, `JCAMPCompression`, `JCAMPFormat`, `JCAMPHeader`, `JCAMPVersion`, `JCAMPUnsupported`); peak tables raise `JCAMPPeakTable` unless `PeakTables="skip"`. Returns the reader struct (as `readSPC`/`readOPUS`) and a `SpectralData` as second output.
- `patworks.io.readTable(file or table)`: tidy CSV/Excel/table import to `SpectralData` — spectrum columns named by their axis value (or `SpectraColumns`), `SampleIDColumn` (default `"SampleID"`), `ResponseColumns`, `MetadataColumns`, `AxisName`, `AxisUnits`, `ResponseUnits`. Reads the CSV layout written by SpectralData export (SampleID, metadata, responses, one column per axis value).
- `importSpectra` dispatches `.jdx`/`.dx`/`.jcamp` to `readJCAMP` and `.csv`/`.tsv`/`.txt`/`.xlsx`/`.xls` files whose column names include a number to `readTable` (other text files are read as a plain numeric matrix as before); new `Method` values `"jcamp"`, `"table"`, `"text"` and `PeakTables`; a second output `[r, d] = importSpectra(file)` returns a `SpectralData` for every format. `demoSpectralReaders` shows a compressed JCAMP-DX compound file instead of the removed format. See [`docs/DATA.md`](docs/DATA.md#import-spectra-from-files).
- New Learn lessons (plain-text Live Scripts): `tabletsCalibrationTransfer`, `cornTransferWithoutStandards`, `coffeeSVMTuning`, `glucoseValidationDesign`, `beerSelectionUnderUncertainty`, `beerExplainingPredictions`, `exploringWithEmbeddings`, `tabletsFromModelToReport`, `blendCompositionWithoutCalibration`, `cornRobustCalibration`; new demos `demoTransferMethods`, `demoModelTuning`, `demoExplainAndEmbed`, `demoPipelineAnatomy`, `demoCalibrationReport`, `demoCalibrationFree`. Every Learn sheet and demo uses `SpectralData` and `patworks.plot`.
- `patworks.report`: `calibration(model, cal, test)` and `classification(model, cal, test)` build a complete report of a fitted model in one call without refitting it (summary card with RMSEC/RMSECV/RMSEP, SEP, bias, slope, Syx, R² and stated-rule flags; data, pipeline, preprocessing, model selection, performance, T²/Q diagnostics with flagged samples, interpretation, bootstrap uncertainty, provenance; for classifiers confusion matrices and per-class sensitivity, specificity and precision). `Report` builds your own (`addSection`, `addText`, `addTable`, `addFigure`, `addMetrics`, `addKeyValue`) and `save` writes one self-contained HTML file (base64 PNG images), a folder with HTML, JSON, CSV evidence and PNG figures, JSON, Markdown, or PDF (full with MATLAB Report Generator, else figures and tables). Existing files are never overwritten without `Overwrite=true`. See [`docs/REPORTS.md`](docs/REPORTS.md).
- `patworks.SpectralData`: spectra with axis, responses and a sample-metadata table; `rows`, `role`, `where`, `window`, `select`, `withX`. Transformers, `Pipeline` and `PLS` accept it (responses and axis taken from the data; preprocessing returns `SpectralData`, projections return scores).
- `patworks.plot`: one-call plots that read axis, units, responses and sample metadata from `SpectralData` and fitted models, draw one figure each (or into `Parent=ax`), and return a standard `patworks.plot.Plot` (`Figure`, `Axes`, `Graphics`, `Data`, `Info`, `save`). Functions: data `spectra`, `preprocessing`, `correlation`, `splits`; models `scores`, `loadings`, `scree`, `cvCurve`, `coefficients`, `importance`, `innerRelation`, `regions`, `screening`, `bootstrap`; prediction `predicted` (RMSE, SEP, bias, R², slope, Syx), `residuals`, `blandAltman`, `intervals`, `trajectory` (with EWMA/CUSUM/Shewhart charts), `comparison`; diagnostics `outlierMap`, `distances`, `contributions`; `transfer`, `confusion`, `classScores`, `designSpace`, `multiwayLoadings`; model selection `tuning` (hyperparameter landscapes, e.g. SVM C × kernel scale), `candidates` (every preprocessing candidate's CV curve), `cvSchemes` (CV designs side by side), `permutation`, `stability`; explanation and images `embedding` (UMAP/t-SNE), `shapley`, `effects` (PDP/ALE), `landscape` (EEM, residual and hyperspectral maps); `trajectory` adds `Chart="shewhart"` and plots precomputed values. `predicted`, `residuals` and `blandAltman` also take precomputed predictions (e.g. out-of-fold, `Predictions={[], cv.OutOfFoldPredictions}` for RMSECV). Metrics are written as a small transparent card (at most four lines) in the emptiest corner and are also returned in `Info`.
- How a model was built: `patworks.plot.pipeline(model, d)` draws a fitted pipeline (or bare estimator) as a flow of boxes from the data to the model — step names such as `SG 15 · d1 · poly 2`, `Range 1100–1700 nm`, `PLS · 5 LV`, what each step learned, the number of variables on each arrow, nested pipelines inline under a bracket, the kept fraction of selectors, classes of classifiers, explained variance, RMSEC (and RMSECV with `Predictions=`), and a thumbnail of the spectra after every step (`ColorBy`, `Summary="mean"`, `MaxSpectra`, `Orientation`). `patworks.plot.searchPath(result)` shows how a `screenPLS`, `gridSearch`/`randomSearch` or `plsPathSearch` result chose its recipe: one column per stage, one node per option coloured by the best CV score reached with it, the chosen model as a thick path and the `TopK` next-best as faint paths (long columns collapse into "+N more"). `summary(pipeline)` returns (or prints) one row per step with name, non-default settings, variables in and out and what was learned. Detailed step names are shared through `plot.internal.stepName(step, Detail=true)`. See [`docs/PLOTTING.md`](docs/PLOTTING.md#how-the-model-was-built) and `tests/PlotApiPipelineTest.m`.
- Every spectral estimator entry point (`fit`, `predict`, `transform`, `fitTransform`, `score`, `diagnostics`, `predictProba`, `decisionFunction`, `fitPredict`, `predictInterval`, `compare`) of the regression, classification, decomposition, outlier, monitoring, `MatlabEstimator`, `FittedImputer`, `MetadataFunctionTransformer`, `MLPCA` and matrix-mode `NPLS` classes accepts `SpectralData`. Responses are optional positional inputs there (taken from the data); `score` raises `patworks:estimator:MissingResponses` when neither is given.
- `patworks.datasets.load(name)` returns a study as `SpectralData` with `Role`, `Instrument`, `Batch` and similar columns; `loadStudy` still returns the struct.
- Help contract: `tools/helpContract` checks every public help block (summary line, example, See also, every option named) and `HelpContractTest` gates the converted namespaces and runs their examples (docs/design/HELP_PLAN.md).
- `reportPATworksTests` runs the suite without input prompts or stopping on failure and writes a compact summary to `artifacts/test-report.txt` (`Name=` filters tests). Intended for MATLAB Online and other interactive sessions.
- `PATWORKS_DEMO_STEPS` environment variable (`"echo"` or `"off"`) overrides `demoSupport.defaultStepMode` so demo walkthroughs do not pause outside `-batch`.
- Advanced first-order calibration transfer in `patworks.adaptation`, written from the published papers: `TransferOrthogonalProjection` (TOP; Andrew & Fearn 2004), `DynamicOrthogonalProjection` (DOP with kernel-regression virtual standards; Zeaiter, Roger & Bellon-Maurel 2006) and `CanonicalCorrelationTransfer` (CCA in a reduced PCA space; Fan et al. 2008). `PiecewiseDirectStandardization` gains `PoolingWindow` (double-window PDS, default 1 = ordinary PDS) and `BackgroundCorrection` (default `true`, the existing local-centering background term of Wang, Veltkamp & Kowalski 1991; `false` fits through-origin local maps). These two options at their defaults leave the algorithm unchanged, but PDS results still change because the local PLS models now default to `Scale=false` (see Changed; pass `Scale=true` for earlier numbers). See [`docs/CALIBRATION_TRANSFER.md`](docs/CALIBRATION_TRANSFER.md).
- Calibration-free and minimal-calibration mixture methods: `patworks.regression.PACLS` (prediction-augmented CLS; Haaland & Melgaard 2000) adds interferent/drift shapes to the CLS library at prediction — supplied (`Augmentation`, `NumAugmentationComponents`), from calibration residuals (`NumResidualComponents`) or per call (`predict(...,Augmentation=Q)`); with no shapes it equals `CLS(Algorithm="ls")`. `CLS(Algorithm="iot")` (IOT; Muteki et al. 2013) gains `EstimateScale` (one fitted pathlength/intensity factor per spectrum, returned as `Scale`; closure alone does not remove it) and `ConditionTolerance` (near-dependent libraries raise `patworks:regression:IndistinguishableMixtures`; ratio in `ConditionRatio`). CLS diagnostics gain a `Scale` field. Existing IOT results are unchanged. See [`docs/MODELS.md`](docs/MODELS.md#calibration-free-and-minimal-calibration-methods) and `tests/MixtureCalibrationFreeTest.m`.

### Changed
- **Error and warning identifiers: one area per namespace (breaking).** Every
  identifier is `patworks:<area>:<Reason>` with the namespace as the area:
  preprocessing `scale`/`scatter`/`baseline`/`projection`/`selection`/
  `smooth`/`physics`/`derivative` → `preprocessing`; `selection`/`rpls` →
  `featureSelection`; `projection` → `decomposition` or `multiway`;
  `integration` → `io`, `compose` or `validation`; `bootstrap`/`assay` →
  `modelSelection`; `semi`/`envelope`/`compose` (MultiBlockRegressor) →
  `regression`; `image` → `detection`; `granules` → `datasets`; `audit` →
  `inspector`; `outliers` and `inspector` swapped back in
  `regressionInfluence`/`CooksDistance`. The two-part IDs gain an area:
  `patworks:NotFitted`, `FeatureMismatch` and `MissingResponses` →
  `patworks:estimator:*`; the `Pipeline` IDs → `patworks:pipeline:*`;
  `NJobs`/pool IDs → `patworks:parallel:*`; `InvalidMatrix` →
  `patworks:arguments:InvalidMatrix`; `NativeOnly` and the filter IDs
  (`InvalidWindowLength`, …) take their namespace. The `<Reason>` part,
  messages and behaviour are unchanged, and `patworks:deprecated:*` stays.
  MATLAB cannot alias identifiers: code that catches or silences an old
  identifier must use the new one. The complete old → new table, the rule
  and its exceptions are in
  [`docs/design/ERROR_IDS.md`](https://github.com/JeppeHagedorn/patworks/blob/main/docs/design/ERROR_IDS.md);
  `tools/auditErrorIds.py --check` enforces the rule.
- **Options renamed before their first release** (added in this cycle, no
  alias): preprocessing `Units` → `PositionUnits` (`RangeSelector`,
  `PeakNormalizer`, `BandNormalizer`, `ConstantBaseline`,
  `ReferenceBaseline`; property too); `DynamicOrthogonalProjection`
  `KernelWidth` → `KernelScale` (and `EffectiveKernelWidth` →
  `EffectiveKernelScale`); `TransferOrthogonalProjection` and
  `DynamicOrthogonalProjection` `Loadings` → `XLoadings`;
  `PiecewiseDirectStandardization` `SecondWindowLength` → `PoolingWindow`;
  `plot.outlierMap`/`plot.distances` `QMethod` → `QLimitMethod` (also the
  `Info` field); `plot.classScores` `Scale="auto|linear|log"` →
  `LogScale="auto|none|all"`; `plot.embedding` `Method` → `AxisLabel` and
  `Reference` → `ShowReference`; `plot.comparison` `Info`/`Data`
  `RMSE_A`/`RMSE_B` → `RMSEA`/`RMSEB`.
- `crossValidate` returns `TrainIndices`/`TestIndices` by default
  (`ReturnIndices=true`); pass `ReturnIndices=false` for the earlier empty
  fields.
- `datasets.load` records what each study's spectra measure in `Info.SignalLabel` ("Absorbance" for the NIR studies, "Raman intensity" for glucose), which plots use for the signal axis; other data default to "Signal".
- `PACLS` with `NumResidualComponents > 0` and no calibration concentrations warns `patworks:regression:ResidualShapesNoEffect`: the residual shapes are then orthogonal to the pure spectra and leave the concentrations equal to CLS (only `AugmentationScores` and `Residuals` change). Fit with concentrations or supply the interferent in `Augmentation`. Results unchanged.
- An explicit `Direction` that contradicts the metric chosen by `Scoring="auto"` (`gridSearch`, `randomSearch`) or reported by the workflow (`permutationTest`) raises `patworks:modelSelection:DirectionConflict`; earlier it silently ranked or tested the opposite way (e.g. `Direction="maximize"` written for the old R² default now meets RMSE).
- Axis-unit steps (`RangeSelector`, `PeakNormalizer`, `BandNormalizer`, `ConstantBaseline`, `ReferenceBaseline`) with `PositionUnits="auto"` and no axis raise `patworks:preprocessing:NoAxis` when a position exceeds the number of variables + 1 (it is clearly an axis value) instead of clipping it to the last variable. Pass the data as `SpectralData` or `Metadata.XAxis`, or `PositionUnits="index"` to clip as before.
- `featureSelection.SRSelector` (and `FoldPLSSelector(Method="sr")`, `plot.importance(Method="sr")`) centres X before computing the selectivity ratio, as defined by Rajalahti et al. (2009). On raw spectra the uncentred ratio passed nearly every variable. `Center=false` gives the earlier (upstream chemotools) behaviour.
- With `SpectralData` and no labels, `score` of `PLSDA`, `SIMCA` and `SVMDA` raises `patworks:data:NoClassLabels` (was `patworks:estimator:MissingResponses`) when the data have no class column, and `fit` no longer uses numeric responses as labels: name a numeric label column with `ClassColumn` (or pass the labels). `Pipeline.diagnostics` no longer passes `d.Y` to a final classifier. `report.classification` defaults to `ClassColumn=""` (the data's class column, else `"Class"`).
- `adaptation.PiecewiseDirectStandardization` local PLS models default to `Scale=false`, like `PLS`; pass `Scale=true` for the earlier behaviour (and upstream chemotools parity).
- **Model defaults (results change).** `regression.PLS`, `classification.PLSDA` and `featureSelection.MCUVESelector` default to `Scale=false` (mean centring only), like `HuberPLS`, `PCR`, `MLR` and `SIMCA`; every model that builds a default `PLS()` inside (`SplitConformalRegressor`, `MultiBlockRegressor`, `FoldPLSSelector`, ...) follows. Pass `Scale=true` for the old autoscaling.
- **SVMDA kernel width.** `classification.SVMDA` defaults to `KernelScale="auto"`: for `Kernel="rbf"` the Gaussian width is the median Euclidean distance between pairs of training rows (standardized when `Scale=true`; at most 500 rows, `round(linspace(1,n,500))`) divided by √2, computed once in `fit` and stored in the new `FittedKernelScale`. A numeric `KernelScale` keeps its meaning; pass `KernelScale=1` for the old default.
- **Multiway sample mode.** `multiway.PARAFAC`, `Tucker`, `NPLS` and `MultiwayPCA` default to `SampleMode=1` (samples in the first mode, as in the bundled dorrit study). Pass `SampleMode=3` for the old default.
- **PARAFAC centring.** `multiway.PARAFAC` defaults to `Center=false`, so its profiles read as spectra. Pass `Center=true` for the old default.
- `multiway.Tucker` still requires `Ranks` (no default); `fit` without it now raises `patworks:multiway:Ranks` with an example call (`Tucker(Ranks=[2 2 2])`).
- Reference-parity tests whose fixtures were generated with autoscaled PLS pass `Scale=true` explicitly; fixture numbers are unchanged.
- **New model-selection defaults (results change).** Pass the earlier value to reproduce older numbers.
  - `crossValidate`, `imputedCrossValidate`, `gridSearch`, `randomSearch` and `nestedValidate` default to `Scoring="auto"`: `"rmse"` for regressors and `"accuracy"` for classifiers (PLSDA, SIMCA, SVMDA, a classification `MatlabEstimator`, a pipeline ending in one, or label responses). `crossValidate` used `Scoring="model"` (the estimator's own score, R² for PLS, higher is better); pass `Scoring="model"` for it. The result's `Scoring` holds the metric used.
  - RMSECV is pooled: `Aggregation` defaults to `"pooled"` (one score over all out-of-fold predictions) in `crossValidate`, `imputedCrossValidate`, `gridSearch`, `randomSearch`, `nestedValidate`, `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch` and `multiIntervalPLSSearch`. Every named metric and callback can be pooled (accuracy and balanced accuracy over all held-out predictions, R², SEP and slope over all held-out rows); `Scoring="model"` cannot, so it keeps the mean of the fold scores. Pass `Aggregation="mean-fold"` for the earlier mean of fold scores.
  - Searches build PLS and PLS-DA without autoscaling: `plsPathSearch`, `plsdaPathSearch`, `intervalPLSSearch` and `multiIntervalPLSSearch` take `Scale` from a default `PLS()`/`PLSDA()` (now `Scale=false`) unless `ModelOptions` sets it, matching `screenPLS` and `bootstrapPLS`. Pass `ModelOptions=struct('Scale', true)` for the earlier autoscaled search models.
  - `permutationTest` defaults to `Direction="auto"`: WORKFLOW may return a result struct with `Score` and `Scoring` (e.g. a `crossValidate` or `nestedValidate` result), and the direction follows the metric as in the searches (minimize RMSE, MSE, MAE, SEP, Syx; maximize R², accuracy, balanced accuracy). A workflow that returns a plain number now needs an explicit `Direction` (`patworks:modelSelection:MissingDirection`); pass `Direction="maximize"` for the earlier default. The result gains `Scoring`.
  - Group-leakage errors (`patworks:modelSelection:GroupLeakage`, `NestedGroupLeakage`) now say how to build group folds: `makeSplits(n, Method="group", Groups=groups)`.
- Axis-aware preprocessing steps read the axis from the data. `RangeSelector`, `PeakNormalizer`, `BandNormalizer`, `ConstantBaseline` and `ReferenceBaseline` take a new `PositionUnits` option (`"auto"` default, `"index"`, `"axis"`): with `"auto"` their positions are axis values whenever an axis is available (the `XAxis` option, or the axis of a `SpectralData` or `Metadata.XAxis` at fit), otherwise variable indices; `"axis"` without an axis raises `patworks:preprocessing:NoAxis`. The adopted axis is stored in `FittedAxis` and re-read on every fit. Code that passes **index** positions to a `SpectralData` (or a fit with `Metadata.XAxis`) must add `PositionUnits="index"`. Omitted positions now always mean the documented variables, never an axis value: with an axis, the default `Start` of `RangeSelector`, `BandNormalizer` and `ReferenceBaseline` is the first variable (was the axis value 0), `PeakNormalizer`'s default `Point` the first variable (was the axis value 1) and `ConstantBaseline`'s default region the first two variables (was axis values 1 to 2).
- `RangeSelector` and `BandNormalizer` keep the full spectrum by default (`End` omitted keeps the last variable). Results change for code relying on the old default `End=-1`, which dropped the last variable; pass `End=-1` (index units) for the old result.
- Help rewritten to the help contract for every public function in `patworks.modelSelection`, `patworks.validation` and `patworks.metrics`: when to use each one (and which sibling instead, e.g. `plsPathSearch` vs `gridSearch` vs `screenPLS`), every option with its default, the result fields, result-changing notes (mean-fold vs pooled RMSECV, n − 1 vs n − 2, absolute `ScoreTolerance` vs fractional `RMSECVTolerance`) and a runnable example on bundled data. `HelpContractTest` now gates these namespaces too.
- Help rewritten to the help contract for every public class and function in `patworks.regression`, `patworks.classification`, `patworks.decomposition`, `patworks.multiway` and `patworks.compose`: plain summaries, when to use each model and which sibling instead (PLS/PCR/MLR, HuberPLS/RobustPLS, PLSDA/SIMCA/SVMDA, PCA/RobustPCA/SparsePCA, PARAFAC/Tucker/NPLS), every option with its default, fitted properties, result-changing notes (scaling and sample-mode defaults; t-SNE cannot place new samples; strict SIMCA can assign no class) and a runnable example on bundled data. `HelpContractTest` gates these namespaces; `Contents.m` lines follow. No code or defaults changed.
- Help rewritten to the help contract for every public class and function in `patworks.outliers`, `patworks.inspector`, `patworks.monitoring`, `patworks.explain` and `patworks.detection`: what each one answers and which sibling to use instead (T²/Q/DModX/Cook's distance, PDP/ALE, permutation importance/Shapley, BatchMonitor/kernelTwoSampleTest), every option with its default, result fields, result-changing notes (batch-local leverage and studentized residuals, one-sided studentized limit, interventional Shapley values, descriptive percentile limits) and a runnable, headless example on bundled or synthetic data. `HelpContractTest` gates these namespaces; `Contents.m` lines follow. No code or defaults changed.
- Help rewritten to the help contract for `SpectralData`, `Pipeline`, `Transformer`, `setup`, `GettingStarted`, `patworks.datasets` and every `patworks.preprocessing` step: when to use each one (and which sibling instead), every option with its default, fitted properties, result-changing notes, and a runnable example on bundled data. `HelpContractTest` now gates these namespaces too.
- Help rewritten to the help contract for every public class and function in `patworks.adaptation`, `patworks.augmentation`, `patworks.featureSelection` and `patworks.utils`: which transfer method to use with or without paired standards (DS/PDS/SST/CCA map spectra, TOP/DOP project instrument effects out), every option with its default, fitted properties, result-changing notes (augmenters also perturb predictions inside a Pipeline; `CARSSelector` returns round 1 unless `StopIteration` is set; `XAxisInterpolator` needs an increasing axis and starts a pool with `NJobs="auto"`; `SRSelector` uses X uncentred) and a runnable example on bundled or synthetic data. `HelpContractTest` gates these namespaces; `Contents.m` lines follow. No code or defaults changed.
- Help rewritten to the help contract for `patworks.doe`, `patworks.io` and `patworks.plotting`: when to use each design, reader and view, every option with its default, result fields, and a runnable example (DoE on a two-factor plan; the readers write a small SPC, OPUS or MRSpectra file to `tempdir` first). Every `patworks.plotting` class and `plot*` function now says it is a lower-level view used by the inspectors and names the `patworks.plot` function to use instead (e.g. `SpectraPlot` → `spectra`, `plotCVSplits` → `splits`/`cvSchemes`, `plotResidualControlChart` → `trajectory`). `HelpContractTest` gates these namespaces; `Contents.m` lines follow. No code or defaults changed.
- Repository moved to standard SHA-1 Git (history converted; commit IDs changed) so MATLAB Online and standard CI tooling can clone it.
- **Python parity dropped.** Augmentation draws from MATLAB `RandStream` ("mt19937ar") instead of a bit-exact NumPy `RandomState` translation; seeded results differ from earlier versions. `getRandomState` now returns `struct(Generator="mt19937ar", State=...)`. Poisson noise uses Knuth's method below rate 10 and Hormann's PTRS above.
- Histogram bin rules live in `plotting.internal.histogramCounts`; the "stone" rule is a direct least-squares cross-validation implementation (Rudemo 1982; Stone 1984).
- Colormap tables reduced to the CC0 viridis, plasma, inferno and magma maps plus built-in tab10/vega10/shap. Matplotlib's named-colour catalogue was replaced by the 148 W3C CSS colour names (`cssColorTable`); `tab:<name>`, `C0`–`C9`, hex codes and MATLAB colour codes still work.
- Feature selection by `TopK` treats scores within rounding of each other as ties and keeps column order.
- CI skips the MATLAB jobs with a notice when no `MLM_LICENSE_TOKEN` secret is configured.
- `preprocessing.VSN` reimplemented from Rabatel et al. (2020) with new internal kernels (`fitVariableSorting`, `variableSortingConsensus`, `applyVariableSorting`, `variableSortingBasis`); public options, properties and error IDs are unchanged, but seeded weights and pair plans differ from earlier versions.
- Claude Code setup: `CLAUDE.md`, `.claude/skills/patworks-dev`, path-scoped `.claude/rules/`.
- `RobustPCA` (ROBPCA) and `RobustPLS` (RSIMPLS) now run on a clean-room native implementation written from the published papers (Rousseeuw & Van Driessen 1999; Croux & Haesbroeck 1999; Hubert, Rousseeuw & Vanden Branden 2005; Hubert & Vanden Branden 2003; de Jong 1993; Rousseeuw et al. 2004) in the new internal package `patworks.internal.robust` (`uniMCD`, `fastMCD`, `robpca`, `rsimpls`, rank-aware `mahalanobis`, chi-square/normal helpers). Public properties, options and error IDs are unchanged; fitted numbers differ from earlier releases. ROBPCA now uses the paper's subset size `max(floor(Alpha*n), floor((n+k+1)/2))`, internal reweighting uses the fixed .975 convention (`Cutoff` sets the diagnostic cutoffs), RobustPLS reports `"requested-components"` for complete fits, `Execution.Backend` is `"native-robpca"`/`"native-rsimpls"`, and the former 50,000-row size limit is gone (FAST-MCD subsamples its first stage above 1,500 rows). The whole project is now under the MIT licence.
- New `tests/RobustCoreTest.m` for the robust kernels.
- `NPLS` now runs on a clean-room native implementation written from Bro (1996), de Jong (1998) and Bro, Smilde & de Jong (2001) (internal `fitMultilinearPLS`, `fitMultilinearCore`, replacing `nplsFit`/`nplsRankOne`); public properties, options and error IDs are unchanged, `Execution.Backend` is `"native-multilinear-pls"`, a complete fit reports `"component-limit"`, early stops report `"no-predictive-covariance"`/`"dependent-scores"`, and fitted numbers can differ from earlier releases.
- `MLPCA` now runs on a clean-room native implementation of the independent-error case written from the published papers (Wentzell et al. 1997; Andrews & Wentzell 1997): new internal kernels `fitWeightedPCA`, `solveWeightedRows`, `projectWeightedRows`, `groupUncertaintyPatterns`, `checkUncertainMatrix`, `weightedSumOfSquares` and `planWeightedSolves` replace `mlpcaALS`/`mlpcaInput`/`mlpcaProject`/`mlpcaWeights`. Public properties, options and documented error IDs are unchanged (invalid data matrices raise `patworks:multiway:MLPCAData`); heterogeneous fits can differ from earlier releases at convergence level, `TerminationReason` values are `"uniform-uncertainty-SVD"`, `"relative-objective"`, `"zero-residual"`, `"maximum-iterations"` and `"nonmonotone-update"`, and `NJobs="auto"` stays serial for small fits.

### Deprecated
Each old name still works in 0.19, warns `patworks:deprecated:<Old>` once per
MATLAB session ("<owner>: <Old> is deprecated; use <New>.") and will be
removed in 0.20; giving both names with different values errors with
`patworks:arguments:AliasConflict`. Old fitted-property names remain as
hidden read-only aliases (no warning).
- Seeds: `RandomState` → `Seed` (option and property) in `PCA`, `RobustPCA`,
  `MCR`, `TSNE`, `UMAP`, `RobustPLS`, `VSN`, `bootstrapPLS`, `bootstrapPCA`
  and the seven augmenters (`AddNoise`, `BaselineShift`, `FractionalShift`,
  `GaussianBroadening`, `IndexShift`, `ScatterShift`, `SpectrumScale`;
  property on `Augmenter`). Defaults unchanged.
- Responses: `TargetIndex` → `Response` (`permutationImportance`,
  `permutationShapley`, `partialDependence`, `accumulatedLocalEffects`,
  `mathworksExplain`, `PredictionGateway` option and property, every
  `PLSInspector` method, `QQPlot`, `PredictedVsActualPlot`,
  `ResidualDistributionPlot`, `OutlierTriagePlot`, `YResidualsPlot` option
  and property); `plotResidualControlChart` `ResponseIndex` → `Response`;
  `limitOfDetection` `YColumns` → `Response`.
- Validation and test sets: `XVal`/`YVal` → `XValidation`/`YValidation`
  (`PLSInspector`, `PCAInspector`, `PreprocessingInspector`);
  `InnerRelationsPlot` `XValScores`, `YValScores`, `ValColorBy`,
  `ValAnnotations`, `ValSampleIDs`, `ValOriginalRows` → `XValidationScores`,
  `YValidationScores`, `ValidationColorBy`, `ValidationAnnotations`,
  `ValidationSampleIDs`, `ValidationOriginalRows`; `limitOfDetection`
  `TestSpectra`/`TestResponses` → `XTest`/`YTest`; `writeModelReport`
  `ValidationResult` and `summarizeWorkflow` `CVResult` → `CrossValidation`.
- Variable groups: `Groups` → `VariableGroups` and `GroupNames` →
  `VariableGroupNames` (`permutationImportance`, `permutationShapley`;
  `Groups` also in `partialDependence`, `accumulatedLocalEffects`,
  `mathworksExplain`, and `BlockScaler` option and property).
- Dimensions: `Axis` → `Dimension` (`SavGol`, `ModifiedSincFilter`,
  `PoissonScaler`; option and property).
- Scaling and regularisation: `SVMDA` `Standardize` → `Scale` (default still
  `true`); `Ridge` → `Regularization` (`SBC`, `ConsistencyRegressor`,
  `StreamingRX`); all option and property.
- Model settings: `SPORT` `Components` → `NumComponents`; `RobustPCA`/
  `RobustPLS` `Cutoff` → `Confidence`; `RecursivePLSSelector` `Iterations` →
  `MaxIterations`; `MetadataFunctionTransformer` `Metadata` →
  `MetadataFields` (constructor option and property); `PLS`/`PLSDA` `Copy`
  (no effect; no replacement).
- Preprocessing: `AsLS` `Penalty` → `Asymmetry`; `ArPLS` `Ratio` →
  `Tolerance`; `SolverType` → `Solver` and `MaxIterAfterWarmstart` →
  `MaxIterationsAfterWarmStart` (`AsLS`, `ArPLS`, `AirPLS`; `SolverType` also
  `WhittakerFilter`); `PQN` `ReferenceSpectrum=` → `Reference=` (the stored
  `ReferenceSpectrum` property keeps its name); `VSN` `Tolerance` →
  `ResidualTolerance`.
- Resampling and design: `mccvOutlierMap` `NumIterations`/`TrainFraction` →
  `NumResamples`/`SampleFraction`; `makeSplits` `Repeats` → `NumRepeats`;
  `doe.design` `NumTries` → `NumStarts`; `ResponseSurfaceModel.predict`
  `Alpha` → `Confidence` (= 1 - Alpha); `permutationImportance` `Metric` →
  `Scoring`; `kernelTwoSampleTest` `Bandwidth` → `KernelScale` (the
  `KernelScale` of `SVMDA`; the result keeps `Bandwidth` next to
  `KernelScale`).
- Plot targets: `plotMCCVOutliers`, `plotDesignSpace` and
  `explain.plotImportance` `Axes` → `Parent`; `plotBootstrapCI` `Figure` →
  `Parent`.
- Fitted properties: `NumTargets` → `NumResponses` (PLS, PLSDA, PCR, MLR,
  HuberPLS, RobustPLS, NPLS, MLPCA, SPORT, MultiBlockRegressor,
  BiasCorrectedRegressor, SplitConformalRegressor, PredictionEnsemble,
  MatlabEstimator, RotatedPredictor); `Iterations` → `NumIterations`
  (`SparsePCA`, `TSNE`, `OSC`, `HuberPLS`); `StopReason` (`HuberPLS`) and
  `ConvergenceStatus` (`MCR`, `SparsePCA`, `TSNE`, `UMAP`) →
  `TerminationReason`; `ComponentsFitted` → `NumComponentsFitted` (`SIMCA`,
  `SPORT`); `BatchMonitor` `QThreshold`/`T2Threshold` → `QLimit`/`T2Limit`.

### Fixed
- **`PLS.Intercept` is the true intercept** (`y = X*Coef.' + Intercept`, i.e. `YMean - XMean*Coef.'`), as documented and as in `HuberPLS`, `RobustPLS`, `MLR` and `PCR`; it held the response mean `YMean` (also inherited by `PLSDA`). Predictions are unchanged. Code that used `Intercept` as the response mean should read `YMean`; `plot.coefficients` now reports the true intercept. `PiecewiseDirectStandardization` and `mccvOutlierMap` were adjusted and give the same numbers.
- **Cross-validation matches `fit` on `SpectralData`.** `crossValidate`, `imputedCrossValidate`, `gridSearch`, `randomSearch`, `plsPathSearch`, `plsdaPathSearch`, `screenPLS`, `intervalPLSSearch`, `multiIntervalPLSSearch`, `nestedValidate`, `permutationTest`, `selectionStability`, `bootstrapPLS` and `bootstrapPCA` accept `SpectralData` as X (`crossValidate(pipe, cal, Splits=s)`; Y optional: `cal.Y`, or the class labels for a classifier). The axis reaches every fold, so an axis-unit step (`RangeSelector(Start=400, End=1100)`) keeps the same nanometres in CV as in `fit(pipe, cal)`; with `cal.X, cal.Y` it read the positions as column indices and the RMSECV belonged to a different model.
- **Per-row metadata is sliced per fold.** `SampleIDs` and column vectors with one entry per row in `Metadata=` (e.g. `Metadata=cal.metadata()`) are now sliced to each fold's (or resample's) rows like `SampleMetadata`; full-length `SampleIDs` made `EPO` and grouped `GLSW` fail in every fold (`patworks:preprocessing:SampleIDsSize`). Matrices and the axis fields still reach every fold whole.
- `EPO` and grouped `GLSW` use `Metadata.SampleIDs` as labels of the `XExternal` rows only when there is no `ExternalSampleIDs`, the length matches the external rows and differs from the fitted rows; the IDs of the fitted spectra are never used as external labels. When every group has a single row they warn `patworks:preprocessing:SingletonGroups` (they remove nothing) instead of silently becoming the identity.
- `predict`, `transform`, `diagnostics` and `score` on `SpectralData` take its responses only when they are finite and have the model's response count: unassayed rows (`Y = NaN`) and a model fitted on one of several responses can be diagnosed; `score` raises `patworks:estimator:MissingResponses` when it needs them. `PACLS.predict` unwraps the data before its diagnostics (it validated `D.Y` against the library).
- `Pipeline` and `crossValidate` do not pass responses to a final `CLS` or `PACLS` with a fixed `PureSpectra` library (new `usesResponses` method), so `fit(Pipeline({SNV(), CLS(Algorithm="iot", PureSpectra=S)}), blends)` works on data with reference values. Passing both `C` and `PureSpectra` to `CLS.fit` directly is still `ConflictingCalibration`.
- `CLS(Algorithm="iot")`, `SPORT`, `DomainInvariantPLS` and `BatchMonitor` build their strict feature-axis guard only from an axis or feature names the user passes (`Metadata.XAxis`), not from the axis a `SpectralData` always carries: fitted on `SpectralData`, they predict plain matrices of the same width.
- `nestedValidate` with `Scoring="auto"` scores the outer folds with the named metric the inner search reports (e.g. `balancedAccuracy`), not always RMSE/accuracy.
- `Transformer.transform` warns `patworks:data:MetadataNotPropagated` (with the cause) when a step cannot carry the spectral metadata, instead of silently returning a matrix; `Pipeline.diagnostics` retries without `Metadata` only when the final model rejects the option, and otherwise reports the real error.
- **Axis positions in preprocessing steps (results change in axis units).** `RangeSelector`, `BandNormalizer`, `ConstantBaseline` and `ReferenceBaseline` read axis-unit `Start`/`End` as an inclusive value interval `[min(Start,End), max(Start,End)]`, like `SpectralData.window`: descending (wavenumber) axes and either order select the same variables, instead of an empty mask or an ordering error. `RangeSelector`, `BandNormalizer` and `ReferenceBaseline` used to drop the variable nearest to `End` in axis units; it is now kept. Index units are unchanged (exclusive `End`, negative/`-1` rules); `ReferenceBaseline` `End=-1` is an axis value in axis units. See `docs/PREPROCESSING.md` for the rule.
- Axis-unit positions more than half a step outside the axis raise `patworks:preprocessing:OutsideAxis` instead of being clamped to the nearest end (catches index-style code such as `PeakNormalizer(Point=300)` on a 400–2250 nm axis). An axis interval with no variable is an error.
- `BandNormalizer(Aggregation="area")` integrates over increasing axis values, so a descending axis no longer flips every spectrum's sign.
- `PeakNormalizer` leaves a spectrum unscaled (warning `patworks:preprocessing:ZeroPeakFactor`) when the value at `Point` is zero, instead of returning Inf/NaN. Zero tests in `PeakNormalizer`, `BandNormalizer` and `ReferenceBaseline` are relative to the data (`|f| <= p*eps(max|x|)`) instead of the absolute 1e-8, so data around 1e-5 (derivatives) are normalized.
- `datasets`: the iris axis is the 1-based feature number 1–4 (was 0–3). Documented that the tablets instrument-1 `transfer` rows duplicate calibration rows 156–195 and how to exclude them (`load` help, `docs/DATA.md`).
- `adaptation.TransferOrthogonalProjection` follows Andrew & Fearn (2004) by default: `Basis="means"` removes the directions of the per-instrument mean spectra (one direction for two instruments). The per-sample paired-difference version is `Basis="differences"` (the earlier behaviour, default `NumComponents` 2). **Results change** for code that relied on the default.
- `adaptation.PiecewiseDirectStandardization` emits one aggregated `patworks:regression:UnstableComponents` warning per fit instead of one per rank-deficient window.
- `adaptation.DirectStandardization` gains `BackgroundCorrection` (Wang, Veltkamp & Kowalski 1991 additive background term, stored in `Bias`; default `false`, unchanged).
- `adaptation.XAxisInterpolator` accepts descending input axes (sorted internally) and descending `CommonXAxis`; `NJobs="auto"` stays serial for a shared axis and for fewer than 500 spectra, so small transforms no longer start a pool.
- `augmentation`: a zero shift in `IndexShift` (any padding mode, including `"mirror"`, which errored) and `FractionalShift` returns the spectrum unchanged; `IndexShift` `"constant"` pads only the vacated end (genuine zeros are kept); `FractionalShift` pads only positions outside the spectrum (the last variable was always replaced), moves bands in the same direction as `IndexShift` and mirrors about the end variable; `GaussianBroadening` treats a zero width as identity (was `patworks:augmentation:ZeroGaussianWidth`); `AddNoise(Distribution="exponential")` is centred (zero mean, SD `Scale`) instead of adding a positive bias. Seeded `FractionalShift` and exponential-noise results differ.
- `featureSelection.CARSSelector` runs all `NumIterations` rounds and returns the subset with the lowest internal RMSECV by default (Li et al. 2009; new `NumFolds`, `BestIteration`, `Path.RMSECV`), instead of round 1, which kept most wavelengths. `StopIteration=K` keeps the round-K behaviour.
- `featureSelection.FoldPLSSelector(Method="sr")` and `"coefficient"` require `Threshold` or `TopK` (`patworks:featureSelection:ThresholdRequired`) instead of silently using the VIP cut-off 1.
- `outliers.StudentizedResiduals.fitPredict(X, Y)` (and every `ModelResiduals` detector) passes `Y` to `fit` and `predict`; it always errored with matrix input. `outliers.DModX` sets its F limit with the model-input variable count, so a pipeline prefix that selects variables no longer gives a wrong limit.
- `inspector.summarizeWorkflow` warns (`patworks:inspector:TriageFailed`), records `OutlierTriage.Error` and adds a `Warnings` entry with the same code when the outlier triage fails, instead of hiding it; `ToolboxVersion` is read from `Contents.m`.
- `doe.designSpaceMC` closes mixture groups: mixture factors that are neither plotted nor fixed share the remainder of the unit sum in proportion to the middle of their bounds; grid points outside the mixture region get probability 0 and `Feasible=false` (new field). Parameter uncertainty uses the fitted model's stored QR factor instead of a leverage reconstruction that fell back to `0.1*eye`.
- `plotting.QQPlot` and `YResidualsPlot`: `AddConfidenceBand=false` hides the band (it drew it).
- Documentation: GLSW attenuation form (`1/sqrt(1 + d/Alpha^2)`, PLS_Toolbox form; formulations with `alpha` not squared use `alpha = Alpha^2`), DOP's uncentred differences, and why `Tucker` and `NPLS` centre by default while `PARAFAC` does not.
- **No silent response fallback (results change).** `plot.predicted`, `residuals`, `blandAltman`, `intervals`, `trajectory`, `distances(Statistic="cooks")`, `pipeline` and `report.calibration` no longer take the last prediction column when the model predicts fewer responses than `Response`: they raise `patworks:plot:ResponseMismatch`. Predictions given as a table are matched to the responses by variable name. `plot.pipeline` gains `Response` (the card and `ColorBy="response"` follow it) and `report.calibration` passes it, so the pipeline card no longer mixes response *r* with response 1.
- `report.calibration` matches test responses to the calibration responses by name (by position only when the test responses are unnamed). A test set without the reported response gets no RMSEP, and the summary and Data section say why.
- **Missing `ColorBy` values are drawn.** Samples with NaN, `<missing>`, `<undefined>` or empty `ColorBy` values were left out of scatter, bar and spectra plots (categorical) or drawn as the lowest value (continuous). They are now a light-grey `"(missing)"` group with a legend entry, or grey points and lines; `Data` gains `ColorMissing`. Per-sample `ColorBy` vectors stay aligned when rows are left out (`innerRelation`, `distances` Cook's). `trajectory(GroupBy=)` draws rows with a missing group as `"(missing)"`.
- **Report T²/Q test flag.** The flag fired whenever one test sample was outside either 95 % limit (about 88 % of the time for 20 in-population samples). It now fires when the count exceeds what chance explains: P(X ≥ k | n, 1 − 0.95²) < 0.01 (binomial), stated in the report; the samples are still listed under Diagnostics.
- **Hotelling T² limits.** `outliers.HotellingT2` gains `PredictionLimit`, A(n²−1)/(n(n−A))·F, exact for new samples (Jackson 1991; Nomikos & MacGregor 1995), and `CalibrationLimit`, (n−1)²/n·Beta(A/2, (n−A−1)/2), exact for calibration samples (Tracy, Young & Mason 1992), both scaled to the model's score-variance divisor (n/(n−1) for PLS, whose T² uses n-divisor variances). `CriticalValue` and `predict` keep the conventional A(n−1)/(n−A)·F limit (pinned by reference fixtures). `plot.outlierMap`, `distances` and the report use `PredictionLimit` (`Info.T2Limit`) and report `Info.T2CalibrationLimit`.
- `plot.residuals(Limits=true)` draws bias ± 2 SD (with a grey bias line) instead of ±2 SD about zero, consistent with the Bland-Altman limits; the report says which limits each plot draws.
- `plot.scores`: the ellipse is the F-based new-sample T² limit of the two plotted components around the mean and covariance of the calibration scores (rotated when the scores are correlated), not an axis-aligned χ² ellipse; `Info` gains `T2Limit`, `EllipseCenter` and `Covariance` (`EllipseRadii` is the half-extent along each component). A one-component model is drawn as its score against the sample index (`Data.SampleIndex`). `plot.scree` works for one component.
- `plot.contributions` gains `Row=`; a numeric SAMPLE is a SampleID only when the SampleID column is numeric and holds it, and a number that is both a SampleID and a different row number raises `patworks:plot:AmbiguousSample`.
- `plot.innerRelation` leaves out only rows missing the modelled response (new `Response` option for a PLS1 on multi-response data); `plot.correlation` is pairwise-complete per variable (`Data.N`), so one NaN no longer removes a sample from every variable.
- `plot.trajectory` runs one EWMA/CUSUM/Shewhart chart per `GroupBy` group, in that group's time order, with limits from `ChartReference` within the group or the first half of the group (`Info.Target`, `ReferenceScale`, `ReferenceCount` per group; `Info.SkippedGroups`). For `Chart="cusum"`, `Data.LowerLimit`/`UpperLimit` are NaN (they were ±k·SD values that were not drawn).
- `report.Report.save` never re-exports a figure: the PNG captured by `addFigure` is written (editing or reusing a figure afterwards no longer changes the report; `save`'s `Resolution` no longer applies to figures). `save(folder, Overwrite=true)` stages the report next to the folder and swaps it in, so no file of an older report remains; files are written to a temporary name and moved.
- `report.calibration` and `report.classification` skip a plot only for documented "not applicable" errors (`report.internal.notApplicable`); any other plot error now stops the report, so plot bugs fail the tests. The "Not shown" note gives the reason.
- `report.classification` leaves samples without a true class out of accuracy, the confusion matrices, class metrics, the misclassified list and the checks (they were counted as misclassified), and says how many.
- `report.calibration` checks slope and bias on the test set only with at least 3 reference values (else on cross-validation) and says when and why a check is skipped.
- Minor: loadings and multiway loadings no longer draw a component in the coral limit colour; `formatValue` prints 999.5–999.99 as "1000" (not "1e+03") and values just below 1 with enough digits (R² 0.9996); Markdown output escapes titles, captions, names, values and table cells and keeps cells on one line; plots that leave out rows say "k with reference" in the subtitle; spectra are labelled from `Info.SignalLabel`/`Info.Signal`, "Intensity" on a Raman axis, else "Signal" (was always "Absorbance"); `plot.spectra(Summary="mean")` uses the same group colours as the other plots; `plot.predicted` without any reference raises `patworks:plot:NoReference`.
- Renamed plot fields: `distances` `Data.AboveLimit` → `OutsideLimit` and `Info.NumAbove` → `NumOutside`; `blandAltman` `Data.OutsideLimits` → `OutsideLimit`. `scores` and `innerRelation` `Data.SampleID` are strings, as elsewhere; `innerRelation` `Data` gains `RowNumber`.

### Removed
- `io.readMRSpectra` and MRSpectra support in `importSpectra`.
- The `wineregion` study (redistribution terms unverified) with `demoWineRegionTuning`, the `wineClassification` and `wineExplainability` Learn sheets and their helper; the curriculum now has 18 sheets.
- Credits: `glucose` is the repository owner's own data.
- An example built on internal data, the PLS_Toolbox catalogue auditor (`tools/auditPLSToolbox.py`), the unused `multiway.internal.vendorScope`, and references to internal tools; vendor timing comparisons removed from `docs/PERFORMANCE.md`.
- The previous robust-estimator port (`patworks.internal.robustlibra`) and its non-commercial third-party notice; `LICENSE`, `README.md`, `CONTRIBUTING.md`, `docs/MODELS.md` and `third_party/KU_PROVENANCE_NOTICE.md` no longer list non-commercial components.

## [0.18.0] - 2026-12-02

### Added
- **Combinatorial Pipeline Screening Engine, Pareto Ratio Plot & Inspector:**
  - `patworks.modelSelection.stepGrid` & `intervalSteps` — expand arbitrary PATworks preprocessing and variable-selection constructors over parameter sweeps while automatically pruning invalid or degenerate parameter tuples.
  - `patworks.modelSelection.screenPLS` & `reconstructScreenedPipeline` — prefix-tree combinatorial screening with zero-leakage hoisting of row-stateless prefixes, shared fold-local subtree traversal, vectorized IKPLS calibration + CV component paths (`RMSEC`, `RMSECV`, `RMSECV / RMSEC`, `SEPCV`, `SyxCV`, `SlopeCV`), and on-demand pipeline reconstruction.
  - `patworks.plotting.ScreeningRatioPlot` & `patworks.inspector.ScreeningInspector` — Barry Wise / Diviner `RMSECV` vs. `RMSECV / RMSEC` Pareto explorer and 3-panel interactive consensus inspector (`demoPipelineScreening`).
- **First-Class `SEP`, `Syx`, and `Slope` Reporting:**
  - Added standalone `patworks.metrics.sep`, `syx`, and `slope` functions, enriched `regressionStatistics`, `pairedModelComparison`, regressor/pipeline `.diagnostics()`, `PLSInspector`, `PredictedVsActualPlot`, `summarizeWorkflow`, and HTML validation reports.
- **Full `ProcessPool` Multi-Core Scaling & Hybrid CPU Scheduling:**
  - Uncapped `parallelPlan` and `parallelWorkerLimit` so warm `Processes`/`Threads` pools and explicit `NJobs > 6` / `Pool="processes"` requests scale across all cluster workers (e.g., 20 workers in R2026b), added `poolConstant` (`parallel.pool.Constant`) zero-IPC data sharing, and added Longest-Processing-Time-First (`candidateTaskOrder`) scheduling.
- **New Bundled Public Studies & End-to-End Plain-Text R2026b Live Script:**
  - Added `"tablets"` (IDRC 2002 Chambersburg NIR Shootout: 195 Cal, 460 Test on Master & Slave spectrometers, 40 paired transfer standards, $\pm 1.3\text{ mg}$ ref precision), `"barley"`, `"straw"`, and `"glucose"` to `patworks.datasets.loadStudy` with full provenance in `third_party/PUBLIC_STUDIES_NOTICE.md`.
  - Added `examples/tabletsChemometricWalkthrough.m` — executed plain-text R2026b Live Script with inline figures walking from raw/SNV inspection and `PCA`/`SparsePCA` through `PLSInspector`, 3-way outlier triage, variable selection, 29,280-model screening, bootstrap CIs, 460-tablet `RMSEP` ratio overlay, and cross-instrument calibration transfer.

### Changed & Optimized
- **Core Codebase `chemotools`-Style Succinctness & Readability Refactoring:** Streamlined numerical, preprocessing, decomposition, selection, and validation classes across `+patworks` while preserving `<= 1e-13` IEEE-754 numerical parity and exact discrete index selection.
- **Unified 18-Package Architecture & Canonical Naming Clean Cut:**
  - Consolidated all spectral baselines, scatter corrections, smoothers, derivatives, scalers, normalizers, intensity conversions, range/index selectors, and clutter filters into `patworks.preprocessing.*` (50 public members).
  - Unified smoothing and derivative Savitzky-Golay filtering into `patworks.preprocessing.SavGol(Window=..., PolyOrder=..., Derivative=..., PaddingMode=...)`, standardized `Window` and `PaddingMode` across filters, and standardized `MaxIterations` on `AirPLS`, `ArPLS`, and `AsLS`.
  - Separated row-wise normalizers (`SNV`, `RNV`, `SubsetSNV`, `MSC`, `EMSC`, `VSN`, `VectorNormalizer`, `RangeNormalizer`, `BandNormalizer`, `PeakNormalizer`, `PQN`, `CenteredVectorNormalizer`) from column-wise scalers (`MeanCenter`, `GroupCenter`, `StandardScaler`, `ParetoScaler`, `PoissonScaler`, `VastScaler`, `MinMaxScaler`, `BlockScaler`, `FeatureModeScaler`), alongside `OSC`, `OPLSFilter`, `DirectOrthogonalization`, `EPO`, `GLSW`, `RangeSelector`, `IndexSelector`, and `IntensityConverter`.
  - Reorganized latent projections and curve resolution under `patworks.decomposition.*` (`PCA`, `RobustPCA`, `SparsePCA`, `RotatedPCA`, `RotatedPredictor`, `orthomax`, `MCR`, `TSNE`, `UMAP`) and `patworks.multiway.MultiwayPCA`, wavelength selectors under `patworks.featureSelection.*` (`VIPSelector`, `SRSelector`, `SPASelector`, `CARSSelector`, `CovSelSelector`, `FoldPLSSelector`, `MCUVESelector`, `RecursivePLSSelector`), flattened `patworks.adaptation.*` (`addOffset`, `divideByReference`, `scaleByFactor`, `subtractReference`, `checkMetadataFunction`), and moved `MatlabEstimator` to `patworks.compose`, `importSpectra`/`FeatureSchema` to `patworks.io`, and HTML/JSON report writers to `patworks.validation`.
  - Renamed core regression/inspection classes (`PLS`, `SBC`, `SPORT`, `PLSInspector`), harmonized `SampleWeights` on `score(...)` and `NumBootstraps` on resampling/statistics APIs, and removed Python-style trailing underscores (`_`) from all public MATLAB properties.
- **3-Way Cross-Platform Performance & Parity Benchmarks (`docs/PERFORMANCE.md`):** Verified **`3.63×` overall geometric-mean speedup** vs Python `chemotools 0.5.0 + scikit-learn 1.9.1` (86 matched workloads) and **`12.26×` overall geometric-mean speedup** vs `PLS_Toolbox 9.6` (79 matched workloads), including `3.23×` / `36.15×` single-spectrum online inference speedups and `8.37×` / `28.96×` core modeling, CV, selection, classification & multiway speedups.

## [0.17.0] - 2026-12-01

### Added
- **Monte Carlo & Bayesian Inference Suite:**
  - `patworks.regression.bayesianCLS` — constrained simplex (Bayesian IOT), nonnegative, and unconstrained mixture unmixing on $O(K^2)$ sufficient statistics with polynomial baseline projection and multi-chain `ESS` / split-$\hat{R}$ diagnostics (`patworks.internal.mcmcDiagnostics`, `patworks.internal.mcStreams`).
  - `patworks.doe.designSpaceMC` & `patworks.plotting.plotDesignSpace` — exact Bayesian/fiducial OLS posterior simulation for joint multi-CQA ICH Q8 Design Space compliance maps.
  - `patworks.validation.propagateSpectralUncertainty` — batched BLAS propagation and variance decomposition of detector noise, wavelength registration shift, additive baseline drift, and multiplicative pathlength variation through any fitted `Pipeline`.
  - `patworks.outliers.mccvOutlierMap` & `patworks.plotting.plotMCCVOutliers` — group-aware Monte Carlo cross-validation Mean–SD outlier triage maps.
  - Expanded `patworks.modelSelection.bootstrapPLS`, `bootstrapPCA`, and `patworks.plotting.plotBootstrapCI` with `"wild-rademacher"`, `"wild-mammen"`, and `"moving-block"` resampling, `QueryX` Jackknife+-after-Bootstrap locally adaptive prediction intervals, and zero-extra-fit simultaneous studentized `sup-t` confidence bands (`BandType="simultaneous"`).
- **Direct-Scores / SIMPLS Solvers & Linked 3-Way Outlier Triage:**
  - Native de Jong `"simpls"` and Andersson `"dspls"` orthonormal-score algorithms in `patworks.regression.PLS` (`Algorithm=1|2|"ikpls1"|"ikpls2"|"simpls"|"dspls"`).
  - `"direct-scores"` scaling mode (`||t_cal|| = 1`, slope $= \sqrt{\text{SSQ}_Y}$) and `ShareYLim` support in `patworks.inspector.plsInnerRelations`, `patworks.plotting.InnerRelationsPlot`, and `PLSInspector`.
  - Interactive 2-D bubble and 3-D (`Reduced T² × Reduced Q × Normalized Cook's D`) `patworks.plotting.OutlierTriagePlot` and `PLSInspector.createOutlierTriagePlot`, synchronized with `SelectionLink`.
- **Agent-Native Inspection, Skills & IDE Support:**
  - `patworks.inspector.summarizeWorkflow` — single-call JSON-ready workflow and chemometric guardrail auditor.
  - Portable workflow intricacies reference (`skills/patworks-matlab/references/chemometrics-intricacies.md`), `"montecarlo"` and `"triage"` executable skill recipes, repository contributor skill (`.github/skills/patworks-dev-r2026b/SKILL.md`), file-scoped instructions (`.github/instructions/`), `functionSignatures.json`, and `demos.xml`.

### Changed & Optimized
- **R2026b Visual & Interactive Harmonization:** Unified all `BasePlot` classes, interactive explorers, UI apps, and HTML reports around **Viridis** (continuous) + **Modern Tableau 10 (`tab10`)** (categorical, `#E15759` coral-red thresholds), `Helvetica` `14 pt` typography, wide spectral aspect ratios (`XLimitMethod="tight"`), 1-based MATLAB coordinates, hover DataTips, clickable legends, zoom-persistent `xregion`/`yregion`/`xline`/`yline`, and chemometric model-spec callout cards (`#LVs`, `RMSEC`/`RMSECV`/`RMSEP`, `R²`, `Bias`).
- **Profiler-Guided Speedups (Preserving `<= 1e-14` Numerical Parity):**
  - `fitIKPLS` (`15.5×` Alg 1, `2.4×` Alg 2), `intervalPLSSearch` (`13.1×`), `HampelFilter` (`11.4×`), `SpectraPlot` (`9.9×` per spectrum at scale), `SPASelector` (`8.5×`), `kernelTwoSampleTest` (`8.4×`), `CovSelSelector` (`6.8×`), `multiIntervalPLSSearch` (`6.4×`), `HuberPLS` (`4.45×`), `PARAFAC` (`3.3×`), `plsPathSearch` (`2.65×`), and `MLPCA` (`2.1×` via R2026b `pagemtimes`/`pagemldivide`).
- **Simplified Architecture:** Raised minimum MATLAB release to `R2026b`, flattened internal bootstrap helpers under `+patworks/+modelSelection/+internal/`, renamed `demoSubspaceAndBootstrap`.

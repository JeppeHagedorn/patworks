# Apps: a whole workflow, Diagnostics, Validation

`patworks.app.Workbench` runs the windows of [apps](apps.md) and
[apps-modelling](apps-modelling.md) on one `patworks.app.WorkflowState`;
Diagnostics looks inside the fitted model, Validation reports it per
cohort. The workbench fits nothing and never reruns a stale stage.

## Workbench: data to a validated model

```matlab
d = patworks.datasets.load("beer");
wb = patworks.app.Workbench(d, Visible="off");
app = open(wb, "data");
cutRange(app, 1880, 2250);
commit(app);   % = Use: stored in the stage; undo(wb) takes it back
app = open(wb, "recipe");
addStep(app, "SNV");
commit(app);
app = open(wb, "model");   % Recipe= and Splits= from the stages
setGrid(app, 1, 6);
runCrossValidation(app);
setValue(app, 3);
commit(app);   % its splits become the splits stage
app = open(wb, "diagnostics");
flag(app, 3, "check the cuvette");
commit(app);   % wb.Proposal: the flagged scans, not applied
app = open(wb, "validation");   % TestSeen= from the workflow
commit(app);
disp(overview(wb))   % status of every stage
close(wb)   % closes its windows too
```

Stages: data, explore, splits, recipe, selection, model, diagnostics,
validation; one whose inputs changed (an excluded scan: splits, model; a
cut range: recipe, model) is *stale* until reopened, also when a window
open during the change hands back. `reviewFlags(wb)` opens Data with
`wb.Proposal` (only the scans Diagnostics flagged) shown excluded; nothing
changes until Data hands back; flags of a stale Diagnostics stage raise
`patworks:app:StaleProposal`. `generateCode(wb)` rebuilds Data to the
model; Diagnostics and Validation are comments. `save(wb, file)`;
`patworks.app.Workbench(Workflow=ws)` opens a state.

## The same chain by script: WorkflowState

Take `inputStamps` when a window opens; `accept` its result with them:

```matlab
ws = patworks.app.WorkflowState(d, DataName="d");
ws = useDefaultSplits(ws);
t = inputStamps(ws, "recipe");
app = patworks.app.Preprocessing(ws.Data, Visible="off");
addStep(app, "SNV");
ws = accept(ws, "Preprocessing", result(app), InputStamps=t);
close(app)
t = inputStamps(ws, "model");
app = patworks.app.Model(ws.Data, Recipe=modelRecipe(ws), Splits=ws.Splits, Visible="off");
setGrid(app, 1, 6);
runCrossValidation(app);
setValue(app, 3);
ws = accept(ws, "Model", result(app), InputStamps=t);
close(app)
file = tempname + ".mat";
save(ws, file);
ws = patworks.app.WorkflowState.load(file);
eval(generateCode(ws));   % curated, splits, recipe, model, fitted, cv, ...
isequal(fitted, ws.Fitted)   % true
```

A result on other inputs is refused. `setRecipe`, `setModel` (and
others) store your own objects; `staleStages(ws)` lists what to redo.

`folder = exportStudy(ws, folder)` writes a portable study (script, data or
with `CopyData=false` only its SHA-256 fingerprints, stage values, tables,
`manifest.json`); it refuses a folder that holds anything.
`r = patworks.app.replayStudy(folder)` runs it again and stops at the first
mismatch with a named error (`patworks:app:StudySourceRows`, `StudyAxis`,
`StudySplits`, `StudyResponse`, `StudyPrediction`, `StudyScore`, ...).

## Diagnostics: inside one model

```matlab
app = patworks.app.Diagnostics(ws.Fitted, ws.Data, Visible="off");
showMap(app, "t2q");   % or "williams", "cooks"
flag(app, 41, "Q above its limit");
g = result(app);   % Table, Limits, CV, Flags, Curation (a proposal)
close(app)
```

`g.Table` is [sampleDiagnostics](diagnostics.md): T² vs Q holds each
cohort to its own T² limit; Cook's distance is for calibration rows only
(new rows grey, *not applicable*, triaged by the prediction-form
|studentized residual| > 2). CV, importance and Shapley run only when
asked; a missing view says why (`app.Available`). Data applies
`g.Curation`, never this window.

## Validation: statistics per cohort

```matlab
app = patworks.app.Validation(ws.Fitted, ws.Data, CV=ws.CV, TestSeen="Test", ...
    NumSimulations=0, Visible="off");
v = result(app);
disp(v.Statistics)   % fit (RMSEC), CV (RMSECV), each cohort (RMSEP)
close(app)
```

It fits and excludes nothing. Every `Role` but "calibration" is a cohort
(`Cohort=`; default test). `TestSeen=` names cohorts seen before the model
was chosen (`["Test" "Validation"]`; `true` = test): marked *seen*, not an
independent estimate. Also `Baseline=` (paired comparison),
`showView(app, "methodPerformance")` with `ErrorLimit=` and other limits,
`writeReport(app, kind, folder)`; `Curation=` only names scans.

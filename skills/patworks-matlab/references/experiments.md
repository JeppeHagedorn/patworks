# Designed experiments: plan, analyse, confirm

Factors in physical units; the response is one number per run. Start from
the aim, not from the name of a design.

## Plan

```matlab
factors = patworks.doe.FactorSchema(["Temperature" "pH"], ...
    Bounds=[40 80; 5 8], Units=["degC" ""]);
suggestion = patworks.doe.suggestDesign(factors, Goal="optimize");   % or "predict", "screen"
disp(suggestion.Reason)
settings = namedargs2cell(suggestion.Options);
plan = patworks.doe.design(factors, settings{:}, Seed=1);

% Before any run: scatter of repeated runs (your estimate), effect that matters
precision = patworks.doe.predictionError(plan, ResidualSD=0.5);
power = patworks.doe.designPower(plan, ResidualSD=0.5, EffectSize=2);
fprintf("Standard error of the predicted mean: %.2f on average\n", precision.AverageError);
disp(power(:, ["Term" "Power"]))
patworks.doe.exportPlan(plan, "run_sheet.csv", ResponseNames=["Yield" "Impurity"]);
```

Already decided? Pass `NumRuns`, `HardToChange` (a factor that is costly
to reset), `NumBlocks` (days, lots) or `ConstraintFcn` to `suggestDesign`.
Text such as "Temperature + 10*pH <= 140" becomes a constraint with
`patworks.doe.linearConstraint`.

## Analyse

The runs are made in the order of the sheet. Rows are matched by `RunID`.

```matlab
sheet = readtable("run_sheet.csv", TextType="string");
t = (sheet.Temperature - 60)/20;   % invented results: replace by yours
p = (sheet.pH - 6.5)/1.5;
wobble = sin(7*(1:height(sheet)).');
sheet.Yield = 85 + 4*t + p - 5*t.^2 - 3*p.^2 + 0.3*wobble;
sheet.Impurity = 1 + 0.5*t + 0.2*p + 0.2*t.^2 + 0.04*wobble;
writetable(sheet, "run_sheet.csv");

[results, info] = patworks.doe.joinResults(plan, "run_sheet.csv");
model = patworks.doe.fitResponseSurface(plan.Schema, plan.PhysicalRuns, ...
    results{:, ["Yield" "Impurity"]}, Model="quadratic");
analysis = model.analyze(ResponseNames=["Yield" "Impurity"]);
disp(analysis.Statistics)   % look at LackOfFitP and PredictedR2 first
```

Runs in groups or blocks: also pass `WholePlots=plan.WholePlots` or
`Blocks=plan.Blocks` to `fitResponseSurface`, or the ranges are wrong.

## Best setting, then new runs

```matlab
limits = [-Inf Inf; -Inf 1.2];   % one row [low high] per response
best = patworks.doe.findBestSetting(model, Goals=["maximize" "limit"], ...
    Limits=limits, Require="interval");   % the range of a new run keeps the limits
disp(best.Setting)
region = patworks.doe.goalRegion(model, Limits=limits);   % room around it
fprintf("Limits met in %.0f %% of the region\n", 100*region.RegionShare);
newRuns = best.Predicted + [0.2 0.02; -0.3 0.01; 0.1 -0.03];   % replace by yours
disp(patworks.doe.confirmRuns(model, best.Setting, newRuns, ResponseNames=["Yield" "Impurity"]))
```

A plan with a limit on combinations: also pass
`ConstraintFcn=plan.Region.ConstraintFcn` to `findBestSetting` and
`goalRegion`. The model does not know that limit; without it the setting can
be one you cannot run.

## The same in windows

`patworks.app.Experiment(factors)` plans and takes the results;
`patworks.app.ResponseSurface(plan, results)` finds and confirms the
setting. A person decides there; scripts can drive them hidden:

```matlab
app = patworks.app.Experiment(plan, Results=results, Visible="off");
disp(app.Check)   % what the plan can show
surface = analyse(app);   % Analyze results
setGoal(surface, "Yield", Goal="maximize");
setGoal(surface, "Impurity", Limits=[-Inf 1.2]);
setRequire(surface, "interval");
r = result(surface);   % Models, Analysis, Best, Setting, ...
code = generateCode(surface);
close(surface)
close(app)
eval(code);   % from plan and results: models, analysis, best, setting
isequal(best.Setting, r.Best.Setting)   % true
```

## Mistakes to avoid

- Calling a predicted best setting a result: confirm it with new runs.
- With the default `Require="prediction"` a best setting often lies on a
  limit, and every second run there misses it.
- `precision` is about the mean; a single run scatters more.
- Repeated samples of one run are not repeated runs.

Many factors: `Goal="screen"` first. Spectra as response: join them with
`patworks.doe.joinSpectra`, then `patworks.doe.asca`. More: `help patworks.doe`.

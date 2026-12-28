# Designed experiments: plan, analyse, confirm

Factors in physical units; the response is one number per run.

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
disp(precision.AverageError)   % of the predicted mean; one run scatters more
disp(power(:, ["Term" "Power"]))
patworks.doe.exportPlan(plan, "run_sheet.csv", ResponseNames=["Yield" "Impurity"]);
```

`suggestDesign` also takes `NumRuns`, `HardToChange` (costly to
reset), `NumBlocks` (days, lots) and `ConstraintFcn`;
`patworks.doe.linearConstraint` makes one from "Temperature + 10*pH <= 140".

## Analyse

Make the runs in the order of the sheet. `RunID` matches the rows.

```matlab
sheet = readtable("run_sheet.csv", TextType="string");
t = (sheet.Temperature - 60)/20;   % invented: replace by yours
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
    Limits=limits, Require="interval");   % range of a new run inside
disp(best.Setting)
region = patworks.doe.goalRegion(model, Limits=limits);   % room around it
disp(region.RegionShare)   % share of all settings that meet the limits
newRuns = best.Predicted + [0.2 0.02; -0.3 0.01; 0.1 -0.03];   % yours
disp(patworks.doe.confirmRuns(model, best.Setting, newRuns, ResponseNames=["Yield" "Impurity"]))
```

A plan with a limit on combinations: also pass `Plan=plan` to both.
The model does not know that limit.

## Which run next?

Choose before the first run. A plan (above) suits one bend per factor and
many runs at once, or effects. Rounds suit few runs at a time, when only
the best setting matters and ridges or several peaks are plausible.

```matlab
ask = {"Goals", "maximize", "ResponseUnits", "%", "WorthwhileGain", 2, "NumRuns", 3};
next = patworks.doe.suggestRuns(factors, [], ask{:});   % first runs, spread evenly
[rounds, sheet] = patworks.doe.addRuns(factors, next);
sheet.Yield = 85 - 0.02*(sheet.Temperature - 66).^2 - 3*(sheet.pH - 6.8).^2;   % yours
sheets = {sheet};

% After every round: the sheets (or files) of ALL rounds
[soFar, ~, rounds] = patworks.doe.joinResults(rounds, sheets);
next = patworks.doe.suggestRuns(rounds, soFar, ask{:});
disp(next.Advice)   % what to do now
if height(next.Settings) > 0
    [rounds, sheet] = patworks.doe.addRuns(rounds, next);   % fill in, then sheets{end+1} = sheet
end
```

No result will come? Write failed, skipped or withdrawn in `State`. Confirm
at the end: `addRuns(rounds, repmat(next.Best.Setting, 3, 1), Type="confirmation")`.

## The same in windows

`patworks.app.Experiment(factors)` plans and takes results;
`patworks.app.ResponseSurface(plan, results)` finds and confirms the
setting; its page Next runs suggests runs and says when to stop
(`suggestRuns(surface, 3)`, `addRuns(surface)`). From a script:

```matlab
surface = patworks.app.ResponseSurface(plan, results, Visible="off");
setGoal(surface, "Yield", Goal="maximize");
setGoal(surface, "Impurity", Limits=[-Inf 1.2]);
setRequire(surface, "interval");
r = result(surface);   % Models, Analysis, Best, Setting, ...
code = generateCode(surface);
close(surface)
eval(code);
isequal(best.Setting, r.Best.Setting)   % true
```

## Mistakes to avoid

- Calling a predicted best setting a result or "the optimum": confirm it.
- Going in rounds where a plan would do; stopping because `Details.Gain`
  is small (it only ranks runs); leaving out the sheets of earlier rounds.
- With the default `Require="prediction"` a best setting often lies on a
  limit, and every second run there misses it.
- Repeated samples of one run are not repeated runs.

Many factors: `Goal="screen"` first. Spectra as response: join them with
`patworks.doe.joinSpectra`, then `patworks.doe.asca`. More: `help patworks.doe`.

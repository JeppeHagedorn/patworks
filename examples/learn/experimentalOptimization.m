%[text] # Coffee, one round after another: which brew next, and when to stop?
%[text] You make a few brews, a panel tastes them, and you want the best cup. With a plan you decide on all brews before the first one. Here every round of brews uses what the earlier ones taught: a smooth model of the results so far proposes the next brews. This way of working is called Bayesian optimisation. The lesson goes from the first brew to the brews that check the chosen setting, with `suggestRuns`, `addRuns` and `joinResults`, and then gives the same number of brews to a classical plan.
%[text] **The coffee and the panel are simulated.** All equations and numbers are invented for teaching; no coffee was brewed and nobody tasted it. Because it is a simulation, the truth can be shown at the end. With real brews it cannot. Everything runs in base MATLAB.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Plan or rounds? Decide before the first run
%[text] - **Take a plan for a second-order model** (`suggestDesign`) if you can make at least 5 runs more than the model has terms, all at once, and expect about one bend per factor, or if you want to know the effect of each factor.
%[text] - **Go in rounds** (`suggestRuns`) if the runs come in small rounds anyway, if only the best setting matters, and if the good settings may lie along a curved ridge, on a plateau or on more than one peak.
%[text] Coffee is a case for rounds. A coarse grind that brews longer can taste like a fine one that brews shorter, so the good brews lie along a curve. And no panel wants fifteen cups in a row.
%%
%[text] ## 2. What may change, and what do we want?
%[text] Two factors: the brewing time and the size of the ground particles. The water always has 92 °C. The panel gives two scores from 0 to 5. `Taste` should be as high as possible; `Bitterness` may be at most 2. Two more numbers are decisions, not statistics: an improvement of 0.3 in taste is worth another round to us (`WorthwhileGain`), and there is coffee for 15 brews (`MaxRuns`).
brew = patworks.doe.FactorSchema(["Time", "Grind"], Bounds=[2 8; 300 1100], Units=["min", "um"]);
scoreNames = ["Taste", "Bitterness"];
goals = ["maximize", "limit"];
limits = [-Inf Inf; -Inf 2];
ask = {"Goals", goals, "Limits", limits, "WorthwhileGain", 0.3, "MaxRuns", 15, "NumRuns", 3};
%[text] And this is the invented process. Hot water dissolves a part of the coffee, more with time and with a finer grind. The brew tastes best when about a fifth is dissolved, and turns bitter beyond that. The panel scatters with a standard deviation of 0.2, and every day it is in another mood, which shifts all scores of the day.
dissolved = @(runs) 27*(1 - exp(-0.55*exp(0.09)*(600./runs.Grind).^1.3.*runs.Time));    % % of the coffee
trueScores = @(runs) [0.8 + 3.8*exp(-((dissolved(runs) - 20.5)/4.5).^2 - ((runs.Time - 4)/5).^2), ...
    0.5 + 4./(1 + exp(-(dissolved(runs) - 21.2)/1.6))];
chance = RandStream("mrg32k3a", Seed=1902);
panel = @(runs) min(max(round(trueScores(runs) + 0.15*randn(chance, 1, 2) + ...
    0.2*randn(chance, height(runs), 2), 1), 0), 5);
%%
%[text] ## 3. The first brews know nothing yet
%[text] Without results there is nothing to follow, so the first brews are spread evenly over both ranges. `addRuns` makes a plan of them: from now on it remembers every round. `Randomize` is on by default, so the sheet lists the brews in random order.
first = patworks.doe.suggestRuns(brew, [], ask{:});
disp(first.Advice)
plan = patworks.doe.addRuns(brew, first);
sheet = patworks.doe.planRunSheet(plan);
%[text] The panel tastes them. One brew never gets that far: the finest grind clogs the filter. Its cells stay empty and its `State` is `failed`. That is not the same as a brew that is still to come: a failed run counts as made, and nothing is proposed close to it again.
sheet = [sheet, array2table(panel(sheet), VariableNames=scoreNames)];
[~, clogged] = min(sheet.Grind);
sheet.Taste(clogged) = NaN;
sheet.Bitterness(clogged) = NaN;
sheet.State(clogged) = "failed";
sheet.Note(clogged) = "filter clogged";
sheet(:, ["RunID", "Time", "Grind", "State", "Taste", "Bitterness"])
sheets = {sheet};
%%
%[text] ## 4. Round after round
%[text] Every round is the same three steps: put the results in, ask what to do, add the proposed brews to the plan. `joinResults` takes the sheets of all rounds and matches them by `RunID`; its third output is the plan with the state of every run. Each round becomes a block of its own, because the panel has another mood every day.
%[text] Read the advice of each round. It says what to do now, how likely it is, by the model, that nothing better by more than 0.3 is left, and what speaks against the model. The first model rests on five brews: expect it to be rough.
while true
    [results, ~, plan] = patworks.doe.joinResults(plan, sheets);
    next = patworks.doe.suggestRuns(plan, results, ask{:});
    fprintf("\nAfter round %d (%s): %s\n", max(plan.RoundNumber), next.Status, next.Advice);
    if height(next.Settings) == 0      % nothing more to brew
        break
    end
    disp([next.Settings, next.Details(:, ["Kind", "Gain", "LimitChance"])])
    plan = patworks.doe.addRuns(plan, next);
    sheet = patworks.doe.planRunSheet(plan, Rounds="last");
    sheet = [sheet, array2table(panel(sheet), VariableNames=scoreNames)];
    sheets{end + 1} = sheet;
end
%[text] `Kind` says why a brew is proposed: `refine` close to the best setting so far, `explore` where the model still knows little. `Gain` is what the brew is expected to add on average, a worse result counting as zero. It ranks the brews of a round. It is no rule for stopping: a gain can be small because the model is wrong.
%[text] The work ends here because the coffee is used up, unless the advice was to stop before. With a score from a panel that is the normal end. The scatter of one brew is nearly as large as the improvement we ask for, and then the model is rarely sure enough to advise stopping.
%%
%[text] ## 5. Where did the brews go, and what does the model believe?
%[text] The first brews (circles) cover the whole region. The later ones (diamonds) gather where the model expects a good cup. This is what makes the method good at finding a setting, and poor at describing the rest of the region.
best = next.Best;
numBrews = height(plan.PhysicalRuns);
shown = plan;
shown.RunTypes(plan.RoundNumber == 1) = "design";      % drawn as circles
runView = patworks.plot.designSpace(shown, Title="Where the brews went", ...
    Subtitle=numBrews + " simulated brews in " + max(plan.RoundNumber) + " rounds");
%[text] `Best` is the setting recommended now: the best expected taste among the settings that keep the limit of the bitterness with a chance of at least 80 %. It is not the brew with the highest score; that one may just have been lucky. `LimitChance` is about the average of many brews, `NewRunLimitChance` about the next single one.
best.Setting
expected = table(scoreNames(:), best.Predicted(:), best.Lower(:), best.Upper(:), ...
    VariableNames=["Score", "Predicted", "Lower", "Upper"])
fprintf("Bitterness at most 2: chance %.0f %% on average, %.0f %% for one brew\n", ...
    100*best.LimitChance, 100*best.NewRunLimitChance);
%[text] One curve per factor, through the best setting, shows what the model believes and how sure it is. Both factors run from the lower to the upper end of their range. The band is the 95 % range of the average taste, the dot is the best setting. Is the band narrow only around the dot?
[curveFigure, ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0], XLabel="Position in the range (%)", ...
    YLabel="Taste (0 to 5)");
hold(ax, "on");
colours = [0.306 0.475 0.655; 0.949 0.557 0.169];      % blue and orange, as in all plots
position = linspace(0, 1, 41).';
curves = gobjects(1, 2);
for k = 1:2
    low = brew.Bounds(k, 1);
    width = diff(brew.Bounds(k, :));
    along = repmat(best.Setting, 41, 1);
    along.(brew.Names(k)) = low + width*position;
    [taste, lower, upper] = next.Model.predict(along, Interval="mean");
    fill(ax, 100*[position; flip(position)], [lower(:, 1); flip(upper(:, 1))], colours(k, :), ...
        FaceAlpha=0.15, EdgeColor="none");
    curves(k) = plot(ax, 100*position, taste(:, 1), Color=colours(k, :), LineWidth=1.6);
    plot(ax, 100*(best.Setting.(brew.Names(k)) - low)/width, best.Predicted(1), "o", ...
        MarkerFaceColor=colours(k, :), MarkerEdgeColor="k");
end
legend(ax, curves, brew.Names + " (" + brew.Bounds(:, 1).' + " to " + brew.Bounds(:, 2).' + ...
    " " + brew.Units + ")", Location="southeast");
title(ax, "Expected taste through the best setting");
%%
%[text] ## 6. Confirm it with new brews
%[text] A setting that was chosen because its prediction is high needs new brews before you rely on it. Add three brews at the best setting as a round of the type `confirmation`, taste them, and ask again. The advice compares their average with the range that the model gave before it saw them, and checks the limit.
%[text] The answer can be a "no", and with a limit that is not rare. The setting was chosen to keep the limit with a chance of at least 80 %, not with certainty, and the average of three brews on one day scatters as well. If it breaks the limit, the advice says not to rely on the setting. Then go on with more brews, or ask for a safer setting with a higher `LimitChance`.
plan = patworks.doe.addRuns(plan, repmat(best.Setting, 3, 1), Type="confirmation");
sheet = patworks.doe.planRunSheet(plan, Rounds="last");
sheet = [sheet, array2table(panel(sheet), VariableNames=scoreNames)];
sheets{end + 1} = sheet;
[results, ~, plan] = patworks.doe.joinResults(plan, sheets);
checked = patworks.doe.suggestRuns(plan, results, ask{:});
checked.Confirmation
disp(checked.Advice)
%%
%[text] ## 7. The same number of brews in one plan
%[text] Was it worth going in rounds? Give the same number of brews to a plan that is made at once: an I-optimal plan for the second-order model, the kind that `suggestDesign` proposes for two factors. The simulated panel even tastes all of them on one day, which is an advantage for the plan: no shifts between days.
atOnce = patworks.doe.design(brew, Family="i-optimal", Model="quadratic", NumRuns=numBrews, ...
    CenterPoints=3, AvoidDuplicates=false, Seed=1);
atOnceScores = panel(atOnce.PhysicalRuns);
quadratic = patworks.doe.fitResponseSurface(brew, atOnce.PhysicalRuns, atOnceScores, Model="quadratic");
planBest = patworks.doe.findBestSetting(quadratic, Goals=goals, Limits=limits);
%[text] Only a simulation can say how good both settings really are. The last two columns are the true scores, without scatter. The row "best possible" comes from a fine grid over the true process. A true bitterness a little above 2 is possible: neither route promises the limit, they only make it likely.
[timeGrid, grindGrid] = ndgrid(linspace(2, 8, 301), linspace(300, 1100, 401));
everywhere = table(timeGrid(:), grindGrid(:), VariableNames=["Time", "Grind"]);
trueEverywhere = trueScores(everywhere);
allowedTaste = trueEverywhere(:, 1);
allowedTaste(trueEverywhere(:, 2) > 2) = -Inf;
[~, top] = max(allowedTaste);
settings = [best.Setting; planBest.Setting; everywhere(top, :)];
truth = trueScores(settings);
comparison = [table(["in rounds"; "one plan"; "best possible"], VariableNames="Route"), settings, ...
    table([best.Predicted(1); planBest.Predicted(1); NaN], truth(:, 1), truth(:, 2), ...
    VariableNames=["PredictedTaste", "TrueTaste", "TrueBitterness"])]
%[text] Read this as one throw of the dice. Another seed gives other scores, other brews and other settings, and sometimes the other winner. What does not depend on luck is the shape: along a curved ridge a second-order model has to be wrong somewhere. It can tell you so itself. The *predicted* R² leaves out each brew in turn, and a small p-value of the lack of fit says that the model misses more than the scatter.
quality = quadratic.analyze(ResponseNames=scoreNames).Statistics;
quality(:, ["Response", "PredictedR2", "LackOfFitP"])
surfaceView = patworks.plot.designSpace(atOnce, quadratic, ResponseName="Taste", ...
    Title="The second-order model of the one plan");
%%
%[text] ## 8. Where a plan does as well
%[text] Now a tamer drink, also invented: its taste has one round top, with one bend per factor, and is measured with a scatter of 0.1. The same plan as in section 7 is made once, and both models look at its results: the second-order model, and the smooth model of `suggestRuns`, which is only asked to judge (`NumRuns=0`).
tamerTaste = @(runs) 4.4 - 1.6*((runs.Time - 5.6)/3).^2 - 1.8*((runs.Grind - 620)/400).^2;
tamerScores = tamerTaste(atOnce.PhysicalRuns) + 0.1*randn(chance, numBrews, 1);
tamerModel = patworks.doe.fitResponseSurface(brew, atOnce.PhysicalRuns, tamerScores, Model="quadratic");
tamerPlanBest = patworks.doe.findBestSetting(tamerModel, Goals="maximize");
judged = patworks.doe.suggestRuns(atOnce, tamerScores, Goals="maximize", ResponseNames="Taste", NumRuns=0);
tamerSettings = [tamerPlanBest.Setting; judged.Best.Setting];
tamerComparison = [table(["second-order model"; "smooth model"], VariableNames="Model"), tamerSettings, ...
    table(tamerTaste(tamerSettings), VariableNames="TrueTaste")]
judged.ModelCheck(:, ["NumRuns", "Error", "QuadraticError", "QuadraticR2", "QuadraticServes"])
%[text] The true top is 4.4. Here the plan leaves next to nothing to gain by going in rounds. It needs one session instead of four, and it also gives the effects and a test of the model. `QuadraticServes` is `yes` when a second-order model predicts left-out runs at least as well as the smooth one and has an R² above 0.9. The advice then says so in words. Do not wait for this message, though: with few or noisy runs it often stays away even if the process is that simple. The choice belongs before the first run.
%[text] In larger simulations with many invented processes both ways were equal on second-order surfaces, the plan slightly better when the scatter was small. Rounds were clearly better on curved ridges and with two peaks. In single cases they were also clearly worse.
learnResult = struct('Name', "experimentalOptimization", 'Status', "passed", ...
    'Metrics', struct('DataKind', "simulated coffee and panel", ...
        'NumBrews', numBrews, 'NumRounds', max(plan.RoundNumber), ...
        'NumFailed', nnz(plan.RunStates == "failed"), 'FinalStatus', next.Status, ...
        'StopChance', next.Stop.Chance, 'BestTime', best.Setting.Time, 'BestGrind', best.Setting.Grind, ...
        'PredictedTaste', best.Predicted(1), 'TrueTasteInRounds', truth(1, 1), ...
        'TrueTasteOnePlan', truth(2, 1), 'TrueTastePossible', truth(3, 1), ...
        'TrueBitternessInRounds', truth(1, 2), 'TrueBitternessOnePlan', truth(2, 2), ...
        'TasteConfirmed', checked.Confirmation.Inside(1), ...
        'TamerTrueTastePlan', tamerComparison.TrueTaste(1), ...
        'TamerTrueTasteSmooth', tamerComparison.TrueTaste(2), ...
        'QuadraticServes', judged.ModelCheck.QuadraticServes), ...
    'Plan', plan, 'Results', results, 'Comparison', comparison, ...
    'Figures', [runView.Figure, curveFigure, surfaceView.Figure], ...
    'Provenance', "Native PATworks lesson; simulated coffee and panel only.");
%%
%[text] ## Recap
%[text] - Choose between a plan and rounds before the first run. A plan suits one bend per factor and many runs at once; rounds suit ridges, plateaus and several peaks when only the best setting matters.
%[text] - Each round is three steps: `joinResults`, `suggestRuns`, `addRuns`. Keep the sheets of all rounds; the plan remembers which run is waiting, failed or left out.
%[text] - The advice names the chance that nothing better by more than your worthwhile gain is left. It is a judgement of the model and no proof, and no model sees a peak that no run came near.
%[text] - `Gain` ranks runs. It is no rule for stopping.
%[text] - The recommended setting is a prediction until new runs confirm it, and that includes the limits.
%%
%[text] ## Try this
%[text] - Change the seed of `chance` in section 2 and run all again, a few times. How often is `TrueTaste` higher in rounds, and how often in the one plan? How far apart are the two rows compared with the scatter of one brew?
%[text] - Set `MaxRuns` to 24. Does the advice to stop come before the coffee is used up? Then set `WorthwhileGain` to 0.8 and compare.
%[text] - Brew at the finest grind that you would still dare and write `withdrawn` instead of `failed` into `State`. What does `suggestRuns` propose close to it now?
%[text] - Raise `LimitChance` to 0.95 in `ask`. How much taste does the safer setting cost?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---

%[text] # Experimental design: plan the runs before you fit the surface
%[text] A response surface is only as good as the experiments behind it. This sheet plans a two-factor experiment (temperature and pH), runs it on a *simulated* process, fits a quadratic model, checks whether the quadratic is adequate, finds the best setting and confirms it with new runs. The last section does the same in two windows. Because the process is simulated, its true optimum is known, so you can see how close the fitted surface gets; with real data you cannot.
%[text] The response is invented for teaching (a known quadratic plus noise); it is not a measurement and implies nothing about any real process. Everything runs in base MATLAB.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Declare the factors
%[text] Each factor has physical bounds and units: temperature 30-70 °C and pH 5-7, each at three levels. Internally the design works in *coded* units, which map each range onto $[-1, 1]$, so that effects of factors with different units can be compared.
schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[30 70; 5 7], ...
    Levels={[30 50 70], [5 6 7]}, Units=["degC", ""]);
%%
%[text] ## 2. Plan the runs
%[text] A quadratic model in two factors has six terms (intercept, two linear effects, their interaction and two squared effects), so it needs at least six distinct settings; a 3 $\\times$ 3 full factorial gives nine. Every setting is run twice and the centre twice more: 20 runs. The replicates are what later lets us separate pure measurement error from lack of fit. The run sheet keeps a stable `RunID` per run and a randomized `RunOrder` for execution, so that slow drifts (a warming room, an ageing probe) do not line up with a factor.
plan = patworks.doe.design(schema, Family="full-factorial", Model="quadratic", ...
    Replicates=2, CenterPoints=2, Seed=7250, Randomize=true);
runSheet = patworks.doe.planRunSheet(plan);
fprintf("%d runs, %d model terms, full rank: %s\n", height(plan.PhysicalRuns), ...
    plan.Diagnostics.NumTerms, string(plan.Diagnostics.IsFullRank));
head(runSheet(:, ["RunID", "RunOrder", "StandardOrder", "Temperature", "pH"]), 8)
%[text] Are 20 runs enough? That depends on the scatter between repeated runs, here assumed to be 0.12, and on the smallest effect that matters to you. `designPower` gives the chance of finding an effect of 0.25, and the smallest effect that is found with 80 % probability: between 0.17 and 0.26, depending on the term.
detection = patworks.doe.designPower(plan, ResidualSD=0.12, EffectSize=0.25);
detection(:, ["Term", "Power", "DetectableEffect"])
%[text] And how precisely will the fitted surface predict? `predictionError` answers before any run is made: here the standard error of the predicted mean is 0.051 on average over the region and at most 0.076. That is the error of the *mean*: a single new run scatters by a further 0.12.
precision = patworks.doe.predictionError(plan, ResidualSD=0.12);
fprintf("Standard error of the predicted mean: %.3f on average, %.3f at most\n", ...
    precision.AverageError, precision.LargestError);
%[text] Not sure which plan to take? Say what you want to learn, and `suggestDesign` proposes one and gives the reason. For the best setting of two factors it proposes an I-optimal plan of 12 runs. We stay with the factorial, because its nine settings and many repeats show best how a model is checked; section 9 compares the two.
suggestion = patworks.doe.suggestDesign(schema, Goal="optimize");
disp(suggestion.Reason)
%%
%[text] ## 3. Where in the factor space are the runs?
%[text] The design-space plot shows each distinct setting once, with marker size growing with the number of replicates. The corners, edges and centre together are what make the curvature estimable.
designView = patworks.plot.designSpace(plan, Title="Planned runs");
%%
%[text] ## 4. Run the experiment (simulated)
%[text] The simulated process is a known quadratic in coded units with Gaussian noise of standard deviation 0.12, drawn from a private random stream so that the sheet is reproducible and leaves the global random state alone. Results are joined to the run sheet by `StandardOrder`, never by assuming that two lists happen to be sorted the same way.
coded = plan.CodedRuns{:, :};
truth = 10 + 2*coded(:, 1) - coded(:, 2) + 1.5*coded(:, 1).*coded(:, 2) ...
    - 2*coded(:, 1).^2 - 1.2*coded(:, 2).^2;
noise = RandStream("mt19937ar", Seed=7251);
response = truth + 0.12*randn(noise, size(coded, 1), 1);
runSheet.SimulatedResponse = response(runSheet.StandardOrder);
%%
%[text] ## 5. Fit the quadratic
%[text] Ordinary least squares on the 20 runs. The coefficients are in coded units: compare their sizes directly to see which effects dominate, and compare them with the simulated truth (2, $-$1, 1.5, $-$2 and $-$1.2 for the linear, interaction and squared terms).
model = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, response, Model="quadratic");
table(model.TermNames(:), model.Coefficients, 'VariableNames', ["Term", "Coefficient"])
%%
%[text] ## 6. Is the quadratic adequate? Lack of fit against pure error
%[text] The residual sum of squares splits into *pure error*, the scatter between replicates of the same setting, which no model can remove, and *lack of fit*, the distance between the setting means and the model. If the quadratic is adequate, both estimate the same noise variance and their ratio $F$ is near 1. The p-value uses the F distribution through `betainc` (base MATLAB). The assumption behind it is independent, constant-variance noise; drift in run order violates it.
[settings, ~, setting] = unique(plan.PhysicalRuns{:, :}, "rows");
settingMean = accumarray(setting, response, [], @mean);
pureErrorSS = sum((response - settingMean(setting)).^2);
pureErrorDF = numel(response) - size(settings, 1);
lackOfFitSS = sum(model.Residuals.^2) - pureErrorSS;
lackOfFitDF = size(settings, 1) - model.Rank;
F = (lackOfFitSS / lackOfFitDF) / (pureErrorSS / pureErrorDF);
p = betainc(pureErrorDF / (pureErrorDF + lackOfFitDF*F), pureErrorDF/2, lackOfFitDF/2);
fprintf("Lack of fit: F(%d, %d) = %.2f, p = %.2f\n", lackOfFitDF, pureErrorDF, F, p);
%[text] A large p-value says the data give no reason to doubt the quadratic. It does not prove the model right: three lack-of-fit degrees of freedom have little power.
%[text] You do not have to compute this yourself. `analyze` returns the whole analysis of variance: a test for every term, and the same lack-of-fit test.
analysis = model.analyze(ResponseNames="Simulated response");
analysis.Anova(:, ["Source", "DF", "SumSq", "F", "pValue"])
%%
%[text] ## 7. The fitted surface and its precision
%[text] The contours show the fitted mean response over the whole design region, with the runs on top. How precise is it? The 95 % confidence interval of the fitted mean is narrowest near the centre, where the design has most information, and widest in the corners.
surfaceView = patworks.plot.designSpace(plan, model, ResponseName="Simulated response", ...
    Title="Fitted quadratic surface");
[temperatureGrid, pHGrid] = meshgrid(linspace(30, 70, 25), linspace(5, 7, 25));
queryRuns = table(temperatureGrid(:), pHGrid(:), 'VariableNames', ["Temperature", "pH"]);
[queryPrediction, lowerMean, upperMean] = model.predict(queryRuns, Interval="mean", Confidence=0.95);
intervalWidth = upperMean - lowerMean;
fprintf("95 %% mean-interval width: %.3f at the narrowest point, %.3f at the widest\n", ...
    min(intervalWidth), max(intervalWidth));
%%
%[text] ## 8. Find the best setting and confirm it
%[text] `findBestSetting` searches the whole region for the highest predicted response and rounds the result to values you can set. `Lower` and `Upper` give the range in which a single new run is expected to fall (95 %). Here the simulation lets us cheat and compute the true optimum for comparison.
best = patworks.doe.findBestSetting(model, Goals="maximize");
best.Setting
fprintf("Predicted %.2f, a new run between %.2f and %.2f\n", best.Predicted, best.Lower, best.Upper);
optimum = [-4 1.5; 1.5 -2.4] \ [-2; 1];   % where the gradient of the true quadratic is zero
fprintf("True optimum (known only because simulated): %.1f degC, pH %.2f\n", ...
    50 + 20*optimum(1), 6 + optimum(2));
%[text] A setting chosen because its prediction is the highest tends to look a little too good, so make a few *new* runs there before you rely on it. `confirmRuns` compares their mean with the range the model gives for a mean of three runs. `Inside` is true when the new runs do not contradict the model at this setting; a right model still fails about once in twenty times.
bestCoded = [(best.Setting.Temperature - 50)/20, best.Setting.pH - 6];
bestTruth = 10 + 2*bestCoded(1) - bestCoded(2) + 1.5*bestCoded(1)*bestCoded(2) ...
    - 2*bestCoded(1)^2 - 1.2*bestCoded(2)^2;
newRuns = bestTruth + 0.12*randn(noise, 3, 1);   % three simulated runs at the setting
confirmation = patworks.doe.confirmRuns(model, best.Setting, newRuns, ...
    ResponseNames="Simulated response");
disp(confirmation)
%[text] Can your equipment only be set to certain values? Then list them and let `optimizeCandidates` rank the list. Here it scores a 21 $\\times$ 21 grid with a desirability that rises from response 0 to 20 and returns the three best.
[candidateT, candidatePH] = meshgrid(linspace(30, 70, 21), linspace(5, 7, 21));
candidates = table(candidateT(:), candidatePH(:), 'VariableNames', ["Temperature", "pH"]);
recommendation = patworks.doe.optimizeCandidates(model, candidates, Goals="maximize", ...
    Bounds=[0 20], TopK=3, MaxCandidates=500);
recommendation.PhysicalRuns
proposalView = patworks.plot.designSpace(recommendation.PhysicalRuns, model, ...
    ResponseName="Simulated response", Title="The three best settings of the list");
%%
%[text] ## 9. Fewer runs: D-optimal or I-optimal?
%[text] With a budget of 12 runs, `design` can choose them for the same quadratic from the nine settings. `"d-optimal"` estimates the coefficients as precisely as possible; `"i-optimal"` predicts as precisely as possible over the whole region. The *average prediction variance* compares them: the squared error of the fitted mean, averaged over the region, in units of the run-to-run variance. The 20 runs above have 0.18. `AvoidDuplicates=false` lets the search repeat a setting, so that both plans keep an estimate of pure error.
dOptimal = patworks.doe.design(schema, Family="d-optimal", Model="quadratic", NumRuns=12, ...
    AvoidDuplicates=false, NumStarts=30, Seed=1);
iOptimal = patworks.doe.design(schema, Family="i-optimal", Model="quadratic", NumRuns=12, ...
    AvoidDuplicates=false, NumStarts=30, Seed=1);
averageVariance = [dOptimal.Diagnostics.AveragePredictionVariance, ...
    iOptimal.Diagnostics.AveragePredictionVariance];
fprintf("Average prediction variance: D-optimal %.3f, I-optimal %.3f\n", averageVariance);
groupcounts(iOptimal.PhysicalRuns, ["Temperature", "pH"])
%[text] The I-optimal plan repeats the centre, the D-optimal plan repeats corners. Take the I-optimal plan when you want to find a good setting, as here. Both depend on the model you assumed, and the search does not prove that no better plan exists.
%[text] In units of the response: with 12 I-optimal runs the average standard error of the predicted mean is 0.066, against 0.051 with the 20 runs. Whether eight runs are worth that difference depends on what a run costs you.
shortPrecision = patworks.doe.predictionError(iOptimal, ResidualSD=0.12);
fprintf("Average standard error: %.3f with 12 runs, %.3f with 20 runs\n", ...
    shortPrecision.AverageError, precision.AverageError);
%%
%[text] ## 10. The same in two windows
%[text] You can do all this without code. `patworks.app.Experiment` plans the runs, shows how precisely a plan predicts and what it can detect, writes the run sheet and takes the results. **Analyze results** then opens `patworks.app.ResponseSurface`, where you set goals, look at the map and the residuals, and confirm the setting. Below, the windows are opened hidden on the plan and results of this sheet, driven by the methods behind their buttons, and closed again. Set `windowVisible = "on"` to see them; they then stay open.
windowVisible = "off";
results = table(plan.RunIDs, response, 'VariableNames', ["RunID", "Response"]);
planner = patworks.app.Experiment(plan, Results=results, ResidualSD=0.12, Visible=windowVisible);
analyst = analyse(planner);                        % the button Analyze results
setGoal(analyst, "Response", Goal="maximize");     % As high as possible
inWindows = analyst.result();
sameBest = isequal(inWindows.Best.Setting, best.Setting);
fprintf("Best setting in the window: %.1f degC, pH %.2f. The same as in section 8: %s\n", ...
    inWindows.Best.Setting.Temperature, inWindows.Best.Setting.pH, string(sameBest));
if windowVisible == "off"
    close(analyst)
    close(planner)
end
%[text] Every window has **Copy as code**, which writes a script with the same functions as this sheet. So you can start in a window and go on in a script.
study = struct('Plan', plan, 'RunSheet', runSheet, 'Model', model, 'Response', response, ...
    'PureErrorDF', pureErrorDF, 'QueryRuns', queryRuns, 'QueryPrediction', queryPrediction, ...
    'LowerMean', lowerMean, 'UpperMean', upperMean, 'Recommendation', recommendation);
learnResult = struct('Name', "experimentalDesignPlanning", 'Status', "passed", ...
    'Metrics', struct('DataKind', "simulated teaching response", ...
        'RunCount', height(plan.PhysicalRuns), 'DistinctSettings', size(settings, 1), ...
        'ModelRank', model.Rank, 'ResidualDF', model.DFE, 'PureErrorDF', pureErrorDF, ...
        'LackOfFitDF', lackOfFitDF, 'PureErrorSS', pureErrorSS, 'LackOfFitF', F, 'LackOfFitP', p, ...
        'ResidualRMSE', sqrt(mean(model.Residuals.^2)), 'MeanIntervalWidth', mean(intervalWidth), ...
        'CandidateCount', height(candidates), ...
        'GlobalOptimumCertified', recommendation.GlobalOptimumCertified, ...
        'DOptimalAverageVariance', averageVariance(1), ...
        'IOptimalAverageVariance', averageVariance(2), ...
        'BestTemperature', best.Setting.Temperature, 'BestPH', best.Setting.pH, ...
        'MeanConfirmed', confirmation.Inside, 'WindowsAgree', sameBest), ...
    'Figures', [designView.Figure, surfaceView.Figure, proposalView.Figure], ...
    'Provenance', "Native PATworks lesson; simulated responses only.");
%%
%[text] ## Recap
%[text] - Declare each factor with physical bounds and work in coded units on $[-1, 1]$, so that effects of factors with different units can be compared directly.
%[text] - A quadratic model in two factors has six terms; replicated settings give a pure-error estimate, and a randomized run order keeps slow drifts from lining up with a factor.
%[text] - Lack of fit is tested against pure error; a large p-value gives no reason to doubt the model but does not prove it, especially with few lack-of-fit degrees of freedom.
%[text] - The fitted surface is most precise near the centre of the design, and a best setting remains a prediction until new runs confirm it.
%[text] - With few runs, an I-optimal plan predicts best and a D-optimal plan estimates the coefficients best, both for the model you state. `suggestDesign` proposes a plan for your goal, and `predictionError` compares plans in units of the response.
%[text] - The windows Experiment and Response surface use the same functions and write the script of what you did.
%[text] - The simulated process *is* a quadratic, the most favourable case for this model; real processes add drift, failed runs and constraints.
%%
%[text] ## Try this
%[text] - Simulate the three proposed runs (use the truth formula of section 4 with new noise) and check whether they fall inside the prediction interval (`Interval="prediction"`).
%[text] - Add a linear drift with run order to `response` (for example `0.05*runSheet.RunOrder`, mapped back with `StandardOrder`) and see whether the lack-of-fit test notices. Why does randomization protect the coefficients but not the error estimate?
%[text] - Remove the corner runs and check `plan.Diagnostics`: which quadratic terms can no longer be estimated?
%[text] - Open `patworks.app.Experiment(schema, Goal="optimize")`, press **Hold this plan** and add runs with the right arrow key. How many runs would you pay for?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---

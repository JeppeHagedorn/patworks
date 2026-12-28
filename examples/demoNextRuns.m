function result = demoNextRuns(options)
    %demoNextRuns - A plan, or one round after another? One case for each
    %   R = demoNextRuns shows patworks.doe.suggestRuns on two processes. The
    %   first has one bend per factor. A plan of 17 runs, made at once, finds
    %   its best setting, and suggestRuns says that a second-order model serves
    %   as well. The second is coffee whose good brews lie along a curve: a
    %   coarse grind that brews longer tastes like a finer one that brews
    %   shorter. There the runs are chosen in rounds, each from the results of
    %   the ones before. BOTH PROCESSES ARE SIMULATED; nothing here is a
    %   measurement.
    %
    %   R.Plan and R.Results are the coffee experiment, R.Next is the last
    %   answer of suggestRuns, and R.Comparison holds the two settings with
    %   their true values, which only a simulation can know.
    %
    %   R = demoNextRuns(Visible="off") creates a hidden figure. No files,
    %   paths or caller RNG are changed. The demo takes about a minute.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.doe.suggestRuns, patworks.doe.addRuns,
    %       demoExperimentalDesign, demoExperimentWindows
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"One bend per factor: a plan made at once", ...
        "All 17 runs are made before anybody looks at a result. A second-order model of the yield then gives the best setting. Does it predict the runs that are left out in turn (PredictedR2)?");
    % @demo 1
    factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
        Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
    atOnce = patworks.doe.design(factors, Family="i-optimal", Model="quadratic", ...
        NumRuns=17, CenterPoints=3, Seed=1);
    noise = 0.5*[.4 -.9 .7 -.2 -.6 1.1 .3 -.8 .5 -.4 .9 -.7 .2 -.3 -.5 .8 -.1].';
    yield = simulatedYield(atOnce.PhysicalRuns) + noise;
    model = patworks.doe.fitResponseSurface(factors, atOnce.PhysicalRuns, yield, Model="quadratic");
    planBest = patworks.doe.findBestSetting(model, Goals="maximize");
    % @end
    quality = model.analyze(ResponseNames="Yield").Statistics;
    demoSupport.observe(mode,quality(:, ["ResidualSD" "R2" "PredictedR2"]));
    demoSupport.observe(mode,[planBest.Setting, table(planBest.Predicted, VariableNames="Yield")]);

    demoSupport.reviewStep(mode,2,"What does suggestRuns say to these results?", ...
        "It fits a smooth model without a stated formula and compares it with the second-order model on left-out runs. NumRuns=0 only asks for a judgement. What does the advice recommend?");
    % @demo 2
    judged = patworks.doe.suggestRuns(atOnce, yield, Goals="maximize", ...
        ResponseNames="Yield", ResponseUnits="%", NumRuns=0);
    check = judged.ModelCheck(:, ["Error" "QuadraticError" "QuadraticServes"]);
    % @end
    demoSupport.observe(mode,check);
    demoSupport.observe(mode,judged.Advice);

    demoSupport.reviewStep(mode,3,"Coffee: the first brews are spread evenly", ...
        "Now a process that does not follow one bend per factor, with time and grind at 92 degC. There are no results yet, so the first brews only cover the region. addRuns makes a plan of them that remembers every round.");
    % @demo 3
    coffee = demoSupport.tastingProcess;
    brew = patworks.doe.FactorSchema(["Time" "Grind"], Bounds=[2 8; 300 1100], Units=["min" "um"]);
    ask = {"Goals", "maximize", "WorthwhileGain", 0.3, "NumRuns", 3};
    first = patworks.doe.suggestRuns(brew, [], ask{:});
    plan = patworks.doe.addRuns(brew, first);
    sheets = {tastedSheet(coffee, plan)};
    % @end
    demoSupport.observe(mode,first.Advice);
    demoSupport.observe(mode,sheets{1}(:, ["RunID" "Time" "Grind" "Taste"]));

    demoSupport.reviewStep(mode,4,"Two rounds, chosen from the results so far", ...
        "Each round is the same: join the results, ask, add the runs. Kind says why a brew is proposed: refine is close to the best setting so far, explore is farther away, spread fills the largest gap. Which one would you have chosen yourself?");
    % @demo 4
    chosen = table();
    for round = 1:2
        [results, ~, plan] = patworks.doe.joinResults(plan, sheets);
        next = patworks.doe.suggestRuns(plan, results, ask{:});
        if height(next.Settings) == 0
            break
        end
        chosen = [chosen; next.Settings, next.Details(:, ["Kind" "Gain"])]; %#ok<AGROW> two rounds
        plan = patworks.doe.addRuns(plan, next);
        sheets{end+1} = tastedSheet(coffee, plan); %#ok<AGROW>
    end
    % @end
    demoSupport.observe(mode,chosen);

    demoSupport.reviewStep(mode,5,"What to do now", ...
        "The advice names the chance that nothing better by more than 0.3 is left. It is a judgement of the model and no proof. The table compares the two models on left-out brews, as in step 2: does the second-order model still serve? Would you brew another round, or confirm the setting?");
    % @demo 5
    [results, ~, plan] = patworks.doe.joinResults(plan, sheets);
    next = patworks.doe.suggestRuns(plan, results, ask{:});
    coffeeCheck = next.ModelCheck(:, ["Error" "QuadraticError" "QuadraticServes"]);
    best = next.Best.Setting;
    % @end
    demoSupport.observe(mode,next.Advice);
    demoSupport.observe(mode,coffeeCheck);
    demoSupport.observe(mode,best);

    shown = plan;                                % the first brews as circles
    shown.RunTypes(plan.RoundNumber == 1) = "design";
    map = patworks.plot.designSpace(shown, Title="Simulated coffee: where the brews went", ...
        Subtitle=height(plan.PhysicalRuns) + " brews in " + max(plan.RoundNumber) + " rounds", ...
        Visible=options.Visible);
    demoSupport.observe(mode,map.Figure);

    comparison = table(["Yield, one plan"; "Coffee, rounds"], ...
        [planBest.Predicted; next.Best.Predicted], ...
        [simulatedYield(planBest.Setting); trueTaste(coffee, best)], ...
        VariableNames=["Case" "Predicted" "True"]);
    metrics = struct('PlanRuns',height(atOnce.PhysicalRuns), ...
        'PredictedR2',quality.PredictedR2, ...
        'YieldAtPlanBest',comparison.True(1), ...
        'QuadraticServesYield',check.QuadraticServes, ...
        'CoffeeRuns',height(plan.PhysicalRuns), ...
        'CoffeeRounds',max(plan.RoundNumber), ...
        'CoffeeStatus',next.Status, ...
        'StopChance',next.Stop.Chance, ...
        'TasteAtBest',comparison.True(2));
    result = demoSupport.result(mfilename,map.Figure,metrics, ...
        'Two simulated processes: a plan serves one bend per factor; rounds suit a curved ridge. One example of each is no comparison of the methods.');
    result.Plan = plan;
    result.Results = results;
    result.Next = next;
    result.Comparison = comparison;
    if demoSupport.showSteps(mode)
        disp(result.Comparison);
    end
end

function yield = simulatedYield(runs)
    % Invented for this demo: second order in the coded factors, without scatter.
    t = (runs.Temperature - 60)/20;
    p = (runs.pH - 6.5)/1.5;
    m = (runs.Time - 35)/25;
    yield = 88 + 3*t + 1.2*p + 4*m - 1.5*t.*p - 2*t.*m - 5.5*t.^2 - 4*p.^2 - 2.2*m.^2;
end

function sheet = tastedSheet(coffee, plan)
    % The run sheet of the last round with the scores of the simulated panel.
    sheet = patworks.doe.planRunSheet(plan, Rounds="last");
    scores = coffee.Taste(at92Degrees(sheet), max(plan.RoundNumber));
    sheet.Taste = scores(:, 1);
end

function taste = trueTaste(coffee, setting)
    scores = coffee.Truth(at92Degrees(setting));
    taste = scores(:, 1);
end

function runs = at92Degrees(brews)
    runs = table(repmat(92, height(brews), 1), brews.Time, brews.Grind, ...
        VariableNames=["Temperature" "Time" "Grind"]);
end

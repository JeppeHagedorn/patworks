function states = responseSurfaceStates()
    %responseSurfaceStates - Gallery states of the Response surface app window
    %   STATES = appGallery.responseSurfaceStates() returns the gallery
    %   states of this window as a struct array of appGallery.entry elements;
    %   see appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.responseSurfaceStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("surface-goals", ...
            "Response surface window on its simulated example (temperature, pH, time; yield at least 85 % and as high as possible, impurity at most 1.3 %): the map at the time of the best setting, in full colour where the predictions meet both limits and faded elsewhere (the info line gives the share in full colour), coral limit lines with a line style per response that the legend shows too, a thick ring with a white rim at the best setting, the selected response grey in the table of goals, Show best grey, the effects with their 95 % ranges and the names Temperature × pH and Temperature², measured against predicted, and the best-setting table with an amber note that the range of the impurity crosses its limit.", ...
            "app", @noData, @(~, position) openSurface(position))
        appGallery.entry("surface-no-goal", ...
            "The same experiment opened without goals: the map in full colour without limit lines, its info line asks for a goal or limit, the table shows the middle of the region and Keep the range inside is grey.", ...
            "app", @exampleData, @(data, position) openSurface(position, data.Plan, data.Results))
        appGallery.entry("surface-interval", ...
            "After Keep the range inside: the map is titled Where the range of a new run stays inside, a smaller area in full colour that the limit lines bound, the best setting moved so that the whole range of a new run keeps both limits (inside in the column Limits) and the map moved with it, no amber note, and the button offers the way back.", ...
            "app", @noData, @(~, position) intervalState(position))
        appGallery.entry("surface-chance", ...
            "The map coloured by the chance that a new run meets every limit, with marks every 10 % on the colour bar and the limits of the predictions on top; the best setting lies on a limit, so its ring is not in the brightest part; the info line says that the responses vary together as in the runs.", ...
            "app", @noData, @(~, position) chanceState(position))
        appGallery.entry("surface-model", ...
            "The Model page for the impurity after temperature:pH was left out: the terms with their boxes, estimates, 95 % ranges, p and VIF (Temperature×pH unticked and grey; the ranges are whole at 1024 px), the analysis of variance with lack of fit, residuals against the prediction and in run order, the statistics and the notes in dark text, of which those to act on start with Caution: the terms were chosen after seeing the data, and the predicted R² fell.", ...
            "app", @noData, @(~, position) modelState(position))
        appGallery.entry("surface-confirm", ...
            "The Confirm page with three new runs at 60 degC, pH 6.5, 40 min: the yield inside its range, the impurity outside (coral diamond), the values in the table and the verdict in coral, which also says that the mean of the impurity misses its limit; under it, without scrolling, the ticked box Made on another day and the button Add these runs to the data.", ...
            "app", @noData, @(~, position) confirmState(position))
        appGallery.entry("surface-added-runs", ...
            "The Model page after three confirmation runs were added to the data: 17 + 3 runs in the first line of the side bar, 20 of 20 runs in the statistics, the box Account for groups of runs (not ticked), and a note that starts with Caution and says that the added runs were made on another day, which this model does not allow for.", ...
            "app", @noData, @(~, position) addedState(position))
        appGallery.entry("surface-next-ready", ...
            "The page Next runs before anything is asked: one bold sentence on top that says to press Suggest runs, the coloured button Suggest runs, the goals in words, the hint of the scatter in grey in A gain worth a run, a prompt in place of the curves, the progress of the 17 yields with filled and hollow circles, the step line of the best run and the coral limit, and an empty table.", ...
            "app", @noData, @(~, position) nextReadyState(position))
        appGallery.entry("surface-next", ...
            "Three suggested runs for the simulated example: the first sentence of the advice in bold on top; three curves of the yield below each other, one per factor, with the same scale up, a light band as the range of a new run, a vertical line and a ring at the best setting, squares for the suggested runs and the selected one filled; the info lines give the error of left-out runs beside that of the quadratic model; the table with IDs 18 to 20, expected ranges, empty results, waiting and why; two lines of reason under it. The advice in the side bar says that the pages Goals, Model and Confirm serve as well.", ...
            "app", @noData, @(~, position) nextState(position))
        appGallery.entry("surface-next-gap", ...
            "A made-up coffee brewing with a taste score, which a quadratic model does not describe: three suggested runs, of which the last fills the largest gap (fill gap in the table, its row marked, the reason under the table); the curves are not parabolas and the info lines give a large error for the quadratic model; 0.2 as the gain worth a run.", ...
            "app", @coffeeData, @(data, position) nextGapState(position, data))
        appGallery.entry("surface-next-results", ...
            "The same with results typed for two runs and the state failed for the third: Add to the data is coloured, Suggest again is grey, the sentence on top says to add the results.", ...
            "app", @coffeeData, @(data, position) nextResultsState(position, data))
        appGallery.entry("surface-next-added", ...
            "After these runs were added: 14 + 3 runs, the prompt in place of the curves, the progress with a dashed line before the new round and grey bars for the ranges that were expected before, no runs in the table, Suggest runs coloured.", ...
            "app", @coffeeData, @(data, position) nextAddedState(position, data))
        appGallery.entry("surface-next-stale", ...
            "A limit was set after one run was suggested: the sentence on top is amber and says that goals, gain or data have changed, Suggest again is coloured, Confirm the best setting is grey, and the run is still in the table.", ...
            "app", @coffeeData, @(data, position) nextStaleState(position, data))
        appGallery.entry("surface-next-stop", ...
            "Advice to stop after two rounds of one run, with a gain of 25 percentage points that nothing can reach: Stopping is reasonable on top, no runs in the table, the curves through the best setting without squares, and Confirm the best setting can be pressed.", ...
            "app", @noData, @(~, position) nextStopState(position))
        appGallery.entry("surface-next-8-factors", ...
            "Eight factors, one a category: eight small curves in two columns with every axis name readable, dots with bars for the two solvents, and a table that scrolls sideways.", ...
            "app", @eightFactorData, @(data, position) nextManyState(position, data))
        appGallery.entry("surface-next-ternary", ...
            "The mixture of three solvents: a curve for each part, along which the other two keep their proportions.", ...
            "app", @mixtureData, @(data, position) nextMixtureState(position, data))
        appGallery.entry("surface-next-unavailable", ...
            "An experiment with whole plots: the sentence on top says in two lines why no runs can be suggested, Suggest runs is grey, and the progress is shown.", ...
            "app", @splitPlotData, @(data, position) nextUnavailableState(position, data))
        appGallery.entry("surface-split-plot", ...
            "Eight groups of four runs (a factor that was hard to change): the info line of measured against predicted gives the scatter between groups and between runs, the range of a new run is for a run in a new group, and the ring at the best setting in the top right corner is whole and clear of the plot's button.", ...
            "app", @splitPlotData, @(data, position) openSurface(position, data.Schema, data.Runs, data.Y, ...
            WholePlots=data.WholePlots, ResponseNames="Strength", Goals="maximize", Limits=[9 Inf]))
        appGallery.entry("surface-ternary", ...
            "A mixture of three solvents: a triangle with the names of the parts at its corners, thin lines every 20 % of each part and no square grid, limits and runs on it, and the effects as the prediction of each pure part and the bend of each pair at half and half.", ...
            "app", @mixtureData, @(data, position) openSurface(position, data.Schema, data.Runs, data.Y, ...
            ResponseNames=["Solubility" "Cost"], Goals=["maximize" "limit"], Limits=[-Inf Inf; -Inf 6]))
        appGallery.entry("surface-saturated", ...
            "Six runs and a model with six terms: grey dots without ranges in the effects, amber words above measured against predicted that R² 1 says nothing, no range in the table, Keep the range inside grey, and an amber note that no runs are left to judge the scatter.", ...
            "app", @saturatedData, @(data, position) openSurface(position, data.Schema, data.Runs, data.Y, ...
            Model="quadratic", ResponseNames="Yield", ResponseUnits="%", Goals="maximize", Limits=[60 Inf]))
        ];
end

function app = openSurface(position, varargin)
    app = patworks.app.ResponseSurface(varargin{:}, Position=position, Visible="off");
end

function app = intervalState(position)
    app = openSurface(position);
    setRequire(app, "interval");
end

function app = chanceState(position)
    app = openSurface(position);
    colorBy(app, "chance");
end

function app = modelState(position)
    app = openSurface(position);
    selectResponse(app, "Impurity");
    setTerm(app, "Impurity", "Temperature:pH", false);
    showPage(app, "model");
end

function app = confirmState(position)
    app = openSurface(position);
    useSetting(app, struct('Temperature', 60, 'pH', 6.5, 'Time', 40));
    startConfirmation(app, 3);
    setConfirmation(app, [88.1 1.45; 89.2 1.38; 88.7 1.49]);
end

function app = addedState(position)
    app = openSurface(position);
    useSetting(app, struct('Temperature', 60, 'pH', 6.5, 'Time', 40));
    setConfirmation(app, [88.1 1.25; 89.2 1.18; 88.7 1.22]);
    addConfirmation(app);
    showPage(app, "model");
end

function app = nextReadyState(position)
    app = openSurface(position);
    showPage(app, "next");
end

function app = nextState(position)
    app = openSurface(position);
    suggestRuns(app, 3);
end

function app = openCoffee(position, data)
    app = openSurface(position, data.Schema, data.Runs, data.Taste, ResponseNames="Taste", Goals="maximize");
end

function app = nextGapState(position, data)
    app = openCoffee(position, data);
    setWorthRun(app, 0.2);
    suggestRuns(app, 3);
    selectRun(app, 3);
end

function app = nextResultsState(position, data)
    app = openCoffee(position, data);
    suggestRuns(app, 3);
    setNextResults(app, [4.2; 3.9; NaN], States=["" "" "failed"]);
end

function app = nextAddedState(position, data)
    app = openCoffee(position, data);
    suggestRuns(app, 3);
    setNextResults(app, [4.2; 3.9; 1.2]);
    addRuns(app);
end

function app = nextStaleState(position, data)
    app = openCoffee(position, data);
    suggestRuns(app, 1);
    setGoal(app, "Taste", Limits=[3 Inf]);
end

function app = nextStopState(position)
    app = openSurface(position);
    setWorthRun(app, 25);
    suggestRuns(app, 1);
    next = result(app).Next;
    setNextResults(app, round(next.Predicted, 1));
    addRuns(app);
    suggestRuns(app, 1);
end

function app = nextManyState(position, data)
    app = openSurface(position, data.Schema, data.Runs, data.Y, ResponseNames="Conversion", ...
        ResponseUnits="%", Goals="maximize", Model="linear");
    suggestRuns(app, 1);
end

function app = nextMixtureState(position, data)
    app = openSurface(position, data.Schema, data.Runs, data.Y(:, 1), ResponseNames="Solubility", Goals="maximize");
    suggestRuns(app, 1);
end

function app = nextUnavailableState(position, data)
    app = openSurface(position, data.Schema, data.Runs, data.Y, WholePlots=data.WholePlots, ...
        ResponseNames="Strength", Goals="maximize");
    showPage(app, "next");
end

function data = noData()
    data = [];
end

function data = exampleData()
    data = patworks.app.internal.exampleExperiment();
end

function data = splitPlotData()
    plots = repelem((1:8).', 4, 1);
    a = repmat([1; -1], 4, 1);
    a = a(plots);
    b = repmat([-1; 1; -1; 1], 8, 1);
    shift = [0.9; -0.8; -1.1; 0.7; 0.4; 0.3; -0.6; 0.2];
    data = struct();
    data.Schema = patworks.doe.FactorSchema(["Temperature" "Speed"], Bounds=[150 190; 20 60], ...
        Units=["degC" "rpm"]);
    data.Runs = table(170 + 20*a, 40 + 20*b, VariableNames=["Temperature" "Speed"]);
    data.Y = 10 + a + 2*b + 0.5*a.*b + shift(plots) + 0.8*sin(2.7*(1:32).');
    data.WholePlots = plots;
end

function data = mixtureData()
    parts = [eye(3); 0.5 0.5 0; 0.5 0 0.5; 0 0.5 0.5; ones(1, 3)/3; ones(1, 3)/3; 2/3 1/6 1/6; 1/6 2/3 1/6; 1/6 1/6 2/3];
    data = struct();
    data.Schema = patworks.doe.FactorSchema(["Water" "Ethanol" "Acetone"], ...
        Types=["mixture" "mixture" "mixture"], Bounds=[0 1; 0 1; 0 1]);
    data.Runs = array2table(parts, VariableNames=["Water" "Ethanol" "Acetone"]);
    noise = 0.3*sin(2.3*(1:size(parts, 1)).');
    solubility = parts*[2; 12; 9] + 14*parts(:, 1).*parts(:, 2) + 6*parts(:, 2).*parts(:, 3) + noise;
    cost = parts*[1; 8; 6] + 0.1*noise;
    data.Y = [solubility cost];
end

function data = coffeeData()
    % Taste scores of a made-up coffee brewing (examples/+demoSupport/
    % tastingProcess.m, which is not on the path here): NOTHING WAS MEASURED.
    % Fourteen settings spread over the region, with scatter.
    values = [ ...
        86 3.5  380 1.7
        88 5.5  500 1.3
        87 2.0  820 0.7
        94 7.5  920 1.0
        90 7.0  720 1.4
        85 5.0 1080 2.5
        92 2.5  660 4.2
        90 4.5 1000 4.3
        83 6.5  540 1.4
        83 6.0  800 2.4
        96 4.0  880 4.1
        98 3.0  460 1.3
        95 5.0  640 1.7
        92 7.5  340 1.5];
    names = ["Temperature" "Time" "Grind"];
    data = struct();
    data.Schema = patworks.doe.FactorSchema(names, Bounds=[82 98; 2 8; 300 1100], Units=["degC" "min" "um"]);
    data.Runs = array2table(values(:, 1:3), VariableNames=names);
    data.Taste = values(:, 4);
end

function data = eightFactorData()
    % Sixteen settings of seven factors and a solvent, spread evenly.
    names = ["Temperature" "Time" "StirringSpeed" "CatalystLoad" "Pressure" "pH" "FeedRatio" "Solvent"];
    bounds = [40 80; 10 60; 200 800; 0.5 5; 1 10; 5 8; 1 3; NaN NaN];
    data = struct();
    data.Schema = patworks.doe.FactorSchema(names, Types=[repmat("continuous", 1, 7), "categorical"], ...
        Bounds=bounds, Levels=[repmat({[]}, 1, 7), {["Ethanol" "Toluene"]}], ...
        Units=["degC" "min" "rpm" "mol%" "bar" "" "" ""]);
    share = mod((1:16).'*sqrt([2 3 5 7 11 13 17]), 1);
    values = round(bounds(1:7, 1).' + share.*diff(bounds(1:7, :), 1, 2).', 1);
    data.Runs = array2table(values, VariableNames=names(1:7));
    data.Runs.Solvent = repmat(["Ethanol"; "Toluene"], 8, 1);
    data.Y = round(55 + 12*share(:, 1) + 8*share(:, 2) - 20*(share(:, 4) - 0.6).^2 + 5*share(:, 6) + ...
        3*repmat([1; -1], 8, 1) + 0.5*sin(5*(1:16).'), 1);
end

function data = saturatedData()
    coded = [-1 -1; 1 -1; -1 1; 1 1; 0 0; 1 0];
    data = struct();
    data.Schema = patworks.doe.FactorSchema(["Temperature" "pH"], Bounds=[20 80; 4 8], Units=["degC" ""]);
    data.Runs = table(50 + 30*coded(:, 1), 6 + 2*coded(:, 2), VariableNames=["Temperature" "pH"]);
    data.Y = [52.1; 61.4; 57.9; 60.2; 66.3; 67.0];
end

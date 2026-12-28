function states = experimentStates()
    %experimentStates - Gallery states of the Experiment app window
    %   STATES = appGallery.experimentStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.experimentStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("experiment-open", ...
            "Experiment window as it opens: three example factors on the page Factors and the suggested I-optimal plan of 17 runs; run counts written in the circles, the prediction error against the share of the region, the chance of finding each effect with the 80 % line, the run sheet, and between the plots plain sentences: what to watch in amber, the rest in dark text under it.", ...
            "app", @() [], @(~, position) openExperiment(position))
        appGallery.entry("experiment-held", ...
            "The page Plan with 24 runs chosen by hand and the plan of 17 runs held: gray rings of one size around the circles (named in the line under the title), a gray dashed curve with both plans in the legend, black ticks on the bars, and the lower prediction error in the sentences.", ...
            "app", @() [], @(~, position) heldState(position))
        appGallery.entry("experiment-screening-8", ...
            "Eight factors to optimize: the window suggests to screen first (definitive screening, 21 runs) and says why; the power plot has a row for the main effects and one for the squares, with the number of terms, instead of bars, and equal terms share a dot.", ...
            "app", @() [], @(~, position) screeningState(position))
        appGallery.entry("experiment-mixture", ...
            "Three parts of a mixture with bounds and a limit on two of them: the runs in a triangle with the parts at its corners, the bounds as thin dark lines and the limit in coral (both named in the line under the title), and settings that nearly coincide in one circle.", ...
            "app", @() [], @(~, position) mixtureState(position))
        appGallery.entry("experiment-split-plot", ...
            "A hard-to-change factor and two blocks: the page Plan with the rows for groups and blocks and their assumed ratios, a line that says what a ratio is (every row visible without scrolling), and the run sheet with the columns Block and Group.", ...
            "app", @() [], @(~, position) splitPlotState(position))
        appGallery.entry("experiment-draft", ...
            "Factors that do not go together yet (upper limits of two mixture parts add up to 0.9): the reason in coral between the plots, No plan yet in every plot, and Use plan disabled.", ...
            "app", @() [], @(~, position) draftState(position))
        appGallery.entry("experiment-results", ...
            "The page Results with two responses, some runs measured: the run sheet over the full width in place of the power plot, the values in its last columns, the count of results and the first run without a result to type in.", ...
            "app", @() [], @(~, position) resultsState(position))
        appGallery.entry("experiment-rounds", ...
            "A plan that began with eight runs made without a plan and got a round of three: the page Plan says that no family planned these runs, the family menu reads Given runs, the design settings and Search are grey, Use suggestion is not, and the run sheet has a column Round.", ...
            "app", @() [], @(~, position) roundsState(position))
        ];
end

function app = openExperiment(position, varargin)
    app = patworks.app.Experiment(varargin{:}, Position=position, Visible="off");
end

function app = roundsState(position)
    factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], ...
        Bounds=[40 80; 5 8; 10 60], Units=["degC" "" "min"]);
    runs = table([42; 48; 55; 61; 66; 70; 75; 79], [5.2; 7.7; 6.1; 5.5; 7.2; 6.6; 7.9; 5.9], ...
        [12; 50; 33; 58; 20; 41; 28; 15], VariableNames=factors.Names);
    plan = patworks.doe.addRuns(factors, runs, Randomize=false);
    plan = patworks.doe.addRuns(plan, table([55; 60; 65], [6; 6.5; 7], [30; 35; 40], VariableNames=factors.Names));
    app = openExperiment(position, plan);
    showPage(app, "plan");
end

function app = heldState(position)
    app = openExperiment(position);
    holdPlan(app);
    setDesign(app, NumRuns=24);
    showPage(app, "plan");
end

function app = screeningState(position)
    names = ["Temperature" "pH" "Time" "Stirring" "Catalyst" "Water" "Pressure" "Feed"];
    factors = patworks.doe.FactorSchema(names, ...
        Bounds=[40 80; 5 8; 10 60; 100 400; 1 3; 0 5; 1 2; 2 8], ...
        Units=["degC" "" "min" "rpm" "g" "%" "bar" "mL/min"]);
    app = openExperiment(position, factors, Goal="optimize");
    showPage(app, "plan");
end

function app = mixtureState(position)
    factors = patworks.doe.FactorSchema(["Water" "Ethanol" "Glycerol"], ...
        Types=["mixture" "mixture" "mixture"], Bounds=[0.2 0.8; 0.1 0.6; 0 0.5]);
    app = openExperiment(position, factors, Constraint="Ethanol + Glycerol <= 0.7");
end

function app = splitPlotState(position)
    app = openExperiment(position, HardToChange="Temperature");
    setDesign(app, NumBlocks=2, BlockEffects="random");
    setAssumed(app, WholePlotVarianceRatio=2);
    showPage(app, "plan");
end

function app = draftState(position)
    app = openExperiment(position);
    setFactor(app, "Temperature", Name="Water", Type="mixture", Bounds=[0.1 0.4], Unit="");
    setFactor(app, "pH", Name="Ethanol", Type="mixture", Bounds=[0.2 0.5]);
end

function app = resultsState(position)
    app = openExperiment(position);
    setResponses(app, ["Yield" "Impurity"], ["%" "mg/L"]);
    sheet = result(app).RunSheet;
    for k = 1:6
        setResult(app, sheet.RunID(k), "Yield", 74 + round(3 * sin(2 * k), 1));
        setResult(app, sheet.RunID(k), "Impurity", 1.2 + round(0.4 * cos(k), 2));
    end
    showPage(app, "results");
end

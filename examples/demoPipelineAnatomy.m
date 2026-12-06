function result = demoPipelineAnatomy(options)
    %demoPipelineAnatomy - Read a fitted pipeline and the search that chose it
    %   RESULT = demoPipelineAnatomy fits a Savitzky-Golay, SNV, range,
    %   centring and PLS pipeline to synthetic NIR spectra and shows what
    %   each step does (summary table and pipeline diagram with thumbnails),
    %   screens two preprocessing stages with screenPLS and draws the search
    %   path, and draws a nested-pipeline search result, whose recipe appears
    %   under a bracket.
    %
    %   RESULT = demoPipelineAnatomy(Visible="off") hides figures.
    %
    %   RESULT has Figures, Metrics and Summary (the step table of step 1).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.Pipeline/summary, patworks.plot.pipeline,
    %       patworks.plot.searchPath, patworks.modelSelection.screenPLS
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    data = analyteSpectra();
    splits = patworks.modelSelection.makeSplits(data.NumSamples, Method="venetian", NumFolds=5);

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Take a fitted pipeline apart", ...
        "Five steps: a first-derivative Savitzky-Golay filter, SNV, a 1100 to 1450 nm window, mean centring and PLS. The table lists what each step learned and how many variables it passes on; the diagram draws the same steps with the spectra after each one, coloured by the analyte.");
    % @demo 1
    template = patworks.Pipeline({ ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
        patworks.preprocessing.SNV(), ...
        patworks.preprocessing.RangeSelector(Start=1100, End=1450), ...
        patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=3)});
    model = fit(template, data);
    steps = summary(model);
    anatomy = patworks.plot.pipeline(model, data, ColorBy="response", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,steps(:, ["Step","Name","WidthIn","WidthOut","Learned"]));
    demoSupport.observe(options.PauseBetweenSteps,anatomy.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Screen two stages and trace the choice", ...
        "screenPLS crosses three derivative options with three scatter corrections and 1 to 5 latent variables (45 models). In the search path each node is coloured by the best RMSECV reached with that option; the thick line is the top-ranked model and the faint lines the runners-up.");
    % @demo 2
    stages = { ...
        {[], patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
            patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=2)}, ...
        {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()}};
    screen = patworks.modelSelection.screenPLS(stages, 1:5, data.X, data.Y, Splits=splits, ...
        Metadata=data.metadata(), NJobs=1);
    searchPlot = patworks.plot.searchPath(screen, Units="% w/w", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,searchPlot.Figure);
    demoSupport.observe(options.PauseBetweenSteps,searchPlot.Data(searchPlot.Data.OnChosenPath, ["StageName","Option","BestScore"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Draw a nested recipe", ...
        "A component-path search whose recipes are pipelines returns Pipeline({recipe, PLS}). The diagram draws the recipe's steps inline under a faint bracket named after it, so the model reads the same as a flat pipeline.");
    % @demo 3
    recipes = struct('Name', {"SNV + MC", "SG d1 + SNV + MC"});
    nested = patworks.modelSelection.plsPathSearch(@recipeSteps, recipes, 1:5, data.X, data.Y, ...
        Splits=splits, Metadata=data.metadata(), NJobs=1);
    bracket = patworks.plot.pipeline(nested.BestEstimator, data, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,bracket.Figure);
    demoSupport.observe(options.PauseBetweenSteps,bracket.Data(:, ["Stage","Name","Group","WidthOut"]));

    metrics = struct('Samples',data.NumSamples,'Variables',data.NumVariables, ...
        'PipelineSteps',height(steps),'VariablesAfterRange',steps.WidthOut(3), ...
        'RMSEC',anatomy.Info.Metrics.RMSEC,'ScreenedModels',screen.NumModels, ...
        'ScreenBestRMSECV',searchPlot.Info.ChosenScore,'ScreenBestLVs',screen.Models.NumComponents(screen.Models.ModelID==screen.BestModelID), ...
        'NestedRecipe',recipes(nested.BestPreprocessingIndex).Name, ...
        'NestedLVs',nested.BestNumComponents,'NestedRMSECV',nested.BestScore, ...
        'NestedGroups',bracket.Info.NumGroups);
    figures = [anatomy.Figure searchPlot.Figure bracket.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Synthetic spectra with one analyte band under scatter and baseline. Read a model as a table, as a diagram and as the path that chose it.');
    result.Summary = steps;
    result.Model = model;
    result.Screen = screen;
    result.Nested = nested;
end

function steps = recipeSteps(recipe)
    % Preprocessing of one candidate recipe, by name.
    if recipe.Name == "SNV + MC"
        steps = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
    else
        steps = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
            patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
    end
end

function data = analyteSpectra()
    % 60 synthetic NIR spectra: an analyte band at 1210 nm and an
    % interferent at 1400 nm under multiplicative scatter, offset and a
    % sloping baseline. The analyte is given in % w/w.
    stream = RandStream('mt19937ar', 'Seed', 2401);
    wavelength = 1000:4:1600;
    band = @(centre, width) exp(-((wavelength - centre) / width).^2);
    n = 60;
    analyte = 2 + 8 * rand(stream, n, 1);
    interferent = rand(stream, n, 1);
    gain = 0.85 + 0.3 * rand(stream, n, 1);
    offset = 0.1 * randn(stream, n, 1);
    slope = 0.05 * randn(stream, n, 1);
    chemistry = 0.6 + 0.04 * analyte * band(1210, 30) + 0.3 * interferent * band(1400, 60) ...
        + 0.4 * band(1500, 120);
    baseline = slope * ((wavelength - 1000) / 600);
    X = gain .* chemistry + offset + baseline + 0.002 * randn(stream, n, numel(wavelength));
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=analyte, ResponseNames="Analyte", ResponseUnits="% w/w", Name="synthetic tablets");
end

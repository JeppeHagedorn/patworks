function result = demoWavelengthSelection(options)
    %demoWavelengthSelection - Compare wavelength selection on public beer spectra
    %   RESULT = demoWavelengthSelection compares all channels, VIP, SR
    %   and successive projections on identical calibration splits. The
    %   component plot displays pooled held-out RMSE in degrees Plato.
    %   The supplied 20-sample external test is used after model selection.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoFoldSelection, demoSelectionStability, demoBeerTuning
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare wavelength selection on public beer spectra", ...
        "Inspect the complete beer spectra. Predict how much external error might change when three selectors are each limited to twelve channels.");
    % @demo 1
    beer = patworks.datasets.loadStudy("beer");
    metadata = struct('XAxis',beer.XAxis,'XAxisUnits',"nm");
    labels = ["Full spectrum","VIP (12 channels)","SR (12 channels)","Projections (12 channels)"];
    candidates = struct('Method',num2cell(["all","vip","sr","projections"]));
    splits = patworks.modelSelection.makeSplits(size(beer.X,1),Method="random",NumFolds=5,Seed=37);
    % @end
    % Fix this tolerance in response units before inspecting external data.
    % @demo 1
    inputFigure = demoSupport.plotInput(beer.XAxis,beer.X(1:4,:), ...
        "Full spectrum before comparing twelve-channel panels","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare the calibration component paths", ...
        "Keep the wavelength selector inside the fit for each training fold.");
    % @demo 2
    search = patworks.modelSelection.plsPathSearch(@makePrefix,candidates,1:6,beer.X,beer.y, ...
        Splits=splits,Metadata=metadata,ModelOptions=struct('Scale',false), ...
        Scoring="rmse",Aggregation="pooled",ScoreTolerance=0.05);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(search.BestNumComponents,search.OptimalNumComponents, ...
            VariableNames=["ChosenWithinTolerance","NumericalOptimum"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the component and wavelength choices", ...
        "Read the tolerance rule and the selected recipe before interpreting its external error.");
    % @demo 3
    fig = patworks.plotting.plotPLSComponentSelection(search,Names=labels, ...
        ScoreLabel="Pooled calibration RMSECV (degrees Plato)",Visible=options.Visible);
    chosen = search.BestEstimator;
    yhat = chosen.predict(beer.XTest,Metadata=metadata);
    fittedPrefix = chosen.Steps{1};
    [~,selected,trace] = fittedPrefix.transformThrough(beer.XTest,numel(fittedPrefix.Steps),Metadata=metadata);
    % @end
    metrics = struct('CalibrationSamples',size(beer.X,1),'TestSamples',size(beer.XTest,1), ...
        'SelectedMethod',labels(search.Results.PreprocessingCandidate(search.BestIndex)), ...
        'SelectedComponents',search.BestNumComponents,'OptimalComponents',search.OptimalNumComponents, ...
        'SelectedChannels',numel(selected.XAxis),'SelectionRMSECV',search.BestScore, ...
        'OptimalRMSECV',search.OptimalScore,'ScoreTolerance',search.ScoreTolerance, ...
        'ExternalRMSEP',patworks.metrics.rmse(beer.yTest,yhat));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Selection used 40 calibration samples. The external RMSEP uses the 20 original test samples.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Search = search;
    result.SelectedWavelengths = selected.XAxis;
    result.PrefixTrace = trace;
    result.Citation = beer.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function prefix = makePrefix(candidate)
    steps = {patworks.preprocessing.SavGol(Window=9,PolyOrder=2)};
    switch candidate.Method
        case "projections"
            steps{end+1} = patworks.featureSelection.SPASelector(NumVariables=12);
        case {"vip","sr"}
            steps{end+1} = patworks.featureSelection.FoldPLSSelector(Method=candidate.Method,TopK=12);
    end
    prefix = patworks.Pipeline(steps);
end

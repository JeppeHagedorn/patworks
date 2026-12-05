function result = demoFoldSelection(options)
    %demoFoldSelection - Tune training-fold VIP and SR selection for PLS
    %   RESULT = demoFoldSelection compares full-spectrum, VIP and SR
    %   pipelines. Supporting PLS models, variable masks and prediction
    %   models are refitted separately within every calibration split.
    %   The winning pipeline is evaluated on an untouched holdout.
    %
    %   RESULT = demoFoldSelection(Visible="off",Dataset="synthetic")
    %   hides figures and uses deterministic grouped synthetic spectra.
    %   Dataset="auto" uses the credited bundled public beer study and
    %   preserves its supplied calibration/test split. Dataset="beer"
    %   explicitly selects that same portable numeric study.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPipelineTuning, patworks.featureSelection.FoldPLSSelector
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.Dataset {mustBeTextScalar, ...
            mustBeMember(options.Dataset,["auto","beer","synthetic"])} = "auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Tune training-fold VIP and SR selection for PLS", ...
        "Inspect the unsliced calibration spectra. At what point in cross-validation should VIP or selectivity ratio learn which wavelengths to keep?");
    % @demo 1
    data = demonstrationData(options.Dataset);
    methods = ["none","vip","sr"];
    % @end
    candidates = struct('Method',{},'Threshold',{},'Components',{});
    for method=methods
        thresholds = [.5 1];
        if method=="none", thresholds=0; end
        for threshold=thresholds
            for count=[2 4]
                candidates(end+1) = struct('Method',method, ...
                    'Threshold',threshold,'Components',count); %#ok<AGROW>
            end
        end
    end
    % @demo 1
    inputFigure = demoSupport.plotInput(data.XAxis,data.X(1:4,:), ...
        "Full calibration spectra before fold-wise variable selection","Spectral coordinate","Spectral intensity",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit each complete recipe inside a fold", ...
        "The supporting PLS fit and the wavelength mask belong to the search.");
    % @demo 2
    search = patworks.modelSelection.gridSearch(@candidatePipeline, ...
        candidates,data.X,data.y,Splits=data.Splits,Scoring='rmse', ...
        Metadata=struct('XAxis',data.XAxis));
    % @end
    %% The holdout first enters the computation after candidate ranking
    demoSupport.observe(options.PauseBetweenSteps,struct2table(search.BestParameters));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect selection and independent predictions", ...
        "Read the candidate errors, retained channels, and predictions from the selected pipeline on the holdout.");
    % @demo 3
    prediction = search.BestEstimator.predict(data.XTest, ...
        Metadata=struct('XAxis',data.XAxis));
    mask = true(1,size(data.X,2));
    if search.BestParameters.Method~="none"
        mask = search.BestEstimator.Steps{3}.getSupport();
    end
    % @end
    figure = demoSupport.newFigure('Training-fold variable selection', ...
        Visible=options.Visible);
    layout = tiledlayout(figure,1,3,'TileSpacing','compact');
    ax = nexttile(layout);
    bar(ax,search.Results.Candidate,search.Results.MeanScore);
    xlabel(ax,'Candidate'); ylabel(ax,'Mean fold RMSE');
    title(ax,sprintf('Selected %s',search.BestParameters.Method));
    ax = nexttile(layout);
    plot(ax,data.XAxis,mean(data.X,1),'Color',[.65 .65 .65]);
    hold(ax,'on');
    scatter(ax,data.XAxis(mask),mean(data.X(:,mask),1),10,'filled');
    xlabel(ax,'Spectral axis'); ylabel(ax,'Mean calibration spectrum');
    title(ax,sprintf('%d of %d variables',nnz(mask),numel(mask)));
    ax = nexttile(layout);
    display = patworks.plotting.PredictedVsActualPlot(data.yTest,prediction);
    display.render(ax,Title=sprintf('Holdout RMSE %.3g', ...
        patworks.metrics.rmse(data.yTest,prediction)));
    metrics = struct('Dataset',data.Name,'CalibrationSamples',size(data.X,1), ...
        'TestSamples',size(data.XTest,1),'Variables',size(data.X,2), ...
        'CandidateCount',numel(candidates),'BestParameters',search.BestParameters, ...
        'CVRMSE',search.BestScore, ...
        'TestRMSE',patworks.metrics.rmse(data.yTest,prediction), ...
        'SelectedVariables',nnz(mask));
    result = demoSupport.result(mfilename,figure,metrics, ...
        'Supporting PLS, selection and prediction PLS are refitted inside each training fold. The holdout is evaluated once after selection; full-spectrum candidates provide a comparison.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Search = search;
    result.SupportMask = mask;
    result.TestPredictions = prediction;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function pipeline = candidatePipeline(parameters)
    steps = {patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11,PolyOrder=2)};
    if parameters.Method~="none"
        steps{end+1} = patworks.featureSelection.FoldPLSSelector( ...
            Method=parameters.Method,Threshold=parameters.Threshold, ...
            ModelFactory=@() patworks.regression.PLS( ...
                NumComponents=3,Scale=false));
    end
    steps{end+1} = patworks.regression.PLS( ...
        NumComponents=parameters.Components,Scale=false);
    pipeline = patworks.Pipeline(steps);
end

function data = demonstrationData(choice)
    if choice~="synthetic"
        data=patworks.datasets.loadStudy("beer");
        data.Splits=patworks.modelSelection.makeSplits(size(data.X,1), ...
            Method='kfold',NumFolds=4,Seed=2300);
        return
    end
    synthetic = demoSupport.makeSpectra();
    data = struct('Name',"Synthetic grouped spectra", ...
        'X',synthetic.Cal.Observed,'y',synthetic.Cal.y, ...
        'XTest',synthetic.Test.Observed,'yTest',synthetic.Test.y, ...
        'XAxis',synthetic.Axis);
    data.Splits = patworks.modelSelection.makeSplits(size(data.X,1), ...
        Method='group',Groups=synthetic.Cal.Groups,NumFolds=3,Seed=2300);
end

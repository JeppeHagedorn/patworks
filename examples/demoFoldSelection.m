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
    %   See also demoPipelineTuning, patworks.featureSelection.FoldPLSSelector,
    %       patworks.plot.regions
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.Dataset {mustBeTextScalar, ...
            mustBeMember(options.Dataset,["auto","beer","synthetic"])} = "auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Tune training-fold VIP and SR selection for PLS", ...
        "Inspect the unsliced calibration spectra. At what point in cross-validation should VIP or selectivity ratio learn which wavelengths to keep?");
    % @demo 1
    [cal,test,splits] = demonstrationData(options.Dataset);
    selectors = ["none","vip","sr"];
    % @end
    candidates = struct('Method',{},'Threshold',{},'Components',{});
    for method=selectors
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
    overview = patworks.plot.spectra(cal, ColorBy=cal.ResponseNames(1), YLabel="Spectral intensity", ...
        Title="Full calibration spectra before fold-wise variable selection", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,overview.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit each complete recipe inside a fold", ...
        "The supporting PLS fit and the wavelength mask belong to the search.");
    % @demo 2
    search = patworks.modelSelection.gridSearch(@candidatePipeline, ...
        candidates,cal.X,cal.Y,Splits=splits,Scoring='rmse', ...
        Metadata=struct('XAxis',cal.Axis));
    % @end
    %% The holdout first enters the computation after candidate ranking
    demoSupport.observe(options.PauseBetweenSteps,struct2table(search.BestParameters));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect selection and independent predictions", ...
        "Read the candidate errors, retained channels, and predictions from the selected pipeline on the holdout.");
    % @demo 3
    ranking = plotCandidates(search,candidates,options.Visible);
    prediction = search.BestEstimator.predict(test.X, ...
        Metadata=struct('XAxis',test.Axis));
    mask = true(1,cal.NumVariables);
    if search.BestParameters.Method~="none"
        mask = search.BestEstimator.Steps{3}.getSupport();
    end
    kept = patworks.plot.regions(mask, cal, YLabel="Spectral intensity", Visible=options.Visible);
    comparison = patworks.plot.predicted(search.BestEstimator, cal, test, Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,comparison.Figure);
    metrics = struct('Dataset',cal.Name,'CalibrationSamples',cal.NumSamples, ...
        'TestSamples',test.NumSamples,'Variables',cal.NumVariables, ...
        'CandidateCount',numel(candidates),'BestParameters',search.BestParameters, ...
        'CVRMSE',search.BestScore, ...
        'TestRMSE',patworks.metrics.rmse(test.Y,prediction), ...
        'SelectedVariables',nnz(mask));
    figures = [overview.Figure ranking kept.Figure comparison.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Supporting PLS, selection and prediction PLS are refitted inside each training fold. The holdout is evaluated once after selection; full-spectrum candidates provide a comparison.');
    result.Search = search;
    result.SupportMask = mask;
    result.TestPredictions = prediction;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function fig = plotCandidates(search,candidates,visible)
    % Mean fold RMSE of every candidate recipe; the selected one is circled.
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5],Visible=visible,Mode="bar");
    hold(ax,'on');
    tab = patworks.plotting.internal.colorMap('tab10');
    scores = search.Results.MeanScore;
    position = search.Results.Candidate;
    bar(ax,position,scores,'FaceColor',tab(1,:),'EdgeColor','none');
    best = find(position==search.BestIndex,1);
    plot(ax,position(best),scores(best),'o','MarkerSize',12, ...
        'MarkerEdgeColor',[.15 .15 .15],'LineWidth',1.6);
    labels = strings(1,numel(candidates));
    for k = 1:numel(candidates)
        selection = "Full spectrum";
        if candidates(k).Method~="none"
            selection = upper(candidates(k).Method)+" > "+candidates(k).Threshold;
        end
        labels(k) = selection+" · "+candidates(k).Components+" LV";
    end
    xticks(ax,1:numel(candidates)); xticklabels(ax,labels); ax.TickLabelInterpreter = 'none';
    patworks.plot.internal.finish(ax,"Candidate recipes", ...
        sprintf("Selected: %s · mean fold RMSE %.3g",labels(search.BestIndex),scores(best)), ...
        "Variable selection · PLS components","Mean fold RMSE (response units)");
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

function [cal,test,splits] = demonstrationData(choice)
    % Calibration and test SpectralData plus calibration splits.
    if choice~="synthetic"
        beer = patworks.datasets.load("beer");
        cal = beer.role("calibration");
        test = beer.role("test");
        splits = patworks.modelSelection.makeSplits(cal.NumSamples, ...
            Method='kfold',NumFolds=4,Seed=2300);
        return
    end
    synthetic = demoSupport.makeSpectra();
    cal = patworks.SpectralData(synthetic.Cal.Observed, Axis=synthetic.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", Y=synthetic.Cal.y, ...
        ResponseNames="Analyte", ResponseUnits="a.u.", ...
        Samples=table(repmat("calibration",numel(synthetic.Cal.y),1),'VariableNames',{'Role'}), ...
        Name="Synthetic grouped spectra");
    test = patworks.SpectralData(synthetic.Test.Observed, Axis=synthetic.Axis, ...
        AxisName="Wavelength", AxisUnits="nm", Y=synthetic.Test.y, ...
        ResponseNames="Analyte", ResponseUnits="a.u.", ...
        Samples=table(repmat("test",numel(synthetic.Test.y),1),'VariableNames',{'Role'}), ...
        Name="Synthetic grouped spectra");
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, ...
        Method='group',Groups=synthetic.Cal.Groups,NumFolds=3,Seed=2300);
end

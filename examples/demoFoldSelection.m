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
    %       patworks.plot.candidates, patworks.plot.regions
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
    ranking = patworks.plot.candidates(search,cal,Labels=selectionLabels(candidates), ...
        Title="Candidate recipes",Visible=options.Visible);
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
    figures = [overview.Figure ranking.Figure kept.Figure comparison.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Supporting PLS, selection and prediction PLS are refitted inside each training fold. The holdout is evaluated once after selection; full-spectrum candidates provide a comparison.');
    result.Search = search;
    result.SupportMask = mask;
    result.TestPredictions = prediction;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function labels = selectionLabels(candidates)
    % One legend label per selection recipe (each recipe has a 2- and a 4-component candidate).
    recipes = candidates(1:2:end);
    labels = strings(numel(recipes),1);
    for k = 1:numel(recipes)
        labels(k) = "Full spectrum";
        if recipes(k).Method~="none"
            labels(k) = upper(recipes(k).Method)+" > "+recipes(k).Threshold;
        end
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

function result=demoBeerTuning(options)
    %demoBeerTuning - Compare native component-path and independent PLS fits
    %   RESULT = demoBeerTuning tunes preprocessing and component count
    %   on the public beer study's 40 calibration rows. The supplied
    %   20-row test set remains outside both calibration searches.
    %   Figures show the calibration spectra, the candidate scores of both
    %   searches, the error curve of the chosen recipe, predicted against
    %   reference (degrees Plato) and the test residuals.
    %
    %   RESULT = demoBeerTuning(Visible="off",NJobs=1) hides figures and
    %   uses serial teaching settings. No external data source is needed.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPipelineTuning, patworks.datasets.load, patworks.plot.cvCurve
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare native component-path and independent PLS fits", ...
        "Inspect the beer calibration spectra and the nine candidate recipes. What should agree if component-path reuse fits the same candidates on identical folds?");
    % @demo 1
    beer=patworks.datasets.load("beer");
    cal=beer.role("calibration");
    test=beer.role("test");
    splits=patworks.modelSelection.makeSplits(cal.NumSamples,Method='kfold',NumFolds=4,Seed=2300);
    schemes=["none","snv_savgol","emsc_savgol"];counts=[2 4 6];
    % @end
    candidates=repmat(struct('Preprocessing',"none",'NumComponents',2),1,9);index=0;
    for scheme=schemes
        for count=counts
            index=index+1;candidates(index)=struct('Preprocessing',scheme,'NumComponents',count);
        end
    end
    preprocessingCandidates=struct('Preprocessing',num2cell(schemes));
    % @demo 1
    overview=patworks.plot.spectra(cal,ColorBy=cal.ResponseNames(1), ...
        Title="Calibration beer spectra before comparing recipes",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,overview.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Run the two searches on identical folds", ...
        "The component path reuses fitted preprocessing only within a training fold.");
    % @demo 2
    pathSearch=patworks.modelSelection.plsPathSearch(@buildPreprocessing, ...
        preprocessingCandidates,counts,cal.X,cal.Y,Splits=splits,Scoring='rmse', ...
        ModelOptions=struct('Scale',false),NJobs=options.NJobs);
    gridSearch=patworks.modelSelection.gridSearch(@buildModel,candidates,cal.X,cal.Y, ...
        Splits=splits,Scoring='rmse',Refit=true,NJobs=options.NJobs);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(pathSearch.BestScore,gridSearch.BestScore, ...
            VariableNames=["PathMeanFoldRMSE","GridMeanFoldRMSE"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare candidate scores from the two searches", ...
        "Compare candidate scores and selected recipes on the same calibration folds, then the error curve of the chosen recipe.");
    % @demo 3
    parity=plotParity(pathSearch,gridSearch,candidates,options.Visible);
    curve=patworks.plot.cvCurve(pathSearch,cal,Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,parity);
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Read the performance of the selected beer model", ...
        "Compare in-sample, pooled out-of-fold, and held-out errors on their own references.");
    % @demo 4
    chosen=pathSearch.BestEstimator;
    pathPrediction=chosen.predict(test);
    gridPrediction=gridSearch.BestEstimator.predict(test.X);
    calPrediction=chosen.predict(cal);
    statistics=demoSupport.calibrationPerformance(cal.Y,calPrediction, ...
        pathSearch.BestCV.OutOfFoldPredictions,test.Y,pathPrediction, ...
        Units="degrees Plato",CreateFigure=false);
    performance=patworks.plot.predicted(chosen,cal,test,Visible=options.Visible);
    errorPlot=patworks.plot.residuals(chosen,test,Versus="reference",Limits=true,Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,performance.Figure);
    scores=statistics.Summary;
    metrics=struct('CalibrationSamples',cal.NumSamples,'TestSamples',test.NumSamples, ...
        'Variables',cal.NumVariables,'CandidateCount',numel(candidates), ...
        'PathPLSFitCalls',pathSearch.Work.PLSFitCalls, ...
        'PathCVRMSE',pathSearch.BestScore,'GridCVRMSE',gridSearch.BestScore, ...
        'ScoreMaxAbsDifference',max(abs(pathSearch.Results.MeanScore-gridSearch.Results.MeanScore)), ...
        'PathCalibrationRMSE',scores.RMSE(1),'PathPooledCVRMSE',scores.RMSE(2), ...
        'PathTestRMSE',scores.RMSE(3),'PathTestBias',scores.Bias(3),'PathTestR2',scores.R2(3), ...
        'GridTestRMSE',patworks.metrics.rmse(test.Y,gridPrediction), ...
        'PredictionMaxAbsDifference',max(abs(pathPrediction-gridPrediction)), ...
        'NativeEngine',true);
    figures=[overview.Figure parity curve.Figure performance.Figure errorPlot.Figure];
    result=demoSupport.result(mfilename,figures,metrics, ...
        'The credited public beer study retains its original 40/20 split. Native component paths share preprocessing only within calibration folds. Independent fits provide a numerical comparison; neither search sees the supplied holdout.');
    result.PathSearch=pathSearch;result.GridSearch=gridSearch;
    result.RegressionStatistics=statistics;
    result.Citation=beer.Provenance.Citation;result.SourceURL=beer.Provenance.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(scores);
        disp(result.Metrics);
    end
end

function fig=plotParity(pathSearch,gridSearch,candidates,visible)
    % Mean fold RMSE of every candidate from both searches; the markers should coincide.
    [fig,ax]=patworks.plotting.setupFigure(FigSize=[8.6 5],Visible=visible);
    hold(ax,'on');
    tab=patworks.plotting.internal.colorMap('tab10');
    position=1:numel(candidates);
    shared=plot(ax,position,pathSearch.Results.MeanScore,'o-','Color',tab(1,:), ...
        'MarkerFaceColor',tab(1,:),'DisplayName','Shared component path');
    independent=plot(ax,position,gridSearch.Results.MeanScore,'x--','Color',tab(2,:), ...
        'MarkerSize',10,'DisplayName','Independent fits');
    labels=strings(1,numel(candidates));
    for k=position
        labels(k)=replace(candidates(k).Preprocessing,"_"," + ")+" · "+candidates(k).NumComponents+" LV";
    end
    xticks(ax,position);xticklabels(ax,labels);ax.TickLabelInterpreter='none';
    xlim(ax,[.5 numel(candidates)+.5]);
    patworks.plotting.internal.enableInteractiveLegend(ax,[shared independent], ...
        {'Shared component path','Independent fits'},'Location','best');
    patworks.plot.internal.finish(ax,"Candidate scores from both searches", ...
        sprintf("Same 4 folds · largest difference %.2g %% Plato", ...
        max(abs(pathSearch.Results.MeanScore-gridSearch.Results.MeanScore))), ...
        "Preprocessing · PLS components","Mean fold RMSE (% Plato)");
end

function model=buildModel(parameters)
    prefix=buildPreprocessing(parameters);
    model=patworks.regression.PLS(NumComponents=parameters.NumComponents,Scale=false);
    if ~isempty(prefix),model=patworks.Pipeline({prefix,model});end
end
function prefix=buildPreprocessing(parameters)
    steps={};
    if parameters.Preprocessing=="snv_savgol"
        steps{end+1}=patworks.preprocessing.SNV();
    elseif parameters.Preprocessing=="emsc_savgol"
        steps{end+1}=patworks.preprocessing.EMSC(Order=2);
    end
    if parameters.Preprocessing~="none"
        steps{end+1}=patworks.preprocessing.SavGol(Window=11,PolyOrder=2);
    end
    prefix=[];if ~isempty(steps),prefix=patworks.Pipeline(steps);end
end

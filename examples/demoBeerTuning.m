function result=demoBeerTuning(options)
    %demoBeerTuning - Compare native component-path and independent PLS fits
    %   RESULT = demoBeerTuning tunes preprocessing and component count
    %   on the public beer study's 40 calibration rows. The supplied
    %   20-row test set remains outside both calibration searches.
    %   The performance figure gives calibration, pooled CV and test
    %   errors in degrees Plato, with predicted-reference and residual plots.
    %
    %   RESULT = demoBeerTuning(Visible="off",NJobs=1) hides figures and
    %   uses serial teaching settings. No external data source is needed.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPipelineTuning, patworks.datasets.loadStudy
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare native component-path and independent PLS fits", ...
        "Inspect the beer calibration spectra and the nine candidate recipes. What should agree if component-path reuse fits the same candidates on identical folds?");
    % @demo 1
    data=patworks.datasets.loadStudy("beer");
    splits=patworks.modelSelection.makeSplits(size(data.X,1),Method='kfold',NumFolds=4,Seed=2300);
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
    inputFigure = demoSupport.plotInput(data.XAxis,data.X(1:4,:), ...
        "Calibration beer spectra before comparing recipes","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Run the two searches on identical folds", ...
        "The component path reuses fitted preprocessing only within a training fold.");
    % @demo 2
    pathSearch=patworks.modelSelection.plsPathSearch(@buildPreprocessing, ...
        preprocessingCandidates,counts,data.X,data.y,Splits=splits,Scoring='rmse', ...
        ModelOptions=struct('Scale',false),NJobs=options.NJobs);
    gridSearch=patworks.modelSelection.gridSearch(@buildModel,candidates,data.X,data.y, ...
        Splits=splits,Scoring='rmse',Refit=true,NJobs=options.NJobs);
    % @end
    palette=patworks.plotting.internal.colorMap('tab10');
    continuous=patworks.plotting.internal.colorMap('viridis');
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(pathSearch.BestScore,gridSearch.BestScore, ...
            VariableNames=["PathMeanFoldRMSE","GridMeanFoldRMSE"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare candidate scores from the two searches", ...
        "Compare candidate scores and selected recipes on the same calibration folds.");
    fig=demoSupport.newFigure('Public beer: native component paths and independent fits',Visible=options.Visible);
    set(fig,'Units','pixels','Position',[60 60 1400 530],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);colororder(ax,continuous(round(linspace(1,size(continuous,1),5)),:));
    plot(ax,data.XAxis,data.X(1:8:end,:).');
    xlabel(ax,'Wavelength (nm)');ylabel(ax,'Absorbance');
    title(ax,'Public calibration spectra: Nørgaard and coauthors');grid(ax,'on');
    % @demo 3
    ax=nexttile(layout);plot(ax,1:9,pathSearch.Results.MeanScore,'o-','Color',palette(1,:));hold(ax,'on');
    plot(ax,1:9,gridSearch.Results.MeanScore,'x--','Color',palette(2,:));
    % @end
    xlabel(ax,'Identical preprocessing/component candidate');ylabel(ax,'Mean fold RMSE (% Plato)');
    title(ax,'Same folds and native PLS criterion');
    legend(ax,{'Shared component path','Independent fits'},'Location','best');grid(ax,'on');

    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Read the performance of the selected beer model", ...
        "Compare in-sample, pooled out-of-fold, and held-out errors on their own references.");
    % @demo 4
    pathPrediction=pathSearch.BestEstimator.predict(data.XTest);
    gridPrediction=gridSearch.BestEstimator.predict(data.XTest);
    calPrediction=pathSearch.BestEstimator.predict(data.X);
    [statistics,performance]=demoSupport.calibrationPerformance(data.y,calPrediction, ...
        pathSearch.BestCV.OutOfFoldPredictions,data.yTest,pathPrediction, ...
        Units="degrees Plato",Visible=options.Visible);
    % @end
    scores=statistics.Summary;
    metrics=struct('CalibrationSamples',size(data.X,1),'TestSamples',size(data.XTest,1), ...
        'Variables',size(data.X,2),'CandidateCount',numel(candidates), ...
        'PathPLSFitCalls',pathSearch.Work.PLSFitCalls, ...
        'PathCVRMSE',pathSearch.BestScore,'GridCVRMSE',gridSearch.BestScore, ...
        'ScoreMaxAbsDifference',max(abs(pathSearch.Results.MeanScore-gridSearch.Results.MeanScore)), ...
        'PathCalibrationRMSE',scores.RMSE(1),'PathPooledCVRMSE',scores.RMSE(2), ...
        'PathTestRMSE',scores.RMSE(3),'PathTestBias',scores.Bias(3),'PathTestR2',scores.R2(3), ...
        'GridTestRMSE',patworks.metrics.rmse(data.yTest,gridPrediction), ...
        'PredictionMaxAbsDifference',max(abs(pathPrediction-gridPrediction)), ...
        'NativeEngine',true);
    result=demoSupport.result(mfilename,[fig performance],metrics, ...
        'The credited public beer study retains its original 40/20 split. Native component paths share preprocessing only within calibration folds. Independent fits provide a numerical comparison; neither search sees the supplied holdout.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.PathSearch=pathSearch;result.GridSearch=gridSearch;
    result.RegressionStatistics=statistics;
    result.Citation=data.Citation;result.SourceURL=data.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(scores);
        disp(result.Metrics);
    end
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

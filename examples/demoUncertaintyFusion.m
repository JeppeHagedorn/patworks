function result = demoUncertaintyFusion(options)
    %demoUncertaintyFusion - Combine models and independently calibrate bounds
    %   RESULT = demoUncertaintyFusion demonstrates train-only OOF member
    %   weighting, separate split-conformal calibration and complete-search
    %   response permutation using generated regression observations.
    %
    %   RESULT = demoUncertaintyFusion(Visible="off",NumPermutations=B)
    %   hides figures and changes the default 19 illustrative null draws.
    %   The default p-value resolution is only 1/20.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.PredictionEnsemble,
    %       patworks.regression.SplitConformalRegressor,
    %       patworks.modelSelection.permutationTest
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.NumPermutations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 19
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Combine models and independently calibrate bounds", ...
        "Keep training, out-of-fold combination, interval calibration, and test evidence separate.");
    % @demo 1
    stream = RandStream('mt19937ar','Seed',511);
    X = randn(stream,80,12);
    y = X(:,1)+.8*X(:,2)-.3*X(:,3)+.2*randn(stream,80,1);
    Xtest = randn(stream,100,12);
    ytest = Xtest(:,1)+.8*Xtest(:,2)-.3*Xtest(:,3)+.2*randn(stream,100,1);
    test = patworks.SpectralData(Xtest,Y=ytest,AxisName="Channel",ResponseNames="Response", ...
        Name="generated independent test");
    members = {patworks.regression.PLS(NumComponents=1,Scale=false), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)};
    ensemble = patworks.regression.PredictionEnsemble(members,CVWeighting=true,Seed=42);
    wrapper = patworks.regression.SplitConformalRegressor(ensemble, ...
        Coverage=.9,CalibrationFraction=.25,Seed=2300);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(size(X,1),size(Xtest,1),VariableNames=["DevelopmentRows","IndependentTestRows"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the combined point predictor and calibrate intervals", ...
        "Preserve the role of each set when fitting weights or choosing an error bound.");
    % @demo 2
    fitted = wrapper.fit(X,y);
    permutation = patworks.modelSelection.permutationTest(@selectedError,X,y, ...
        Direction="minimize",NumPermutations=options.NumPermutations,Seed=17);
    % @end
    weights = fitted.FittedEstimator.MemberWeights;
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(["1 component";"3 components"],weights(:),VariableNames=["Member","OOFWeight"]));
    demoSupport.observe(options.PauseBetweenSteps,table(permutation.PValue,VariableNames="WorkflowPermutationP"));

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal predictions and calibrated interval coverage", ...
        "Read fusion weights and interval errors with their assigned data roles.");
    % @demo 3
    [lower,upper,prediction,intervalInfo] = fitted.predictInterval(Xtest);
    covered = ytest>=lower & ytest<=upper;
    predictionPlot = patworks.plot.predicted(fitted,test,Names="test",Visible=options.Visible);
    intervalPlot = patworks.plot.intervals(fitted,test,Visible=options.Visible);
    % @end
    nullFigure = permutationFigure(permutation,options.Visible);

    metrics = struct('ProperTrainingRows',fitted.NumTrainingRows, ...
        'CalibrationRows',fitted.NumCalibrationRows,'TestRows',numel(ytest), ...
        'NominalCoverage',intervalInfo.Coverage,'ObservedTestCoverage',mean(covered), ...
        'TestRMSE',patworks.metrics.rmse(ytest,prediction), ...
        'MemberWeights',weights, ...
        'PermutationCount',permutation.NumPermutations,'PermutationPValue',permutation.PValue);
    figures = [predictionPlot.Figure,intervalPlot.Figure,nullFigure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Member weights use OOF predictions from proper training only. The conformal calibration responses never train the point model. Test coverage is an observation on 100 generated rows, not a coverage proof. Nineteen default permutations are illustrative; each reruns interval/component selection and the p-value floor is 1/20.');
    result.Model = fitted;
    result.Permutation = permutation;
    result.IntervalInfo = intervalInfo;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function error = selectedError(X,y)
    splits = patworks.modelSelection.makeSplits(size(X,1),NumFolds=3,Seed=42);
    choice = patworks.modelSelection.intervalPLSSearch(X,y,Width=4, ...
        Components=1:3,Splits=splits,ModelOptions=struct('Scale',false),Refit=false);
    error = choice.BestScore;
end

function fig = permutationFigure(permutation,visible)
    % Null distribution of the complete-search CV RMSE with the observed value.
    % No patworks.plot function draws a permutation null, so this stays bespoke.
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible,Mode="bar");
    hold(ax,'on');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    numBins = max(3,ceil(sqrt(permutation.NumPermutations)));
    histogram(ax,permutation.NullStatistics,numBins,'FaceColor',tab10(1,:),'EdgeColor','white', ...
        'DisplayName','Permuted responses');
    xline(ax,permutation.ObservedStatistic,'-','Color',[0.2 0.2 0.2],'LineWidth',1.5, ...
        'DisplayName','Observed responses');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Response permutation test", ...
        sprintf("%d null draws  ·  p = %.3g",permutation.NumPermutations,permutation.PValue), ...
        "Complete-search CV RMSE","Null draws");
end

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
    demoSupport.observe(options.PauseBetweenSteps,table(permutation.PValue,VariableNames="WorkflowPermutationP"));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal predictions and calibrated interval coverage", ...
        "Read fusion weights and interval errors with their assigned data roles.");
    % @demo 3
    [lower,upper,prediction,intervalInfo] = fitted.predictInterval(Xtest);
    covered = ytest>=lower & ytest<=upper;
    [~,order] = sort(prediction);
    % @end
    fig = demoSupport.newFigure('Model fusion and independent calibration',Visible=options.Visible);
    fig.Position(4) = 7;
    palette = patworks.plotting.internal.colorMap('tab10');
    continuousMap = patworks.plotting.internal.colorMap('viridis');
    colormap(fig,continuousMap);
    layout = tiledlayout(fig,2,2,'TileSpacing','compact');
    ax = nexttile(layout);
    colororder(ax,palette);
    display = patworks.plotting.PredictedVsActualPlot(ytest,prediction, ...
        ColorBy=ytest,ColorMode="continuous",Colormap="viridis",ColorbarLabel="Observed response");
    display.render(ax,Title=sprintf('Independent test RMSE %.3g',patworks.metrics.rmse(ytest,prediction)));
    ax = nexttile(layout);
    colororder(ax,palette);
    x = (1:numel(order)).';
    fill(ax,[x;flipud(x)],[lower(order);flipud(upper(order))], ...
        continuousMap(195,:),'FaceAlpha',.25,'EdgeColor','none'); hold(ax,'on');
    plot(ax,x,prediction(order),'Color',palette(1,:));
    scatter(ax,x,ytest(order),12,palette(8,:),'filled');
    xlabel(ax,'Test samples ordered by point prediction'); ylabel(ax,'Response');
    title(ax,sprintf('90%% intervals: %d/%d test rows covered',nnz(covered),numel(covered)));
    ax = nexttile(layout);
    colororder(ax,palette);
    bar(ax,1:2,fitted.FittedEstimator.MemberWeights, ...
        'FaceColor','flat','CData',palette(1:2,:));
    xticks(ax,[1 2]); xticklabels(ax,{'1 component','3 components'});
    ylabel(ax,'OOF-calibrated member weight'); title(ax,'Proper-training data only');
    ax = nexttile(layout);
    colororder(ax,palette);
    histogram(ax,permutation.NullStatistics,max(3,ceil(sqrt(options.NumPermutations))), ...
        'FaceColor',palette(1,:)); hold(ax,'on');
    xline(ax,permutation.ObservedStatistic,'Color',palette(2,:),'LineWidth',1.5);
    xlabel(ax,'Complete-search CV RMSE'); ylabel(ax,'Null draws');
    title(ax,sprintf('Response permutation p = %.3g',permutation.PValue));
    metrics = struct('ProperTrainingRows',fitted.NumTrainingRows, ...
        'CalibrationRows',fitted.NumCalibrationRows,'TestRows',numel(ytest), ...
        'NominalCoverage',intervalInfo.Coverage,'ObservedTestCoverage',mean(covered), ...
        'TestRMSE',patworks.metrics.rmse(ytest,prediction), ...
        'MemberWeights',fitted.FittedEstimator.MemberWeights, ...
        'PermutationCount',permutation.NumPermutations,'PermutationPValue',permutation.PValue);
    result = demoSupport.result(mfilename,fig,metrics, ...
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

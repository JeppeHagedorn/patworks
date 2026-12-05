function result = demoMatlabModels(options)
    %demoMatlabModels - Compare optional MATLAB SVM and tree model backends
    %   RESULT = demoMatlabModels evaluates SVM and bagged-tree regression
    %   and classification pipelines on deterministic synthetic spectra.
    %   Native preprocessing and PCA are fitted within calibration folds.
    %   Separate holdouts are evaluated after fitting calibration models.
    %
    %   RESULT = demoMatlabModels(Visible="off",Dataset="beer") hides
    %   figures and uses the credited public beer holdout for regression.
    %   Classification remains a separate synthetic three-class problem.
    %   Missing optional products return an explicit skipped result.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.compose.MatlabEstimator, demoPipelineTuning
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.Dataset {mustBeTextScalar, ...
            mustBeMember(options.Dataset,["synthetic","beer"])} = "synthetic"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare optional MATLAB SVM and tree model backends", ...
        "Use identical generated tasks and partitions to compare optional MATLAB estimators.");
    % @demo 1
    [available,reason] = patworks.compose.MatlabEstimator.isAvailable();
    % @end
    if ~available
        result = skipped(reason);
        return
    end
    % @demo 1
    [regression,reason] = regressionData(options.Dataset);
    % @end
    if strlength(reason)>0
        result = skipped(reason);
        return
    end
    % @demo 1
    classification = classificationData();
    % @end
    methods = ["svm","ensemble"];
    regressionModels = cell(1,2);
    classificationModels = cell(1,2);
    regressionCV = zeros(1,2);
    regressionTest = zeros(1,2);
    classificationCV = zeros(1,2);
    classificationTest = zeros(1,2);
    predictions = cell(1,2);
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(size(regression.X,1),size(classification.X,1), ...
            VariableNames=["RegressionTrainingRows","ClassificationTrainingRows"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare the models on the holdouts", ...
        "Read grouped regression errors and class-aware accuracy separately for SVM and bagged trees.");
    for index=1:numel(methods)
        method = methods(index);
        % @demo 2
        model = modelPipeline("regression",method);
        cv = patworks.modelSelection.crossValidate(model, ...
            regression.X,regression.y,Splits=regression.Splits,Scoring='rmse');
        regressionCV(index) = cv.MeanScore;
        regressionModels{index} = model.fit(regression.X,regression.y);
        predictions{index} = regressionModels{index}.predict(regression.XTest);
        % @end
        regressionTest(index) = patworks.metrics.rmse( ...
            regression.yTest,predictions{index});
        % @demo 2
        model = modelPipeline("classification",method);
        cv = patworks.modelSelection.crossValidate(model, ...
            classification.X,classification.y, ...
            Splits=classification.Splits,Scoring='balancedAccuracy');
        classificationCV(index) = cv.MeanScore;
        classificationModels{index} = model.fit(classification.X,classification.y);
        predictedClass = classificationModels{index}.predict(classification.XTest);
        % @end
        classificationTest(index) = patworks.metrics.balancedAccuracy( ...
            classification.yTest,predictedClass);
    end
    figure = demoSupport.newFigure('MATLAB models in spectral pipelines', ...
        Visible=options.Visible);
    figure.Position(4) = 7;
    layout = tiledlayout(figure,2,2,'TileSpacing','compact');
    ax = nexttile(layout);
    bar(ax,[regressionCV(:),regressionTest(:)]);
    xticks(ax,1:2); xticklabels(ax,{'SVM','Bagged trees'});
    ylabel(ax,'Regression RMSE'); legend(ax,{'CV','Holdout'},'Location','best');
    title(ax,regression.Name);
    ax = nexttile(layout);
    plot(ax,regression.yTest,predictions{1},'o', ...
        regression.yTest,predictions{2},'s'); hold(ax,'on');
    limits = [min(regression.yTest),max(regression.yTest)];
    plot(ax,limits,limits,'k--');
    xlabel(ax,'Actual'); ylabel(ax,'Predicted');
    legend(ax,{'SVM','Bagged trees','Ideal'},'Location','best');
    title(ax,'Regression holdout predictions');
    ax = nexttile(layout);
    bar(ax,[classificationCV(:),classificationTest(:)]);
    xticks(ax,1:2); xticklabels(ax,{'SVM ECOC','Bagged trees'});
    ylim(ax,[0 1.05]); ylabel(ax,'Balanced accuracy');
    legend(ax,{'CV','Holdout'},'Location','best');
    title(ax,'Synthetic three-class spectra');
    ax = nexttile(layout);
    plot(ax,classification.XAxis,classification.X(1:12,:).');
    xlabel(ax,'Wavelength'); ylabel(ax,'Observed spectrum');
    title(ax,'Independent classification fixture');
    metrics = struct('RegressionDataset',regression.Name, ...
        'RegressionCalibrationSamples',size(regression.X,1), ...
        'RegressionTestSamples',size(regression.XTest,1), ...
        'SVMRegressionCVRMSE',regressionCV(1), ...
        'TreeRegressionCVRMSE',regressionCV(2), ...
        'SVMRegressionTestRMSE',regressionTest(1), ...
        'TreeRegressionTestRMSE',regressionTest(2), ...
        'SVMClassificationCVBalancedAccuracy',classificationCV(1), ...
        'TreeClassificationCVBalancedAccuracy',classificationCV(2), ...
        'SVMClassificationTestBalancedAccuracy',classificationTest(1), ...
        'TreeClassificationTestBalancedAccuracy',classificationTest(2));
    result = demoSupport.result(mfilename,figure,metrics, ...
        'Optional MathWorks engines share native preprocessing/CV contracts. Models use calibration rows only; scores and fitted models retain MATLAB definitions. These small examples do not compare numerical parity across libraries.');
    result.RegressionModels = regressionModels;
    result.ClassificationModels = classificationModels;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function pipeline = modelPipeline(task,method)
    if method=="svm"
        settings = struct('KernelFunction','gaussian', ...
            'KernelScale','auto','Standardize',true,'BoxConstraint',10);
        if task=="regression", settings.Epsilon=.01; end
    else
        settings = struct('NumLearningCycles',20, ...
            'TreeOptions',struct('MinLeafSize',2));
    end
    model = patworks.compose.MatlabEstimator( ...
        Task=task,Method=method,ModelOptions=settings,Seed=2300);
    pipeline = patworks.Pipeline({ ...
        patworks.preprocessing.SNV(), ...
        patworks.decomposition.PCA(NumComponents=4),model});
end

function [data,reason] = regressionData(choice)
    reason = "";
    if choice=="beer"
        data=patworks.datasets.loadStudy("beer");
        data.Splits = patworks.modelSelection.makeSplits(size(data.X,1), ...
            Method='kfold',NumFolds=4,Seed=2300);
    else
        spectra = demoSupport.makeSpectra(NumVariables=128);
        data = struct('Name',"Synthetic grouped regression", ...
            'X',spectra.Cal.Observed,'y',spectra.Cal.y, ...
            'XTest',spectra.Test.Observed,'yTest',spectra.Test.y);
        data.Splits = patworks.modelSelection.makeSplits(size(data.X,1), ...
            Method='group',Groups=spectra.Cal.Groups,NumFolds=3,Seed=2300);
    end
end

function data = classificationData()
    stream = RandStream('mt19937ar','Seed',741);
    axis = linspace(900,1700,128);
    peaks = exp(-((axis-[1090;1300;1520])/45).^2);
    labels = mod((1:48).'-1,3)+1;
    scale = .8+.4*rand(stream,48,1);
    X = scale.*peaks(labels,:)+.05*randn(stream,48,128)+ ...
        .15*rand(stream,48,1);
    training = 1:36;
    test = 37:48;
    names = ["first";"second";"third"];
    data = struct('X',X(training,:),'y',names(labels(training)), ...
        'XTest',X(test,:),'yTest',names(labels(test)),'XAxis',axis);
    data.Splits = patworks.modelSelection.makeSplits(numel(training), ...
        Method='stratified',Labels=data.y,NumFolds=3,Seed=2300);
end

function result = skipped(reason)
    result = demoSupport.result('demoMatlabModels',gobjects(0),struct(),reason);
    result.Status = "skipped";
end

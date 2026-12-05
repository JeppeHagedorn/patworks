classdef MatlabEstimatorTest < matlab.unittest.TestCase
    %MatlabEstimatorTest - Verify optional MATLAB model interoperability

    properties (TestParameter)
        family = struct( ...
            'regressionSVM',struct('Task',"regression",'Method',"svm"), ...
            'classificationSVM',struct('Task',"classification",'Method',"svm"), ...
            'regressionTrees',struct('Task',"regression",'Method',"ensemble"), ...
            'classificationTrees',struct('Task',"classification",'Method',"ensemble"))
        classifier = struct('svm',"svm",'ensemble',"ensemble")
        labelType = struct('numeric',"numeric",'logical',"logical", ...
            'string',"string",'cellstr',"cellstr",'categorical',"categorical")
        blockedOption = struct('crossval',"CrossVal",'partialCrossval',"CrossV", ...
            'weights',"Weights",'parallel',"Options",'learners',"Learners", ...
            'classes',"ClassNames",'hyperopt',"OptimizeHyperparameters")
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function preserveCallerRandomState(testCase)
            previous = rng;
            testCase.addTeardown(@() rng(previous));
        end
    end

    methods (Test)
        function retainsUnfittedSettingsWithoutRequiringOptionalProduct(testCase)
            options = struct('KernelFunction','gaussian','BoxConstraint',3);
            model = patworks.compose.MatlabEstimator( ...
                Task='classification',ModelOptions=options,Seed=71);
            testCase.verifyFalse(model.IsFitted);
            testCase.verifyEqual(model.Task,"classification");
            testCase.verifyEqual(model.Method,"svm");
            testCase.verifyEqual(model.ModelOptions,options);
            testCase.verifyEqual(model.Seed,71);
            testCase.verifyEmpty(model.Model);
            testCase.verifyEmpty(model.Classes);
        end

        function rejectsEmbeddedEvaluationAndTrainingRowSettings(testCase,blockedOption)
            options = struct();
            options.(blockedOption) = true;
            testCase.verifyError(@() patworks.compose.MatlabEstimator( ...
                ModelOptions=options), ...
                'patworks:integration:UnsupportedModelOption');
        end

        function rejectsTreeOptionsForSVM(testCase)
            testCase.verifyError(@() patworks.compose.MatlabEstimator( ...
                ModelOptions=struct('TreeOptions',struct())), ...
                'patworks:integration:UnsupportedModelOption');
        end

        function rejectsNonstructTreeOptions(testCase)
            testCase.verifyError(@() patworks.compose.MatlabEstimator( ...
                Method='ensemble',ModelOptions=struct('TreeOptions',4)), ...
                'patworks:integration:InvalidTreeOptions');
        end

        function rejectsPredictionBeforeFit(testCase)
            model = patworks.compose.MatlabEstimator();
            testCase.verifyError(@() model.predict(ones(3,2)), ...
                'patworks:NotFitted');
        end

        function availabilityExplainsOptionalDependency(testCase)
            [available,reason] = patworks.compose.MatlabEstimator.isAvailable();
            testCase.verifyClass(available,'logical');
            testCase.verifySize(available,[1 1]);
            testCase.verifyClass(reason,'string');
        end
    end

    methods (Test,TestTags={'Statistics','Integration'})
        function matchesDirectMATLABEngine(testCase,family)
            requireStatistics(testCase);
            [X,y,Xtest] = modelData(family.Task);
            model = makeModel(family);
            fitted = model.fit(X,y);
            [expected,backend] = directPrediction(family,X,y,Xtest,model.Seed);

            testCase.verifyFalse(model.IsFitted);
            testCase.verifyEmpty(model.Model);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyEqual(fitted.predict(Xtest),expected,AbsTol=1e-12);
            testCase.verifyEqual(fitted.Backend,backend);
            testCase.verifyEqual(fitted.NumSamples,size(X,1));
            testCase.verifyEqual(fitted.NumFeaturesIn,size(X,2));
        end

        function fittingPreservesCallerRNG(testCase,family)
            requireStatistics(testCase);
            previous = rng;
            testCase.addTeardown(@() rng(previous));
            rng(918,'twister');
            expected = rng;
            [X,y] = modelData(family.Task);
            fitted = makeModel(family).fit(X,y);
            actual = rng;

            testCase.verifyEqual(actual,expected);
            testCase.verifyTrue(fitted.IsFitted);
        end

        function repeatedFitsUseExplicitSeed(testCase,family)
            requireStatistics(testCase);
            [X,y,Xtest] = modelData(family.Task);
            first = makeModel(family).fit(X,y);
            rand(1,7);
            second = makeModel(family).fit(X,y);

            testCase.verifyEqual(first.predict(Xtest),second.predict(Xtest),AbsTol=0);
        end

        function participatesInPipelineAndTrainingOnlyCV(testCase,family)
            requireStatistics(testCase);
            [X,y,~,folds] = modelData(family.Task);
            template = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(),makeModel(family)});
            actual = patworks.modelSelection.crossValidate(template,X,y, ...
                FoldIDs=folds,Scoring=scoringFor(family.Task),ReturnModels=true, ...
                Metadata=struct('XAxis',1:size(X,2)));
            rows = folds~=1;
            expected = template.fit(X(rows,:),y(rows,:));

            testCase.verifyEqual(actual.SplitPredictions{1}, ...
                expected.predict(X(~rows,:)),AbsTol=1e-12);
            testCase.verifyEqual(actual.FittedModels{1}.Steps{1}.Mean, ...
                mean(X(rows,:),1),AbsTol=1e-13);
            testCase.verifyEqual(actual.FittedModels{1}.Steps{2}.NumSamples,nnz(rows));
            testCase.verifyEqual(size(actual.OutOfFoldPredictions,1),size(X,1));
        end

        function evaluationWeightsMatchNativeMetric(testCase,family)
            requireStatistics(testCase);
            [X,y] = modelData(family.Task);
            fitted = makeModel(family).fit(X,y);
            weights = (1:size(X,1)).';
            actual = fitted.score(X,y,SampleWeights=weights);
            expected = patworks.metrics.evaluate(y,fitted.predict(X), ...
                Metric=scoreMetric(family.Task),SampleWeights=weights);

            testCase.verifyEqual(actual,expected,AbsTol=0);
            testCase.verifyEqual(fitted.NumSamples,size(X,1));
        end

        function compactModelsPersist(testCase,family)
            requireStatistics(testCase);
            [X,y,Xtest] = modelData(family.Task);
            fitted = makeModel(family).fit(X,y);
            restored = persisted(fitted);

            testCase.verifyTrue(restored.IsFitted);
            testCase.verifyEqual(restored.predict(Xtest),fitted.predict(Xtest),AbsTol=0);
            testCase.verifyEqual(restored.Classes,fitted.Classes);
        end

        function validatesPredictorWidth(testCase,family)
            requireStatistics(testCase);
            [X,y] = modelData(family.Task);
            fitted = makeModel(family).fit(X,y);
            testCase.verifyError(@() fitted.predict(X(:,1:2)), ...
                'patworks:FeatureMismatch');
        end

        function classificationPreservesLabelTypes(testCase,classifier,labelType)
            requireStatistics(testCase);
            [X,y,Xtest] = labelledData(labelType);
            fitted = makeModel(struct('Task',"classification",'Method',classifier)).fit(X,y);
            [prediction,scores] = fitted.predict(Xtest);

            testCase.verifyClass(prediction,class(y));
            testCase.verifySize(prediction,[size(Xtest,1) 1]);
            testCase.verifyEqual(fitted.Classes,unique(y,'sorted'));
            testCase.verifyTrue(all(ismember(prediction,fitted.Classes)));
            testCase.verifySize(scores,[size(Xtest,1) numel(fitted.Classes)]);
        end

        function classificationUsesObservedTrainingClassesOnly(testCase,classifier)
            requireStatistics(testCase);
            [X,y] = modelData("classification");
            rows = y~=3;
            model = makeModel(struct('Task',"classification",'Method',classifier));
            fitted = model.fit(X(rows,:),y(rows));
            prediction = fitted.predict(X(~rows,:));

            testCase.verifyEqual(fitted.Classes,[1;2]);
            testCase.verifyFalse(any(prediction==3));
            testCase.verifyEqual(fitted.score(X(~rows,:),y(~rows)),0);
        end

        function nativeSearchRefitsSelectedBackend(testCase,classifier)
            requireStatistics(testCase);
            [X,y,~,folds] = modelData("classification");
            candidates = struct('Method',{classifier,classifier},'Standardize',{false,true});
            result = patworks.modelSelection.gridSearch( ...
                @classificationCandidate,candidates,X,y,FoldIDs=folds,Scoring='accuracy');
            expected = classificationCandidate(result.BestParameters).fit(X,y);

            testCase.verifyEqual(result.Results.Status,["passed";"passed"]);
            testCase.verifyEqual(result.Direction,"maximize");
            testCase.verifyEqual(result.BestEstimator.Steps{2}.NumSamples,size(X,1));
            testCase.verifyEqual(result.BestEstimator.predict(X),expected.predict(X));
        end

        function failedTrainingRestoresRNG(testCase,classifier)
            requireStatistics(testCase);
            previous = rng;
            testCase.addTeardown(@() rng(previous));
            rng(731,'twister');
            expected = rng;
            [caught,actual] = failedFit(classifier);

            testCase.verifyNotEmpty(caught);
            testCase.verifyEqual(actual,expected);
        end

        function rejectsMultipleRegressionTargets(testCase)
            requireStatistics(testCase);
            model = patworks.compose.MatlabEstimator();
            testCase.verifyError(@() model.fit(ones(4,2),ones(4,2)), ...
                'patworks:integration:InvalidRegressionTarget');
        end

        function rejectsMisalignedRegressionTargets(testCase)
            requireStatistics(testCase);
            model = patworks.compose.MatlabEstimator();
            testCase.verifyError(@() model.fit(ones(4,2),(1:3).'), ...
                'patworks:integration:InvalidRegressionTarget');
        end

        function rejectsMissingClassLabels(testCase)
            requireStatistics(testCase);
            labels = ["a";"b";missing;"a"];
            model = patworks.compose.MatlabEstimator(Task='classification');
            testCase.verifyError(@() model.fit(ones(4,2),labels), ...
                'patworks:integration:InvalidClassLabels');
        end

        function rejectsSingleObservedClass(testCase)
            requireStatistics(testCase);
            model = patworks.compose.MatlabEstimator(Task='classification');
            testCase.verifyError(@() model.fit(ones(4,2),ones(4,1)), ...
                'patworks:integration:TooFewClasses');
        end

        function rejectsFittedCVTemplates(testCase)
            requireStatistics(testCase);
            [X,y,~,folds] = modelData("regression");
            fitted = patworks.compose.MatlabEstimator().fit(X,y);
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                fitted,X,y,FoldIDs=folds,Scoring='rmse'), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function regressionReturnsEmptyVendorScores(testCase)
            requireStatistics(testCase);
            [X,y] = modelData("regression");
            fitted = patworks.compose.MatlabEstimator().fit(X,y);
            [prediction,scores] = fitted.predict(X(1,:));

            testCase.verifySize(prediction,[1 1]);
            testCase.verifyEmpty(scores);
        end
    end
end

function requireStatistics(testCase)
    [available,reason] = patworks.compose.MatlabEstimator.isAvailable();
    testCase.assumeTrue(available,char(reason));
end

function [X,y,Xtest,folds] = modelData(task)
    stream = RandStream('mt19937ar','Seed',180);
    group = mod((1:36).'-1,3)+1;
    X = [group+.1*randn(stream,36,1),randn(stream,36,4)];
    testGroup = mod((1:9).'-1,3)+1;
    Xtest = [testGroup+.1*randn(stream,9,1),randn(stream,9,4)];
    if task=="classification"
        y = group;
    else
        y = 2*X(:,1)-.5*X(:,2)+.1*X(:,3).^2;
    end
    folds = mod(floor(((1:36).'-1)/3),3)+1;
end

function options = engineOptions(method)
    if method=="svm"
        options = struct('KernelFunction','linear','Standardize',false, ...
            'BoxConstraint',5);
    else
        options = struct('NumLearningCycles',6, ...
            'TreeOptions',struct('MinLeafSize',2));
    end
end

function model = makeModel(family)
    model = patworks.compose.MatlabEstimator( ...
        Task=family.Task,Method=family.Method, ...
        ModelOptions=engineOptions(family.Method),Seed=2300);
end

function [prediction,backend] = directPrediction(family,X,y,Xtest,seed)
    previous = rng;
    cleanup = onCleanup(@() rng(previous));
    rng(seed,'twister');
    classes = [];
    if family.Task=="classification", [classes,~,y]=unique(y,'sorted'); end
    if family.Method=="svm"
        if family.Task=="regression"
            model = fitrsvm(X,y,'KernelFunction','linear','Standardize',false, ...
                'BoxConstraint',5);
            backend = "fitrsvm";
        else
            learners = templateSVM('KernelFunction','linear', ...
                'Standardize',false,'BoxConstraint',5);
            model = fitcecoc(X,y,'Learners',learners);
            backend = "fitcecoc";
        end
    else
        learners = templateTree('MinLeafSize',2);
        if family.Task=="regression"
            model = fitrensemble(X,y,'Method','Bag','NumLearningCycles',6, ...
                'Learners',learners);
            backend = "fitrensemble";
        else
            model = fitcensemble(X,y,'Method','Bag','NumLearningCycles',6, ...
                'Learners',learners);
            backend = "fitcensemble";
        end
    end
    prediction = predict(compact(model),Xtest);
    if ~isempty(classes), prediction=classes(prediction); end
end

function metric = scoringFor(task)
    if task=="classification", metric="accuracy"; else, metric="rmse"; end
end

function metric = scoreMetric(task)
    if task=="classification", metric="accuracy"; else, metric="r2"; end
end

function [X,y,Xtest] = labelledData(type)
    [X,y,Xtest] = modelData("classification");
    switch type
        case "numeric"
            y = int16(y*10);
        case "logical"
            y = y==1;
        case "string"
            y = "class"+string(y);
        case "cellstr"
            y = cellstr("class"+string(y));
        case "categorical"
            y = categorical("class"+string(y));
    end
end

function pipeline = classificationCandidate(parameters)
    model = makeModel(struct('Task',"classification",'Method',parameters.Method));
    pipeline = patworks.Pipeline({ ...
        patworks.preprocessing.StandardScaler(WithStd=parameters.Standardize),model});
end

function [caught,state] = failedFit(method)
    [X,y] = modelData("regression");
    if method=="svm"
        settings = struct('KernelFunction','not-a-valid-kernel');
    else
        settings = struct('Method','not-a-valid-ensemble-method');
    end
    model = patworks.compose.MatlabEstimator( ...
        Method=method,ModelOptions=settings);
    caught = [];
    try
        model.fit(X,y);
    catch problem
        caught = problem;
    end
    state = rng;
end

function restored = persisted(fitted)
    path = [tempname '.mat'];
    cleanup = onCleanup(@() delete(path));
    save(path,'fitted');
    loaded = load(path,'fitted');
    restored = loaded.fitted;
end

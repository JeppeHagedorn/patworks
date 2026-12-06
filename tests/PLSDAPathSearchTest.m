classdef PLSDAPathSearchTest < matlab.unittest.TestCase
    %PLSDAPathSearchTest - Verify class paths against independent PLSDA fits

    properties (TestParameter)
        modelCase = struct( ...
            'numeric',struct('Labels',"numeric",'Algorithm',1,'DType',"double",'Scale',true,'Tolerance',2e-11), ...
            'strings',struct('Labels',"string",'Algorithm',2,'DType',"double",'Scale',true,'Tolerance',2e-11), ...
            'cells',struct('Labels',"cell",'Algorithm',1,'DType',"double",'Scale',false,'Tolerance',2e-11), ...
            'categorical',struct('Labels',"categorical",'Algorithm',2,'DType',"double",'Scale',false,'Tolerance',2e-11), ...
            'binary',struct('Labels',"logical",'Algorithm',1,'DType',"double",'Scale',true,'Tolerance',2e-11), ...
            'single',struct('Labels',"string",'Algorithm',2,'DType',"single",'Scale',true,'Tolerance',3e-4))
    end

    methods (TestClassSetup)
        function rootOnPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function publicClassPathMatchesIndependentModels(testCase,modelCase)
            [X,y] = classData(modelCase.Labels);
            args = namedargs2cell(rmfield(modelCase,{'Labels','Tolerance'}));
            maximum = patworks.classification.PLSDA(args{:},NumComponents=4).fit(X,y);
            [labels,probabilities,decisions] = maximum.predictClassPath(X(1:5,:));
            expected = independentPaths(X,y,X(1:5,:),args,4);

            testCase.verifyEqual(labels,expected.Labels);
            testCase.verifyEqual(double(probabilities),double(expected.Probabilities), ...
                AbsTol=modelCase.Tolerance);
            testCase.verifyEqual(double(decisions),double(expected.Decisions), ...
                AbsTol=modelCase.Tolerance);
            testCase.verifyEqual(labels(:,4),maximum.predict(X(1:5,:)));
            testCase.verifyEqual(probabilities(:,:,4),maximum.predictProba(X(1:5,:)),AbsTol=0);
            testCase.verifyEqual(decisions(:,:,4),maximum.decisionFunction(X(1:5,:)),AbsTol=0);
        end

        function classPathsPreserveOneRowShapeAndClassType(testCase,modelCase)
            [X,y] = classData(modelCase.Labels);
            args = namedargs2cell(rmfield(modelCase,{'Labels','Tolerance'}));
            fitted = patworks.classification.PLSDA(args{:},NumComponents=3).fit(X,y);
            labels = fitted.predictClassPath(X(1,:));

            testCase.verifySize(labels,[1 3]);
            testCase.verifyClass(labels,class(y));
            testCase.verifyEqual(labels(:,3),reshape(fitted.predict(X(1,:)),1,1));
        end

        function searchMatchesIndependentFitsAndRefitsWinner(testCase,modelCase)
            [X,y,splits] = classData(modelCase.Labels);
            modelOptions = rmfield(modelCase,{'Labels','Tolerance'});
            candidates = struct('Autoscale',{false,true});
            path = patworks.modelSelection.plsdaPathSearch(@prefix,candidates,[1 2 3], ...
                X,y,Splits=splits,ModelOptions=modelOptions);
            grid = patworks.modelSelection.gridSearch(@(p) pipeline(p,modelOptions), ...
                expand(candidates,[1 2 3]),X,y,Splits=splits,Scoring="balancedAccuracy");

            testCase.verifyEqual(path.Results.MeanScore,grid.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(path.Results.Rank,grid.Results.Rank);
            testCase.verifyEqual(path.BestIndex,grid.BestIndex);
            testCase.verifyEqual(path.BestCV.OutOfFoldPredictions,grid.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(path.BestEstimator.predict(X),grid.BestEstimator.predict(X));
            testCase.verifyEqual(path.Work.PLSFitCalls,7);
            testCase.verifyEqual(path.BestEstimator.Steps{2}.NumComponents,path.BestNumComponents);
            testCase.verifySize(path.BestEstimator.Steps{2}.XScores,[size(X,1),path.BestNumComponents]);
        end

        function weightedClassificationAndCallbackAgreeWithGrid(testCase)
            [X,y,splits] = classData("string");
            weights = (1:size(X,1)).';
            scoring = @(truth,prediction,w) patworks.metrics.accuracy( ...
                truth,prediction,SampleWeights=w);
            path = patworks.modelSelection.plsdaPathSearch(@prefix,struct('Autoscale',false), ...
                [1 2],X,y,Splits=splits,SampleWeights=weights,Scoring=scoring,Direction="maximize");
            grid = patworks.modelSelection.gridSearch(@(p) pipeline(p,struct()), ...
                expand(struct('Autoscale',false),[1 2]),X,y,Splits=splits, ...
                SampleWeights=weights,Scoring=scoring,Direction="maximize");

            testCase.verifyEqual(path.Results.MeanScore,grid.Results.MeanScore,AbsTol=0);
            testCase.verifyEqual(path.BestCV.OutOfFoldPredictions,grid.BestCV.OutOfFoldPredictions);
        end

        function partialRepeatedSplitsRetainClassPredictions(testCase)
            [X,y] = classData("categorical");
            splits = struct('TrainIndices',{(1:15).',(1:18).'}, ...
                'TestIndices',{(16:24).',(19:24).'});
            path = patworks.modelSelection.plsdaPathSearch(@(~) [],struct(), ...
                [1 2],X,y,Splits=splits,Refit=false);

            testCase.verifyFalse(path.BestCV.IsPartition);
            testCase.verifyEmpty(path.BestCV.OutOfFoldPredictions);
            testCase.verifyEmpty(path.BestEstimator);
            testCase.verifyEqual(path.BestCV.TestCounts,[zeros(15,1);ones(3,1);2*ones(6,1)]);
            testCase.verifyClass(path.BestCV.SplitPredictions{1},'categorical');
        end

        function infeasibleHighCountsLeaveLowerCandidatesAvailable(testCase)
            [X,y,splits] = classData("numeric");
            path = patworks.modelSelection.plsdaPathSearch(@(~) [],struct(), ...
                [1 40 2],X,y,Splits=splits);

            testCase.verifyEqual(path.Results.Status,["passed";"failed";"passed"]);
            testCase.verifyEqual(path.Results.ErrorIdentifier(2), ...
                "patworks:regression:TooManyComponents");
            testCase.verifyEqual(path.Work.PLSFitCalls,4);
        end

        function fittedPrefixesAndUnseededStreamsAreRejected(testCase)
            [X,y,splits] = classData("numeric");
            fitted = patworks.preprocessing.StandardScaler().fit(X);
            testCase.verifyError(@() patworks.modelSelection.plsdaPathSearch( ...
                @(~) fitted,struct(),[1 2],X,y,Splits=splits,ErrorAction="error"), ...
                'patworks:modelSelection:FittedTemplate');
            testCase.verifyError(@() patworks.modelSelection.plsdaPathSearch( ...
                @(~) patworks.augmentation.AddNoise(),struct(),[1 2],X,y, ...
                Splits=splits,ErrorAction="error"), ...
                'patworks:modelSelection:UnseededPathPreprocessing');
        end

        function wrongScoringAndInvalidLabelsHaveExplicitErrors(testCase)
            [X,y,splits] = classData("numeric");
            testCase.verifyError(@() patworks.modelSelection.plsdaPathSearch( ...
                @(~) [],struct(),[1 2],X,y,Splits=splits,Scoring="rmse"), ...
                'patworks:modelSelection:PathScoring');
            testCase.verifyError(@() patworks.modelSelection.plsdaPathSearch( ...
                @(~) [],struct(),[1 2],X,y+.1,Splits=splits), ...
                'patworks:modelSelection:InvalidLabels');
        end

        function branchedAugmentationSeedChecksApplyToBothPaths(testCase)
            [X,y,splits] = classData("numeric");
            factory = @(~) patworks.compose.FeatureUnion( ...
                {'noise',patworks.augmentation.AddNoise()});

            testCase.verifyError(@() patworks.modelSelection.plsdaPathSearch( ...
                factory,struct(),[1 2],X,y,Splits=splits,ErrorAction="error"), ...
                'patworks:modelSelection:UnseededPathPreprocessing');
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                factory,struct(),[1 2],X,double(y),Splits=splits,ErrorAction="error"), ...
                'patworks:modelSelection:UnseededPathPreprocessing');
        end

        function singleClassDegeneratePathsRetainLabelAndProbabilityMeaning(testCase)
            state = warning('off','patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(state));
            [X,~] = classData("numeric");
            y = repmat("only",size(X,1),1);
            fitted = patworks.classification.PLSDA(NumComponents=3).fit(X,y);
            [labels,probabilities,decisions] = fitted.predictClassPath(X(1:4,:));

            testCase.verifyEqual(labels,repmat("only",4,3));
            testCase.verifyEqual(probabilities,ones(4,1,3),AbsTol=0);
            testCase.verifyEqual(decisions,zeros(4,1,3),AbsTol=0);
        end
    end
end

function [X,y,splits] = classData(labelType)
    t = (1:24).';
    X = [sin(t/3),cos(t/4),sin(t/5),cos(t/7),sin(t),t/24];
    y = repmat((1:3).',8,1);
    switch labelType
        case "string", y = "region"+string(y);
        case "cell", y = cellstr("region"+string(y));
        case "logical", y = y==2;
        case "categorical", y = categorical("region"+string(y));
    end
    splits = patworks.modelSelection.makeSplits(24,Method="stratified", ...
        Labels=y,NumFolds=3,Seed=513);
end

function result = independentPaths(X,y,test,args,count)
    first = patworks.classification.PLSDA(args{:},NumComponents=1).fit(X,y);
    result.Labels = repmat(first.predict(test),1,count);
    c = numel(first.Classes); d = c;
    if c==2, d = 1; end
    result.Probabilities = zeros(size(test,1),c,count,'like',first.XScores);
    result.Decisions = zeros(size(test,1),d,count,'like',first.XScores);
    for a=1:count
        model = patworks.classification.PLSDA(args{:},NumComponents=a).fit(X,y);
        result.Labels(:,a) = model.predict(test);
        result.Probabilities(:,:,a) = model.predictProba(test);
        result.Decisions(:,:,a) = model.decisionFunction(test);
    end
end

function result = prefix(settings)
    result = patworks.preprocessing.StandardScaler(WithStd=settings.Autoscale);
end

function result = pipeline(settings,modelOptions)
    args = namedargs2cell(modelOptions);
    result = patworks.Pipeline({prefix(settings), ...
        patworks.classification.PLSDA(args{:},NumComponents=settings.Components)});
end

function result = expand(prefixes,components)
    result = repmat(struct('Autoscale',false,'Components',1),1,numel(prefixes)*numel(components));
    index = 0;
    for p=1:numel(prefixes)
        for component=components
            index = index+1;
            result(index) = struct('Autoscale',prefixes(p).Autoscale,'Components',component);
        end
    end
end

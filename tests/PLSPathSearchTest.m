classdef PLSPathSearchTest < matlab.unittest.TestCase
    %PLSPathSearchTest - Verify reusable paths against independent model fits

    properties (TestParameter)
        modelCase = struct( ...
            'doubleOne',struct('Algorithm',1,'DType',"double",'Targets',1,'Tolerance',2e-12), ...
            'doubleTwo',struct('Algorithm',2,'DType',"double",'Targets',2,'Tolerance',2e-12), ...
            'singleOne',struct('Algorithm',1,'DType',"single",'Targets',2,'Tolerance',2e-5), ...
            'singleTwo',struct('Algorithm',2,'DType',"single",'Targets',1,'Tolerance',2e-5))
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function pathMatchesIndependentFitsForAlgorithmsAndPrecisions(testCase,modelCase)
            [X,responses,folds] = regressionData();
            y = responses(:,1:modelCase.Targets);
            modelOptions = struct('Algorithm',modelCase.Algorithm, ...
                'DType',modelCase.DType,'Scale',false);
            candidates = struct('Scheme',{"none","row"});
            components = [1 2 3];
            fast = patworks.modelSelection.plsPathSearch( ...
                @preprocessor,candidates,components,X,y,FoldIDs=folds,ModelOptions=modelOptions);
            slow = patworks.modelSelection.gridSearch( ...
                @(p) fullModel(p,modelOptions),expandedCandidates(candidates,components), ...
                X,y,FoldIDs=folds,Scoring='rmse');

            testCase.verifyEqual(fast.Results.MeanScore,slow.Results.MeanScore, ...
                AbsTol=modelCase.Tolerance);
            testCase.verifyEqual(fast.BestIndex,slow.BestIndex);
            testCase.verifyClass(fast.BestCV.OutOfFoldPredictions,char(modelCase.DType));
            testCase.verifyEqual(double(fast.BestCV.OutOfFoldPredictions), ...
                double(slow.BestCV.OutOfFoldPredictions),AbsTol=modelCase.Tolerance);
            testCase.verifyClass(fast.BestEstimator.predict(X),char(modelCase.DType));
            testCase.verifyEqual(double(fast.BestEstimator.predict(X)), ...
                double(slow.BestEstimator.predict(X)),AbsTol=modelCase.Tolerance);
            testCase.verifyEqual(fast.Results.PreprocessingCandidate,[1;1;1;2;2;2]);
            testCase.verifyEqual(fast.Results.NumComponents,[1;2;3;1;2;3]);
            testCase.verifyEqual(fast.Work.PLSFitCalls,7);
            % The batched PLS1 engine (one response, double, IKPLS 1) applies
            % the row-wise SNV prefix once instead of once per fold.
            prefixFits = 3;
            if modelCase.Targets==1 && modelCase.DType=="double" && modelCase.Algorithm==1 && ...
                    patworks.internal.fastPLS1()
                prefixFits = 1;
            end
            testCase.verifyEqual(fast.Work.PreprocessingFitCalls, ...
                prefixFits+double(fast.BestPreprocessingIndex==2));
        end

        function defaultsArePooledRmsecvWithUnscaledPLS(testCase)
            [X,y,folds] = regressionData();
            result = patworks.modelSelection.plsPathSearch(@(~) [], ...
                struct(),[1 2 3],X,y(:,1),FoldIDs=folds,NJobs=1);
            scaled = patworks.modelSelection.plsPathSearch(@(~) [], ...
                struct(),[1 2 3],X,y(:,1),FoldIDs=folds,NJobs=1, ...
                ModelOptions=struct('Scale',true),Aggregation="mean-fold");

            testCase.verifyEqual(result.Aggregation,"pooled");
            testCase.verifyFalse(result.BestEstimator.Scale);
            residual = result.BestCV.OutOfFoldPredictions-y(:,1);
            testCase.verifyEqual(result.BestScore,sqrt(mean(residual.^2)),AbsTol=1e-12);
            testCase.verifyEqual(result.Results.SelectionScore,result.Results.PooledScore);
            testCase.verifyTrue(scaled.BestEstimator.Scale);
            testCase.verifyEqual(scaled.Aggregation,"mean-fold");
            testCase.verifyEqual(scaled.Results.SelectionScore,scaled.Results.MeanScore);
            direct = patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=scaled.BestNumComponents,Scale=true),X,y(:,1), ...
                FoldIDs=folds,Aggregation="mean-fold",NJobs=1);
            testCase.verifyEqual(scaled.BestScore,direct.Score,AbsTol=2e-12);
        end

        function eachPreprocessingFoldIsFreshAndFinalRefitUsesAllRows(testCase)
            [X,y,folds] = regressionData();
            [factory,countCalls] = countingFactory();
            result = patworks.modelSelection.plsPathSearch(factory, ...
                struct(),[1 2 3],X,y(:,1),FoldIDs=folds,NJobs=1);

            testCase.verifyEqual(countCalls(),4);
            testCase.verifyEqual(result.Work.PLSFitCalls,4);
            testCase.verifyEqual(result.Work.PreprocessingFitCalls,4);
            testCase.verifyEqual(result.BestEstimator.Steps{1}.Mean,mean(X,1),AbsTol=1e-13);
            testCase.verifyEqual(result.BestEstimator.Steps{2}.NumComponents, ...
                result.BestNumComponents);
            testCase.verifySize(result.BestEstimator.Steps{2}.XScores, ...
                [size(X,1) result.BestNumComponents]);
        end

        function noRefitRetainsOnlyValidationResults(testCase)
            [X,y,folds] = regressionData();
            [factory,countCalls] = countingFactory();
            result = patworks.modelSelection.plsPathSearch(factory, ...
                struct(),[1 2],X,y(:,1),FoldIDs=folds,Refit=false,NJobs=1);

            testCase.verifyEqual(countCalls(),3);
            testCase.verifyEqual(result.Work.PLSFitCalls,3);
            testCase.verifyEmpty(result.BestEstimator);
            testCase.verifyEqual(result.RefitSeconds,0,AbsTol=0);
            testCase.verifyEmpty(result.BestCV.FittedModels);
            testCase.verifyTrue(result.BestCV.IsPartition);
        end

        function weightedCallbackAndMetadataMatchIndependentGrid(testCase)
            [base,y,folds] = regressionData();
            factors = 1+(1:size(base,1)).'/10;
            X = base.*factors;
            static = struct('reference',(101:105).'); % whole (not one row per sample)
            sample = struct('factor',factors);
            weights = (1:size(X,1)).';
            scoring = @(truth,prediction,w) sum(w.*abs(truth-prediction))/sum(w);
            candidates = struct('Scheme',"metadata");
            modelOptions = struct('Scale',false);
            fast = patworks.modelSelection.plsPathSearch( ...
                @preprocessor,candidates,[1 2],X,y(:,1),FoldIDs=folds, ...
                Scoring=scoring,Direction='minimize',SampleWeights=weights, ...
                Metadata=static,SampleMetadata=sample,ModelOptions=modelOptions);
            slow = patworks.modelSelection.gridSearch( ...
                @(p) fullModel(p,modelOptions),expandedCandidates(candidates,[1 2]), ...
                X,y(:,1),FoldIDs=folds,Scoring=scoring,Direction='minimize', ...
                SampleWeights=weights,Metadata=static,SampleMetadata=sample);

            testCase.verifyEqual(fast.Results.MeanScore,slow.Results.MeanScore,AbsTol=2e-12);
            testCase.verifyEqual(fast.BestCV.OutOfFoldPredictions, ...
                slow.BestCV.OutOfFoldPredictions,AbsTol=2e-12);
            testCase.verifyEqual(fast.BestEstimator.predict(X, ...
                Metadata=struct('factor',factors,'reference',static.reference)), ...
                slow.BestEstimator.predict(X, ...
                Metadata=struct('factor',factors,'reference',static.reference)),AbsTol=2e-12);
        end

        function repeatedAndPartialSplitsRetainCoverageAndPredictions(testCase)
            [X,y] = regressionData();
            splits = struct('TrainIndices',{(1:10).',(1:12).'}, ...
                'TestIndices',{(11:18).',(13:18).'});
            candidates = struct('Scheme',"none");
            fast = patworks.modelSelection.plsPathSearch( ...
                @preprocessor,candidates,[1 2 3],X,y,Splits=splits,Refit=false);
            slow = patworks.modelSelection.gridSearch( ...
                @(p) fullModel(p,struct('Scale',false)),expandedCandidates(candidates,[1 2 3]), ...
                X,y,Splits=splits,Refit=false);

            testCase.verifyEqual(fast.Results.MeanScore,slow.Results.MeanScore,AbsTol=2e-12);
            testCase.verifyFalse(fast.BestCV.IsPartition);
            testCase.verifyEmpty(fast.BestCV.OutOfFoldPredictions);
            testCase.verifyEqual(fast.BestCV.TestCounts,[zeros(10,1);ones(2,1);2*ones(6,1)]);
            testCase.verifyEqual(fast.BestCV.TestIndices,{(11:18).';(13:18).'});
            testCase.verifyEqual(fast.BestCV.SplitPredictions{2}, ...
                slow.BestCV.SplitPredictions{2},AbsTol=2e-12);
        end

        function oneRowMultiresponseScoresUseResponseAveraging(testCase)
            [X,y] = regressionData();
            splits = struct('TrainIndices',(1:17).','TestIndices',18);
            result = patworks.modelSelection.plsPathSearch(@(~) [], ...
                struct(),[1 2],X,y,Splits=splits,Refit=false);
            expected = mean(abs(result.BestCV.SplitPredictions{1}-y(18,:)));

            testCase.verifySize(result.BestCV.SplitPredictions{1},[1 2]);
            testCase.verifyEqual(result.BestScore,expected,AbsTol=2e-12);
        end

        function infeasibleCountsFailWithoutDiscardingLowerCounts(testCase)
            [X,y,folds] = regressionData();
            result = patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 40 2],X,y(:,1),FoldIDs=folds);

            testCase.verifyEqual(result.Results.Status,["passed";"failed";"passed"]);
            testCase.verifyTrue(isnan(result.Results.MeanScore(2)));
            testCase.verifyEqual(result.Results.ErrorIdentifier(2), ...
                "patworks:regression:TooManyComponents");
            testCase.verifyTrue(isinf(result.Results.Rank(2)));
            testCase.verifyEqual(result.Work.PLSFitCalls,4);
        end

        function strictInfeasibleCountStopsWithSourceError(testCase)
            [X,y,folds] = regressionData();
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 40],X,y(:,1),FoldIDs=folds,ErrorAction='error'), ...
                'patworks:regression:TooManyComponents');
        end

        function degeneratePathMatchesRepeatedCoefficientConvention(testCase)
            state = warning('off','patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(state));
            X = repmat((1:12).',1,4); y = 2*X(:,1)+1;
            folds = repmat((1:3).',4,1);
            candidates = struct('Scheme',"none");
            fast = patworks.modelSelection.plsPathSearch( ...
                @preprocessor,candidates,[1 2 3],X,y,FoldIDs=folds,Refit=false);
            slow = patworks.modelSelection.gridSearch( ...
                @(p) fullModel(p,struct('Scale',false)),expandedCandidates(candidates,[1 2 3]), ...
                X,y,FoldIDs=folds,Refit=false);

            testCase.verifyEqual(fast.Results.MeanScore,slow.Results.MeanScore,AbsTol=1e-12);
            testCase.verifyEqual(fast.BestCV.OutOfFoldPredictions, ...
                slow.BestCV.OutOfFoldPredictions,AbsTol=1e-12);
            testCase.verifyEqual(fast.BestIndex,1);
        end

        function seededAugmentationSharesTheIndependentGridRealization(testCase)
            [X,y,folds] = regressionData();
            candidates = struct('Scheme',"seeded");
            fast = patworks.modelSelection.plsPathSearch( ...
                @preprocessor,candidates,[1 2],X,y(:,1),FoldIDs=folds);
            slow = patworks.modelSelection.gridSearch( ...
                @(p) fullModel(p,struct('Scale',false)),expandedCandidates(candidates,[1 2]), ...
                X,y(:,1),FoldIDs=folds);

            testCase.verifyEqual(fast.Results.MeanScore,slow.Results.MeanScore,AbsTol=2e-12);
            testCase.verifyEqual(fast.BestCV.OutOfFoldPredictions, ...
                slow.BestCV.OutOfFoldPredictions,AbsTol=2e-12);
        end

        function unseededAndSharedStreamsAreRejected(testCase)
            [X,y,folds] = regressionData();
            shared = patworks.augmentation.internal.RandomState(23);
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) patworks.augmentation.AddNoise(Scale=.01), ...
                struct(),[1 2],X,y(:,1),FoldIDs=folds,ErrorAction='error'), ...
                'patworks:modelSelection:UnseededPathPreprocessing');
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) patworks.augmentation.AddNoise(Scale=.01,Seed=shared), ...
                struct(),[1 2],X,y(:,1),FoldIDs=folds,ErrorAction='error'), ...
                'patworks:modelSelection:UnseededPathPreprocessing');
        end

        function fittedPrefixesAreRejectedBeforeReuse(testCase)
            [X,y,folds] = regressionData();
            prefix = patworks.preprocessing.StandardScaler().fit(X);
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) prefix,struct(),[1 2],X,y(:,1),FoldIDs=folds,ErrorAction='error'), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function validatesComponentModelAndScoringContracts(testCase)
            [X,y,folds] = regressionData();
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 1],X,y(:,1),FoldIDs=folds), ...
                'patworks:modelSelection:DuplicateComponents');
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 2],X,y(:,1),FoldIDs=folds, ...
                ModelOptions=struct('NumComponents',3)), ...
                'patworks:modelSelection:PathModelOptions');
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 2],X,y(:,1),FoldIDs=folds,Scoring='accuracy'), ...
                'patworks:modelSelection:PathScoring');
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 2],X,y(:,1),FoldIDs=folds, ...
                Scoring=@(a,b) mean(abs(a-b))), ...
                'patworks:modelSelection:MissingDirection');
        end

        function callbacksCannotScoreValidationSetsWithZeroTotalWeight(testCase)
            [X,y] = regressionData();
            split = struct('TrainIndices',(1:12).','TestIndices',(13:18).');
            weights = [ones(12,1);zeros(6,1)];
            testCase.verifyError(@() patworks.modelSelection.plsPathSearch( ...
                @(~) [],struct(),[1 2],X,y(:,1),Splits=split, ...
                SampleWeights=weights,Scoring=@(~,~,~) 1,Direction='minimize', ...
                Aggregation="mean-fold",ErrorAction='error'),'patworks:modelSelection:InvalidWeights');
        end
    end
end

function [X,y,folds] = regressionData()
    t = linspace(-1.3,1.6,18).';
    X = [t t.^2 sin(2*t) cos(3*t) exp(.4*t)];
    y = [1.3*t+.4*t.^2+.2*sin(2*t)-.3*cos(3*t)+.11*exp(.4*t), ...
        -.2*t+.6*t.^2-.7*sin(2*t)+.3*cos(3*t)-.2*exp(.4*t)];
    folds = repmat((1:3).',6,1);
end

function prefix = preprocessor(settings)
    switch settings.Scheme
        case "none", prefix = [];
        case "row", prefix = patworks.preprocessing.SNV();
        case "metadata"
            prefix = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@metadataCorrection,MetadataFields=["factor","reference"]);
        case "seeded"
            prefix = patworks.augmentation.AddNoise(Scale=.002,Seed=23);
        otherwise
            error('patworks:test:UnknownPrefix','Unknown test preprocessing scheme.');
    end
end

function result = metadataCorrection(X,metadata)
    assert(isequal(metadata.reference,(101:105).'));
    result = X./metadata.factor;
end

function model = fullModel(settings,options)
    prefix = preprocessor(settings);
    args = namedargs2cell(options);
    model = patworks.regression.PLS(args{:},NumComponents=settings.Components);
    if ~isempty(prefix), model = patworks.Pipeline({prefix,model}); end
end

function expanded = expandedCandidates(candidates,components)
    expanded = repmat(struct('Scheme',"none",'Components',1), ...
        1,numel(candidates)*numel(components));
    for group=1:numel(candidates)
        for index=1:numel(components)
            row = (group-1)*numel(components)+index;
            expanded(row) = struct('Scheme',candidates(group).Scheme, ...
                'Components',components(index));
        end
    end
end

function [factory,counter] = countingFactory()
    calls = 0;
    factory = @construct;
    counter = @readCount;
    function prefix = construct(~)
        calls = calls+1;
        prefix = patworks.preprocessing.StandardScaler(WithStd=false);
    end
    function value = readCount()
        value = calls;
    end
end

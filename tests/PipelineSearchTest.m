classdef PipelineSearchTest < matlab.unittest.TestCase
    %PipelineSearchTest - Verify fresh model tuning and split evaluation

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function gridFindsRecoverableModelAndRefitsOnAllCalibrationRows(testCase)
            [X,y,folds] = regressionData();
            candidates = struct('Components',{1,2});
            result = patworks.modelSelection.gridSearch( ...
                @componentPipeline,candidates,X,y,FoldIDs=folds);

            testCase.verifyEqual(result.BestIndex,2);
            testCase.verifyEqual(result.BestParameters.Components,2);
            testCase.verifyLessThan(result.BestScore,1e-10);
            testCase.verifyEqual(result.Direction,"minimize");
            testCase.verifyGreaterThan(result.Results.MeanScore(1), ...
                result.Results.MeanScore(2));
            testCase.verifyTrue(result.BestEstimator.IsFitted);
            testCase.verifyEqual(result.BestEstimator.Steps{1}.Mean, ...
                mean(X,1),AbsTol=1e-13);
            testCase.verifyEqual(result.BestEstimator.predict(X),y,AbsTol=1e-10);
        end

        function tiedCandidatesKeepInputOrderAndConstructFreshValues(testCase)
            [X,y,folds] = regressionData();
            [factory,countCalls] = countingFactory();
            candidates = struct('Components',{2,2});
            result = patworks.modelSelection.gridSearch( ...
                factory,candidates,X,y,FoldIDs=folds,NJobs=1);

            testCase.verifyEqual(result.BestIndex,1);
            testCase.verifyEqual(result.Results.Rank,[1;2]);
            testCase.verifyEqual(result.Results.MeanScore(1), ...
                result.Results.MeanScore(2),AbsTol=0);
            testCase.verifyEqual(countCalls(),7); % Two by three folds + refit.
        end

        function noRefitLeavesBestEstimatorEmpty(testCase)
            [X,y,folds] = regressionData();
            [factory,countCalls] = countingFactory();
            result = patworks.modelSelection.gridSearch( ...
                factory,struct('Components',2),X,y,FoldIDs=folds,Refit=false,NJobs=1);

            testCase.verifyEmpty(result.BestEstimator);
            testCase.verifyEqual(result.RefitSeconds,0,AbsTol=0);
            testCase.verifyEqual(countCalls(),3);
        end

        function recordsCandidateErrorsWithoutHidingSuccessfulResults(testCase)
            [X,y,folds] = regressionData();
            candidates = struct('Components',{-1,2});
            result = patworks.modelSelection.gridSearch( ...
                @checkedPipeline,candidates,X,y,FoldIDs=folds);

            testCase.verifyEqual(result.BestIndex,2);
            testCase.verifyEqual(result.Results.Status,["failed";"passed"]);
            testCase.verifyEqual(result.Results.ErrorIdentifier(1), ...
                "patworks:test:CandidateFailure");
            testCase.verifyTrue(isnan(result.Results.MeanScore(1)));
            testCase.verifyTrue(isinf(result.Results.Rank(1)));
            testCase.verifyEqual(result.Results.Rank(2),1);
        end

        function strictCandidateErrorsStopImmediately(testCase)
            [X,y,folds] = regressionData();
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @checkedPipeline,struct('Components',-1),X,y, ...
                FoldIDs=folds,ErrorAction='error'), ...
                'patworks:test:CandidateFailure');
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @checkedPipeline,struct('Components',-1),X,y,FoldIDs=folds), ...
                'patworks:modelSelection:NoSuccessfulCandidates');
        end

        function fittedFactoryReturnsAreRejected(testCase)
            [X,y,folds] = regressionData();
            template = componentPipeline(struct('Components',2));
            fitted = template.fit(X,y);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                @(~) fitted,struct(),X,y,FoldIDs=folds,ErrorAction='error'), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function callbacksRequireExplicitDirectionBeforeConstruction(testCase)
            [X,y,folds] = regressionData();
            [factory,countCalls] = countingFactory();
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct('Components',2),X,y,FoldIDs=folds, ...
                Scoring=@(truth,prediction) sum(abs(truth-prediction))), ...
                'patworks:modelSelection:MissingDirection');
            testCase.verifyEqual(countCalls(),0);
        end

        function customCallbackAndNamedR2UseSpecifiedRanking(testCase)
            [X,y,folds] = regressionData();
            candidates = struct('Components',{1,2});
            callback = patworks.modelSelection.gridSearch( ...
                @componentPipeline,candidates,X,y,FoldIDs=folds, ...
                Scoring=@(truth,prediction) mean(abs(truth-prediction)), ...
                Direction='minimize',Refit=false);
            r2 = patworks.modelSelection.gridSearch( ...
                @componentPipeline,candidates,X,y,FoldIDs=folds, ...
                Scoring='r2',Refit=false);

            testCase.verifyEqual(callback.BestIndex,2);
            testCase.verifyEqual(r2.BestIndex,2);
            testCase.verifyEqual(r2.Direction,"maximize");
            testCase.verifyEqual(r2.BestScore,1,AbsTol=1e-12);
        end

        function namedWeightsAndThreeArgumentCallbackMatchExplicitSplits(testCase)
            [X,y,folds] = regressionData();
            weights = (1:size(X,1)).';
            scorer = @(truth,prediction,w) sqrt(sum(w.*(truth-prediction).^2)/sum(w));
            named = patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',1)),X,y, ...
                FoldIDs=folds,Scoring='rmse',SampleWeights=weights);
            callback = patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',1)),X,y, ...
                FoldIDs=folds,Scoring=scorer,SampleWeights=weights);
            rows = folds==1;
            manual = scorer(y(rows),named.SplitPredictions{1},weights(rows));

            testCase.verifyEqual(named.FoldScores,callback.FoldScores,AbsTol=1e-12);
            testCase.verifyEqual(named.FoldScores(1),manual,AbsTol=1e-12);
        end

        function scoringRejectsNonfiniteCallbackResults(testCase)
            [X,y,folds] = regressionData();
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',1)),X,y, ...
                FoldIDs=folds,Scoring=@(~,~) NaN), ...
                'patworks:modelSelection:InvalidScore');
        end

        function holdoutFitsScalerOnTrainingRowsOnly(testCase)
            [X,y] = regressionData();
            split = struct('TrainIndices',(1:8).','TestIndices',(9:12).');
            result = patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',2)),X,y, ...
                Splits=split,Scoring='rmse',ReturnModels=true);

            testCase.verifyFalse(result.IsPartition);
            testCase.verifyEmpty(result.OutOfFoldPredictions);
            testCase.verifyEqual(result.FittedModels{1}.Steps{1}.Mean, ...
                mean(X(1:8,:),1),AbsTol=1e-13);
            testCase.verifyEqual(result.TestCounts,[zeros(8,1);ones(4,1)]);
            testCase.verifyEqual(result.TestIndices{1},(9:12).');
            testCase.verifyEqual(result.SplitPredictions{1},y(9:12),AbsTol=1e-10);
        end

        function repeatedTestRowsRetainPredictionsWithoutOverwritingOOF(testCase)
            [X,y] = regressionData();
            splits = struct('TrainIndices',{(1:8).',(1:6).'}, ...
                'TestIndices',{(9:12).',(7:12).'});
            result = patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',2)),X,y, ...
                Splits=splits,Scoring='rmse');

            testCase.verifyFalse(result.IsPartition);
            testCase.verifyEmpty(result.OutOfFoldPredictions);
            testCase.verifyEqual(result.TestCounts,[zeros(6,1);ones(2,1);2*ones(4,1)]);
            testCase.verifySize(result.SplitPredictions{1},[4 1]);
            testCase.verifySize(result.SplitPredictions{2},[6 1]);
        end

        function namedMetricPreservesOneRowMultiresponseBatches(testCase)
            [X,y] = regressionData();
            responses = [y 3*y+2];
            split = struct('TrainIndices',(1:11).','TestIndices',12);
            result = patworks.modelSelection.crossValidate( ...
                @() componentPipeline(struct('Components',1)),X,responses, ...
                Splits=split,Scoring='rmse');
            expected = mean(abs(result.SplitPredictions{1}-responses(12,:)));

            testCase.verifySize(result.SplitPredictions{1},[1 2]);
            testCase.verifyEqual(result.MeanScore,expected,AbsTol=1e-12);
        end

        function searchSlicesRowMetadataAndKeepsStaticReferencesUnchanged(testCase)
            [base,y,folds] = regressionData();
            factors = 1+(1:12).'/10;
            X = base.*factors;
            result = patworks.modelSelection.gridSearch( ...
                @metadataPipeline,struct('Components',2),X,y,FoldIDs=folds, ...
                Metadata=struct('reference',(101:105).'), ...
                SampleMetadata=struct('factor',factors));

            testCase.verifyLessThan(result.BestScore,1e-10);
            testCase.verifyEqual(result.BestEstimator.predict(X, ...
                Metadata=struct('factor',factors,'reference',(101:105).')), ...
                y,AbsTol=1e-10);
        end

        function finiteRandomSearchIsReproducibleAndPreservesGlobalStream(testCase)
            [X,y,folds] = regressionData();
            original = rng;
            testCase.addTeardown(@() rng(original));
            candidates = struct('Components',{1,2,1,2,1,2});
            first = patworks.modelSelection.randomSearch( ...
                @componentPipeline,candidates,X,y,FoldIDs=folds, ...
                NumCandidates=3,Seed=17,Refit=false);
            second = patworks.modelSelection.randomSearch( ...
                @componentPipeline,candidates,X,y,FoldIDs=folds, ...
                NumCandidates=3,Seed=17,Refit=false);

            testCase.verifyEqual(rng,original);
            testCase.verifyEqual(first.CandidateIndices,second.CandidateIndices);
            testCase.verifyEqual(numel(unique(first.CandidateIndices)),3);
            testCase.verifyEqual(first.BestOriginalIndex, ...
                first.CandidateIndices(first.BestIndex));
            testCase.verifyEqual(first.Results.MeanScore,second.Results.MeanScore,AbsTol=0);
        end

        function parameterGridEnumeratesMixedValueCombinations(testCase)
            candidates = patworks.modelSelection.parameterGrid( ...
                struct('Components',[1 2],'Method',["SNV" "EMSC"]));
            testCase.verifyEqual(numel(candidates),4);
            testCase.verifyEqual([candidates.Components],[1 2 1 2]);
            testCase.verifyEqual([candidates.Method],["SNV" "SNV" "EMSC" "EMSC"]);
            testCase.verifyEqual(patworks.modelSelection.parameterGrid(struct()),struct());
            testCase.verifyError(@() patworks.modelSelection.parameterGrid( ...
                struct('Components',[])),'patworks:modelSelection:InvalidGrid');
        end
    end
end

function [X,y,folds] = regressionData()
    x = (-5.5:5.5).';
    X = [x sin((1:12).')];
    y = 2*X(:,1)+4*X(:,2)+3;
    folds = repmat((1:3).',4,1);
end

function model = componentPipeline(settings)
    model = patworks.Pipeline({ ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.regression.PLS( ...
            NumComponents=settings.Components,Scale=false)});
end

function model = checkedPipeline(settings)
    if settings.Components<1
        error('patworks:test:CandidateFailure','Deliberate invalid candidate.');
    end
    model = componentPipeline(settings);
end

function [factory,countCalls] = countingFactory()
    count = 0;
    factory = @build;
    countCalls = @readCount;
    function model = build(settings)
        count = count+1;
        model = componentPipeline(settings);
    end
    function value = readCount()
        value = count;
    end
end

function model = metadataPipeline(settings)
    correction = patworks.adaptation.MetadataFunctionTransformer( ...
        Func=@correctMetadata,MetadataFields=["factor","reference"]);
    model = patworks.Pipeline({correction, ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.regression.PLS( ...
            NumComponents=settings.Components,Scale=false)});
end

function corrected = correctMetadata(X,metadata)
    if size(metadata.factor,1)~=size(X,1) || ...
            ~isequal(metadata.reference,(101:105).')
        error('patworks:test:MetadataMisalignment', ...
            'Row factors must follow the current batch; static references must not be sliced.');
    end
    corrected = X./metadata.factor;
end

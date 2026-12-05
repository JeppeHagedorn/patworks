classdef ParallelCVSafetyTest < matlab.unittest.TestCase
    %ParallelCVSafetyTest - Isolate mutable streams and serial callbacks

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function defaultAutoKeepsSharedAugmentationOnClient(testCase)
            [X,y,folds] = data();
            shared = patworks.augmentation.internal.RandomState(17);
            serialStream = patworks.augmentation.internal.RandomState(17);
            automatic = patworks.modelSelection.crossValidate( ...
                noiseModel(shared),X,y,FoldIDs=folds,Scoring="rmse");
            serial = patworks.modelSelection.crossValidate( ...
                noiseModel(serialStream),X,y,FoldIDs=folds,Scoring="rmse",NJobs=1);
            testCase.verifyEqual(automatic.Execution.Reason,"shared-augmentation-stream");
            testCase.verifyEqual(automatic.OutOfFoldPredictions,serial.OutOfFoldPredictions);
            testCase.verifyEqual(shared.getState(),serialStream.getState());
        end

        function explicitSerialRetainsLegacySharedAugmentation(testCase)
            [X,y,folds] = data();
            shared = patworks.augmentation.internal.RandomState(17);
            before = shared.getState();
            actual = patworks.modelSelection.crossValidate( ...
                noiseModel(shared),X,y,FoldIDs=folds,NJobs=1,Scoring="rmse");

            testCase.verifyEqual(actual.Execution.Method,"serial");
            testCase.verifyNotEqual(shared.getState(),before);
            testCase.verifyTrue(all(isfinite(actual.FoldScores)));
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
        end

        function callbackFailureDoesNotLeakSerialPolicy(testCase)
            [X,y,~,outer] = data();
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                @failingSearch,X,y,OuterSplits=outer,NJobs=1), ...
                'support:SerialCallbackFailure');
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
        end
    end

    methods (Test,TestTags={'Parallel','PCT'})
        function sharedTemplateStreamRejectsBeforeAnyDraw(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            shared = patworks.augmentation.internal.RandomState(17);
            before = shared.getState();
            testCase.verifyError(@()patworks.modelSelection.crossValidate( ...
                noiseModel(shared),X,y,FoldIDs=folds,NJobs=6,Scoring="rmse"), ...
                'patworks:modelSelection:UnseededParallelEstimator');
            testCase.verifyEqual(shared.getState(),before);
        end

        function factoryCannotHideSharedAugmentationStream(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            shared = patworks.augmentation.internal.RandomState(19);
            before = shared.getState();
            factory = @()noiseModel(shared);
            testCase.verifyError(@()patworks.modelSelection.crossValidate( ...
                factory,X,y,FoldIDs=folds,NJobs=6,Scoring="rmse"), ...
                'patworks:modelSelection:UnseededParallelEstimator');
            testCase.verifyEqual(shared.getState(),before);
        end

        function columnBranchesCannotHideSharedAugmentationStream(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            shared = patworks.augmentation.internal.RandomState(23);
            before = shared.getState();
            branch = patworks.compose.ColumnTransformer({ ...
                'noise',patworks.augmentation.AddNoise(Scale=.01,RandomState=shared),'all'});
            model = patworks.Pipeline({branch, ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.verifyError(@()patworks.modelSelection.crossValidate( ...
                model,X,y,FoldIDs=folds,NJobs=6,Scoring="rmse"), ...
                'patworks:modelSelection:UnseededParallelEstimator');
            testCase.verifyEqual(shared.getState(),before);
        end

        function defaultSharedNativeStreamRejectsBeforeAnyDraw(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            globalStream = patworks.augmentation.internal.globalRandomState();
            before = globalStream.getState();
            testCase.addTeardown(@()globalStream.setState(before));
            testCase.verifyError(@()patworks.modelSelection.crossValidate( ...
                noiseModel([]),X,y,FoldIDs=folds,NJobs=6,Scoring="rmse"), ...
                'patworks:modelSelection:UnseededParallelEstimator');
            testCase.verifyEqual(globalStream.getState(),before);
        end

        function independentIntegerSeedsKeepDirectCvParity(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            before = rng;
            serial = patworks.modelSelection.crossValidate( ...
                noiseModel(29),X,y,FoldIDs=folds,NJobs=1,Scoring="rmse");
            actual = patworks.modelSelection.crossValidate( ...
                noiseModel(29),X,y,FoldIDs=folds,NJobs=6,Scoring="rmse");

            testCase.verifyEqual(actual.OutOfFoldPredictions,serial.OutOfFoldPredictions,AbsTol=0);
            testCase.verifyEqual(actual.FoldScores,serial.FoldScores,AbsTol=0);
            testCase.verifyEqual(rng,before);
        end

        function workerNestedSerialCvStillRejectsSharedAugmentation(testCase)
            requirePool(testCase);
            [X,y,~,outer] = data();
            globalStream = patworks.augmentation.internal.globalRandomState();
            before = globalStream.getState();
            testCase.addTeardown(@()globalStream.setState(before));
            testCase.verifyError(@()patworks.modelSelection.nestedValidate( ...
                @unsafeInnerSearch,X,y,OuterSplits=outer,NJobs=6), ...
                'patworks:modelSelection:UnseededParallelEstimator');
            testCase.verifyEqual(globalStream.getState(),before);
        end

        function nestedSerialOptOutSuppressesForcedCallbackCv(testCase)
            pool = requirePool(testCase);
            [X,y,~,outer] = data();
            callback = @(a,b,c,d)support.parallelNestedSearch(a,b,c,d,ProbeInner=true);
            actual = patworks.modelSelection.nestedValidate(callback,X,y, ...
                OuterSplits=outer,NJobs=1);

            testCase.verifyEqual(actual.Execution.Method,"serial");
            testCase.verifyEqual(string(cellfun(@(s)s.Inner.Execution.Method, ...
                actual.Searches,UniformOutput=false)),repmat("serial",3,1));
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function directSerialOptOutCoversEstimatorCallbacks(testCase)
            requirePool(testCase);
            [X,y,folds] = data();
            actual = patworks.modelSelection.crossValidate( ...
                support.ParallelFoldEstimator(ProbeNested=true),X,y, ...
                FoldIDs=folds,NJobs=1,ReturnModels=true);

            testCase.verifyEqual(string(cellfun(@(m)m.InnerExecution.Method, ...
                actual.FittedModels,UniformOutput=false)),repmat("serial",3,1));
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
        end
    end
end

function model = noiseModel(state)
    model = patworks.Pipeline({ ...
        patworks.augmentation.AddNoise(Scale=.01,RandomState=state), ...
        patworks.regression.PLS(NumComponents=2)});
end

function [X,y,folds,outer] = data()
    rows = (1:24).';
    X = [rows,sin(rows/3),cos(rows/4)];
    y = 2*X(:,2)-X(:,3);
    folds = repmat((1:3).',8,1);
    outer = struct('TrainIndices',{find(folds~=1),find(folds~=2),find(folds~=3)}, ...
        'TestIndices',{find(folds==1),find(folds==2),find(folds==3)});
end

function pool = requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'PCT is required.');
    pool = gcp('nocreate');
    if isempty(pool)
        pool = parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@()delete(pool));
    end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2, ...
        'This test reuses existing pools and requires two workers.');
end

function result = failingSearch(~,~,~,~)
    result = []; %#ok<NASGU>
    error('support:SerialCallbackFailure','Deliberate serial callback error.');
end

function result = unsafeInnerSearch(X,y,inner,~)
    cv = patworks.modelSelection.crossValidate(noiseModel([]),X,y, ...
        Splits=inner,NJobs=1,Scoring="rmse");
    fitted = support.ParallelFoldEstimator().fit(X,y);
    result = struct('BestEstimator',fitted,'Inner',cv);
end

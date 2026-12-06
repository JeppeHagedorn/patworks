classdef ModelSelectionCompatibilityTest < matlab.unittest.TestCase
    %ModelSelectionCompatibilityTest - Guard legacy scoring and safe factories

    properties (TestParameter)
        invalidScoring = struct('multiple',["rmse" "mae"], ...
            'numeric',1,'cell',{{'rmse'}})
    end

    methods (TestClassSetup)
        function addFolders(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(folder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
        end
    end

    methods (Test)
        function mutableDirectTemplatesRequireFactoriesBeforeAnyFit(testCase)
            template = testSupport.HandleRegressor();
            X = (1:6).';
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,X,2*X,FoldIDs=[1;2;1;2;1;2],Scoring='rmse'), ...
                'patworks:modelSelection:InvalidEstimator');
            testCase.verifyFalse(template.IsFitted);
        end

        function factoriesCreateDistinctMutableFittedStates(testCase)
            X = (1:6).';
            result = patworks.modelSelection.crossValidate( ...
                @() testSupport.HandleRegressor(),X,2*X, ...
                FoldIDs=[1;2;1;2;1;2],Scoring='rmse',ReturnModels=true);

            testCase.verifyTrue(result.FittedModels{1}.IsFitted);
            testCase.verifyTrue(result.FittedModels{2}.IsFitted);
            testCase.verifyFalse(result.FittedModels{1}==result.FittedModels{2});
            testCase.verifyEqual(result.FittedModels{1}.Mean,8,AbsTol=1e-14);
            testCase.verifyEqual(result.FittedModels{2}.Mean,6,AbsTol=1e-14);
        end

        function nestedHandleRequiresFreshPipelinePerFold(testCase)
            X = (1:6).';
            folds = [1;2;1;2;1;2];
            makePipeline = @(member) patworks.Pipeline({patworks.Pipeline({member})});
            shared = testSupport.HandleRegressor();
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                makePipeline(shared),X,2*X,FoldIDs=folds,NJobs=1), ...
                'patworks:modelSelection:InvalidEstimator');
            testCase.verifyFalse(shared.IsFitted);

            factory = @() makePipeline(testSupport.HandleRegressor());
            cv = patworks.modelSelection.crossValidate(factory,X,2*X, ...
                FoldIDs=folds,NJobs=1,ReturnModels=true,Scoring="rmse");
            testCase.verifyEqual(cv.FittedModels{1}.predict(X),repmat(8,6,1));
            testCase.verifyEqual(cv.FittedModels{2}.predict(X),repmat(6,6,1));
        end

        function legacyDefaultKeepsUndefinedLeaveOneOutR2AndPredictions(testCase)
            old = warning('off','patworks:regression:UndefinedR2');
            testCase.addTeardown(@() warning(old));
            X = (1:5).';
            template = patworks.regression.PLS(NumComponents=1);
            result = patworks.modelSelection.crossValidate( ...
                template,X,2*X+3,FoldIDs=(1:5).',Scoring='model');

            testCase.verifyTrue(all(isnan(result.FoldScores)));
            testCase.verifyTrue(isnan(result.MeanScore));
            testCase.verifyTrue(result.IsPartition);
            testCase.verifyEqual(result.OutOfFoldPredictions,2*X+3,AbsTol=1e-11);
        end

        function undefinedNamedR2RemainsAnExplicitEvaluationError(testCase)
            X = (1:5).';
            template = patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,X,2*X+3,FoldIDs=(1:5).',Scoring='r2',Aggregation="mean-fold"), ...
                'patworks:modelSelection:InvalidScore');
        end

        function gridSearchCannotRankUndefinedLegacyModelScores(testCase)
            old = warning('off','patworks:regression:UndefinedR2');
            testCase.addTeardown(@() warning(old));
            X = (1:5).';
            factory = @(~) patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct(),X,2*X+3,FoldIDs=(1:5).', ...
                Scoring='model',Direction='maximize',ErrorAction='error'), ...
                'patworks:modelSelection:InvalidScore');
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct(),X,2*X+3,FoldIDs=(1:5).', ...
                Scoring='model',Direction='maximize'), ...
                'patworks:modelSelection:NoSuccessfulCandidates');
        end

        function gridRejectsNonscalarOrNontextScoringBeforeComparisons(testCase,invalidScoring)
            X = (1:6).';
            factory = @(~) patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct(),X,2*X,FoldIDs=[1;2;1;2;1;2], ...
                Scoring=invalidScoring),'patworks:modelSelection:InvalidScoring');
        end

        function gridRequiresScalarDirectionAndErrorPolicy(testCase)
            X = (1:6).';
            factory = @(~) patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct(),X,2*X,FoldIDs=[1;2;1;2;1;2], ...
                Direction=["auto" "minimize"]), ...
                'MATLAB:validators:mustBeTextScalar');
            testCase.verifyError(@() patworks.modelSelection.gridSearch( ...
                factory,struct(),X,2*X,FoldIDs=[1;2;1;2;1;2], ...
                ErrorAction=["record" "error"]), ...
                'MATLAB:validators:mustBeTextScalar');
        end

        function validationRejectsOverflowingTotalWeightsBeforeModelScoring(testCase)
            X = (1:6).';
            template = patworks.regression.PLS(NumComponents=1);
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,X,2*X,FoldIDs=[1;2;1;2;1;2], ...
                SampleWeights=repmat(realmax,6,1)), ...
                'patworks:modelSelection:InvalidWeights');
        end
    end
end

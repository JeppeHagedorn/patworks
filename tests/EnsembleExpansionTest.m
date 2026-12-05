classdef EnsembleExpansionTest < matlab.unittest.TestCase
    %EnsembleExpansionTest - Check train-only regression model fusion
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function meanAveragesPredictionsFromCalibratedMembers(testCase)
            [X,y,Xtest] = data();
            ensemble = patworks.regression.PredictionEnsemble(members());
            fitted = ensemble.fit(X,y);
            individual = fitted.predictMembers(Xtest);
            testCase.verifyEqual(fitted.predict(Xtest),mean(individual,3),AbsTol=1e-12);
            testCase.verifyFalse(ensemble.IsFitted);
        end
        function fixedWeightsAreNormalizedAndApplied(testCase)
            [X,y,Xtest] = data();
            fitted = patworks.regression.PredictionEnsemble(members(),Weights=[3 1]);
            fitted = fitted.fit(X,y); individual = fitted.predictMembers(Xtest);
            testCase.verifyEqual(fitted.MemberWeights,[.75;.25],AbsTol=1e-15);
            testCase.verifyEqual(fitted.predict(Xtest), ...
                .75*individual(:,:,1)+.25*individual(:,:,2),AbsTol=1e-12);
        end
        function medianIsAnActualMemberMedian(testCase)
            [X,y,Xtest] = data();
            values = [members(),{patworks.regression.PLS(NumComponents=2,Scale=false)}];
            fitted = patworks.regression.PredictionEnsemble(values,Method="median");
            fitted = fitted.fit(X,y);
            testCase.verifyEqual(fitted.predict(Xtest),median(fitted.predictMembers(Xtest),3),AbsTol=1e-12);
        end
        function cvWeightsUseIndependentOutOfFoldErrors(testCase)
            [X,y] = data();
            values = members();
            fitted = patworks.regression.PredictionEnsemble(values,CVWeighting=true,NumWeightFolds=3);
            fitted = fitted.fit(X,y);
            first = patworks.modelSelection.crossValidate(values{1},X,y, ...
                Splits=fitted.WeightSplits,Scoring="mse");
            second = patworks.modelSelection.crossValidate(values{2},X,y, ...
                Splits=fitted.WeightSplits,Scoring="mse");
            expected = [mean((first.OutOfFoldPredictions-y).^2,'all'); ...
                mean((second.OutOfFoldPredictions-y).^2,'all')];
            testCase.verifyEqual(fitted.CVErrors,expected,AbsTol=2e-12);
            testCase.verifyGreaterThan(fitted.MemberWeights(2),fitted.MemberWeights(1));
        end
        function multiresponseModelsRetainTheirTargets(testCase)
            [X,y,Xtest] = data();
            fitted = patworks.regression.PredictionEnsemble(members());
            fitted = fitted.fit(X,[y 10*y]);
            testCase.verifySize(fitted.predictMembers(Xtest),[size(Xtest,1) 2 2]);
            testCase.verifySize(fitted.predict(Xtest),[size(Xtest,1) 2]);
        end
        function entireEnsembleFitsInsideOuterValidation(testCase)
            [X,y] = data();
            model = patworks.regression.PredictionEnsemble(members(),CVWeighting=true);
            folds = mod((1:size(X,1)).'-1,3)+1;
            result = patworks.modelSelection.crossValidate(model,X,y,FoldIDs=folds,Scoring="rmse");
            testCase.verifySize(result.OutOfFoldPredictions,size(y));
            testCase.verifyTrue(isfinite(result.MeanScore));
        end
        function groupedWeightCalibrationDoesNotSplitReplicates(testCase)
            [X,y] = data(); groups = repelem((1:12).',3);
            fitted = patworks.regression.PredictionEnsemble(members(), ...
                CVWeighting=true,GroupField="Batch");
            fitted = fitted.fit(X,y,Metadata=struct('Batch',groups));
            splits = fitted.WeightSplits;
            testCase.verifyEmpty(intersect(groups(splits(1).TrainIndices),groups(splits(1).TestIndices)));
        end
        function rejectsFittedChildrenAndContradictoryWeights(testCase)
            [X,y] = data(); values = members();
            values{1} = values{1}.fit(X,y);
            testCase.verifyError(@() patworks.regression.PredictionEnsemble(values), ...
                'patworks:modelSelection:FittedTemplate');
            testCase.verifyError(@() patworks.regression.PredictionEnsemble(members(), ...
                Weights=[1 -1]),'patworks:regression:EnsembleWeights');
            testCase.verifyError(@() patworks.regression.PredictionEnsemble(members(), ...
                Method="median",CVWeighting=true),'patworks:regression:EnsembleWeights');
        end
    end
end

function values = members()
    values = {patworks.regression.PLS(NumComponents=1,Scale=false), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)};
end

function [X,y,Xtest] = data()
    t = (1:36).'; scales = [10 5 3 1 .5 .2];
    X = cos(pi*(t-.5)*(1:6)/36).*scales;
    y = X(:,1)/10+5*X(:,3)/3;
    tt = (1.2:3.1:35).';
    Xtest = cos(pi*(tt-.5)*(1:6)/36).*scales;
end

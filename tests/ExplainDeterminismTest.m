classdef ExplainDeterminismTest < matlab.unittest.TestCase
    %ExplainDeterminismTest - Keep work arithmetic and reproducible random streams valid
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function integerRepeatCountsCannotSaturateThePreflightBudget(testCase)
            [predictor,readCount]=counter();
            testCase.verifyError(@() patworks.explain.permutationImportance( ...
                predictor,reshape(1:200,100,2),(1:100).', ...
                NumRepeats=uint8(3),MaxEvaluations=699), ...
                'patworks:explain:Budget');
            testCase.verifyEqual(readCount(),0);
        end
        function nestedAdvancingAugmentersCannotBecomePredictionGateways(testCase)
            X=cos((1:24).'*(1:4)/7); y=X(:,1)+.4*X(:,3);
            prefix=patworks.Pipeline({patworks.augmentation.AddNoise( ...
                Scale=.1,RandomState=13),patworks.preprocessing.StandardScaler()});
            fitted=fit(patworks.Pipeline({prefix, ...
                patworks.regression.PLS(NumComponents=2)}),X,y);
            before=fitted.Steps{1}.Steps{1}.getRandomState();
            testCase.verifyError(@() patworks.explain.PredictionGateway(fitted), ...
                'patworks:explain:StochasticPredictor');
            testCase.verifyEqual(fitted.Steps{1}.Steps{1}.getRandomState(),before);
        end
        function integerShapleyCountsKeepTheirExactWorkAndLinearTruth(testCase)
            result=patworks.explain.permutationShapley( ...
                @(X) X(:,1)+2*X(:,2),[1 2],[0 0;1 1], ...
                NumPermutations=uint8(3),MaxEvaluations=uint8(9));
            testCase.verifyEqual(result.Values,[.5 3],AbsTol=1e-12);
            testCase.verifyEqual(result.Work.PredictionRows,9);
        end
        function integerGridCountsKeepExactLinearPartialDependence(testCase)
            result=patworks.explain.partialDependence(@(X) 2*X, ...
                (0:5).',NumGridPoints=uint8(5),MaxEvaluations=uint8(30));
            testCase.verifyEqual(result.Grid,linspace(0,5,5).',AbsTol=1e-12);
            testCase.verifyEqual(result.PartialDependence,2*result.Grid,AbsTol=1e-12);
            testCase.verifyEqual(result.Work.PredictionRows,30);
        end
        function integerALEBinsKeepCountCenteredLinearEffects(testCase)
            result=patworks.explain.accumulatedLocalEffects(@(X) 2*X, ...
                [.5;1.5;2.5],NumBins=uint8(3),MaxEvaluations=uint8(6));
            testCase.verifyEqual(result.Effects, ...
                2*(result.BinCenters-mean(result.BinCenters)),AbsTol=1e-12);
            testCase.verifyEqual(result.BinCounts,ones(3,1));
            testCase.verifyEqual(result.Work.PredictionRows,6);
        end
    end
end
function [f,readCount]=counter()
    calls=0; f=@predict; readCount=@read;
    function y=predict(X), calls=calls+1; y=X(:,1); end
    function value=read(), value=calls; end
end

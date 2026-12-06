classdef ExplainEffectsTest < matlab.unittest.TestCase
    %ExplainEffectsTest - Check raw-coordinate ICE, PDP and local effects
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function linearPartialDependenceAndICEHaveKnownValues(testCase)
            X=[1 2;3 4;5 6]; grid=[0;2;7];
            result=patworks.explain.partialDependence(@(X) 2*X(:,1)+3*X(:,2), ...
                X,Feature=1,Grid=grid);
            testCase.verifyEqual(result.ICE,2*grid.'+3*X(:,2),AbsTol=1e-12);
            testCase.verifyEqual(result.PartialDependence,2*grid+3*mean(X(:,2)),AbsTol=1e-12);
            testCase.verifyEqual(result.Work.PredictionRows,9);
        end
        function partialDependenceChangesRawCoordinatesThroughThePipeline(testCase)
            X=[(1:20).',sin((1:20).')]; y=2*X(:,1)-X(:,2);
            pipe=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2,Scale=false)});
            fitted=pipe.fit(X,y);
            result=patworks.explain.partialDependence(fitted,X,Feature=1,Grid=[1;10]);
            altered=X; altered(:,1)=10;
            testCase.verifyEqual(result.ICE(:,2),fitted.predict(altered),AbsTol=1e-12);
        end
        function constantFeatureUsesOneGridAndZeroALE(testCase)
            X=[ones(6,1)*7,(1:6).'];
            pdp=patworks.explain.partialDependence(@(X) sum(X,2),X,Feature=1);
            ale=patworks.explain.accumulatedLocalEffects(@(X) sum(X,2),X,Feature=1);
            testCase.verifyEqual(pdp.Grid,7);
            testCase.verifyEqual(ale.Effects,0);
            testCase.verifyEqual(ale.BinCounts,6);
            testCase.verifyTrue(ale.ConstantFeature);
        end
        function linearALEUsesObservedBinWeightsForCentering(testCase)
            X=[(.5:1:3.5).',[1;5;-2;7]];
            result=patworks.explain.accumulatedLocalEffects( ...
                @(X) 2*X(:,1)+3*X(:,2),X,Feature=1,Edges=0:4);
            testCase.verifyEqual(result.Effects,[-3;-1;1;3],AbsTol=1e-12);
            testCase.verifyEqual(result.BinCounts,ones(4,1));
            testCase.verifyEqual(sum(result.BinCounts.*result.Effects),0,AbsTol=1e-12);
            testCase.verifyEqual(result.Work.PredictionRows,8);
        end
        function emptyALEBinsAreVisibleAndDisconnectedSegmentsAreCentered(testCase)
            X=[.5;3.5];
            result=patworks.explain.accumulatedLocalEffects(@(X) 2*X,X,Edges=0:4);
            testCase.verifyEqual(result.BinCounts,[1;0;0;1]);
            testCase.verifyTrue(all(isnan(result.Effects(2:3))));
            testCase.verifyEqual(result.Effects([1 4]),[0;0],AbsTol=1e-12);
            testCase.verifyTrue(result.HasGaps);
            testCase.verifyEqual(result.Segment,[1;0;0;2]);
        end
        function quantileTiesCollapseWithoutInventingEmptyEstimates(testCase)
            result=patworks.explain.accumulatedLocalEffects(@(X) X.^2, ...
                [0;0;0;1;1;2;2;2],NumBins=7);
            testCase.verifyTrue(all(diff(result.Edges)>0));
            testCase.verifyEqual(sum(result.BinCounts),8);
            testCase.verifyTrue(all(isfinite(result.Effects(result.BinCounts>0))));
        end
        function groupedCoordinatesRequireAnExplicitJointEffectDesign(testCase)
            X=ones(5,3);
            testCase.verifyError(@() patworks.explain.partialDependence( ...
                @(X) sum(X,2),X,Feature=1,VariableGroups={[1 2],3}), ...
                'patworks:explain:GroupedFeature');
            testCase.verifyError(@() patworks.explain.accumulatedLocalEffects( ...
                @(X) sum(X,2),X,Feature=1,VariableGroups={[1 2],3}), ...
                'patworks:explain:GroupedFeature');
        end
        function effectsHonorBudgetsBeforeCallbackAndPreserveRandomness(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            testCase.verifyError(@() patworks.explain.partialDependence( ...
                @forbidden,ones(5,2),Grid=[1;2;3],MaxEvaluations=14), ...
                'patworks:explain:Budget');
            testCase.verifyError(@() patworks.explain.accumulatedLocalEffects( ...
                @forbidden,(1:5).',MaxEvaluations=9), ...
                'patworks:explain:Budget');
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
    end
end
function y=forbidden(~) %#ok<STOUT>
    error('explaintest:UnexpectedPrediction','Budget must be checked first.');
end

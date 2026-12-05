classdef DOEDesirabilityTest < matlab.unittest.TestCase
    %DOEDesirabilityTest - Check bounded multiresponse candidate objectives
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function maximizeAndMinimizeUseKnownBoundedGeometricMean(testCase)
            [score,info]=patworks.doe.desirability([0 0;5 5;10 10], ...
                Goals=["maximize","minimize"],Bounds=[0 10;0 10]);
            testCase.verifyEqual(score,[0;.5;0],AbsTol=1e-14);
            testCase.verifyEqual(info.Individual,[0 1;.5 .5;1 0],AbsTol=1e-14);
        end
        function targetAndImportanceHaveExplicitMeaning(testCase)
            [score,info]=patworks.doe.desirability([2 5;4 5;6 5], ...
                Goals=["target","maximize"],Bounds=[2 6;0 10], ...
                Targets=[4 NaN],Importance=[1 3]);
            testCase.verifyEqual(info.Individual,[0 .5;1 .5;0 .5],AbsTol=1e-14);
            testCase.verifyEqual(score,[0;.5^.75;0],AbsTol=1e-14);
        end
        function candidateRankingUsesModelPredictionsAndStableTies(testCase)
            schema=patworks.doe.FactorSchema("Dose",Bounds=[0 10]);
            runs=table([0;5;10],VariableNames={'Dose'});
            model=patworks.doe.fitResponseSurface(schema,runs,[0 10;5 5;10 0]);
            result=patworks.doe.optimizeCandidates(model,runs, ...
                Goals=["maximize","maximize"],Bounds=[0 10;0 10],TopK=2);
            testCase.verifyEqual(result.SelectedIndices,[2;1]);
            testCase.verifyEqual(result.Desirability,[.5;0],AbsTol=1e-12);
            testCase.verifyFalse(result.GlobalOptimumCertified);
        end
        function constraintsAndCandidateBudgetAreEnforced(testCase)
            schema=patworks.doe.FactorSchema("Dose",Bounds=[0 10]);
            runs=table([0;5;10],VariableNames={'Dose'});
            model=patworks.doe.fitResponseSurface(schema,runs,[0;5;10]);
            result=patworks.doe.optimizeCandidates(model,runs, ...
                Goals="maximize",Bounds=[0 10], ...
                ConstraintFcn=@(r) r.Dose<=5);
            testCase.verifyEqual(result.SelectedIndices,2);
            testCase.verifyError(@() patworks.doe.optimizeCandidates( ...
                model,runs,Goals="maximize",Bounds=[0 10],MaxCandidates=2), ...
                'patworks:doe:CandidateBudget');
        end
        function targetOutsideBoundsIsRejected(testCase)
            testCase.verifyError(@() patworks.doe.desirability(5, ...
                Goals="target",Bounds=[0 10],Targets=12), ...
                'patworks:doe:DesirabilitySettings');
        end
    end
end

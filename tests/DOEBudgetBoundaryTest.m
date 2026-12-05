classdef DOEBudgetBoundaryTest < matlab.unittest.TestCase
    %DOEBudgetBoundaryTest - Bound actual optional-family run counts
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function sixFactorBoxBehnkenFitsItsActualFortyEightRunBudget(testCase)
            testCase.assumeTrue(~isempty(which('bbdesign')) && ...
                license('test','Statistics_Toolbox'));
            schema=patworks.doe.FactorSchema("Factor"+string(1:6), ...
                Bounds=repmat([-1 1],6,1));
            plan=patworks.doe.design(schema,Family="box-behnken", ...
                CenterPoints=0,MaxCandidates=50,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),48);
        end
        function aCapBelowTheActualBoxBehnkenSizeStillRejects(testCase)
            testCase.assumeTrue(~isempty(which('bbdesign')) && ...
                license('test','Statistics_Toolbox'));
            schema=patworks.doe.FactorSchema("Factor"+string(1:6), ...
                Bounds=repmat([-1 1],6,1));
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="box-behnken",CenterPoints=0,MaxCandidates=47), ...
                'patworks:doe:CandidateBudget');
        end
    end
end

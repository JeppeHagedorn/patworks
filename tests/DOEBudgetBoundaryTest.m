classdef DOEBudgetBoundaryTest < matlab.unittest.TestCase
    %DOEBudgetBoundaryTest - Bound the actual run counts of the classical families
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function sixFactorBoxBehnkenFitsItsActualFortyEightRunBudget(testCase)
            schema=patworks.doe.FactorSchema("Factor"+string(1:6), ...
                Bounds=repmat([-1 1],6,1));
            plan=patworks.doe.design(schema,Family="box-behnken", ...
                CenterPoints=0,MaxCandidates=50,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),48);
        end
        function aCapBelowTheActualBoxBehnkenSizeStillRejects(testCase)
            schema=patworks.doe.FactorSchema("Factor"+string(1:6), ...
                Bounds=repmat([-1 1],6,1));
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="box-behnken",CenterPoints=0,MaxCandidates=47), ...
                'patworks:doe:CandidateBudget');
        end
        function boxBehnkenBudgetUsesTheActualSize(testCase)
            % Box and Behnken (1960), Table 4, for 16 factors; 2k(k-1) runs for
            % 8 and 17. Above 16 factors the size is checked before the blocks
            % are listed.
            sizes=[8 16 17]; runs=[112 384 544];
            for index=1:numel(sizes)
                p=sizes(index);
                schema=patworks.doe.FactorSchema("Factor"+(1:p), ...
                    Bounds=repmat([-1 1],p,1));
                plan=patworks.doe.design(schema,Family="box-behnken", ...
                    MaxCandidates=runs(index),Randomize=false);
                testCase.verifyEqual(height(plan.PhysicalRuns),runs(index));
                testCase.verifyError(@() patworks.doe.design(schema, ...
                    Family="box-behnken",MaxCandidates=runs(index)-1), ...
                    'patworks:doe:CandidateBudget');
            end
        end
        function centralCompositeBudgetCountsCubeAndAxialRuns(testCase)
            schema=patworks.doe.FactorSchema(["A","B","C"]);
            plan=patworks.doe.design(schema,Family="central-composite", ...
                MaxCandidates=14,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),14);
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="central-composite",MaxCandidates=13), ...
                'patworks:doe:CandidateBudget');
        end
        function fractionalFactorialBudgetCountsBaseRuns(testCase)
            schema=patworks.doe.FactorSchema(["A","B","C","D"]);
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b c abc",MaxCandidates=8,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),8);
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="fractional-factorial",Generators="a b c abc",MaxCandidates=7), ...
                'patworks:doe:CandidateBudget');
            % 2^17 = 131072 runs exceed the default of 50000.
            letters=join(string(('a':'q').')," ");
            schema=patworks.doe.FactorSchema("Factor"+(1:17));
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="fractional-factorial",Generators=letters), ...
                'patworks:doe:CandidateBudget');
        end
    end
end

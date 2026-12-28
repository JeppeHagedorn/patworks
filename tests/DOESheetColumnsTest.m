classdef DOESheetColumnsTest < matlab.unittest.TestCase
    %DOESheetColumnsTest - One list of the run-sheet columns, in step with those who use them
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function listHoldsEveryColumnOfASheet(testCase)
            factors = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8]);
            plan = patworks.doe.design(factors, Family="full-factorial");
            plan.WholePlots = (1:height(plan.PhysicalRuns)).';
            sheet = patworks.doe.planRunSheet(plan);
            own = setdiff(string(sheet.Properties.VariableNames), factors.Names);
            names = patworks.doe.internal.sheetColumns();
            testCase.verifyTrue(all(ismember(own, names)), strjoin(own, " "));
            testCase.verifySize(names, [1 11]);
            testCase.verifyEqual(numel(unique(names)), 11);
        end
        function roundColumnsArePartOfTheList(testCase)
            rounds = patworks.doe.internal.sheetColumns("rounds");
            testCase.verifyEqual(rounds, ["RoundNumber", "State", "Note"]);
            testCase.verifyTrue(all(ismember(rounds, patworks.doe.internal.sheetColumns("all"))));
        end
        function factorsOfOlderPlansStillLoad(testCase)
            % FactorSchema refuses what it refused in 1.3.0 and nothing more.
            allowed = [patworks.doe.internal.sheetColumns("rounds"), "WholePlot"];
            for name = allowed
                schema = patworks.doe.FactorSchema([name, "pH"]);
                testCase.verifyEqual(schema.Names, [name, "pH"]);
            end
            for name = setdiff(patworks.doe.internal.sheetColumns(), allowed)
                testCase.verifyError(@() patworks.doe.FactorSchema([name, "pH"]), ...
                    'patworks:doe:FactorNames', name);
            end
        end
    end
end

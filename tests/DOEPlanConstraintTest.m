classdef DOEPlanConstraintTest < matlab.unittest.TestCase
    %DOEPlanConstraintTest - The condition stored in a plan reaches those who search
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        % --- The helper planConstraint ----------------------------------------
        function withoutAConditionThereIsNone(testCase)
            for input = {factors(), planWith([]), []}
                testCase.verifyEqual(patworks.doe.internal.planConstraint(input{1}), []);
                testCase.verifyEqual(patworks.doe.internal.planConstraint(input{1}, []), []);
            end
            old = rmfield(planWith([]), 'Region');           % a plan of 1.2.0
            testCase.verifyEqual(patworks.doe.internal.planConstraint(old), []);
        end
        function oneConditionComesBackUnchanged(testCase)
            stored = @(runs) runs.Temperature + 10*runs.pH <= 140;
            extra = @(runs) runs.pH <= 7;
            plan = planWith(stored);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan), stored);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan, []), stored);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan, plan.Region.ConstraintFcn), stored);
            for input = {factors(), planWith([]), []}
                testCase.verifyEqual(patworks.doe.internal.planConstraint(input{1}, extra), extra);
            end
        end
        function bothConditionsMustHold(testCase)
            plan = planWith(@(runs) runs.Temperature + 10*runs.pH <= 140);
            both = patworks.doe.internal.planConstraint(plan, @(runs) runs.pH <= 7);
            % Allowed by both, broken: the first, the second, both.
            runs = table([60; 80; 41; 80], [6; 7; 8; 8], VariableNames=["Temperature", "pH"]);
            testCase.verifyEqual(both(runs), [true; false; false; false]);
            testCase.verifyEqual(both(runs(1, :)), true);
            testCase.verifyEqual(both(runs([], :)), true(0, 1));

            region = patworks.doe.internal.regionPoints(plan.Schema, both);
            settings = plan.Schema.decode(array2table([region.Grid; region.Sample], ...
                VariableNames=plan.Schema.Names));
            testCase.verifyGreaterThan(height(settings), 1000);
            testCase.verifyLessThanOrEqual(max(settings.Temperature + 10*settings.pH), 140 + 1e-9);
            testCase.verifyLessThanOrEqual(max(settings.pH), 7 + 1e-9);
        end
        function bothConditionsSurviveSaving(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = planWith(@(runs) runs.Temperature <= 60);
            plan.Region.ConstraintFcn = patworks.doe.internal.planConstraint(plan, @(runs) runs.pH <= 7);
            save(fullfile(folder, 'plan.mat'), 'plan');
            loaded = load(fullfile(folder, 'plan.mat'));
            constraint = patworks.doe.internal.planConstraint(loaded.plan);
            runs = table([60; 61; 60], [7; 7; 8], VariableNames=["Temperature", "pH"]);
            testCase.verifyEqual(constraint(runs), [true; false; false]);
        end
        function aLostConditionIsNotPassedOver(testCase)
            % A plan of 1.2.0 records only that there was a condition; a plan
            % read from a text record holds no function.
            stored = @(runs) runs.pH <= 7;
            old = rmfield(planWith(stored), 'Region');
            text = planWith(stored);
            text.Region.ConstraintFcn = "@(runs)runs.pH<=7";
            for plan = {old, text}
                testCase.verifyError(@() patworks.doe.internal.planConstraint(plan{1}), ...
                    'patworks:doe:Constraint');
                testCase.verifyEqual(patworks.doe.internal.planConstraint(plan{1}, stored), stored);
            end
        end
        function wrongInputsAreRefused(testCase)
            plan = planWith(@(runs) runs.pH <= 7);
            for wrong = {5, "plan", struct('Setting', 1), [plan, plan]}
                testCase.verifyError(@() patworks.doe.internal.planConstraint(wrong{1}), ...
                    'patworks:doe:PlanInput');
            end
            testCase.verifyError(@() patworks.doe.internal.planConstraint(plan, "pH <= 7"), ...
                'patworks:doe:Constraint');
            both = patworks.doe.internal.planConstraint(plan, @(runs) runs.Temperature.' <= 60);
            testCase.verifyError(@() both(plan.PhysicalRuns), 'patworks:doe:Constraint');
        end
        function factorsMustBeThoseOfTheModel(testCase)
            stored = @(runs) runs.pH <= 7;
            plan = planWith(stored);
            % Other bounds, units and order are no obstacle: names decide.
            same = patworks.doe.FactorSchema(["pH", "Temperature"], Bounds=[5 7; 40 90], Units=["", "degC"]);
            testCase.verifyEqual(patworks.doe.internal.planConstraint(plan, [], same), stored);
            testCase.verifyEqual(patworks.doe.internal.planConstraint([], [], same), []);
            other = patworks.doe.FactorSchema(["Time", "pH"]);
            for input = {plan, plan.Schema}
                testCase.verifyError(@() patworks.doe.internal.planConstraint(input{1}, [], other), ...
                    'patworks:doe:SchemaMismatch');
            end
        end

        % --- Functions that take a plan ---------------------------------------
        function bestSettingKeepsTheConditionOfThePlan(testCase)
            % Yield rises with both factors, up to 100 at (80, 8). On the line
            % of the condition it is highest, 90, at (80, 6).
            [plan, model] = planAndModel(@(runs) runs.Temperature + 10*runs.pH <= 140 + 1e-9);
            best = patworks.doe.findBestSetting(model, Goals="maximize");
            testCase.verifyEqual(best.Setting{:, :}, [80 8]);
            best = patworks.doe.findBestSetting(model, Goals="maximize", Plan=plan);
            testCase.verifyLessThanOrEqual(best.Setting.Temperature + 10*best.Setting.pH, 140 + 1e-9);
            testCase.verifyEqual(best.Predicted, 90, AbsTol=1e-3);
            testCase.verifyEqual(best.Setting{:, :}, [80 6], AbsTol=1e-6);
            % One more condition: both hold.
            extra = @(runs) runs.Temperature <= 70;
            best = patworks.doe.findBestSetting(model, Goals="maximize", Plan=plan, ConstraintFcn=extra);
            testCase.verifyEqual(best.Setting{:, :}, [70 7], AbsTol=1e-6);
            % Without Plan the result is that of ConstraintFcn alone.
            stored = plan.Region.ConstraintFcn;
            testCase.verifyEqual( ...
                patworks.doe.findBestSetting(model, Goals="maximize", Plan=plan), ...
                patworks.doe.findBestSetting(model, Goals="maximize", ConstraintFcn=stored));
            other = patworks.doe.FactorSchema(["Time", "pH"]);
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", Plan=other), ...
                'patworks:doe:SchemaMismatch');
            testCase.verifyError(@() patworks.doe.findBestSetting(model, Goals="maximize", Plan=3), ...
                'patworks:doe:PlanInput');
        end
        function regionKeepsTheConditionOfThePlan(testCase)
            stored = @(runs) runs.Temperature + 10*runs.pH <= 140 + 1e-9;
            extra = @(runs) runs.Temperature <= 70;
            [plan, model] = planAndModel(stored);
            region = patworks.doe.goalRegion(model, Limits=[80 Inf], GridSize=21, Plan=plan);
            testCase.verifyEqual(region.Feasible(:), stored(region.Settings));
            same = patworks.doe.goalRegion(model, Limits=[80 Inf], GridSize=21, ConstraintFcn=stored);
            testCase.verifyEqual([region.SliceShare, region.RegionShare], [same.SliceShare, same.RegionShare]);
            region = patworks.doe.goalRegion(model, Limits=[80 Inf], GridSize=21, Plan=plan, ...
                ConstraintFcn=extra, IncludeRegionShare=false);
            testCase.verifyEqual(region.Feasible(:), stored(region.Settings) & extra(region.Settings));
            old = plan;
            old.Region.ConstraintFcn = "@(runs)runs.pH<=7";
            testCase.verifyError(@() patworks.doe.goalRegion(model, Limits=[80 Inf], Plan=old), ...
                'patworks:doe:Constraint');
        end
    end
end

function [plan, model] = planAndModel(constraint)
    % A plan with a condition and a model that needs no plan of its own: yield
    % 100 - (80 - Temperature) - 5*(8 - pH).
    plan = planWith(constraint);
    runs = table([40; 80; 40; 80; 60], [5; 5; 8; 8; 6.5], VariableNames=["Temperature", "pH"]);
    yield = 100 - (80 - runs.Temperature) - 5*(8 - runs.pH);
    model = patworks.doe.fitResponseSurface(factors(), runs, yield);
end

function schema = factors()
    schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[40 80; 5 8]);
end

function plan = planWith(constraint)
    plan = patworks.doe.design(factors(), Family="full-factorial", ConstraintFcn=constraint);
end

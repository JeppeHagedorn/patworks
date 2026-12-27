classdef DOEPredictionErrorTest < matlab.unittest.TestCase
    %DOEPredictionErrorTest - Check the share of the region that a plan predicts well
    %   doe_windows_reference.json comes from an independent Python
    %   implementation that draws the same points; the other expected values are
    %   closed forms.
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(folder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
            testCase.Reference = jsondecode(fileread( ...
                fullfile(folder, 'fixtures', 'doe_windows_reference.json')));
        end
    end
    methods (Test)
        function matchesReferenceCurves(testCase)
            cases = testCase.Reference.Precision;
            testCase.assertNumElements(cases, 4);
            for k = 1:numel(cases)
                item = cases(k);
                schema = codedSchema(size(item.Runs, 2));
                if contains(item.Name, "mixture"), schema = doetest.mixtureSchema(); end
                result = patworks.doe.predictionError(planOf(schema, item.Runs, item.Model));
                testCase.verifyEqual(result.Share, (0:100).'/100, AbsTol=1e-15);
                testCase.verifyEqual(result.StandardError(1:100), item.StandardError(1:100), ...
                    item.Name, RelTol=1e-9);
                testCase.verifyEqual(result.Source, "sampled", item.Name);
                testCase.verifyEqual(result.NumPoints, 20000, item.Name);
            end
        end
        function closedForms(testCase)
            % One factor, two runs: the variance (1+x^2)/2 grows from the
            % middle. Two factors: (1+a^2+b^2)/4, equal on circles that fit the
            % square up to a share of pi/4.
            line = patworks.doe.predictionError(planOf(codedSchema(1), [-1; 1], "linear"));
            testCase.verifyEqual(line.StandardError, sqrt((1 + line.Share.^2)/2), AbsTol=0.002);
            square = patworks.doe.predictionError( ...
                planOf(codedSchema(2), [-1 -1; 1 -1; -1 1; 1 1], "linear"));
            inside = square.Share <= 0.78;
            testCase.verifyEqual(square.StandardError(inside), ...
                sqrt((1 + 4*square.Share(inside)/pi)/4), AbsTol=0.002);
            testCase.verifyEqual(square.LargestError, sqrt(3)/2, RelTol=1e-12);
            testCase.verifyEqual(square.AverageError, sqrt(5/12), RelTol=1e-12);
        end
        function scalesWithScatter(testCase)
            plan = patworks.doe.design(doetest.processSchema(), CenterPoints=2);
            one = patworks.doe.predictionError(plan);
            some = patworks.doe.predictionError(plan, ResidualSD=0.4);
            testCase.verifyEqual([one.ResidualSD some.ResidualSD], [1 0.4]);
            for name = ["StandardError", "AverageError", "LargestError"]
                testCase.verifyEqual(some.(name), 0.4*one.(name), RelTol=1e-12);
            end
        end
        function averageAgreesWithDiagnostics(testCase)
            schema = doetest.processSchema();
            below = @(runs) runs.Temperature + 10*runs.pH <= 130;
            plans = {patworks.doe.design(schema, CenterPoints=2), ...
                patworks.doe.design(schema, Family="d-optimal", NumRuns=6, ConstraintFcn=below, NumStarts=2), ...
                patworks.doe.design(doetest.mixtureSchema(), Family="mixture"), ...
                patworks.doe.design(schema, Family="d-optimal", NumRuns=8, NumStarts=2, ...
                HardToChange="Temperature", NumWholePlots=4)};
            for k = 1:numel(plans)
                result = patworks.doe.predictionError(plans{k});
                expected = plans{k}.Diagnostics;
                testCase.verifyEqual(result.AverageError^2, expected.AveragePredictionVariance, RelTol=1e-10);
                testCase.verifyEqual(result.LargestError^2, expected.MaxPredictionVariance, RelTol=1e-10);
                testCase.verifyEqual(result.StandardError(end), result.LargestError);
                testCase.verifyTrue(issorted(result.StandardError));
                % The points agree with the exact average.
                testCase.verifyEqual(mean(result.StandardError.^2), result.AverageError^2, RelTol=0.03);
            end
        end
        function hardToChangeFactorCostsPrecision(testCase)
            % A changes between four groups of two runs, B inside each. With the
            % scatter between groups as large as that between runs the constant
            % and A have variance (1 + 1/2)/4 = 3/8, B has 1/8.
            schema = codedSchema(2);
            plan = patworks.doe.design(schema, Replicates=2, HardToChange="X1", ...
                WholePlots=[1; 2; 1; 2; 3; 4; 3; 4]);
            points = array2table([0 0; 0 1; 1 0; 1 1], VariableNames=["X1", "X2"]);
            result = patworks.doe.predictionError(plan, PredictionRuns=points);
            testCase.verifyEqual(result.StandardError([26 51 76 101]), ...
                sqrt([3/8; 4/8; 6/8; 7/8]), RelTol=1e-10);
        end
        function rankDeficientIsNaN(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Model="quadratic");
            result = patworks.doe.predictionError(plan);
            testCase.verifyEqual(result.StandardError, NaN(101, 1));
            testCase.verifyEqual([result.AverageError result.LargestError], [NaN NaN]);
            testCase.verifyEqual(result.Share(end), 1);
        end
        function predictionRuns(testCase)
            schema = codedSchema(2);
            names = ["X1", "X2"];
            plan = patworks.doe.design(schema);
            result = patworks.doe.predictionError(plan, ...
                PredictionRuns=array2table([0 0], VariableNames=names));
            testCase.verifyEqual(result.StandardError, repmat(0.5, 101, 1), AbsTol=1e-12);
            testCase.verifyEqual([result.AverageError result.LargestError], [0.5 0.5], AbsTol=1e-12);
            testCase.verifyEqual(result.Source, "prediction-runs");
            testCase.verifyEqual(result.NumPoints, 1);

            % Variances 0.25, 0.5, 0.75 and 0.375, in this order.
            runs = array2table([0 0; 1 0; 1 1; 0.5 0.5], VariableNames=names);
            given = patworks.doe.predictionError(plan, PredictionRuns=runs);
            testCase.verifyEqual(given.StandardError([1 26 27 76 77 101]), ...
                sqrt([0.25; 0.25; 0.375; 0.5; 0.75; 0.75]), AbsTol=1e-12);
            testCase.verifyEqual(given.AverageError, sqrt(1.875/4), AbsTol=1e-12);
            testCase.verifyEqual(given.LargestError, sqrt(0.75), AbsTol=1e-12);
            stored = patworks.doe.predictionError( ...
                patworks.doe.design(schema, PredictionRuns=runs));
            testCase.verifyEqual(stored.StandardError, given.StandardError, AbsTol=1e-12);
            testCase.verifyEqual(stored.Source, given.Source);
        end
        function openingPlan(testCase)
            % The I-optimal plan of 17 runs for three factors.
            item = testCase.Reference.Opening;
            result = patworks.doe.predictionError( ...
                planOf(codedSchema(3), item.CodedRuns, "quadratic"));
            testCase.verifyEqual(result.StandardError(1:100), item.StandardError(1:100), RelTol=1e-9);
            testCase.verifyEqual(result.AverageError^2, item.AveragePredictionVariance, RelTol=1e-9);
            testCase.verifyEqual(result.LargestError^2, item.MaxPredictionVariance, RelTol=1e-9);
        end
        function wrongInputsAreRefused(testCase)
            plan = patworks.doe.design(doetest.processSchema());
            testCase.verifyError(@() patworks.doe.predictionError(plan, ResidualSD=0), ...
                'MATLAB:validators:mustBePositive');
            outside = table(100, 5, VariableNames=["Temperature", "pH"]);
            testCase.verifyError(@() patworks.doe.predictionError(plan, PredictionRuns=outside), ...
                'patworks:doe:FactorBounds');
        end
    end
end

function schema = codedSchema(numFactors)
    schema = patworks.doe.FactorSchema("X" + (1:numFactors));
end

function plan = planOf(schema, runs, model)
    % A plan with exactly these runs.
    runs = array2table(runs, VariableNames=cellstr(schema.Names));
    plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=height(runs), ...
        ForcedRuns=runs, Model=model);
end

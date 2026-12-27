classdef DOEConfirmRunsTest < matlab.unittest.TestCase
    %DOEConfirmRunsTest - Check new runs against the range the model gives them
    %   The ranges of a simulated process come from doe_windows_reference.json,
    %   an independent Python implementation. The others are closed forms.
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
        function rangesMatchTheReference(testCase)
            [model, setting] = exampleModel(testCase.Reference);
            expected = testCase.Reference.Confirm;
            runs = {[88 1.2], [88 1.2; 90 1.25; 89 1.3]};
            for k = 1:2
                result = patworks.doe.confirmRuns(model, setting, runs{k}, ...
                    ResponseNames=["Yield", "Impurity"]);
                testCase.verifyEqual(result.Response, ["Yield"; "Impurity"]);
                testCase.verifyEqual(result.NumRuns, repmat(expected.NumRuns(k), 2, 1));
                testCase.verifyEqual(result.Mean, mean(runs{k}, 1).', RelTol=1e-14);
                testCase.verifyEqual(result.Predicted, expected.Predicted, RelTol=1e-9);
                testCase.verifyEqual(result.Upper - result.Predicted, expected.HalfWidth(k, :).', ...
                    RelTol=1e-9);
                testCase.verifyEqual(result.Predicted - result.Lower, expected.HalfWidth(k, :).', ...
                    RelTol=1e-9);
                testCase.verifyEqual(result.Inside, [true; true]);
            end
            testCase.verifySubstring(char(result.Properties.Description), 'does not prove');
        end
        function averageOfThreeIsJudgedMoreStrictlyThanOneRun(testCase)
            % 1.5 above the prediction: inside for one run, outside for three.
            [model, setting] = exampleModel(testCase.Reference);
            y = testCase.Reference.Confirm.Predicted.' + [1.5 0];
            one = patworks.doe.confirmRuns(model, setting, y);
            three = patworks.doe.confirmRuns(model, setting, y + [-0.1 0; 0 0; 0.1 0]);
            testCase.verifyEqual(one.Inside, [true; true]);
            testCase.verifyEqual(three.Inside, [false; true]);
            testCase.verifyEqual(three.Mean, one.Mean, RelTol=1e-12);
            testCase.verifyEqual(one.Response, ["Y1"; "Y2"]);
            % A higher level gives a wider range.
            wide = patworks.doe.confirmRuns(model, setting, y + [-0.1 0; 0 0; 0.1 0], Confidence=0.99);
            testCase.verifyLessThan(wide.Lower, three.Lower);
            testCase.verifyTrue(wide.Inside(1));
        end
        function oneRunGivesTheRangeOfPredict(testCase)
            [model, setting] = exampleModel(testCase.Reference);
            result = patworks.doe.confirmRuns(model, setting, [88 1.2], Confidence=0.9);
            [predicted, lower, upper] = model.predict(setting, Interval="prediction", Confidence=0.9);
            testCase.verifyEqual(result{:, ["Predicted", "Lower", "Upper"]}, [predicted; lower; upper].');
        end
        function missingValuesCountPerResponse(testCase)
            [model, setting] = exampleModel(testCase.Reference);
            half = testCase.Reference.Confirm.HalfWidth;
            result = patworks.doe.confirmRuns(model, setting, [88 NaN; 89 1.2; 90 NaN]);
            testCase.verifyEqual(result.NumRuns, [3; 1]);
            testCase.verifyEqual(result.Mean, [89; 1.2], RelTol=1e-14);
            testCase.verifyEqual(result.Upper - result.Predicted, [half(2, 1); half(1, 2)], RelTol=1e-9);
            % A response without values is not confirmed.
            result = patworks.doe.confirmRuns(model, setting, [88 NaN; 89 NaN]);
            testCase.verifyEqual(result.NumRuns, [2; 0]);
            testCase.verifyEqual(result{2, ["Mean", "Lower", "Upper"]}, NaN(1, 3));
            testCase.verifyEqual(result.Inside, [true; false]);
            testCase.verifyEqual(result.Predicted, testCase.Reference.Confirm.Predicted, RelTol=1e-9);
            result = patworks.doe.confirmRuns(model, setting, zeros(0, 2));
            testCase.verifyEqual(result.NumRuns, [0; 0]);
            testCase.verifyEqual(result.Inside, [false; false]);
        end
        function severalModelsAndWholePlots(testCase)
            % The new runs share one new whole plot.
            plots = repelem((1:6).', 4);
            a = repelem([-1; 1; 1; -1; 1; -1], 4);
            b = repmat([-1; 1; 1; -1], 6, 1);
            shift = [.9; -.8; .5; -1.1; .7; .4];
            y = 10 + a + 2*b + shift(plots) + .2*sin(2.3*(1:24).');
            schema = patworks.doe.FactorSchema(["A", "B"]);
            runs = table(a, b, VariableNames={'A', 'B'});
            split = patworks.doe.fitResponseSurface(schema, runs, y, Model="interactions", ...
                WholePlots=plots);
            plain = patworks.doe.fitResponseSurface(schema, runs, y);
            parts = split.VarianceComponents.Variance;
            testCase.assertGreaterThan(parts(1), 0);
            setting = table(1, 0, VariableNames={'A', 'B'});
            result = patworks.doe.confirmRuns({split, plain}, setting, [11 11; 11.2 11.2; 11.1 NaN]);
            testCase.verifyEqual(result.NumRuns, [3; 2]);
            % Balanced data: the variance is a combination of the two mean
            % squares, with the degrees of freedom of Satterthwaite.
            plotSquare = parts(2) + 4*parts(1); runSquare = parts(2);
            forPlots = 1/12 + 1/4; forRuns = 1/3 - 1/4;
            variance = forPlots*plotSquare + forRuns*runSquare;
            df = variance^2/((forPlots*plotSquare)^2/4 + (forRuns*runSquare)^2/16);
            half = patworks.doe.internal.tCritical(0.05, df)*sqrt(variance);
            testCase.verifyEqual(result.Upper(1) - result.Predicted(1), half, RelTol=1e-6);
            % Independent runs: h = 1/24 + 1/24 at A = 1, B = 0.
            half = patworks.doe.internal.tCritical(0.05, 21)*sqrt(plain.ResidualVariance*(1/12 + 1/2));
            testCase.verifyEqual(result.Upper(2) - result.Predicted(2), half, RelTol=1e-10);
        end
        function saturatedModelConfirmsNothing(testCase)
            runs = table([20; 80; 20], [4; 4; 8], VariableNames={'Temperature', 'pH'});
            model = patworks.doe.fitResponseSurface(doetest.processSchema(), runs, [1; 2; 3]);
            result = patworks.doe.confirmRuns(model, runs(2, :), [2 2 2]);
            testCase.verifyEqual(result.NumRuns, 3);
            testCase.verifyEqual(result.Predicted, 2, AbsTol=1e-12);
            testCase.verifyEqual([result.Lower, result.Upper], [NaN NaN]);
            testCase.verifyFalse(result.Inside);
        end
        function wrongInputsAreRefused(testCase)
            [model, setting] = exampleModel(testCase.Reference);
            call = @(varargin) patworks.doe.confirmRuns(model, varargin{:});
            testCase.verifyError(@() call([setting; setting], [88 1.2]), 'patworks:doe:NewRuns');
            testCase.verifyError(@() call([60 6.5 40], [88 1.2]), 'patworks:doe:NewRuns');
            testCase.verifyError(@() call(setting, [88; 1.2]), 'patworks:doe:ResponseSize');
            testCase.verifyError(@() call(setting, [88 Inf]), 'patworks:doe:ResponseSize');
            testCase.verifyError(@() call(setting, [88 1.2], 'ResponseNames', "Yield"), ...
                'patworks:doe:ResponseSize');
            testCase.verifyError(@() call(setting(:, 1:2), [88 1.2]), 'patworks:doe:FactorNames');
            setting.pH = 9;
            testCase.verifyError(@() call(setting, [88 1.2]), 'patworks:doe:FactorBounds');
            testCase.verifyError(@() patworks.doe.confirmRuns([], setting, 1), ...
                'patworks:doe:InvalidModels');
        end
    end
end

function [model, setting] = exampleModel(reference)
    example = reference.Example;
    names = reshape(cellstr(example.FactorNames), 1, []);
    schema = patworks.doe.FactorSchema(string(names), Bounds=example.Bounds);
    model = patworks.doe.fitResponseSurface(schema, ...
        array2table(example.PhysicalRuns, VariableNames=names), example.Responses, Model="quadratic");
    setting = array2table(reference.Confirm.Physical.', VariableNames=names);
end

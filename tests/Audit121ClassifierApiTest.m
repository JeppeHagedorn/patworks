classdef Audit121ClassifierApiTest < matlab.unittest.TestCase
    %Audit121ClassifierApiTest - Fixes to classifier, PLS and pipeline diagnostics
    %   One test per finding of the audit of 1.2.0. The three classes are
    %   far apart, so the expected label of every row is the label supplied;
    %   the other expected values are literals or least-squares closed forms.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function diagnosticsKeepCellLabelsInOneStruct(testCase)
            % A cell array of labels made struct() build one struct per
            % class (or fail), which also broke predict of SIMCA and SVMDA.
            [X, labels] = classData();
            n = size(X, 1);
            names = ["alpha"; "beta"; "gamma"];
            simca = patworks.classification.SIMCA(NumComponents=1, ...
                PredictionRule="mostprobable", NJobs=1);
            models = {simca, patworks.classification.SVMDA(NJobs=1), ...
                patworks.classification.DiscriminantAnalysis()};
            perSample = {'NearestClass', '', 'Labels'};
            for k = 1:numel(models)
                name = string(class(models{k}));
                model = fit(models{k}, X, labels);
                for rows = {1:n, n}
                    data = diagnostics(model, X(rows{1}, :));
                    testCase.assertTrue(isstruct(data) && isscalar(data), name);
                    testCase.verifyTrue(iscellstr(data.Classes), name);
                    testCase.verifyEqual(string(data.Classes(:)), names, name);
                    if ~isempty(perSample{k})
                        testCase.verifyEqual(data.(perSample{k}), labels(rows{1}), name);
                    end
                end
                testCase.verifyEqual(predict(model, X), labels, name);
            end

            plsda = fit(patworks.classification.PLSDA(NumComponents=2), X, labels);
            for rows = {1:n, n}
                data = diagnostics(plsda, X(rows{1}, :));
                testCase.assertTrue(isstruct(data) && isscalar(data));
                testCase.verifyEqual(data.Predictions, labels(rows{1}));
                testCase.verifySize(data.Scores, [numel(rows{1}), 2]);
            end
        end

        function pipelineDiagnosticsKeepCellPredictions(testCase)
            % KNN has no diagnostics method: the pipeline returns the
            % predictions itself, and labels are never read as responses.
            [X, labels, codes] = classData();
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.classification.KNN(NumNeighbors=3)});
            fitted = fit(template, X, labels);
            data = diagnostics(fitted, X);
            testCase.assertTrue(isstruct(data) && isscalar(data));
            testCase.verifyEqual(data.Predictions, labels);
            testCase.verifyEqual(data.Predictions, predict(fitted, X));
            testCase.verifyTrue(isequaln(diagnostics(fitted, X, labels), data));

            numbered = fit(template, X, codes);
            data = diagnostics(numbered, X, codes);
            testCase.verifyEqual(data.Predictions, codes);
            testCase.verifyEmpty(data.Residuals);
            testCase.verifyEmpty(data.Metrics);
        end

        function plsdaDiagnosticsIgnoreLabels(testCase)
            [X, labels, codes] = classData();
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.classification.PLSDA(NumComponents=2)});
            given = {labels, string(labels), codes};
            for k = 1:numel(given)
                fitted = fit(template, X, given{k});
                expected = diagnostics(fitted, X);
                testCase.assertTrue(isstruct(expected) && isscalar(expected));
                actual = diagnostics(fitted, X, given{k}, Metadata=struct('XAxis', 1:size(X, 2)));
                testCase.verifyTrue(isequaln(actual, expected), class(given{k}));
                testCase.verifyEmpty(actual.Residuals);
                testCase.verifyEmpty(actual.Metrics);
            end
        end

        function simcaDiagnosticsAcceptLabels(testCase)
            [X, labels, codes] = classData();
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.classification.SIMCA(NumComponents=1, NJobs=1)});
            metadata = struct('XAxis', 1:size(X, 2));
            given = {labels, string(labels), codes};
            for k = 1:numel(given)
                fitted = fit(template, X, given{k});
                expected = diagnostics(fitted, X);
                testCase.assertTrue(isstruct(expected) && isscalar(expected));
                testCase.verifySize(expected.Membership, [size(X, 1), 3]);
                testCase.verifyTrue(isequaln(diagnostics(fitted, X, given{k}), expected), class(given{k}));
                testCase.verifyTrue(isequaln( ...
                    diagnostics(fitted, X, given{k}, Metadata=metadata), expected), class(given{k}));
                testCase.verifyTrue(isequaln( ...
                    diagnostics(fitted, X, Metadata=metadata), expected), class(given{k}));
            end
        end

        function multiBlockDiagnosticsKeepFloatIDs(testCase)
            % The response is a linear function of the joined columns, so a
            % PLS with all three components reproduces it.
            t = linspace(-1.4, 1.5, 12).';
            y = 2*t + 0.5*t.^2 - t.^3;
            ids = (101.5:112.5).';
            blocks.nir = struct('Data', [t, t.^2], 'SampleIDs', ids);
            blocks.raman = struct('Data', flipud(t.^3), 'SampleIDs', flipud(ids));
            template = patworks.regression.MultiBlockRegressor( ...
                Estimator=patworks.regression.PLS(NumComponents=3));
            fitted = fit(template, blocks, y);

            data = diagnostics(fitted, blocks, y);
            testCase.assertTrue(isstruct(data) && isscalar(data));
            expected = ["101.5"; "102.5"; "103.5"; "104.5"; "105.5"; "106.5"; ...
                "107.5"; "108.5"; "109.5"; "110.5"; "111.5"; "112.5"];
            testCase.verifyEqual(data.SampleIDs, expected);
            testCase.verifyEqual(fitted.TrainingSampleIDs, expected);
            testCase.verifyEqual(data.Predictions, y, AbsTol=1e-9);
            testCase.verifyEqual(data.Residuals, zeros(12, 1), AbsTol=1e-9);
        end

        function scoreIsUndefinedWithOnePositiveWeight(testCase)
            % One sample has no variance to explain; before, the score was 1
            % or 0, by whether the prediction equalled the reference exactly.
            X = (1:6).';
            y = [1; 3; 2; 5; 4; 6];
            model = fit(patworks.regression.PLS(NumComponents=1), X, y);
            single = [1; 0; 0; 0; 0; 0];
            value = testCase.verifyWarning(@() score(model, X, y, SampleWeights=single), ...
                'patworks:regression:UndefinedR2');
            testCase.verifyTrue(isnan(value));
            value = testCase.verifyWarning( ...
                @() score(model, X, predict(model, X), SampleWeights=single), ...
                'patworks:regression:UndefinedR2');
            testCase.verifyTrue(isnan(value));

            % Two samples: 1 - SSE/SST of those rows about their own mean,
            % with the predictions of the least-squares line.
            design = [ones(6, 1), X];
            fittedLine = design*(design\y);
            expected = 1 - sum((y(1:2) - fittedLine(1:2)).^2)/sum((y(1:2) - mean(y(1:2))).^2);
            value = testCase.verifyWarningFree( ...
                @() score(model, X, y, SampleWeights=[1; 1; 0; 0; 0; 0]));
            testCase.verifyEqual(value, expected, RelTol=1e-10);
        end
    end
end

function [X, labels, codes] = classData()
    % Eight noisy copies of a rising, a falling and a peaked spectrum, with
    % the classes interleaved; the names are sorted as the codes.
    stream = RandStream('mt19937ar', 'Seed', 1210);
    codes = repmat([3; 1; 2], 8, 1);
    names = {'alpha'; 'beta'; 'gamma'};
    labels = names(codes);
    shapes = [linspace(0, 1, 6); linspace(1, 0, 6); 0 0.5 1 1 0.5 0];
    X = 1 + shapes(codes, :) + 0.02*randn(stream, numel(codes), 6);
end

classdef Audit121DiagnosticsTest < matlab.unittest.TestCase
    %Audit121DiagnosticsTest - Fixes to CooksDistance and summarizeWorkflow after 1.2.0
    %   CooksDistance(Method="refit") accepts SpectralData and gives every
    %   deleted fit the sample IDs of its own rows; summarizeWorkflow passes
    %   on the error the model raises and accepts a function-handle scorer.
    %   Expected values are closed forms, deletion loops written out here,
    %   or the numeric call form, which NativeCooksDistanceTest pins.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function cooksRefitAcceptsSpectralData(testCase)
            % The SampleIDs a SpectralData carries are one per row; they
            % used to stop every refit with InfluenceMetadata.
            [X, y] = calibrationData();
            d = patworks.SpectralData(X, Axis=1100 + 10*(1:size(X, 2)), AxisUnits="nm", Y=y);
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            template = patworks.outliers.CooksDistance(model, Method="refit", NJobs=1);

            fromData = fit(template, d);
            fromMatrix = fit(template, X, y);

            testCase.verifyTrue(all(fromData.Statistics.RefitStatus == "ok", 'all'));
            testCase.verifyTrue(all(isfinite(fromData.Statistics.CooksDistance), 'all'));
            testCase.verifyEqual(fromData.Statistics.CooksDistance, ...
                fromMatrix.Statistics.CooksDistance, RelTol=1e-12);
            testCase.verifyEqual(fromData.CriticalValue, 4/size(X, 1), RelTol=1e-12);
            testCase.verifyEqual(fromData.CriticalValue, fromMatrix.CriticalValue, RelTol=1e-12);

            expected = fromMatrix.Statistics.CooksDistance;
            testCase.verifyEqual(predictResiduals(fromData, d), expected, RelTol=1e-12);
            testCase.verifyEqual(predictResiduals(fromData, X, y), expected, RelTol=1e-12);
            testCase.verifyEqual(predictResiduals(fromMatrix, X, y), expected, RelTol=1e-12);
            testCase.verifyEqual(fitPredictResiduals(template, d), expected, RelTol=1e-12);
            testCase.verifyEqual(predict(fromData, d), predict(fromMatrix, X, y));
            testCase.verifyEqual(fitPredict(template, d), predict(fromMatrix, X, y));
        end

        function cooksRefitGivesAPrefixTheIDsOfItsRows(testCase)
            % GLSW(Mode="grouped") reads one Metadata.SampleIDs per fitted
            % row. Reference: the deletion loop written out, with the IDs of
            % the kept rows, and D = sum(change^2)/(p*s^2) with p = 3 (two
            % LVs and the intercept) and s^2 = SSE/(n - p).
            [X, y, ids] = calibrationData();
            d = patworks.SpectralData(X, Y=y, SampleIDs=ids);
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.GLSW(Mode="grouped", Alpha=0.5), ...
                patworks.regression.PLS(NumComponents=2, Scale=false)});
            model = fit(pipe, d);

            detector = fit(patworks.outliers.CooksDistance(model, Method="refit", NJobs=1), d);

            n = size(X, 1);
            baseline = predict(model, X);
            variance = sum((y - baseline).^2)/(n - 3);
            expected = zeros(n, 1);
            for row = 1:n
                keep = (1:n).' ~= row;
                deleted = fit(pipe, X(keep, :), y(keep), Metadata=struct('SampleIDs', ids(keep)));
                expected(row) = sum((baseline - predict(deleted, X)).^2)/(3*variance);
            end
            testCase.verifyTrue(all(detector.Statistics.RefitStatus == "ok", 'all'));
            testCase.verifyEqual(detector.Statistics.CooksDistance, expected, RelTol=1e-8);
            testCase.verifyEqual(predictResiduals(detector, d), detector.Statistics.CooksDistance);
        end

        function cooksRefitKeepsTheCallersMetadataRules(testCase)
            % SampleIDs given as SampleMetadata replace those of the data;
            % given as Metadata they are still refused, as for a matrix.
            [X, y, ids] = calibrationData();
            d = patworks.SpectralData(X, Y=y);              % its own IDs: 1..n, all different
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.GLSW(Mode="grouped", Alpha=0.5), ...
                patworks.regression.PLS(NumComponents=2, Scale=false)});
            rows = struct('SampleIDs', ids);
            model = fit(pipe, X, y, Metadata=rows);
            template = patworks.outliers.CooksDistance(model, Method="refit", NJobs=1);

            fromData = fit(template, d, SampleMetadata=rows);
            fromMatrix = fit(template, X, y, SampleMetadata=rows);

            testCase.verifyTrue(all(fromData.Statistics.RefitStatus == "ok", 'all'));
            testCase.verifyEqual(fromData.Statistics.CooksDistance, ...
                fromMatrix.Statistics.CooksDistance, RelTol=1e-12);
            testCase.verifyError(@() fit(template, d, Metadata=rows), ...
                'patworks:diagnostics:InfluenceMetadata');
            testCase.verifyError(@() fit(template, X, y, Metadata=rows), ...
                'patworks:diagnostics:InfluenceMetadata');
        end

        function summarizeWorkflowReportsThePredictError(testCase)
            % A wrong axis was hidden: predict was tried again without
            % metadata and the caller read "Prediction metadata must contain
            % XAxis" (MissingFeatureMetadata) although the axis was given.
            [X, y] = calibrationData();
            wavelengths = 1100 + 10*(1:size(X, 2));
            meta = struct('XAxis', wavelengths, 'XAxisUnits', "nm");
            model = fit(patworks.Pipeline({patworks.io.FeatureSchema(), ...
                patworks.regression.PLS(NumComponents=2)}), X, y, Metadata=meta);

            testCase.verifyError(@() patworks.diagnostics.summarizeWorkflow( ...
                model, X, y, Axis=wavelengths + 2, AxisUnits="nm"), 'patworks:io:FeatureAxis');
            testCase.verifyError(@() patworks.diagnostics.summarizeWorkflow( ...
                model, X, y, Axis=wavelengths, AxisUnits="cm^-1"), 'patworks:io:FeatureUnits');

            summary = patworks.diagnostics.summarizeWorkflow(model, X, y, Axis=wavelengths, AxisUnits="nm");
            residual = y - predict(model, X, Metadata=meta);
            testCase.verifyEqual(summary.Performance.Calibration.RMSE, ...
                sqrt(mean(residual.^2)), RelTol=1e-10);
        end

        function summarizeWorkflowRetriesAPredictWithoutOptions(testCase)
            % predict(model, X) of this model takes no Metadata option, so
            % the axis cannot be passed on; the error is 0.5 in every row.
            [X, y] = calibrationData();
            b = [1; -2; 0.5; 0; 1];
            model = testSupport.FunctionPredictor(@(Z) Z*b + 0.5);
            summary = patworks.diagnostics.summarizeWorkflow(model, X, X*b, ...
                XTest=X(1:6, :), YTest=X(1:6, :)*b, Axis=1:size(X, 2));
            testCase.verifyEqual(summary.Performance.Calibration.RMSE, 0.5, AbsTol=1e-12);
            testCase.verifyEqual(summary.Performance.ExternalTest.RMSE, 0.5, AbsTol=1e-12);
            testCase.verifyEqual(summary.Data.CalibrationSamples, numel(y));
        end

        function summarizeWorkflowAcceptsAHandleScorer(testCase)
            % string() of a function handle is an error; the metric is the
            % text of the handle, in the struct and in the JSON.
            [X, y] = calibrationData();
            template = patworks.regression.PLS(NumComponents=2);
            splits = patworks.modelSelection.makeSplits(numel(y), Method="venetian", NumFolds=4);
            scorer = @(a, b) max(abs(a - b), [], 'all');
            cv = patworks.modelSelection.crossValidate(template, X, y, ...
                Splits=splits, Scoring=scorer, NJobs=1);
            testCase.assertClass(cv.Scoring, 'function_handle');

            [summary, json] = patworks.diagnostics.summarizeWorkflow( ...
                fit(template, X, y), X, y, CrossValidation=cv);
            decoded = jsondecode(char(json));
            expected = string(func2str(scorer));
            testCase.verifyEqual(summary.Performance.CrossValidation.Metric, expected);
            testCase.verifyEqual(string(decoded.Performance.CrossValidation.Metric), expected);

            named = patworks.modelSelection.crossValidate(template, X, y, ...
                Splits=splits, Scoring="rmse", NJobs=1);
            summary = patworks.diagnostics.summarizeWorkflow( ...
                fit(template, X, y), X, y, CrossValidation=named);
            testCase.verifyEqual(summary.Performance.CrossValidation.Metric, "rmse");
        end
    end
end

function [X, y, ids] = calibrationData()
    % 24 spectra (six samples, four scans each) in five variables, with a
    % response that follows two directions of X plus a small deviation.
    t = (1:24).';
    X = [sin(t/4), cos(t/7), t/20, 0.3*sin(1.7*t), 0.2*cos(2.3*t)];
    y = 1 + X*[2; -0.5; 1; 0.3; -0.4] + 0.15*sin(t.^2);
    ids = repelem("S" + (1:6), 4).';
end

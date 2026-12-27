classdef PlotApiReviewFixesTest < matlab.unittest.TestCase
    %PlotApiReviewFixesTest - patworks.plot fixes from the plot/report review
    %   One test per Critical and Major finding: responses are never mixed,
    %   missing ColorBy values stay visible, limits are centred and F-based,
    %   charts run per group, and one-component models plot.

    properties
        Data      % 40 samples, two responses (API mg, Moisture %), Batch and Role
        PLS1      % MeanCenter + PLS(2) fitted on API only (matrix input)
        PLS2      % MeanCenter + PLS(2) fitted on both responses
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.Data = PlotApiReviewFixesTest.twoResponses();
            cal = testCase.Data.role("calibration");
            template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.PLS1 = fit(template, cal.X, cal.Y(:, 1));
            testCase.PLS2 = fit(template, cal);
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Static)
        function d = twoResponses()
            stream = RandStream('mt19937ar', 'Seed', 11);
            n = 40; axis = 1000:10:1290;
            C = 0.2 + rand(stream, n, 2);
            S = [exp(-((axis - 1080)/30).^2); exp(-((axis - 1200)/30).^2)];
            X = C * S + 0.01 * randn(stream, n, numel(axis));
            Y = [10 * C(:, 1), 5 * C(:, 2)] + 0.02 * randn(stream, n, 2);
            role = repmat("calibration", n, 1); role(31:end) = "test";
            batch = "B" + string(mod((1:n).', 3) + 1);
            samples = table("S" + string(1:n).', role, batch, (1:n).', ...
                'VariableNames', {'SampleID', 'Role', 'Batch', 'Time'});
            d = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", AxisUnits="nm", ...
                Y=Y, ResponseNames=["API", "Moisture"], ResponseUnits=["mg", "%"], ...
                Samples=samples, Name="two responses");
        end
    end

    methods (Test)
        % ------------------------------------------------------------- C1
        function fewerResponseColumnsThanResponseErrors(testCase)
            test = testCase.Data.role("test");
            testCase.verifyError(@() patworks.plot.predicted(testCase.PLS1, test, Response=2, ...
                Visible="off"), 'patworks:plot:ResponseMismatch');
            testCase.verifyError(@() patworks.plot.residuals(testCase.PLS1, test, Response=2, ...
                Visible="off"), 'patworks:plot:ResponseMismatch');
            testCase.verifyError(@() patworks.plot.blandAltman(testCase.PLS1, test, Response=2, ...
                Visible="off"), 'patworks:plot:ResponseMismatch');
            % The single response of a PLS1 is still compared with response 1.
            h = patworks.plot.predicted(testCase.PLS1, test, Visible="off");
            testCase.verifyEqual(h.Data.Reference, test.Y(:, 1));
        end

        function namedPredictionsSelectTheResponseByName(testCase)
            test = testCase.Data.role("test");
            P = predict(testCase.PLS2, test);
            named = array2table(P(:, [2 1]), 'VariableNames', {'Moisture', 'API'});
            h = patworks.plot.predicted(named, test, Response=1, Visible="off");
            testCase.verifyEqual(h.Data.Predicted, P(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Reference, test.Y(:, 1));
            onlyMoisture = array2table(P(:, 2), 'VariableNames', {'Moisture'});
            h = patworks.plot.residuals(onlyMoisture, test, Response=2, Visible="off");
            testCase.verifyEqual(h.Data.Predicted, P(:, 2), AbsTol=1e-12);
            testCase.verifyError(@() patworks.plot.residuals(onlyMoisture, test, Response=1, ...
                Visible="off"), 'patworks:plot:ResponseMismatch');
        end

        % ------------------------------------------------------------- C2
        function pipelineCardReportsTheRequestedResponse(testCase)
            cal = testCase.Data.role("calibration");
            h = patworks.plot.pipeline(testCase.PLS2, cal, Response=2, Visible="off");
            P = predict(testCase.PLS2, cal);
            testCase.verifyEqual(h.Info.Metrics.RMSEC, sqrt(mean((P(:, 2) - cal.Y(:, 2)).^2)), ...
                RelTol=1e-10);
            testCase.verifyEqual(h.Info.Metrics.Units, "%");
            cv = P + 0.1;   % stand-in out-of-fold predictions, both columns
            withCV = patworks.plot.pipeline(testCase.PLS2, cal, Response=2, Predictions=cv, ...
                Visible="off");
            testCase.verifyEqual(withCV.Info.Metrics.RMSECV, ...
                sqrt(mean((cv(:, 2) - cal.Y(:, 2)).^2)), RelTol=1e-10);
            testCase.verifyError(@() patworks.plot.pipeline(testCase.PLS1, cal, Response=2, ...
                Visible="off"), 'patworks:plot:ResponseMismatch');
        end

        % ------------------------------------------------------------- C3
        function missingCategoricalColorByIsDrawnGrey(testCase)
            d = testCase.Data;
            samples = d.Samples;
            samples.Batch(5) = "";
            samples.Batch(7) = missing;
            d = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, Samples=samples);
            h = patworks.plot.outlierMap(testCase.PLS2, d, ColorBy="Batch", Visible="off");
            drawn = arrayfun(@(p) numel(p.XData), h.Graphics.Points);
            testCase.verifyEqual(sum(drawn), d.NumSamples, 'A sample without Batch was left out.');
            testCase.verifyTrue(any(string(h.Graphics.Legend.String) == "(missing)"));
            testCase.verifyEqual(find(h.Data.ColorMissing), [5; 7]);
            testCase.verifyEqual(h.Data.Color([5 7]), ["(missing)"; "(missing)"]);
            grey = patworks.plot.internal.missingColor();
            missingSeries = h.Graphics.Points(string({h.Graphics.Points.DisplayName}) == "(missing)");
            testCase.verifyEqual(missingSeries.CData, grey, AbsTol=1e-12);

            lines = patworks.plot.spectra(d, ColorBy="Batch", Visible="off");
            testCase.verifyTrue(any(string(lines.Graphics.Legend.String) == "(missing)"));
        end

        % ------------------------------------------------------------- C4
        function missingContinuousColorByIsGreyNotTheMinimum(testCase)
            d = testCase.Data;
            Y = d.Y; Y([3 8], 1) = NaN;
            d = patworks.SpectralData(d.X, Axis=d.Axis, Y=Y, ResponseNames=d.ResponseNames, ...
                Samples=d.Samples);
            h = patworks.plot.spectra(d, ColorBy="API", Visible="off");
            grey = patworks.plot.internal.missingColor();
            testCase.verifyEqual(h.Graphics.Lines(3).Color(1:3), grey, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Lines(8).Color(1:3), grey, AbsTol=1e-12);
            viridis = patworks.plotting.internal.colorMap('viridis');
            testCase.verifyGreaterThan(norm(h.Graphics.Lines(3).Color(1:3) - viridis(1, :)), 0.1);
            testCase.verifyEqual(find(h.Data.ColorMissing), [3; 8]);

            values = d.Y(:, 1);
            map = patworks.plot.scores(testCase.PLS2, d, ColorBy=values, Visible="off");
            drawn = arrayfun(@(p) numel(p.XData), map.Graphics.Points);
            testCase.verifyEqual(sum(drawn), d.NumSamples);
        end

        % ------------------------------------------------------------- M2
        function residualLimitsAreCentredOnTheBias(testCase)
            test = testCase.Data.role("test");
            stream = RandStream('mt19937ar', 'Seed', 3);
            p = test.Y(:, 1) + 1.5 + 0.2 * randn(stream, test.NumSamples, 1);
            h = patworks.plot.residuals(p, test, Limits=true, Visible="off");
            e = p - test.Y(:, 1);
            testCase.verifyEqual(h.Info.Limits, mean(e) + [-2 2] * std(e), AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Bias.Value, mean(e), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.OutsideLimit, abs(e - mean(e)) > 2 * std(e));
            agreement = patworks.plot.blandAltman(p, test, Visible="off");
            testCase.verifyEqual(mean(agreement.Info.Limits), mean(h.Info.Limits), AbsTol=1e-12);
            testCase.verifyTrue(ismember('OutsideLimit', agreement.Data.Properties.VariableNames));
        end

        % ------------------------------------------------------------- M3
        function contributionsNeverGuessBetweenRowAndSampleID(testCase)
            d = testCase.Data;
            plain = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y);   % numeric SampleIDs 1..40
            numbered = plain.rows(2:2:40);                              % IDs 2,4,...,40
            testCase.verifyError(@() patworks.plot.contributions(testCase.PLS2, numbered, 4, ...
                Visible="off"), 'patworks:plot:AmbiguousSample');
            byRow = patworks.plot.contributions(testCase.PLS2, numbered, Row=4, Visible="off");
            testCase.verifyEqual(byRow.Info.Row, 4);
            byID = patworks.plot.contributions(testCase.PLS2, numbered, 40, Visible="off");
            testCase.verifyEqual(byID.Info.Row, 20);
            onlyRow = patworks.plot.contributions(testCase.PLS2, numbered, 3, Visible="off");
            testCase.verifyEqual(onlyRow.Info.Row, 3);
            testCase.verifyError(@() patworks.plot.contributions(testCase.PLS2, numbered, 4, Row=2, ...
                Visible="off"), 'patworks:plot:Sample');
        end

        function contributionsNameTheAxisTheModelSees(testCase)
            % A PCA prefix leaves no axis: 1-based index. A window at the
            % start of an axis 1:p keeps the axis, although its values
            % are the same as an index.
            d = testCase.Data;
            time = patworks.SpectralData(d.X, Axis=1:30, AxisName="Time", AxisUnits="s", Y=d.Y(:, 1));
            scores = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.PLS(NumComponents=2)}), time);
            h = patworks.plot.contributions(scores, time, Row=4, Visible="off");
            testCase.verifyEqual(h.Data.Axis, (1:3).');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Model input variable (index)");
            window = fit(patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=1:10), ...
                patworks.regression.PLS(NumComponents=2)}), time);
            h = patworks.plot.contributions(window, time, Row=4, Visible="off");
            testCase.verifyEqual(h.Data.Axis, (1:10).');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Time (s)");
        end

        % ------------------------------------------------------------- M4
        function innerRelationFiltersOnlyTheModelledResponse(testCase)
            cal = testCase.Data.role("calibration");
            Y = cal.Y; Y(1:2:end, 2) = NaN;   % the other response is sparse
            sparse = patworks.SpectralData(cal.X, Axis=cal.Axis, Y=Y, Samples=cal.Samples);
            colour = (1:cal.NumSamples).';
            h = patworks.plot.innerRelation(testCase.PLS1, sparse, ColorBy=colour, Visible="off");
            testCase.verifyEqual(height(h.Data), cal.NumSamples);

            Y(4, 1) = NaN;   % a missing modelled response leaves that row out
            partial = patworks.SpectralData(cal.X, Axis=cal.Axis, Y=Y, Samples=cal.Samples);
            h = patworks.plot.innerRelation(testCase.PLS1, partial, ColorBy=colour, Visible="off");
            testCase.verifyEqual(h.Data.RowNumber, setdiff(1:cal.NumSamples, 4).');
            testCase.verifyEqual(h.Data.Color, setdiff(colour, 4));
        end

        % ------------------------------------------------------------- M5
        function correlationIsPairwiseComplete(testCase)
            d = testCase.Data;
            X = d.X; X(6, 3) = NaN;   % one dead value in one variable
            masked = patworks.SpectralData(X, Axis=d.Axis, Y=d.Y);
            h = patworks.plot.correlation(masked, Visible="off");
            testCase.verifyEqual(h.Info.N, d.NumSamples);
            R = corrcoef(d.X(:, 10), d.Y(:, 1));
            testCase.verifyEqual(h.Data.r(10), R(1, 2), AbsTol=1e-10);
            keep = setdiff(1:d.NumSamples, 6);
            R = corrcoef(d.X(keep, 3), d.Y(keep, 1));
            testCase.verifyEqual(h.Data.r(3), R(1, 2), AbsTol=1e-10);
            testCase.verifyEqual(h.Data.N(3), d.NumSamples - 1);
        end

        % ------------------------------------------------------------- M6
        function trajectoryChartsRunPerGroup(testCase)
            d = testCase.Data;
            samples = d.Samples;
            samples.Time = mod((0:39).', 10);   % time restarts in every batch of 10
            samples.Run = "R" + string(floor((0:39).' / 10) + 1);
            d = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, Samples=samples);
            lambda = 0.3;
            h = patworks.plot.trajectory(testCase.PLS2, d, GroupBy="Run", Chart="ewma", ...
                Lambda=lambda, Visible="off");
            P = predict(testCase.PLS2, d);
            testCase.verifyNumElements(h.Info.Target, 4);
            for k = 1:4
                rows = (k - 1) * 10 + (1:10);
                p = P(rows, 1);
                target = mean(p(1:5));     % the first half of the run
                s = std(p(1:5));
                z = (p - target) / s;
                smoothed = filter(lambda, [1, lambda - 1], z);
                inGroup = h.Data.Group == "R" + k;
                testCase.verifyEqual(h.Info.Target(k), target, AbsTol=1e-12);
                testCase.verifyEqual(h.Data.EWMA(inGroup), target + s * smoothed, AbsTol=1e-10);
            end
            testCase.verifyNumElements(h.Graphics.EWMA, 4);
        end

        % ------------------------------------------------------------- M12
        function oneComponentModelsPlot(testCase)
            cal = testCase.Data.role("calibration");
            one = fit(patworks.regression.PLS(NumComponents=1), cal);
            scree = patworks.plot.scree(one, Visible="off");
            testCase.verifyEqual(scree.Info.NumComponents, 1);
            testCase.verifyNumElements(scree.Graphics.Bars, 2);
            h = patworks.plot.scores(one, cal, Visible="off");
            testCase.verifyEqual(h.Data.SampleIndex, (1:cal.NumSamples).');
            testCase.verifyEqual(h.Data.LV1, transform(one, cal), AbsTol=1e-12);
            n = cal.NumSamples;
            x = betaincinv(0.95, 0.5, (n - 1)/2);
            limit = (n^2 - 1)/(n*(n - 1)) * (n - 1) * x/(1 - x);
            testCase.verifyEqual(h.Info.T2Limit, limit, RelTol=1e-10);
        end

        % ------------------------------------------------------------- M13
        function scoresEllipseUsesTheScoreCovarianceAndFLimit(testCase)
            cal = testCase.Data.role("calibration");
            h = patworks.plot.scores(testCase.PLS2, testCase.Data, Visible="off");
            T = testCase.PLS2.Steps{end}.XScores;
            n = size(T, 1);
            x = betaincinv(0.95, 1, (n - 2)/2);
            limit = 2*(n^2 - 1)/(n*(n - 2)) * ((n - 2)/2) * x/(1 - x);
            S = cov(T);
            projected = transform(testCase.PLS2, testCase.Data) - mean(T, 1);
            outside = sum((projected / S) .* projected, 2) > limit;
            testCase.verifyEqual(h.Info.T2Limit, limit, RelTol=1e-10);
            testCase.verifyEqual(h.Data.OutsideLimit, outside);
            testCase.verifyEqual(h.Info.Covariance, S, AbsTol=1e-12);
            testCase.verifyEqual(cal.NumSamples, n);
        end

        % ---------------------------------------------------------- minor
        function minorConsistencyFixes(testCase)
            testCase.verifyEqual(patworks.plot.internal.formatValue(999.7), "1000");
            testCase.verifyEqual(patworks.plot.internal.formatValue(0.9996), "0.9996");
            testCase.verifyEqual(patworks.plot.internal.formatValue(0.5), "0.5");

            model = fit(patworks.decomposition.PCA(NumComponents=5), testCase.Data);
            h = patworks.plot.loadings(model, Components=1:5, Visible="off");
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            for k = 1:5
                testCase.verifyGreaterThan(norm(h.Graphics.Lines(k).Color(1:3) - coral), 0.1, ...
                    'A component is drawn in the limit colour.');
            end

            plain = patworks.plot.spectra(testCase.Data, Visible="off");
            testCase.verifyEqual(string(plain.Axes.YLabel.String), "Signal");
            told = patworks.SpectralData(testCase.Data.X, Axis=testCase.Data.Axis, ...
                Info=struct('Signal', "absorbance"));
            labelled = patworks.plot.spectra(told, Visible="off");
            testCase.verifyEqual(string(labelled.Axes.YLabel.String), "Absorbance");

            test = testCase.Data.role("test");
            Y = test.Y; Y(1:3, 1) = NaN;
            partial = patworks.SpectralData(test.X, Axis=test.Axis, Y=Y, Samples=test.Samples);
            r = patworks.plot.residuals(testCase.PLS2, partial, Visible="off");
            testCase.verifyTrue(any(contains(string(r.Axes.Subtitle.String), "7 with reference")));
            testCase.verifyError(@() patworks.plot.predicted(NaN(10, 1), test, Visible="off"), ...
                'patworks:plot:NoReference');
        end
    end
end

classdef PlotApiTest < matlab.unittest.TestCase
    %PlotApiTest - Contract of patworks.plot: standard output, styling and numbers

    properties
        Data
        Model
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 3);
            n = 30; axis = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((axis - 1250)/40).^2);
            X = concentration * peak + 0.5 + 0.05*randn(stream, n, numel(axis));
            role = repmat("calibration", n, 1); role(21:end) = "test";
            samples = table("S" + string(1:n).', role, mod((1:n).', 3) + 1, ...
                'VariableNames', {'SampleID', 'Role', 'Batch'});
            testCase.Data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic");
            pipe = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.Model = pipe.fit(testCase.Data.role("calibration"));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        function spectraReturnTheStandardPlot(testCase)
            d = testCase.Data;
            h = patworks.plot.spectra(d, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(height(h.Data), d.NumSamples);
            testCase.verifyEqual(h.Data.SampleID, d.SampleID);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(numel(h.Graphics.Lines), d.NumSamples);
            testCase.verifyEqual(string(h.Axes.Title.String), "Spectra");
            testCase.verifyTrue(contains(string(h.Axes.Subtitle.String), "synthetic"));
            testCase.verifyEqual(h.Info.AxisRange, [1000 1490]);
        end

        function spectraColourByResponseRoleAndColumn(testCase)
            d = testCase.Data;
            byResponse = patworks.plot.spectra(d, ColorBy="API", Visible="off");
            testCase.verifyEqual(byResponse.Info.ColorKind, "continuous");
            testCase.verifyEqual(string(byResponse.Graphics.Colorbar.Label.String), "API (mg)");
            byRole = patworks.plot.spectra(d, ColorBy="role", Visible="off");
            testCase.verifyEqual(byRole.Info.ColorKind, "categorical");
            testCase.verifyEqual(string(byRole.Graphics.Legend.String), ["calibration" "test"]);
            blue = patworks.plotting.internal.colorRgb(patworks.plotting.Style.DatasetColors.train);
            testCase.verifyEqual(byRole.Graphics.Lines(1).Color(1:3), blue, AbsTol=1e-12);
            byBatch = patworks.plot.spectra(d, ColorBy="Batch", Visible="off");
            testCase.verifyEqual(numel(byBatch.Graphics.Legend.String), 3);
            testCase.verifyError(@() patworks.plot.spectra(d, ColorBy="Nope", Visible="off"), ...
                'patworks:plot:ColorBy');
        end

        function spectraMeanSummaryAndExcludedRegions(testCase)
            d = testCase.Data;
            h = patworks.plot.spectra(d, ColorBy="role", Summary="mean", ...
                Exclude=[1400 1490], Visible="off");
            testCase.verifyEqual(h.Data.Group, ["calibration"; "test"]);
            testCase.verifyEqual(h.Data.N, [20; 10]);
            testCase.verifyEqual(h.Data.Mean(1, :), mean(d.role("calibration").X, 1), AbsTol=1e-12);
            testCase.verifyEqual(numel(h.Graphics.Excluded), 1);
            testCase.verifyTrue(contains(string(h.Axes.Subtitle.String), "mean"));
        end

        function plainMatricesAreAccepted(testCase)
            h = patworks.plot.spectra(rand(4, 6), Axis=10:10:60, Visible="off");
            testCase.verifyEqual(h.Info.AxisRange, [10 60]);
        end

        function parentDrawsIntoTheCallersLayout(testCase)
            fig = figure(Visible="off");
            layout = tiledlayout(fig, 1, 2);
            ax = nexttile(layout);
            h = patworks.plot.spectra(testCase.Data, Parent=ax);
            testCase.verifyEqual(h.Axes, ax);
            testCase.verifyEqual(h.Figure, fig);
            h.close();
            testCase.verifyTrue(isgraphics(fig));
        end

        function scoresUseTheModelAndMarkTheLimit(testCase)
            d = testCase.Data;
            h = patworks.plot.scores(testCase.Model, d, ColorBy="role", Visible="off");
            testCase.verifyEqual(height(h.Data), d.NumSamples);
            T = transform(testCase.Model, d);
            testCase.verifyEqual(h.Data.LV1, T(:, 1), AbsTol=1e-12);
            testCase.verifyTrue(startsWith(string(h.Axes.XLabel.String), "LV1 ("));
            testCase.verifyTrue(contains(string(h.Axes.XLabel.String), "% Y"));
            calibration = testCase.Model.Steps{end}.XScores;
            % New-sample T² limit of two components: 2(n²-1)/(n(n-2)) F(0.95; 2, n-2).
            n = size(calibration, 1);
            x = betaincinv(0.95, 1, (n - 2)/2);
            limit = 2*(n^2 - 1)/(n*(n - 2)) * ((n - 2)/2) * x/(1 - x);
            expected = sqrt(var(calibration(:, 1)) * limit);
            testCase.verifyEqual(h.Info.T2Limit, limit, RelTol=1e-10);
            testCase.verifyEqual(h.Info.EllipseRadii(1), expected, RelTol=1e-10);
            testCase.verifyEqual(h.Info.NumOutside, nnz(h.Data.OutsideLimit));
            testCase.verifyTrue(contains(string(h.Axes.Subtitle.String), "PLS  ·  2 LV  ·  MC"));
        end

        function scoresWithoutDataShowCalibration(testCase)
            h = patworks.plot.scores(testCase.Model, Visible="off", Ellipse=false);
            testCase.verifyEqual(height(h.Data), 20);
            testCase.verifyEmpty(h.Graphics.Ellipse);
        end

        function pcaScoresReportExplainedVariance(testCase)
            model = patworks.decomposition.PCA(NumComponents=3).fit(testCase.Data);
            h = patworks.plot.scores(model, testCase.Data, Components=[1 3], Visible="off");
            ratio = 100 * model.ExplainedVarianceRatio;
            testCase.verifyEqual(string(h.Axes.YLabel.String), sprintf("PC3 (%.1f %%)", ratio(3)));
        end

        function predictedReportsRoleNamedMetrics(testCase)
            d = testCase.Data;
            cal = d.role("calibration"); test = d.role("test");
            h = patworks.plot.predicted(testCase.Model, cal, test, Visible="off");
            testCase.verifyEqual(h.Info.Metrics.Metric, ["RMSEC"; "RMSEP"]);
            yhat = predict(testCase.Model, test);
            testCase.verifyEqual(h.Info.Metrics.RMSE(2), sqrt(mean((yhat - test.Y).^2)), RelTol=1e-12);
            testCase.verifyEqual(h.Info.Metrics.Bias(2), mean(yhat - test.Y), AbsTol=1e-12);
            residual = yhat - test.Y;
            testCase.verifyEqual(h.Info.Metrics.SEP(2), std(residual), RelTol=1e-12);
            line = polyfit(test.Y, yhat, 1);
            testCase.verifyEqual(h.Info.Metrics.Slope(2), line(1), RelTol=1e-10);
            fitted = polyval(line, test.Y);
            testCase.verifyEqual(h.Info.Metrics.Syx(2), sqrt(sum((yhat - fitted).^2) / (numel(yhat) - 2)), RelTol=1e-10);
            testCase.verifyEqual(numel(splitlines(string(h.Graphics.Metrics.String))), 4);
            testCase.verifyEqual(height(h.Data), d.NumSamples);
            testCase.verifyEqual(h.Axes.XLim, h.Axes.YLim);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Reference API (mg)");
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "RMSEP")) && any(contains(card, "mg")));
            testCase.verifyTrue(any(contains(card, "SEP")) && any(contains(card, "Slope")) && any(contains(card, "Syx")));
        end

        function metricsCardIsTransparentAndOptional(testCase)
            d = testCase.Data;
            full = patworks.plot.predicted(testCase.Model, d.role("test"), Visible="off");
            testCase.verifyEqual(full.Graphics.Metrics.BackgroundColor, 'none');
            testCase.verifyEqual(full.Graphics.Metrics.EdgeColor, 'none');
            compact = patworks.plot.predicted(testCase.Model, d.role("test"), Metrics="compact", Visible="off");
            testCase.verifyEqual(numel(splitlines(string(compact.Graphics.Metrics.String))), 1);
            none = patworks.plot.predicted(testCase.Model, d.role("test"), Metrics="none", Visible="off");
            testCase.verifyEmpty(none.Graphics.Metrics);
            testCase.verifyEqual(height(none.Info.Metrics), 1);
        end

        function predictedAcceptsPrecomputedPredictions(testCase)
            cal = testCase.Data.role("calibration");
            outOfFold = cal.Y + 0.1 * (-1).^(1:cal.NumSamples).';   % stand-in CV predictions
            h = patworks.plot.predicted(testCase.Model, cal, cal, Predictions={[], outOfFold}, ...
                Names=["calibration" "cross-validation"], Visible="off");
            testCase.verifyEqual(h.Info.Metrics.Metric, ["RMSEC"; "RMSECV"]);
            testCase.verifyEqual(h.Info.Metrics.RMSE(2), 0.1, RelTol=1e-12);
            only = patworks.plot.predicted(outOfFold, cal, Names="cv", Visible="off");
            testCase.verifyEqual(only.Info.Metrics.Metric, "RMSECV");
            testCase.verifyFalse(startsWith(string(only.Axes.Subtitle.String), "  ·"));
            testCase.verifyError(@() patworks.plot.predicted(outOfFold, cal, cal, Visible="off"), ...
                'patworks:plot:NoModel');
            testCase.verifyError(@() patworks.plot.predicted(outOfFold(1:3), cal, Visible="off"), ...
                'patworks:plot:Prediction');
            r = patworks.plot.residuals(outOfFold, cal, Visible="off");
            testCase.verifyEqual(r.Data.Residual, outOfFold - cal.Y, AbsTol=1e-12);
        end

        function predictedSkipsMissingReferences(testCase)
            d = testCase.Data.role("test");
            Y = d.Y; Y(1:3) = NaN;
            unassayed = patworks.SpectralData(d.X, Axis=d.Axis, Y=Y, Samples=d.Samples);
            h = patworks.plot.predicted(testCase.Model, unassayed, Visible="off");
            testCase.verifyEqual(height(h.Data), 7);
            testCase.verifyEqual(h.Info.Metrics.N, 7);
        end

        function savingWritesAFile(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            h = patworks.plot.spectra(testCase.Data, Visible="off");
            file = fullfile(folder, "spectra.png");
            h.save(file);
            testCase.verifyTrue(isfile(file));
        end

        function formatValueUsesThreeSignificantFigures(testCase)
            testCase.verifyEqual(patworks.plot.internal.formatValue(1.8434), "1.84");
            testCase.verifyEqual(patworks.plot.internal.formatValue(1834.2), "1834");
            testCase.verifyEqual(patworks.plot.internal.formatValue(-0.0312), char(8722) + "0.0312");
        end
    end
end

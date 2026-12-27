classdef PlotApiGroupBTest < matlab.unittest.TestCase
    %PlotApiGroupBTest - patworks.plot prediction and diagnostics plots: numbers and style

    properties
        Data
        Model
        Spiked
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 7);
            n = 30; axis = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((axis - 1250)/40).^2);
            X = concentration * peak + 0.5 + 0.05*randn(stream, n, numel(axis));
            role = repmat("calibration", n, 1); role(21:end) = "test";
            samples = table("S" + string(1:n).', role, mod((1:n).', 3) + 1, 2*(1:n).', ...
                'VariableNames', {'SampleID', 'Role', 'Batch', 'Time'});
            testCase.Data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic", Info=struct('TimeUnits', "min"));
            pipe = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.Model = pipe.fit(testCase.Data.role("calibration"));
            % Test sample S25 gets a band the model has never seen (an orthogonal outlier).
            spiked = X;
            spiked(25, :) = spiked(25, :) + 2*exp(-((axis - 1100)/20).^2);
            testCase.Spiked = testCase.Data.withX(spiked);
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods
        function [q, t2] = independentDistances(testCase, d)
            % Q and T² straight from the fitted steps, not through the outlier classes.
            center = testCase.Model.Steps{1};
            pls = testCase.Model.Steps{end};
            Xc = center.transform(d.X);
            diagnostics = pls.diagnostics(Xc);
            q = diagnostics.QResiduals;
            t2 = sum(diagnostics.Scores.^2 ./ var(pls.XScores, 0, 1), 2);
        end
    end

    methods (Test)
        function residualsAgainstPredicted(testCase)
            d = testCase.Data;
            h = patworks.plot.residuals(testCase.Model, d, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            e = predict(testCase.Model, d) - d.Y;
            testCase.verifyEqual(h.Data.Residual, e, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.X, h.Data.Predicted);
            testCase.verifyEqual(h.Data.SampleID, string(d.SampleID));
            testCase.verifyEqual(h.Info.RMSE, sqrt(mean(e.^2)), RelTol=1e-12);
            testCase.verifyEqual(h.Info.Bias, mean(e), AbsTol=1e-12);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Predicted API (mg)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Residual API (mg)");
            testCase.verifyEqual(h.Graphics.ZeroLine.Value, 0);
            testCase.verifyEmpty(h.Graphics.Limits);
            testCase.verifyEmpty(h.Graphics.Legend);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "RMSE")) && any(contains(card, "mg")));
        end

        function residualsLimitsOrderAndTime(testCase)
            d = testCase.Data;
            h = patworks.plot.residuals(testCase.Model, d, Versus="reference", Limits=true, ...
                ColorBy="role", Visible="off");
            e = predict(testCase.Model, d) - d.Y;
            testCase.verifyEqual(h.Info.Limits, mean(e) + [-2 2] * std(e), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.NumOutside, nnz(abs(e - mean(e)) > 2*std(e)));
            testCase.verifyEqual(numel(h.Graphics.Limits), 2);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Limits(1).Color, coral, AbsTol=1e-12);
            testCase.verifyEqual(string(h.Graphics.Limits(1).LineStyle), "--");
            testCase.verifyEqual(h.Data.X, d.Y);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["calibration" "test"]);

            byOrder = patworks.plot.residuals(testCase.Model, d, Versus="order", Visible="off");
            testCase.verifyEqual(byOrder.Data.X, (1:30).');
            byTime = patworks.plot.residuals(testCase.Model, d, Versus="time", Visible="off");
            testCase.verifyEqual(byTime.Data.X, 2*(1:30).');
            testCase.verifyEqual(string(byTime.Axes.XLabel.String), "Time (min)");
            noTime = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y);
            testCase.verifyError(@() patworks.plot.residuals(testCase.Model, noTime, ...
                Versus="time", Visible="off"), 'patworks:plot:TimeColumn');
        end

        function residualsSkipMissingReferences(testCase)
            d = testCase.Data.role("test");
            Y = d.Y; Y([2 5]) = NaN;
            partial = patworks.SpectralData(d.X, Axis=d.Axis, Y=Y, Samples=d.Samples);
            h = patworks.plot.residuals(testCase.Model, partial, Versus="order", Visible="off");
            testCase.verifyEqual(height(h.Data), 8);
            testCase.verifyEqual(h.Data.RowNumber, [1 3 4 6 7 8 9 10].');
        end

        function blandAltmanBiasAndLimitsOfAgreement(testCase)
            d = testCase.Data.role("test");
            h = patworks.plot.blandAltman(testCase.Model, d, Visible="off");
            p = predict(testCase.Model, d);
            difference = p - d.Y;
            testCase.verifyEqual(h.Data.Mean, (p + d.Y)/2, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Difference, difference, AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Bias, mean(difference), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.SD, std(difference), RelTol=1e-12);
            testCase.verifyEqual(h.Info.Limits, mean(difference) + [-1.96 1.96]*std(difference), ...
                AbsTol=1e-12);
            testCase.verifyEqual(h.Info.N, 10);
            testCase.verifyEqual(h.Graphics.Bias.Value, h.Info.Bias, AbsTol=1e-12);
            testCase.verifyEqual(sort([h.Graphics.Limits.Value]), h.Info.Limits, AbsTol=1e-12);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Limits(2).Color, coral, AbsTol=1e-12);
            testCase.verifyNotEqual(h.Graphics.Bias.Color, coral);
            testCase.verifyTrue(endsWith(string(h.Axes.YLabel.String), "API (mg)"));
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "PLS  ·  2 LV  ·  MC")));
        end

        function trajectoryFollowsTimeAndGroups(testCase)
            d = testCase.Data;
            reversed = d.rows(30:-1:1);
            h = patworks.plot.trajectory(testCase.Model, reversed, Visible="off");
            testCase.verifyEqual(h.Data.SampleID, string(d.SampleID));   % sorted by Time again
            testCase.verifyEqual(h.Data.Predicted, predict(testCase.Model, d), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Reference, d.Y);
            testCase.verifyEqual(numel(h.Graphics.Lines), 1);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Time (min)");
            % The axis carries the references too; without them it names the prediction.
            testCase.verifyEqual(string(h.Axes.YLabel.String), "API (mg)");
            unknown = patworks.SpectralData(d.X, Axis=d.Axis, Y=NaN(size(d.Y)), ...
                ResponseNames="API", ResponseUnits="mg", Samples=d.Samples);
            unknown = patworks.plot.trajectory(testCase.Model, unknown, Visible="off");
            testCase.verifyEqual(string(unknown.Axes.YLabel.String), "Predicted API (mg)");

            grouped = patworks.plot.trajectory(testCase.Model, d, GroupBy="Batch", Visible="off");
            testCase.verifyEqual(numel(grouped.Graphics.Lines), 3);
            testCase.verifyEqual(string(grouped.Graphics.Legend.String), ["Batch " + (1:3), "Reference"]);
            first = grouped.Data(grouped.Data.Group == "1", :);
            testCase.verifyEqual(first.RowNumber, (3:3:30).');
            testCase.verifyEqual(grouped.Graphics.Lines(1).XData(:), first.Time);

            ordered = patworks.plot.trajectory(testCase.Model, ...
                patworks.SpectralData(d.X, Axis=d.Axis), Visible="off");
            testCase.verifyEqual(string(ordered.Axes.XLabel.String), "Sample order");
            testCase.verifyEmpty(ordered.Graphics.References);
        end

        function trajectoryEwmaMatchesClosedForm(testCase)
            d = testCase.Data;
            lambda = 0.3;
            h = patworks.plot.trajectory(testCase.Model, d, Chart="ewma", Lambda=lambda, ...
                Visible="off");
            p = predict(testCase.Model, d);
            target = mean(p); s = std(p);
            z = (p - target) / s;
            smoothed = filter(lambda, [1, lambda - 1], z);
            k = (1:numel(p)).';
            width = 3 * sqrt(lambda/(2 - lambda) * (1 - (1 - lambda).^(2*k)));
            testCase.verifyEqual(h.Data.EWMA, target + s*smoothed, AbsTol=1e-10);
            testCase.verifyEqual(h.Data.UpperLimit, target + s*width, AbsTol=1e-10);
            testCase.verifyEqual(h.Data.Alarm, abs(smoothed) > width);
            testCase.verifyEqual(h.Info.NumAlarms, nnz(abs(smoothed) > width));
            testCase.verifyEqual(h.Info.Target, target, AbsTol=1e-12);
            testCase.verifyEqual(numel(h.Graphics.Limits), 2);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Limits(1).Color, coral, AbsTol=1e-12);
            testCase.verifyTrue(any(string(h.Graphics.Legend.String) == "EWMA limits"));
        end

        function trajectoryCusumAlarms(testCase)
            d = testCase.Data;
            h = patworks.plot.trajectory(testCase.Model, d, Chart="cusum", ...
                ChartReference=1:10, Visible="off");
            p = predict(testCase.Model, d);
            target = mean(p(1:10)); s = std(p(1:10));
            positive = 0; negative = 0; alarm = false(30, 1);
            for i = 1:30
                z = (p(i) - target) / s;
                positive = max(0, positive + z - 0.5);
                negative = min(0, negative + z + 0.5);
                alarm(i) = positive > 5 || negative < -5;
            end
            testCase.verifyEqual(h.Data.Alarm, alarm);
            testCase.verifyEqual(h.Info.ReferenceCount, 10);
            testCase.verifyTrue(any(alarm));
            testCase.verifyEqual(numel(h.Graphics.Alarms.XData), nnz(alarm));
            testCase.verifyEmpty(h.Graphics.Limits);
        end

        function intervalsFromConformalModel(testCase)
            cal = testCase.Data.role("calibration");
            test = testCase.Data.role("test");
            conformal = patworks.regression.SplitConformalRegressor( ...
                patworks.regression.PLS(NumComponents=2), Coverage=0.8);
            conformal = conformal.fit(cal.X, cal.Y);
            h = patworks.plot.intervals(conformal, test, Visible="off");
            [lo, hi, p] = conformal.predictInterval(test.X);
            [reference, order] = sort(test.Y);
            testCase.verifyEqual(h.Data.Reference, reference);
            testCase.verifyEqual(h.Data.Predicted, p(order), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Lower, lo(order), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Width, hi(order) - lo(order), AbsTol=1e-12);
            covered = test.Y >= lo & test.Y <= hi;
            testCase.verifyEqual(h.Info.Coverage, mean(covered), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.NominalCoverage, 0.8);
            testCase.verifyEqual(h.Info.Source, "model");
            testCase.verifyEqual(h.Axes.XLim, h.Axes.YLim);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "Coverage")) && any(contains(card, "nominal 80")));
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Reference API (mg)");
            if ~isempty(h.Graphics.Legend)
                % The legend took the north-west even when the card was there.
                vertical = "south";
                if string(h.Graphics.Metrics.VerticalAlignment) == "top"
                    vertical = "north";
                end
                horizontal = "east";
                if string(h.Graphics.Metrics.HorizontalAlignment) == "left"
                    horizontal = "west";
                end
                testCase.verifyNotEqual(string(h.Graphics.Legend.Location), vertical + horizontal);
            end
        end

        function intervalsFromExplicitLimits(testCase)
            test = testCase.Data.role("test");
            p = predict(testCase.Model, test);
            h = patworks.plot.intervals(testCase.Model, test, Lower=p - 1, Upper=p + 1, ...
                Visible="off");
            testCase.verifyEqual(h.Data.Width, 2*ones(10, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Source, "explicit");
            testCase.verifyTrue(isnan(h.Info.NominalCoverage));
            testCase.verifyEqual(h.Info.Coverage, mean(abs(p - test.Y) <= 1), AbsTol=1e-12);
            testCase.verifyError(@() patworks.plot.intervals(testCase.Model, test, ...
                Lower=p, Visible="off"), 'patworks:plot:Intervals');
            testCase.verifyError(@() patworks.plot.intervals(testCase.Model, test, ...
                Visible="off"), 'patworks:plot:Intervals');
        end

        function outlierMapUsesModelLimitsAndQuadrants(testCase)
            d = testCase.Spiked;
            cal = d.role("calibration");
            h = patworks.plot.outlierMap(testCase.Model, d, Visible="off");
            [q, t2] = testCase.independentDistances(d);
            testCase.verifyEqual(h.Data.Q, q, RelTol=1e-10);
            testCase.verifyEqual(h.Data.T2, t2, RelTol=1e-10);
            t2Detector = patworks.outliers.HotellingT2(testCase.Model).fit(cal.X);
            qDetector = patworks.outliers.QResiduals(testCase.Model).fit(cal.X);
            testCase.verifyEqual(h.Info.T2Limit, t2Detector.PredictionLimit, RelTol=1e-12);
            testCase.verifyEqual(h.Info.T2CalibrationLimit, t2Detector.CalibrationLimit, RelTol=1e-12);
            testCase.verifyEqual(h.Info.QLimit, qDetector.CriticalValue, RelTol=1e-12);
            testCase.verifyTrue(contains(h.Info.LimitReference, "calibration"));
            highT2 = t2 > h.Info.T2Limit; highQ = q > h.Info.QLimit;
            testCase.verifyTrue(all(h.Data.Quadrant(~highT2 & ~highQ) == "regular"));
            testCase.verifyTrue(all(h.Data.Quadrant(~highT2 & highQ) == "orthogonal outlier"));
            testCase.verifyTrue(all(h.Data.Quadrant(highT2 & ~highQ) == "good leverage"));
            testCase.verifyTrue(all(h.Data.Quadrant(highT2 & highQ) == "bad leverage"));
            testCase.verifyEqual(sum(h.Info.Quadrants.N), 30);
            testCase.verifyTrue(highQ(25));
            testCase.verifyTrue(any(h.Data.Quadrant(25) == ["orthogonal outlier", "bad leverage"]));
            testCase.verifyEqual(h.Graphics.Limits(1).Value, h.Info.T2Limit, RelTol=1e-12);
            testCase.verifyEqual(h.Graphics.Limits(2).Value, h.Info.QLimit, RelTol=1e-12);
            testCase.verifyTrue(any(contains(string(get(h.Graphics.Labels, 'String')), "S25")));
            testCase.verifyTrue(startsWith(string(h.Axes.XLabel.String), "Hotelling T² (2 LV"));
            testCase.verifyTrue(startsWith(string(h.Axes.YLabel.String), "Q residual"));
            conformal = patworks.regression.SplitConformalRegressor(patworks.regression.PLS());
            testCase.verifyError(@() patworks.plot.outlierMap(conformal, d, Visible="off"), ...
                'patworks:plot:UnsupportedModel');
        end

        function distancesDrawStatisticAndLimit(testCase)
            d = testCase.Spiked;
            [q, t2] = testCase.independentDistances(d);
            h = patworks.plot.distances(testCase.Model, d, Visible="off");
            testCase.verifyEqual(h.Data.Value, t2, RelTol=1e-10);
            testCase.verifyEqual(string(h.Axes.Title.String), "Hotelling T²");
            qPlot = patworks.plot.distances(testCase.Model, d, Statistic="q", ColorBy="role", ...
                Visible="off");
            testCase.verifyEqual(qPlot.Data.Value, q, RelTol=1e-10);
            testCase.verifyEqual(qPlot.Data.OutsideLimit, q > qPlot.Info.Limit);
            testCase.verifyEqual(qPlot.Graphics.Limit.Value, qPlot.Info.Limit);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(qPlot.Graphics.Limit.Color, coral, AbsTol=1e-12);
            testCase.verifyEqual(string(qPlot.Graphics.Legend.String), ["calibration" "test"]);
            testCase.verifyEqual(numel(qPlot.Graphics.Labels), min(5, qPlot.Info.NumOutside));
            testCase.verifyTrue(any(contains(string(get(qPlot.Graphics.Labels, 'String')), "S25")));
            testCase.verifyEqual(string(qPlot.Axes.XLabel.String), "Sample (row order)");
        end

        function distancesCooksUseCalibrationRows(testCase)
            d = testCase.Data;
            cal = d.role("calibration");
            h = patworks.plot.distances(testCase.Model, d, Statistic="cooks", Visible="off");
            influence = patworks.inspector.regressionInfluence(testCase.Model, cal.X, cal.Y, ...
                Metadata=cal.metadata());
            testCase.verifyEqual(height(h.Data), 20);
            testCase.verifyEqual(h.Data.RowNumber, (1:20).');
            testCase.verifyEqual(h.Data.Value, influence.CooksDistance(:, 1, end), RelTol=1e-10);
            testCase.verifyEqual(h.Info.Limit, 4/20, RelTol=1e-12);
            testCase.verifyEqual(string(h.Axes.Title.String), "Cook's distance");
        end

        function contributionsExplainTheOutlier(testCase)
            d = testCase.Spiked;
            h = patworks.plot.contributions(testCase.Model, d, "S25", Visible="off");
            [q, t2] = testCase.independentDistances(d);
            testCase.verifyEqual(h.Info.Row, 25);
            testCase.verifyEqual(sum(h.Data.Contribution), q(25), RelTol=1e-10);
            testCase.verifyEqual(h.Info.Total, q(25), RelTol=1e-10);
            testCase.verifyEqual(h.Data.Contribution, h.Data.Amplitude.^2, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Axis, d.Axis(:));
            cal = d.role("calibration");
            pls = testCase.Model.Steps{end};
            Xc = testCase.Model.Steps{1}.transform(cal.X);
            residual = Xc - pls.inverseTransform(pls.transform(Xc));
            testCase.verifyEqual(h.Data.CalibrationMean, mean(residual.^2, 1).', AbsTol=1e-12);
            % The spike at 1100 nm stands far above what calibration samples show
            % there (Top5 can be led by the extrapolated analyte band instead).
            spike = abs(h.Data.Axis - 1100) <= 20;
            testCase.verifyGreaterThan(mean(h.Data.Contribution(spike)), ...
                20 * mean(h.Data.CalibrationMean(spike)));
            testCase.verifyNumElements(h.Info.Top5, 5);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["Sample S25" "Calibration mean"]);
            testCase.verifyEqual(h.Graphics.Reference.Color, ...
                patworks.plotting.internal.colorRgb(patworks.plotting.Style.ReferenceColor), AbsTol=1e-12);

            byRow = patworks.plot.contributions(testCase.Model, d, 25, Statistic="t2", Visible="off");
            testCase.verifyEqual(sum(byRow.Data.Contribution), t2(25), RelTol=1e-8);
            testCase.verifyError(@() patworks.plot.contributions(testCase.Model, ...
                d.rows([1 1 2]), "S1", Visible="off"), 'patworks:plot:Sample');
            testCase.verifyError(@() patworks.plot.contributions(testCase.Model, d, "nope", ...
                Visible="off"), 'patworks:plot:Sample');
        end

        function parentAndTitleOverrides(testCase)
            fig = figure(Visible="off");
            layout = tiledlayout(fig, 1, 2);
            ax = nexttile(layout);
            h = patworks.plot.blandAltman(testCase.Model, testCase.Data, Parent=ax, ...
                Title="Agreement", Subtitle="custom");
            testCase.verifyEqual(h.Axes, ax);
            testCase.verifyEqual(string(ax.Title.String), "Agreement");
            testCase.verifyEqual(string(ax.Subtitle.String), "custom");
            h.close();
            testCase.verifyTrue(isgraphics(fig));
        end
    end
end

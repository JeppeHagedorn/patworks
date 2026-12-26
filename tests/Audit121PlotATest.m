classdef Audit121PlotATest < matlab.unittest.TestCase
    %Audit121PlotATest - Fixes to patworks.plot from the audit of 1.2.0, part a
    %   Limit lines stay inside the axes, unfitted range selectors have a
    %   name, replicates count every factor, groups keep their colours when
    %   another group has no rows, and subtitles count the references used.
    %   Expected values are closed forms, enumerations or the documented
    %   palette order.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Static)
        function d = values(reference, samples)
            % Reference values with a placeholder spectrum, for precomputed predictions.
            arguments
                reference (:,1) double
                samples table = table()
            end
            n = numel(reference);
            if width(samples) == 0
                samples = table("S" + string((1:n).'), 'VariableNames', {'SampleID'});
            end
            d = patworks.SpectralData(zeros(n, 1), Y=reference, ResponseNames="API", ...
                ResponseUnits="mg", Samples=samples, Name="set");
        end

        function [X, y] = bandSpectra(n)
            % A band proportional to the reference plus a small second band.
            axisValues = 1000:10:1490;
            y = linspace(1, 10, n).';
            X = y * exp(-((axisValues - 1250)/40).^2) + ...
                0.01*cos(3*(1:n).') * exp(-((axisValues - 1100)/40).^2);
        end

        function match = named(handles, name)
            % The one graphics object with this DisplayName.
            match = handles(string({handles.DisplayName}) == name);
        end

        function color = tab10(row)
            map = patworks.plotting.internal.colorMap('tab10');
            color = map(row, :);
        end
    end

    methods
        function verifyLinesInView(testCase, ax, lines)
            % Every constant line lies strictly inside the axis it crosses.
            testCase.assertNotEmpty(lines);
            for k = 1:numel(lines)
                limits = ax.YLim;
                if strcmpi(string(lines(k).InterceptAxis), "x")
                    limits = ax.XLim;
                end
                testCase.verifyGreaterThan(lines(k).Value, limits(1));
                testCase.verifyLessThan(lines(k).Value, limits(2));
            end
        end
    end

    methods (Test)
        % ------------------------------------------------------------ limit lines
        function blandAltmanLimitsAreInView(testCase)
            % Differences evenly spread over [-1, 1]: their SD is 0.6728, so
            % both kinds of limits lie beyond every point.
            y = (1:10).';
            spread = linspace(-1, 1, 10).';
            d = testCase.values(y);

            h = patworks.plot.blandAltman(y + spread, d, Visible="off");
            testCase.verifyEqual(h.Info.Limits, [-1.96 1.96]*std(spread), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Limits(2), 1.31871, AbsTol=1e-5);
            testCase.verifyLinesInView(h.Axes, [h.Graphics.Bias; h.Graphics.Limits]);
            testCase.verifyEqual(string(h.Axes.XLimMode), "auto");

            r = patworks.plot.residuals(y + spread, d, Limits=true, Visible="off");
            testCase.verifyEqual(r.Info.Limits(2), 1.34562, AbsTol=1e-5);
            testCase.verifyLinesInView(r.Axes, [r.Graphics.Bias; r.Graphics.Limits]);

            % Without limits the axis stays automatic.
            plain = patworks.plot.residuals(y + spread, d, Visible="off");
            testCase.verifyEqual(string(plain.Axes.YLimMode), "auto");
        end

        function overlayWithoutLimitsGetsItsFrameBack(testCase)
            % The first draw widens the axis to its limits. A later draw into
            % the same axes must not be clipped by that frame.
            y = (1:10).';
            spread = linspace(-1, 1, 10).';
            d = testCase.values(y);
            h = patworks.plot.residuals(y + spread, d, Limits=true, Visible="off");
            testCase.verifyEqual(string(h.Axes.YLimMode), "manual");

            second = patworks.plot.residuals(y + 5*spread, d, Parent=h.Axes);

            testCase.verifyEqual(second.Axes, h.Axes);
            testCase.verifyLessThanOrEqual(h.Axes.YLim(1), -5 + 1e-9);
            testCase.verifyGreaterThanOrEqual(h.Axes.YLim(2), 5 - 1e-9);
            testCase.verifyEqual(string(h.Axes.YLimMode), "auto");
        end

        function shewhartLimitsAreInView(testCase)
            % A process in control: 30 values within 0.2, limits at 3 SD.
            residuals = 0.2*linspace(-1, 1, 30).';
            h = patworks.plot.trajectory(residuals, Chart="shewhart", ChartReference=1:30, ...
                Target=0, Visible="off");
            testCase.verifyEqual(sort([h.Graphics.Limits.Value]), [-0.364279 0.364279], AbsTol=1e-6);
            testCase.verifyLinesInView(h.Axes, h.Graphics.Limits);
            testCase.verifyEqual(h.Info.NumAlarms, 0);
            card = strjoin(reshape(string(h.Graphics.Metrics.String), 1, []), " ");
            testCase.verifySubstring(card, "0 alarms");
        end

        function oneComponentScoreLimitsAreInView(testCase)
            [X, y] = testCase.bandSpectra(20);
            model = fit(patworks.regression.PLS(NumComponents=1), X, y);
            h = patworks.plot.scores(model, X, Visible="off");
            % The case needs limits well beyond every score.
            testCase.assertGreaterThan(max([h.Graphics.Ellipse.Value]), 1.2*max(abs(h.Data.LV1)));
            testCase.assertNumElements(h.Graphics.Ellipse, 2);
            testCase.verifyLinesInView(h.Axes, h.Graphics.Ellipse);
        end

        function screeningLimitIsInView(testCase)
            % Every model passes, so both limits lie beyond the cloud.
            id = (1:4).';
            rmsecv = [1.00; 1.01; 1.02; 1.03];
            ratio = [1.20; 1.10; 1.15; 1.12];
            models = table(id, id, rmsecv ./ ratio, rmsecv, ratio, ...
                'VariableNames', {'ModelID', 'NumComponents', 'RMSEC', 'RMSECV', 'Ratio'});
            result = struct('Models', models, 'BestModelID', 1, ...
                'Thresholds', struct('MaxRatio', 1.25, 'RMSECVLimit', 1.05));
            h = patworks.plot.screening(result, Visible="off");
            testCase.verifyEqual([h.Graphics.Limits.Value], [1.05 1.25]);
            testCase.verifyLinesInView(h.Axes, h.Graphics.Limits);
            % The y limits are the plot's own: 0.9 to 1.25 times the maximum ratio.
            testCase.verifyEqual(h.Axes.YLim, [0.9 1.5625], AbsTol=1e-12);
        end

        % -------------------------------------------------------------- step names
        function unfittedRangeSelectorIsNamed(testCase)
            range = @(varargin) patworks.preprocessing.RangeSelector(varargin{:});
            T = summary(patworks.Pipeline({range('Start', 1100), ...
                patworks.regression.PLS(NumComponents=4)}));
            testCase.verifyEqual(height(T), 2);
            testCase.verifyEqual(T.Name(1), "Range 1100:end");

            nameOf = @(step, varargin) patworks.plot.internal.stepName(step, 'Detail', true, varargin{:});
            testCase.verifyEqual(nameOf(range('End', 1700)), "Range start:1700");
            testCase.verifyEqual(nameOf(range()), "Range all");
            testCase.verifyEqual(nameOf(range('Start', 5, 'End', 15)), "Range 5:15");

            % Axis values: the settings are named, in the units of the axis.
            axisValues = 1000:10:1490;
            onAxis = {'Axis', axisValues, 'Units', "nm"};
            dash = char(8211);
            testCase.verifyEqual(nameOf(range('Start', 1100, 'Axis', axisValues), 'Units', "nm"), ...
                "Range 1100" + dash + "end nm");
            testCase.verifyEqual(nameOf(range('Start', 1100, 'End', 1390), onAxis{:}), ...
                "Range 1100" + dash + "1390 nm");
            testCase.verifyEqual(nameOf(range('End', 1390), onAxis{:}), ...
                "Range start" + dash + "1390 nm");
            testCase.verifyEqual(nameOf(range(), onAxis{:}), "Range all");
        end

        function rangeSelectorIndicesAreNamedByTheirAxisValues(testCase)
            % Variable indices exclude End. The name before fit is checked
            % against the variables the fitted selector keeps.
            axisValues = 1000:10:1490;
            settings = {{'Start', 5, 'End', 15}, {'Start', 5}, {'End', -1}, {'End', 15}};
            expected = ["1040" "1130"; "1040" "1490"; "1000" "1480"; "1000" "1130"];
            for k = 1:numel(settings)
                step = patworks.preprocessing.RangeSelector(settings{k}{:}, 'PositionUnits', "index");
                wanted = "Range " + expected(k, 1) + char(8211) + expected(k, 2) + " nm";
                before = patworks.plot.internal.stepName(step, Detail=true, Axis=axisValues, Units="nm");
                testCase.verifyEqual(before, wanted);
                fitted = fit(step, ones(3, 50));
                kept = axisValues(getSupport(fitted));
                testCase.verifyEqual(string([min(kept) max(kept)]), expected(k, :));

                % The same with the axis given to the selector itself.
                own = patworks.preprocessing.RangeSelector(settings{k}{:}, ...
                    'PositionUnits', "index", 'Axis', axisValues);
                testCase.verifyEqual(patworks.plot.internal.stepName(own, Detail=true, Units="nm"), wanted);
            end
        end

        % ------------------------------------------------------------ design space
        function replicatesCountEveryFactor(testCase)
            % A 2^3 factorial on two of its factors: four points of two runs
            % each, which are not replicates.
            schema = patworks.doe.FactorSchema(["Temperature", "pH", "Time"], ...
                Bounds=[20 80; 4 8; 1 5]);
            plan = patworks.doe.design(schema, Family="full-factorial", Randomize=false);
            h = patworks.plot.designSpace(plan, Visible="off");
            testCase.verifyEqual(h.Data.Replicates, ones(8, 1));
            testCase.verifyEqual(h.Data.RunsAtPoint, 2*ones(8, 1));
            testCase.verifyEqual(h.Info.NumPoints, 4);
            % The marker size follows the runs at the point.
            testCase.verifyEqual(reshape(h.Graphics.Points(1).SizeData, [], 1), ...
                repmat(1.5*patworks.plotting.Style.MarkerSize, 4, 1), AbsTol=1e-12);

            % The data tip names the runs a marker stands for.
            rows = h.Graphics.Points(1).DataTipTemplate.DataTipRows;
            tip = rows(strcmp({rows.Label}, 'Runs'));
            first = h.Data.Temperature == h.Graphics.Points(1).XData(1) & ...
                h.Data.pH == h.Graphics.Points(1).YData(1);
            texts = string(tip.Value);
            testCase.verifyEqual(texts(1), strjoin(h.Data.RunID(first), ", "));

            % The same with a categorical third factor and every run done twice.
            schema = patworks.doe.FactorSchema(["Temperature", "pH", "Catalyst"], ...
                Types=["continuous", "continuous", "categorical"], ...
                Bounds=[20 80; 4 8; NaN NaN], Levels={[20 80], [4 8], ["A", "B"]});
            plan = patworks.doe.design(schema, Family="full-factorial", Replicates=2, Randomize=false);
            h = patworks.plot.designSpace(plan, Visible="off");
            testCase.verifyEqual(h.Data.Replicates, 2*ones(16, 1));
            testCase.verifyEqual(h.Data.RunsAtPoint, 4*ones(16, 1));
        end

        function replicatesIgnoreTheRunType(testCase)
            % A forced run on a corner of the design repeats that setting,
            % but is drawn with its own marker.
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8]);
            forced = table(20, 4, 'VariableNames', {'Temperature', 'pH'});
            plan = patworks.doe.design(schema, Family="full-factorial", ForcedRuns=forced, ...
                Randomize=false);
            h = patworks.plot.designSpace(plan, Visible="off");
            corner = h.Data.Temperature == 20 & h.Data.pH == 4;
            testCase.assertEqual(nnz(corner), 2);
            testCase.verifyEqual(h.Data.Replicates, 1 + double(corner));
            testCase.verifyEqual(h.Data.RunsAtPoint, ones(5, 1));
            testCase.verifyEqual(h.Info.NumPoints, 5);
        end

        % ------------------------------------------------------------------ colours
        function tenFoldsSayThatColoursRepeat(testCase)
            ten = patworks.plot.cvSchemes(40, "venetian", NumFolds=10, Visible="off");
            testCase.verifyEmpty(ten.Graphics.Keys);
            testCase.verifySubstring(string(ten.Axes.Subtitle.String), "fold colours repeat");

            nine = patworks.plot.cvSchemes(40, "venetian", NumFolds=9, Visible="off");
            testCase.verifyEqual(string({nine.Graphics.Keys.DisplayName}), "Fold " + (1:9));
            colours = vertcat(nine.Graphics.Keys.MarkerFaceColor);
            testCase.verifySize(unique(round(colours, 6), 'rows'), [9 3]);
            testCase.verifyFalse(contains(string(nine.Axes.Subtitle.String), "repeat"));
        end

        function groupColoursSurviveAnEmptiedGroup(testCase)
            % Batch B has no reference values and is the test set, so the
            % residual plots and Cook's distance drop it. Batch C keeps the
            % third colour and marker, which it has in the score plot.
            [X, y] = testCase.bandSpectra(30);
            batch = repelem(["A"; "B"; "C"], 10);
            role = repmat("calibration", 30, 1);
            role(batch == "B") = "test";
            y = y + 0.3*sin(2*(1:30).');   % a fit without residuals has no Cook's distance
            y(batch == "B") = NaN;
            d = patworks.SpectralData(X, Axis=1000:10:1490, Y=y, ResponseNames="API", ...
                Samples=table(batch, role, 'VariableNames', {'Batch', 'Role'}));
            model = fit(patworks.regression.PLS(NumComponents=2), d.role("calibration"));

            scores = patworks.plot.scores(model, d, ColorBy="Batch", Visible="off");
            wanted = testCase.named(scores.Graphics.Points, "C");
            testCase.verifyEqual(wanted.CData, testCase.tab10(3), AbsTol=1e-12);

            views = {patworks.plot.residuals(model, d, ColorBy="Batch", Visible="off"), ...
                patworks.plot.blandAltman(model, d, ColorBy="Batch", Visible="off"), ...
                patworks.plot.innerRelation(model, d, ColorBy="Batch", Visible="off")};
            for k = 1:numel(views)
                testCase.verifyNumElements(views{k}.Graphics.Points, 2);
                shown = testCase.named(views{k}.Graphics.Points, "C");
                testCase.verifyEqual(shown.CData, wanted.CData, AbsTol=1e-12);
                testCase.verifyEqual(string(shown.Marker), string(wanted.Marker));
            end

            cooks = patworks.plot.distances(model, d, Statistic="cooks", ColorBy="Batch", Visible="off");
            testCase.verifyNumElements(cooks.Graphics.Bars, 2);
            bars = testCase.named(cooks.Graphics.Bars, "C");
            testCase.verifyEqual(bars.FaceColor, wanted.CData, AbsTol=1e-12);
        end

        function spectraColoursSurviveAnEmptiedGroup(testCase)
            % drawSpectra takes its colours by the same rule.
            spec = struct('Kind', "categorical", 'Values', ["A"; "C"], ...
                'Groups', ["A"; "B"; "C"], 'Label', "Batch");
            fig = figure('Visible', 'off');
            ax = axes(fig);
            hold(ax, 'on');
            lines = patworks.plot.internal.drawSpectra(ax, 1:3, [1 2 3; 2 3 4], spec);
            testCase.verifyNumElements(lines, 2);
            testCase.verifyEqual(lines(2).Color(1:3), testCase.tab10(3), AbsTol=1e-12);
        end

        function trajectoryGroupsKeepTheRoleStyleRule(testCase)
            % Beside a role name the other groups take purple and brown
            % (tab10 rows 5 and 6), as in every other plot.
            phase = repelem(["calibration"; "B"; "C"], 5);
            y = linspace(1, 10, 15).';
            p = y + 0.1*cos((1:15).');
            d = testCase.values(y, table(phase, 'VariableNames', {'Phase'}));
            h = patworks.plot.trajectory(p, d, GroupBy="Phase", Visible="off");
            testCase.assertNumElements(h.Graphics.Lines, 3);
            blue = patworks.plotting.internal.colorRgb("#4E79A7");
            testCase.verifyEqual(h.Graphics.Lines(1).Color, blue, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Lines(2).Color, testCase.tab10(5), AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Lines(3).Color, testCase.tab10(6), AbsTol=1e-12);

            points = patworks.plot.residuals(p, d, ColorBy="Phase", Visible="off");
            for k = 1:3
                testCase.verifyEqual(points.Graphics.Points(k).CData, h.Graphics.Lines(k).Color, ...
                    AbsTol=1e-12);
            end
        end

        % ---------------------------------------------------------------- subtitles
        function intervalsSubtitleCountsReferences(testCase)
            y = linspace(1, 10, 30).';
            p = y + 0.1;
            y(3:3:24) = NaN;
            h = patworks.plot.intervals(p, testCase.values(y), Lower=p - 1, Upper=p + 1, Visible="off");
            testCase.verifyEqual(h.Info.N, 22);
            testCase.verifySubstring(string(h.Axes.Subtitle.String), "22 with reference");
        end

        function predictedSubtitleCountsReferences(testCase)
            y = linspace(1, 10, 30).';
            p = y + 0.1*cos((1:30).');
            complete = testCase.values(y);
            holes = y;
            holes(3:3:24) = NaN;
            partial = testCase.values(holes);

            h = patworks.plot.predicted(p, partial, Visible="off");
            testCase.verifySubstring(string(h.Axes.Subtitle.String), "22 of 30 with reference");
            h = patworks.plot.predicted(p, complete, Visible="off");
            testCase.verifyFalse(contains(string(h.Axes.Subtitle.String), "with reference"));
            h = patworks.plot.predicted(p, partial, Subtitle="my own", Visible="off");
            testCase.verifyEqual(string(h.Axes.Subtitle.String), "my own");

            short = y(1:10);
            short([2 5 7]) = NaN;
            h = patworks.plot.predicted(p, complete, testCase.values(short), ...
                Predictions={[], p(1:10)}, Names=["cal" "test"], Visible="off");
            testCase.verifySubstring(string(h.Axes.Subtitle.String), ...
                "cal 30 of 30, test 7 of 10 with reference");
        end
    end
end

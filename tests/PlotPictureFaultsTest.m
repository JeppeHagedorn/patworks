classdef PlotPictureFaultsTest < matlab.unittest.TestCase
    %PlotPictureFaultsTest - Labels, cards and legends stay readable in patworks.plot
    %   Properties of the drawn plots, not pixel positions: chooseCorner
    %   keeps clear of texts, limit lines and histogram bars, labels stay
    %   inside the frame, long texts take a second line, markers keep off the
    %   frame, legends name what is drawn, and cards count what the reader
    %   sees.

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
        function ax = unitAxes()
            % Hidden axes from 0 to 1 with one point in the middle.
            ax = axes(figure(Visible="off"));
            hold(ax, 'on');
            plot(ax, 0.5, 0.5, 'o');
            xlim(ax, [0 1]);
            ylim(ax, [0 1]);
        end
    end

    methods (Test)
        %% The corner of a card or legend
        function cornerAvoidsTextsAndLimitLines(testCase)
            corner = @(ax) patworks.plotting.internal.chooseCorner(ax);
            ax = testCase.unitAxes();
            testCase.verifyEqual(corner(ax), "northeast");
            % Dotted lines are neutral references, like the grid.
            yline(ax, 0.9, ':');
            testCase.verifyEqual(corner(ax), "northeast");
            sample = text(ax, 0.95, 0.95, "S12345", HorizontalAlignment="right");
            testCase.verifyEqual(corner(ax), "northwest");
            sample.Visible = "off";
            testCase.verifyEqual(corner(ax), "northeast");
            sample.Visible = "on";
            % A limit line through both upper corners leaves the lower ones.
            limit = yline(ax, 0.9, '--', "Limit", HandleVisibility="off");
            testCase.verifyEqual(corner(ax), "southeast");
            % The answer does not depend on the layout having been done.
            drawnow;
            testCase.verifyEqual(corner(ax), "southeast");
            delete(limit);
            testCase.verifyEqual(corner(ax), "northwest");
        end

        function aSampleInACornerCanCostMoreThanAText(testCase)
            % One sample of 220 is a share of 0.5 %: less than a text. With
            % PointCost the corner with the text is taken instead; points
            % of a curve are no samples.
            ax = testCase.unitAxes();
            hold(ax, 'on');
            x = [repmat(0.5, 199, 1); repmat(0.1, 10, 1); repmat(0.9, 10, 1); 0.9];
            y = [repmat(0.5, 199, 1); repmat(0.1, 20, 1); 0.9];
            points = scatter(ax, x, y);
            text(ax, 0.1, 0.9, "A");
            set(ax, 'XLim', [0 1], 'YLim', [0 1]);
            corner = @(varargin) patworks.plotting.internal.chooseCorner(ax, varargin{:});
            testCase.verifyEqual(corner(), "northeast");
            testCase.verifyEqual(corner(PointCost=0.25), "northwest");
            delete(points);
            curve = plot(ax, x, y, '-');
            set(ax, 'XLim', [0 1], 'YLim', [0 1]);
            testCase.verifyEqual(corner(PointCost=0.25), "northeast");
            set(curve, 'LineStyle', 'none', 'Marker', 'o');
            testCase.verifyEqual(corner(PointCost=0.25), "northwest");
        end

        function cornerIgnoresTheTitleAndLabels(testCase)
            ax = testCase.unitAxes();
            title(ax, "A title", "A subtitle");
            xlabel(ax, "x");
            ylabel(ax, "y");
            testCase.verifyEqual(patworks.plotting.internal.chooseCorner(ax), "northeast");
        end

        function cornerAvoidsHistogramBars(testCase)
            fig = figure(Visible="off");
            ax = axes(fig);
            histogram(ax, 'BinEdges', 0:10, 'BinCounts', 0:9);
            xlim(ax, [0 10]);
            ylim(ax, [0 10]);
            testCase.verifyEqual(patworks.plotting.internal.chooseCorner(ax), "northwest");
            % An axes with nothing but a text has a free corner too.
            empty = axes(figure(Visible="off"));
            text(empty, 0.95, 0.95, "S12345", HorizontalAlignment="right");
            testCase.verifyEqual(patworks.plotting.internal.chooseCorner(empty), "northwest");
        end

        %% Texts of the axes
        function longSubtitleAndYLabelTakeASecondLine(testCase)
            [~, ax] = patworks.plotting.setupFigure(FigSize=[4 3], Visible="off");
            pieces = ["PLS" "4 LV" "autoscaled spectra" "beer calibration set" "n = 40" ...
                "variables 926" "random subsets" "ten folds"];
            subtitleText = strjoin(pieces, "  ·  ");
            yText = "Centred effect on the predicted concentration of original extract (% Plato)";
            patworks.plot.internal.finish(ax, "Title", subtitleText, "x", yText);
            shown = linesOf(ax.Subtitle);
            testCase.verifyEqual(numel(shown), 2);
            testCase.verifyEqual(strjoin(shown, "  ·  "), subtitleText);
            shown = linesOf(ax.YLabel);
            testCase.verifyEqual(numel(shown), 2);
            testCase.verifyEqual(strjoin(shown, " "), yText);

            % The unit in brackets stays in one piece; only a bracket longer
            % than a line is broken inside.
            [~, wide] = patworks.plotting.setupFigure(FigSize=[8.6 5.0], Visible="off");
            yText = "Centred effect on predicted original extract (% Plato)";
            patworks.plot.internal.finish(wide, "Title", "", "x", yText);
            shown = linesOf(wide.YLabel);
            testCase.verifyEqual(numel(shown), 2);
            testCase.verifyEqual(strjoin(shown, " "), yText);
            testCase.verifyTrue(endsWith(shown(end), "(% Plato)"));
            yText = "Response (" + strjoin(repmat("word", 1, 16), " ") + ")";
            patworks.plot.internal.finish(wide, "Title", "", "x", yText);
            shown = linesOf(wide.YLabel);
            testCase.verifyEqual(strjoin(shown, " "), yText);
            testCase.verifyTrue(startsWith(shown(1), "Response (word"));

            % Short texts, and texts without a place to break, are untouched.
            unbroken = join(repmat("x", 1, 200), "");
            patworks.plot.internal.finish(ax, "Title", unbroken, "x", "Predicted (mg)");
            testCase.verifyEqual(linesOf(ax.Subtitle), unbroken);
            testCase.verifyEqual(linesOf(ax.YLabel), "Predicted (mg)");

            % A tile has only its share of the figure.
            fig = figure(Visible="off", Position=[100 100 1200 500]);
            layout = tiledlayout(fig, 1, 4);
            tile = nexttile(layout);
            patworks.plot.internal.finish(tile, "Title", subtitleText);
            testCase.verifyEqual(strjoin(linesOf(tile.Subtitle), "  ·  "), subtitleText);
            testCase.verifyEqual(numel(linesOf(tile.Subtitle)), 2);
        end

        %% Labels beside points
        function outwardLabelsStayInsideTheFrame(testCase)
            [~, ax] = patworks.plotting.setupFigure(FigSize=[6 6], Visible="off");
            hold(ax, 'on');
            xlim(ax, [-1.05 1.05]);
            ylim(ax, [-1.05 1.05]);
            x = [1; 1; 0; 0; -1; 0.7; 0.3];
            y = [0; 0.01; 1; -1; 0; 0.7; 0.3];
            names = "Band " + string((1:7).') + " nm";
            handles = patworks.plot.internal.outwardLabels(ax, x, y, names, [0 0 0]);
            testCase.assertEqual(numel(handles), 7);
            boxes = zeros(7, 4);
            for k = 1:7
                e = handles(k).Extent;
                boxes(k, :) = [e(1), e(1) + e(3), e(2), e(2) + e(4)];
                testCase.verifyEqual(string(handles(k).String), names(k));
                testCase.verifyEqual(string(handles(k).Units), "data");
            end
            testCase.verifyGreaterThan(boxes(:, [1 3]), -1.05);
            testCase.verifyLessThan(boxes(:, [2 4]), 1.05);
            % Two neighbours at the same edge do not cover each other.
            apart = boxes(1, 4) <= boxes(2, 3) || boxes(2, 4) <= boxes(1, 3);
            testCase.verifyTrue(apart);
            % A label with room keeps its place outside of the point.
            testCase.verifyGreaterThan(boxes(7, 1), 0.3);
            testCase.verifyGreaterThan(boxes(7, 3), 0.3);
        end

        %% Colours and groups
        function groupsCarryNames(testCase)
            iris = patworks.datasets.load("iris");
            spec = patworks.plot.internal.colorSpec(iris, "Class");
            testCase.verifyEqual(sort(spec.Groups), sort(string(categories(iris.Samples.Class))));

            % Group numbers get the name of their column. The five-pointed
            % and six-pointed stars are larger than the other markers.
            samples = table("S" + string(1:7).', (1:7).', 'VariableNames', {'SampleID', 'Instrument'});
            d = patworks.SpectralData(zeros(7, 1), Samples=samples);
            spec = patworks.plot.internal.colorSpec(d, "Instrument");
            [~, ax] = patworks.plotting.setupFigure(Visible="off");
            hold(ax, 'on');
            [handles, labels] = patworks.plot.internal.drawPoints(ax, (1:7).', (1:7).', spec, d.SampleID);
            testCase.verifyEqual(labels, "Instrument " + string(1:7).');
            star = ismember(string(get(handles, 'Marker')), ["pentagram" "hexagram"]);
            area = cell2mat(get(handles, 'SizeData'));
            testCase.assertEqual(nnz(star), 2);
            testCase.verifyGreaterThan(min(area(star)), max(area(~star)));
        end

        function groupNumbersReadTheSameInEveryPlot(testCase)
            [model, d] = calibration();
            d = d.join(table(d.SampleID, repmat([1; 2], d.NumSamples / 2, 1), ...
                'VariableNames', {'SampleID', 'Instrument'}));
            names = "Instrument " + (1:2);
            h = patworks.plot.spectra(d, ColorBy="Instrument", Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), names);
            h = patworks.plot.spectra(d, ColorBy="Instrument", Summary="mean", Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), names + " (n = 15)");
            testCase.verifyEqual(h.Data.Group, ["1"; "2"]);
            h = patworks.plot.distances(model, d, ColorBy="Instrument", Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), names);
            h = patworks.plot.trajectory(model, d, GroupBy="Instrument", Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), [names "Reference"]);

            % Group names, and the group without a value, stay as they are.
            named = @(groups) patworks.plot.internal.groupNames(groups, "Batch");
            testCase.verifyEqual(named(["A"; "2"]), ["A"; "2"]);
            testCase.verifyEqual(named(["3"; "(missing)"]), ["Batch 3"; "(missing)"]);
            testCase.verifyEqual(named("(missing)"), "(missing)");
            testCase.verifyEqual(patworks.plot.internal.groupNames(["1"; "2"], ""), ["1"; "2"]);
        end

        %% Cards and legends of single plots
        function screeningCardCountsTheModelsInsideTheLimits(testCase)
            % Models 1-3 lie inside both limits. With a limit below every
            % model the screen's own fallback is not called a sweet spot.
            id = (1:4).';
            rmsecv = [1.00; 1.01; 1.02; 1.30];
            ratio = [1.20; 1.10; 1.15; 1.12];
            sweet = [true; false; false; false];
            models = table(id, id, rmsecv ./ ratio, rmsecv, ratio, sweet, 'VariableNames', ...
                {'ModelID', 'NumComponents', 'RMSEC', 'RMSECV', 'Ratio', 'InSweetSpot'});
            result = struct('Models', models, 'BestModelID', 1, ...
                'Thresholds', struct('MaxRatio', 1.25, 'RMSECVLimit', 1.05));
            h = patworks.plot.screening(result, Visible="off");
            testCase.verifySubstring(cardOf(h), "3 in sweet spot");
            testCase.verifyEqual(h.Info.NumSweetSpot, 1);
            testCase.verifyTrue(any(linesOf(h.Graphics.Legend) == "1 LV"));
            testCase.verifyLessThan(h.Axes.XLim(1), min(rmsecv));
            testCase.verifyGreaterThan(h.Axes.XLim(2), max(rmsecv));

            result.Thresholds.MaxRatio = 1.05;
            h = patworks.plot.screening(result, Visible="off");
            testCase.verifySubstring(cardOf(h), "none within both limits");
        end

        function tuningUsesALogAxisFromTwoDecades(testCase)
            values = [0.3 1 3 10 30];
            for top = [30 3]
                used = values(values <= top);
                parameters = arrayfun(@(v) struct('BoxConstraint', v), used(:), 'UniformOutput', false);
                count = numel(used);
                results = table((1:count).', repmat("passed", count, 1), parameters, ...
                    'VariableNames', {'MeanScore', 'Status', 'Parameters'});
                result = struct('Results', results, 'BestIndex', 1, 'Scoring', "rmse");
                h = patworks.plot.tuning(result, Visible="off");
                expected = "linear";
                if top == 30
                    expected = "log";
                end
                testCase.verifyEqual(string(h.Axes.XScale), expected);
            end
        end

        function markersKeepOffTheFrameAndLegendsNameTheSeries(testCase)
            [model, d] = calibration();
            h = patworks.plot.residuals(model, d, Limits=true, Visible="off");
            testCase.verifyTrue(inside(h.Axes, h.Data.X, h.Data.Residual));
            h = patworks.plot.trajectory(model, d, Visible="off");
            testCase.verifyTrue(inside(h.Axes, (1:d.NumSamples).', [h.Data.Predicted, h.Data.Reference]));
            testCase.verifyEqual(linesOf(h.Graphics.Legend), ["Predicted" "Reference"]);
            h = patworks.plot.scores(model, d, Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), "95 % limit");
            h = patworks.plot.scores(model, d, ColorBy="role", Visible="off");
            testCase.verifyEqual(linesOf(h.Graphics.Legend), ["calibration" "test" "95 % limit"]);
        end

        function cardsUseTheShortNames(testCase)
            [model, d] = calibration();
            h = patworks.plot.predicted(model, d.role("calibration"), Visible="off");
            card = cardOf(h);
            testCase.verifySubstring(card, "RPDC ");
            testCase.verifyFalse(contains(card, "SD/RMSE"));
            h = patworks.plot.outlierMap(model, d, ColorBy="role", Visible="off");
            % Free height for the card above the data and the Q limit.
            top = max([h.Data.Q; h.Info.QLimit]);
            testCase.verifyGreaterThan(h.Axes.YLim(2), 1.2 * top);
            testCase.verifyEqual(string(h.Graphics.Legend.Location), "northeastoutside");
        end
    end
end

function tf = inside(ax, x, y)
    tf = all(x > ax.XLim(1) & x < ax.XLim(2)) && all(y > ax.YLim(1) & y < ax.YLim(2), 'all');
end

function lines = linesOf(handle)
    % The lines of a text, or the entries of a legend, as a string row.
    lines = strip(splitlines(join(reshape(string(handle.String), 1, []), newline)));
    lines = reshape(lines, 1, []);
end

function text = cardOf(h)
    text = join(linesOf(h.Graphics.Metrics), " ");
end

function [model, d] = calibration()
    % 30 spectra of one band, rows 1-20 calibration and 21-30 test.
    stream = RandStream('mt19937ar', 'Seed', 7);
    n = 30;
    axisValues = 1000:10:1490;
    y = linspace(1, 10, n).' + 0.2 * randn(stream, n, 1);
    X = y * exp(-((axisValues - 1250) / 40).^2) + 0.05 * randn(stream, n, numel(axisValues));
    role = repmat("calibration", n, 1);
    role(21:end) = "test";
    samples = table("S" + string(1:n).', role, 'VariableNames', {'SampleID', 'Role'});
    d = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="API", ResponseUnits="mg", Samples=samples);
    model = fit(patworks.regression.PLS(NumComponents=2), d.role("calibration"));
end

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

        function legendsAskedForTheClearestCornerCoverNoSample(testCase)
            ax = axes(figure(Visible="off"));
            x = [repmat(0.5, 199, 1); 0.1];
            y = [repmat(0.5, 199, 1); 0.95];
            scatter(ax, x, y, 'DisplayName', "Train");
            set(ax, 'XLim', [0 1], 'YLim', [0 1]);
            patworks.plotting.internal.updateLegend(ax, Location="clearest");
            testCase.verifyEqual(string(ax.Legend.Location), "northeast");
            testCase.verifyEqual(string(ax.Legend.String), "Train");
        end

        function aCardWithABoxCoversNoLoneSample(testCase)
            % Curves in every region but the southeast, which holds one
            % sample of 200: the smallest share, but a box would hide it.
            ax = testCase.unitAxes();
            hold(ax, 'on');
            scatter(ax, [repmat(0.5, 199, 1); 0.9], [repmat(0.5, 199, 1); 0.1]);
            plot(ax, [0 1], [0.9 0.9], '-');
            plot(ax, [0 0.5], [0.1 0.1], '-');
            set(ax, 'XLim', [0 1], 'YLim', [0 1]);
            side = @(card) string({card.HorizontalAlignment, card.VerticalAlignment});
            card = patworks.plotting.internal.metricsBox(ax, "r = 0.9", Location="auto");
            testCase.verifyNotEqual(side(card), ["right" "bottom"]);
            % Text without a box hides nothing: the smallest share.
            card = patworks.plotting.internal.metricsBox(ax, "r = 0.9", Location="auto", Transparent=true);
            testCase.verifyEqual(side(card), ["right" "bottom"]);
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

            % A long text turns inwards, whatever size the display reports.
            long = patworks.plot.internal.outwardLabels(ax, [0.8; -0.8], [0; 0.02], ...
                repmat("A label of forty characters, all counted", 2, 1), [0 0 0]);
            testCase.verifyEqual(string(long(1).HorizontalAlignment), "right");
            testCase.verifyEqual(string(long(2).HorizontalAlignment), "left");
        end

        function biplotFixesItsFrameBeforeTheLabels(testCase)
            iris = patworks.datasets.load("iris");
            model = fit(patworks.decomposition.PCA(NumComponents=2), iris);
            h = patworks.plot.biplot(model, iris, Visible="off");
            tips = h.Info.LoadingDisplayFactor * h.Info.Loadings(h.Info.Selected, :);
            shown = [0 0; h.Info.Scores; tips];
            testCase.verifyTrue(inside(h.Axes, shown(:, 1), shown(:, 2)));
            testCase.verifyEqual(h.Axes.XLim, ...
                [min(shown(:, 1)), max(shown(:, 1))] + 0.07 * [-1 1] * spanOf(shown(:, 1)), AbsTol=1e-12);
            % The longest arrow ends near the frame: its label (Petal Length)
            % turns to the inner side.
            [~, longest] = max(abs(tips(:, 1)));
            label = h.Graphics.VariableLabels(longest);
            testCase.verifyEqual(lower(string(label.String)), lower(string(iris.Info.FeatureNames(3))));
            expected = "right";
            if tips(longest, 1) < 0
                expected = "left";
            end
            testCase.verifyEqual(string(label.HorizontalAlignment), expected);
        end

        function legendsOfEqualAspectAxesHaveANamedCorner(testCase)
            corners = ["northeast" "northwest" "southeast" "southwest"];
            ax = testCase.unitAxes();
            testCase.verifyEqual(patworks.plot.internal.legendCorner(ax, []), "best");
            ax.DataAspectRatio = [1 1 1];
            testCase.verifyEqual(patworks.plot.internal.legendCorner(ax, []), ...
                patworks.plotting.internal.chooseCorner(ax));

            iris = patworks.datasets.load("iris");
            model = fit(patworks.decomposition.PCA(NumComponents=2), iris);
            h = patworks.plot.biplot(model, iris, ColorBy="Class", Visible="off");
            testCase.verifyTrue(ismember(string(h.Graphics.Legend.Location), corners));
            h = patworks.plot.correlationLoadings(model, iris, Visible="off");
            corner = string(h.Graphics.Legend.Location);
            testCase.assertTrue(ismember(corner, corners));
            % Four variables: the legend takes a corner without any.
            side = [2 * endsWith(corner, "east") - 1, 2 * startsWith(corner, "north") - 1];
            hidden = all(h.Data.Correlations .* side > [0.168 0.546], 2);
            testCase.verifyFalse(any(hidden));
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
            % Their thin arms have an edge in their own colour, not in white.
            for k = reshape(find(star), 1, [])
                testCase.verifyEqual(handles(k).MarkerEdgeColor, handles(k).CData, AbsTol=1e-12);
            end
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

            % A high ratio limit makes the axis long: the lowest model still
            % keeps off the frame.
            result.Models.Ratio(4) = 0.98;
            result.Models.RMSEC(4) = 1.30 / 0.98;
            result.Thresholds.MaxRatio = 4;
            h = patworks.plot.screening(result, Visible="off");
            testCase.verifyGreaterThan(0.98 - h.Axes.YLim(1), 0.03 * diff(h.Axes.YLim));
        end

        function cardsUseShortLines(testCase)
            iris = patworks.datasets.load("iris");
            model = fit(patworks.classification.SIMCA(NumComponents=2), iris);
            h = patworks.plot.classScores(model, iris, Visible="off");
            names = h.Info.Classes;
            lines = linesOf(h.Graphics.Metrics);
            testCase.verifyEqual(lines(1:2), ["Only " + names(1) + " " + h.Info.NumOnlyA, ...
                "Only " + names(2) + " " + h.Info.NumOnlyB]);
            testCase.verifyEqual(lines(3), "Both " + h.Info.NumBoth + "  ·  neither " + h.Info.NumNeither);
            testCase.verifySubstring(join(linesOf(h.Axes.Subtitle), "  ·  "), ...
                sprintf("%g %% limits", 100 * h.Info.Confidence));

            [model, d] = calibration();
            h = patworks.plot.outlierMap(model, d, Visible="off");
            count = h.Info.Quadrants.N;
            testCase.verifyEqual(linesOf(h.Graphics.Metrics), ["Orthogonal outliers " + count(3), ...
                "Bad leverage " + count(4), "Good leverage " + count(2), "Regular " + count(1)]);
        end

        %% More samples than pixels
        function cvSchemesDrawLanesForManySamples(testCase)
            n = 730;
            make = @(varargin) patworks.modelSelection.makeSplits(n, varargin{:});
            plans = struct('Blocks', make(Method="contiguous", NumFolds=4), ...
                'Blinds', make(Method="venetian", NumFolds=4), ...
                'Holdout', make(Method="holdout", TestFraction=0.25));
            h = patworks.plot.cvSchemes(n, plans, Visible="off");
            testCase.verifyEqual(h.Info.SamplesPerColumn, 3);
            testCase.verifyEqual(size(h.Info.FoldCodes), [3 n]);
            % Each column is one lane cell per fold: the fold when it tests
            % one of the three samples, else -1. The last lane is "not tested".
            levels = [1 2 3 4 0];
            expected = -ones(15, 244);
            for s = 1:3
                for k = 1:5
                    for c = 1:244
                        members = 3 * c - 2:min(3 * c, n);
                        if any(h.Info.FoldCodes(s, members) == levels(k))
                            expected(5 * (s - 1) + k, c) = levels(k);
                        end
                    end
                end
            end
            drawn = h.Graphics.Image;
            testCase.verifyEqual(drawn.CData, expected);
            testCase.verifyEqual(drawn.XData, [2 731]);
            testCase.verifyEqual(drawn.YData, [0.6 3.4], AbsTol=1e-12);
            % One colour per code, white first.
            testCase.verifyEqual(size(colormap(h.Axes), 1), 6);
            testCase.verifyEqual(h.Axes.CLim, [-1.5 4.5]);
            map = colormap(h.Axes);
            testCase.verifyEqual(map(1, :), [1 1 1]);
            testCase.verifySubstring(join(linesOf(h.Axes.Subtitle), "  ·  "), "columns of 3 samples");

            % Too many folds for lanes: the grid, and a note.
            h = patworks.plot.cvSchemes(n, {make(NumFolds=25)}, Visible="off");
            testCase.verifyEqual(h.Graphics.Image.CData, h.Info.FoldCodes);
            testCase.verifyEqual(h.Info.SamplesPerColumn, 1);
            testCase.verifySubstring(join(linesOf(h.Axes.Subtitle), "  ·  "), "zoom in");
            % 350 samples have a column each.
            h = patworks.plot.cvSchemes(350, "venetian", NumFolds=4, Visible="off");
            testCase.verifyEqual(h.Graphics.Image.CData, h.Info.FoldCodes);
            testCase.verifyFalse(contains(join(linesOf(h.Axes.Subtitle), " "), "zoom in"));
        end

        function longRowLabelsLeaveLessRoomForTheSubtitle(testCase)
            % The labels push the axes to the right; the subtitle was
            % measured from the default left edge and its end, the number
            % of samples, was cut at the edge of the figure.
            n = 728;
            plan = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=4);
            names = "Venetian blinds, four folds, long name " + (1:4);
            h = patworks.plot.cvSchemes(n, {plan, plan, plan, plan}, Names=names, Visible="off");
            shown = linesOf(h.Axes.Subtitle);
            testCase.verifyEqual(numel(shown), 2);
            testCase.verifyEqual(strjoin(shown, "  ·  "), ...
                "4 designs  ·  one lane per fold, columns of 3 samples  ·  n = 728");
            % Short labels leave the room the text needs.
            h = patworks.plot.cvSchemes(n, {plan, plan, plan, plan}, Names=["A" "B" "C" "D"], Visible="off");
            testCase.verifyEqual(numel(linesOf(h.Axes.Subtitle)), 1);
        end

        function splitsSayWhenColumnsAreTooNarrow(testCase)
            % Folds that alternate from sample to sample need the note above
            % 350 samples; whole blocks are drawn as they are.
            cases = {730, "venetian", true; 730, "contiguous", false; 350, "venetian", false};
            for k = 1:size(cases, 1)
                n = cases{k, 1};
                plan = patworks.modelSelection.makeSplits(n, Method=cases{k, 2}, NumFolds=4);
                h = patworks.plot.splits(plan, n, Visible="off");
                shown = join(linesOf(h.Axes.Subtitle), "  ·  ");
                testCase.verifyEqual(contains(shown, "zoom in"), cases{k, 3});
                testCase.verifyEqual(h.Graphics.Image.CData, h.Info.RoleCodes);
            end
        end

        %% Drawing classes of the inspectors
        function cohortCardsAreShortAndHideNothing(testCase)
            ax = axes(figure(Visible="off"));
            train = patworks.plotting.PredictedVsActualPlot([1; 2; 3; 4], [1.1; 1.9; 3.1; 3.9], ...
                Label="Train", Units="mg", NumComponents=2);
            train.render(ax);
            box = findall(ax, 'Tag', 'PATworksMetricsBox');
            testCase.assertNumElements(box, 1);
            shown = join(linesOf(box), " ");
            % The errors cancel: no sign and no round-off.
            testCase.verifySubstring(shown, "Bias = 0");
            testCase.verifyFalse(contains(shown, "Bias = 0."));
            testCase.verifyTrue(isnumeric(box.BackgroundColor));
            testCase.verifyEqual(count(shown, " mg"), 1);
            testCase.verifyFalse(contains(shown, "SD/RMSE"));

            test = patworks.plotting.PredictedVsActualPlot([1.5; 2.5; 3.5], [1.6; 2.7; 3.8], ...
                Label="Test", Units="mg", AddIdealLine=false);
            test.render(ax);
            box = findall(ax, 'Tag', 'PATworksMetricsBox');
            testCase.assertNumElements(box, 1);
            shown = join(linesOf(box), " ");
            testCase.verifyEqual(count(shown, "(n="), 2);
            testCase.verifySubstring(shown, "Bias = +0.2");
            testCase.verifyEqual(count(shown, " mg"), 2);
            testCase.verifyEqual(string(box.BackgroundColor), "none");
        end

        function residualDistributionLeavesHeightForItsTexts(testCase)
            % The sum of these residuals is 5.6e-17, not 0.
            residuals = patworks.plotting.ResidualDistributionPlot([0.1; 0.2; -0.3], Bins=3);
            [~, ax] = residuals.render(Visible="off");
            data = residuals.getData();
            testCase.verifyGreaterThanOrEqual(ax.YLim(2), 1.25 * max([data.Counts(:); data.NormalY(:)]) - 1e-12);
            testCase.verifyEqual(ax.YLim(1), 0);
            box = findall(ax, 'Tag', 'PATworksMetricsBox');
            testCase.verifyTrue(ismember("Mean: 0", linesOf(box)));
            % 0 for a normal distribution, so it is named as the excess.
            testCase.verifyTrue(any(startsWith(linesOf(box), "Excess kurtosis: ")));
            testCase.verifySubstring(join(linesOf(ax.Legend), " "), "μ = 0,");
        end

        function varianceLegendKeepsClearOfTheTickLabels(testCase)
            [model, ~] = calibration();
            ratio = model.ExplainedXVarianceRatio;
            shown = patworks.plotting.ExplainedVariancePlot(ratio);
            [~, ax] = shown.render(Visible="off");
            testCase.verifyEqual(string(ax.Legend.Location), "east");
        end

        function residualTipsNameTheHorizontalAxis(testCase)
            r = [0.1; -0.2; 0.1];
            cases = {{}, {}, "Sample Index"; {'XValues', [1; 2; 3]}, {}, "X Values"; ...
                {'XValues', [1; 2; 3]}, {'XLabel', "Predicted (mg)"}, "Predicted (mg)"};
            for k = 1:size(cases, 1)
                shown = patworks.plotting.YResidualsPlot(r, cases{k, 1}{:});
                [~, ax] = shown.render('Visible', "off", cases{k, 2}{:});
                points = findobj(ax, 'Type', 'scatter');
                testCase.assertNumElements(points, 1);
                rows = points.DataTipTemplate.DataTipRows;
                testCase.verifyEqual(string(rows(1).Label), cases{k, 3});
                testCase.verifyEqual(string(ax.XLabel.String), cases{k, 3});
            end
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

function width = spanOf(x)
    width = max(x) - min(x);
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

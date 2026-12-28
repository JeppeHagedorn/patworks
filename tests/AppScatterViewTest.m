classdef AppScatterViewTest < matlab.unittest.TestCase
    %AppScatterViewTest - The shared sample scatter view: 1:1 line, zero line, log axes, cohort labels, click rule
    %   The drawing basics (cohorts, keys, limits, prompts) are covered in
    %   AppExploreTest; this class covers what Model and Classification
    %   use the view for, and the rules every app plot shares: ticks of a
    %   log axis, the corner of a legend, a bias of rounding noise.

    methods (Test, TestTags = {'Graphics'})
        function diagonalGivesBothAxesOneRange(testCase)
            [view, ax] = testCase.openView();
            view.setDiagonal(true);
            view.setPoints([1; 2; 3], [1.5; 4; 2], repmat("Calibration", 3, 1));
            testCase.verifyEqual(ax.XLim, ax.YLim);
            testCase.verifyLessThan(ax.XLim(1), 1);
            testCase.verifyGreaterThan(ax.XLim(2), 4);
            diagonal = findall(ax, 'Tag', 'PATworksDiagonal');
            testCase.verifyEqual(diagonal.XData, ax.XLim);
            testCase.verifyEqual(diagonal.YData, ax.XLim);
            testCase.verifyEqual(string(ax.Legend.String(end)), "1:1");
            % A zoom, then resetView: one range again.
            ax.XLim = [2 3];
            view.resetView();
            testCase.verifyEqual(ax.XLim, ax.YLim);
            view.setDiagonal(false);
            testCase.verifyTrue(all(isnan(diagonal.XData)));
            testCase.verifyFalse(any(string(ax.Legend.String) == "1:1"));
        end

        function zeroLineAloneAndCohortLabels(testCase)
            [view, ax] = testCase.openView();
            view.setPoints([1; 2; 3], [-1; 0; 1], ["Calibration"; "Calibration"; "Test"]);
            view.setZeroLines(true, "y");
            testCase.verifyEqual(zeroLines(ax), "y");
            view.setPrompt("Wait");
            testCase.verifyEmpty(zeroLines(ax));
            view.setPrompt("");
            testCase.verifyEqual(zeroLines(ax), "y", 'The prompt keeps the choice of line.');
            view.setZeroLines(true, "both");
            testCase.verifyEqual(sort(zeroLines(ax)), ["x", "y"]);
            view.setCohortLabel("Calibration", "Calibration (CV)");
            testCase.verifyEqual(string(ax.Legend.String(1:2)), ["Calibration (CV) · 2", "Test · 1"]);
            view.setCohortLabel("Calibration", "");
            testCase.verifyEqual(string(ax.Legend.String(1)), "Calibration · 2");
            inside = patworks.app.internal.ScatterView(axes(ancestor(ax, 'figure')), LegendLocation="northwest");
            testCase.addTeardown(@() delete(inside));
            inside.setPoints([1; 2], [1; 2], ["Calibration"; "Test"]);
            testCase.verifyEqual(string(inside.Axes.Legend.Location), "northwest");
            testCase.verifyEqual(string(inside.Axes.Legend.Orientation), "vertical");
            % "corner": the corner the points leave clearest, chosen in
            % MATLAB (MATLAB's "best" is placed by the browser); it moves
            % when the points do.
            corner = patworks.app.internal.ScatterView(axes(ancestor(ax, 'figure')), LegendLocation="corner");
            testCase.addTeardown(@() delete(corner));
            x = [0.1; 0.15; 0.2; 0.9; 0.95; 1];
            corner.setPoints(x, x, repmat("Calibration", 6, 1));
            testCase.verifyTrue(ismember(string(corner.Axes.Legend.Location), ["northwest", "southeast"]));
            first = string(corner.Axes.Legend.Location);
            corner.setPoints(x, 1 - x, repmat("Calibration", 6, 1));
            second = string(corner.Axes.Legend.Location);
            testCase.verifyTrue(ismember(second, ["northeast", "southwest"]), second);
            testCase.verifyNotEqual(second, first);
            % A zoom or pan (new limits) moves it too: three clusters
            % (top left, bottom right, bottom left) leave only the top
            % right corner clear; zoomed so that the top left cluster
            % fills the top right corner, the legend leaves it.
            zoomed = patworks.app.internal.ScatterView(axes(ancestor(ax, 'figure')), LegendLocation="corner");
            testCase.addTeardown(@() delete(zoomed));
            px = [0.1; 0.15; 0.2; 0.8; 0.85; 0.9; 0.1; 0.15; 0.2];
            py = [0.8; 0.85; 0.9; 0.1; 0.15; 0.2; 0.1; 0.15; 0.2];
            zoomed.setPoints(px, py, repmat("Calibration", 9, 1));
            set(zoomed.Axes, 'XLim', [0 1], 'YLim', [0 1]);
            drawnow;
            testCase.verifyEqual(string(zoomed.Axes.Legend.Location), "northeast");
            set(zoomed.Axes, 'XLim', [-0.5 0.22], 'YLim', [0.3 0.92]);
            drawnow;
            moved = string(zoomed.Axes.Legend.Location);
            testCase.verifyNotEqual(moved, "northeast");
            testCase.verifyEqual(moved, patworks.plotting.internal.chooseCorner(zoomed.Axes, BoxSize=[0.48 0.34]));
            testCase.verifyError(@() patworks.app.internal.ScatterView(axes(ancestor(ax, 'figure')), ...
                LegendLocation="best"), 'MATLAB:validators:mustBeMember');
        end

        function aFixedHeaderNeverChangesTheAxesTitle(testCase)
            % FixedHeader: the title and info line are text objects; the
            % axes' own title and subtitle keep one blank line each, so a
            % tiled layout never measures new text.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, Title="Map", Tag="V", FixedHeader=true, ...
                InfoLines=1, InfoWidth=Inf);
            testCase.addTeardown(@() delete(view));
            view.setPoints([1; 2], [1; 2], ["Calibration"; "Test"]);
            view.setTitle("Predicted vs reference · NumComponents = 4");
            view.setInfo("Calibration: cross-validated");
            testCase.verifyEqual(view.TitleString, "Predicted vs reference · NumComponents = 4");
            testCase.verifyEqual(view.InfoString, "Calibration: cross-validated");
            testCase.verifyEqual(string(ax.Title.String), " ");
            testCase.verifyEqual(string(ax.Subtitle.String), " ");
            title = findall(ax, 'Tag', 'VTitle');
            info = findall(ax, 'Tag', 'VInfo');
            testCase.verifyEqual(string(title.String{1}), "Predicted vs reference · NumComponents = 4");
            testCase.verifyEqual(string(info.String), "Calibration: cross-validated");
            header = patworks.app.internal.TileHeader(axes(fig), Title="Curve", Tag="C");
            header.setInfo("PLS");
            header.setInfo("PLS");
            testCase.verifyEqual([header.Title, header.Info], ["Curve", "PLS"]);
            delete(header);
            testCase.verifyEmpty(findall(fig, 'Tag', 'CTitle'));

            % Layout=: the title of the layout reserves the room, once.
            layout = tiledlayout(uipanel(fig), 1, 1);
            ax = nexttile(layout);
            header = patworks.app.internal.TileHeader(ax, Title="Map", Tag="L", InfoLines=2, Layout=layout);
            testCase.addTeardown(@() delete(header));
            header.setInfo("Yield");
            testCase.verifyEqual(reshape(string(layout.Title.String), 1, []), [" " " "]);
            testCase.verifyEmpty(char(ax.Title.String));
            testCase.verifyEmpty(char(ax.Subtitle.String));
            testCase.verifyEqual(string(header.TitleText.String{1}), "Map");

            % By default the info line keeps to one of two plots side by
            % side (a 1024 px window): two lines of HalfWidth characters.
            half = patworks.app.internal.ScatterView(axes(fig), Title="Map", Tag="H", FixedHeader=true);
            testCase.addTeardown(@() delete(half));
            half.setInfo("Scores 1 vs 3 · 95 % ellipse · T² 5.68 calibration, 6.83 new rows");
            info = findall(half.Axes, 'Tag', 'HInfo');
            testCase.verifyEqual(reshape(string(info.String), 1, []), ...
                ["Scores 1 vs 3 · 95 % ellipse", "T² 5.68 calibration, 6.83 new rows"]);
            testCase.verifyLessThanOrEqual(max(strlength(string(info.String))), ...
                patworks.app.internal.TileHeader.HalfWidth);
            testCase.verifyFalse(half.Header.Shortened);

            % InfoLines=2: two blank subtitle lines at the title's size
            % reserve the room once (the title is padded at that size); a
            % long info line is broken at its " · " separators into lines
            % of at most InfoWidth characters; a short one takes the first
            % line, under the title.
            ax = axes(fig);
            wide = patworks.app.internal.ScatterView(ax, Title="Map", Tag="W", FixedHeader=true, ...
                InfoLines=2, InfoWidth=40);
            testCase.addTeardown(@() delete(wide));
            testCase.verifyEqual(reshape(string(ax.Subtitle.String), 1, []), [" " " "]);
            title = findall(ax, 'Tag', 'WTitle');
            testCase.verifyEqual(reshape(string(title.String), 1, []), ["Map" string(char(160)) string(char(160))]);
            testCase.verifyEqual(ax.Subtitle.FontSize, title.FontSize);
            info = findall(ax, 'Tag', 'WInfo');
            long = "PC1 vs PC2 · mean-centred · fitted on 40 calibration · 20 projected";
            wide.setInfo(long);
            testCase.verifyEqual(wide.InfoString, long);
            testCase.verifyEqual(reshape(string(info.String), 1, []), ...
                ["PC1 vs PC2 · mean-centred", "fitted on 40 calibration · 20 projected"]);
            testCase.verifyFalse(wide.Header.Shortened);
            wide.setInfo("PLS · 4 LV");
            testCase.verifyEqual(reshape(string(info.String), 1, []), ["PLS · 4 LV" string(char(160))]);
            % Too long for two lines: the end is cut, marked "…".
            wide.setInfo(long + " · after PolynomialBaseline → SNV → SavGol");
            testCase.verifyTrue(wide.Header.Shortened);
            testCase.verifyEqual(reshape(string(info.String), 1, []), ...
                ["PC1 vs PC2 · mean-centred · fitted on 40", "calibration · 20 projected · after…"]);
            testCase.verifyEqual(wide.InfoString, long + " · after PolynomialBaseline → SNV → SavGol");

            breakInfo = @patworks.app.internal.TileHeader.breakInfo;
            testCase.verifyEqual(breakInfo("a · b · c", 3, 1), ["a" "b" "c"]);
            testCase.verifyEqual(breakInfo("a · b · c", 2, 100), "a · b · c");
            % A part longer than the width breaks at spaces; a word that
            % still does not fit is cut, and text beyond the lines ends
            % in "…" after the last whole word, without a separator.
            [lines, cut] = breakInfo("one long part without separators", 2, 5);
            testCase.verifyEqual(lines, ["one", "long…"]);
            testCase.verifyTrue(cut);
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 2, 5), ["aaaa", "b…"]);
            testCase.verifyEqual(breakInfo("abcdefghij", 3, 6), ["abcd", "efghij"]);
            % The fewest lines that keep every line within the width, the
            % longest as short as it can be.
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 3, 8), ["aaaa · b", "c · dddd"]);
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 3, 7), ["aaaa", "b · c", "dddd"]);
            % A recipe is one part: it breaks at its arrows, which end the
            % line.
            [lines, cut] = breakInfo("after PolynomialBaseline → SNV → SavGol → NorrisWilliamsDerivative", 3, 40);
            testCase.verifyEqual(lines, ["after PolynomialBaseline → SNV →", "SavGol → NorrisWilliamsDerivative"]);
            testCase.verifyFalse(cut);
            % Explore's longest texts at 40 characters and three lines:
            % every line within 40; what does not fit is cut and marked.
            texts = ["PC1 vs PC2 · mean-centred · fitted on 40 calibration · 20 projected · " + ...
                "after PolynomialBaseline → SNV → SavGol → NorrisWilliamsDerivative", ...
                "mean-centred · fitted on 400 calibration · cannot place the 200 others · " + ...
                "trustworthiness 0.99 · after SNV → SavGol", ...
                "mean-centred · fitted on 400 calibration · cannot place the 200 others · trustworthiness 0.99", ...
                "3 SPC · T² on the full covariance · limits from 400 calibration · 120 beyond a limit"];
            for text = texts
                [lines, cut] = breakInfo(text, 3, 40);
                testCase.verifyLessThanOrEqual(numel(lines), 3, text);
                testCase.verifyLessThanOrEqual(max(strlength(lines)), 40, text);
                testCase.verifyEqual(cut, endsWith(lines(end), "…"), text);
            end
            [lines, cut] = breakInfo(texts(1), 3, 40);
            testCase.verifyTrue(cut);
            testCase.verifyEqual(lines, ["PC1 vs PC2 · mean-centred · fitted on 40", ...
                "calibration · 20 projected · after", "PolynomialBaseline → SNV → SavGol…"]);
            [lines, cut] = breakInfo(texts(3), 3, 40);
            testCase.verifyFalse(cut);
            testCase.verifyEqual(lines, ["mean-centred · fitted on 400 calibration", ...
                "cannot place the 200 others", "trustworthiness 0.99"]);
            % The influence plot in its own width: no number leaves its
            % word, and thousands of samples fit.
            [lines, cut] = breakInfo("3 SPC · T² on the full covariance · limits from 2000 calibration · " + ...
                "130 beyond a limit", 3, patworks.app.internal.TileHeader.HalfWidth);
            testCase.verifyFalse(cut);
            testCase.verifyEqual(lines, ["3 SPC · T² on the full covariance", ...
                "limits from 2000 calibration", "130 beyond a limit"]);
        end

        function logAxesAndFixedLimits(testCase)
            [view, ax] = testCase.openView();
            view.setAxisScale("log");
            view.setAxisLimits([0.1 1000], [0.1 1000]);
            view.setPoints([1; 10; 100], [1; 10; 100], repmat("Calibration", 3, 1));
            testCase.verifyEqual(string(ax.XScale), "log");
            testCase.verifyEqual(ax.XLim, [0.1 1000]);
            % Distance on the log scale: 12 is near 10, not near nothing.
            testCase.verifyEqual(view.clickAt(12, 11), 2);
            testCase.verifyEqual(view.clickAt(1.1, 0.9), 1);
            ax.XLim = [1 2];
            view.resetView();
            testCase.verifyEqual(ax.XLim, [0.1 1000]);
            view.setAxisScale("linear");
            view.setAxisLimits();
            testCase.verifyEqual(string(ax.XLimMode), "auto");
        end

        function aLogAxisHasReadableTicks(testCase)
            % MATLAB named one tick only on a log axis of a small tile: no
            % value could be read. At least two ticks have a label, for the
            % current limits, also after a zoom; a linear axis has MATLAB's.
            [view, ax] = testCase.openView();
            view.setPoints([1; 10; 100], [0.04; 0.2; 0.5], repmat("Calibration", 3, 1));
            view.setAxisScale("log");
            view.setAxisLimits([0.5 200], [0.03 0.6]);
            testCase.verifyEqual(ax.XTick, [1 10 100], RelTol=1e-12);
            testCase.verifyEqual(string(ax.XTickLabelMode), "auto");
            testCase.verifyEqual(ax.YTick, [0.05 0.1 0.2 0.5], RelTol=1e-12);
            testCase.verifyEqual(reshape(string(ax.YTickLabel), 1, []), ["0.05" "0.1" "0.2" "0.5"]);
            % A zoom gives the ticks of the new view.
            ax.XLim = [2 30];
            drawnow;
            testCase.verifyEqual(ax.XTick, [2 5 10 20], RelTol=1e-12);
            testCase.verifyEqual(reshape(string(ax.XTickLabel), 1, []), ["2" "5" "10" "20"]);
            view.resetView();
            testCase.verifyEqual(ax.XTick, [1 10 100], RelTol=1e-12);
            testCase.verifyEqual(string(ax.XTickLabelMode), "auto", 'The plain numbers do not stay.');
            view.setAxisScale("linear", "log");
            testCase.verifyEqual(string({ax.XTickMode, ax.YTickMode}), ["auto" "manual"]);
            view.setAxisScale("linear");
            testCase.verifyEqual(string({ax.YTickMode, ax.YTickLabelMode}), ["auto" "auto"]);
        end

        function theNameOfAPointStaysInsideTheFrame(testCase)
            % Right of and above its point; left of a point in the right third.
            [view, ax] = testCase.openView();
            view.setPoints([1; 5; 9], [1; 2; 3], repmat("Calibration", 3, 1), ["first"; "second"; "third"]);
            view.setAxisLimits([0 10], [0 4]);
            view.highlight(1);
            label = findall(ax, 'Tag', 'PATworksPointLabel');
            testCase.verifyEqual(string(label.HorizontalAlignment), "left");
            testCase.verifyEqual(string(label.String), "    first");
            view.highlight(3);
            testCase.verifyEqual(string(label.HorizontalAlignment), "right");
            testCase.verifyEqual(string(label.String), "third    ");
            % A zoom that puts the point in the left part turns it back.
            ax.XLim = [8 14];
            drawnow;
            testCase.verifyEqual(string(label.HorizontalAlignment), "left");
            testCase.verifyEqual(string(label.String), "    third");
        end

        function theNameOfAPointTakesTheClearestSide(testCase)
            % Away from other samples, the limit lines and the other names.
            [view, ax] = testCase.openView();
            view.setPoints([5; 5.6; 5.8; 3; 3], [2; 2.1; 2.1; 1; 1.02], repmat("Calibration", 5, 1), ...
                ["one"; "b"; "c"; "four"; "five"]);
            view.setAxisLimits([0 10], [0 4]);
            view.highlight(1);
            label = findall(ax, 'Tag', 'PATworksPointLabel');
            side = @() string({label.HorizontalAlignment, label.VerticalAlignment});
            testCase.verifyEqual(side(), ["right" "bottom"], 'Two samples right of it.');
            view.setLimitLines(4.5, NaN, "limits");
            testCase.verifyEqual(side(), ["left" "top"], 'And a limit line left of it.');
            view.setLimitLines(NaN, NaN, "");
            testCase.verifyEqual(side(), ["right" "bottom"]);
            view.setLimitCurve([4.5 4.5], [0 4], "limit");
            testCase.verifyEqual(side(), ["left" "top"], 'A limit curve counts as a limit line does.');
            view.setLimitCurve();
            view.setSecondCurve([4.5 4.5], [0 4], "limit");
            testCase.verifyEqual(side(), ["left" "top"]);
            % Several changes in one go: placed once the legend is released.
            view.holdLegend(true);
            view.setSecondCurve();
            view.holdLegend(false);
            testCase.verifyEqual(side(), ["right" "bottom"]);
            % Two selected samples on one spot: two sides.
            view.highlight([4 5]);
            label = flip(findall(ax, 'Tag', 'PATworksPointLabel', 'Visible', 'on'));
            testCase.assertNumElements(label, 2);
            testCase.verifyNotEqual(string({label(1).HorizontalAlignment, label(1).VerticalAlignment}), ...
                string({label(2).HorizontalAlignment, label(2).VerticalAlignment}));
        end

        function theNameOfAPointKeepsOffRingsAndZeroLines(testCase)
            [view, ax] = testCase.openView();
            view.setPoints([5; 5.6], [2; 2], repmat("Calibration", 2, 1), ["one"; "two"]);
            view.setAxisLimits([0 10], [0 4]);
            labels = @() flip(findall(ax, 'Tag', 'PATworksPointLabel', 'Visible', 'on'));
            side = @(label) string({label.HorizontalAlignment, label.VerticalAlignment});
            % The ring of the other one is right of it.
            view.highlight([1 2]);
            shown = labels();
            testCase.assertNumElements(shown, 2);
            testCase.verifyEqual(side(shown(1)), ["right" "bottom"]);
            testCase.verifyEqual(side(shown(2)), ["left" "bottom"]);
            % Limits on both sides, a zero line below.
            view.setPoints([5; 9], [0.1; 1], repmat("Calibration", 2, 1), ["one"; "two"]);
            view.setAxisLimits([0 10], [-2 2]);
            view.highlight(1);
            view.setSecondCurve([5.5 5.5], [0 1], "limit");
            view.setLimitCurve([4.5 4.5], [-2 2], "limit");
            view.setZeroLines(true, "y");
            view.highlight(1);
            shown = labels();
            testCase.assertNumElements(shown, 1);
            testCase.verifyEqual(side(shown), ["center" "bottom"], 'Over the point.');
            % A text of two lines comes back in rows.
            words = strjoin(reshape(string(shown.String), 1, []), newline);
            testCase.verifyEqual(strtrim(words), "one");
            % A small pan leaves the side and does not set the text again.
            shown.String = "as it was";
            ax.XLim = [0 10.01];
            drawnow;
            testCase.verifyEqual(string(shown.String), "as it was");
            view.setSecondCurve();
            view.setLimitCurve();
            testCase.verifyEqual(side(labels()), ["left" "bottom"]);
            % A zero line through the upper half: below the ring.
            view.setPoints([5; 9], [-0.1; 1], repmat("Calibration", 2, 1), ["one"; "two"]);
            testCase.verifyEqual(side(labels()), ["left" "top"]);
        end

        function theNameOfAPointKeepsOffTheLegend(testCase)
            % Left of the point is the legend, right of it another point: the
            % name goes over the point. Without the legend it would be left.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, LegendLocation="northwest");
            testCase.addTeardown(@() delete(view));
            view.setPoints([6; 7], [3; 3], repmat("Calibration", 2, 1), ["sample"; "b"]);
            view.setAxisLimits([0 10], [0 4]);
            box = view.LegendBox;
            testCase.assertEqual(box, [0.48 0.34], 'The legend reaches to 0.52 of the width, from 0.62 of the height.');
            view.highlight(1);
            label = findall(ax, 'Tag', 'PATworksPointLabel');
            testCase.assertNumElements(label, 1);
            testCase.verifyEqual(string({label.HorizontalAlignment, label.VerticalAlignment}), ["center" "bottom"]);
        end

        function aVerticalSecondLimitRunsOverTheWholeHeight(testCase)
            [view, ax] = testCase.openView();
            view.setPoints((1:5).', (1:5).', repmat("Calibration", 5, 1));
            view.setSecondCurve([3 3], [0 1], "new rows");
            upright = findall(ax, 'Tag', 'PATworksSecondX');
            testCase.assertNumElements(upright, 1);
            testCase.verifyEqual(upright.Value, 3);
            testCase.verifyEqual(string(upright.Visible), "on");
            testCase.verifyEqual(string(upright.LineStyle), ":");
            curve = findall(ax, 'Tag', 'PATworksSecondCurve');
            testCase.verifyEqual(curve.XData, [3 3]);
            testCase.verifyTrue(all(isnan(curve.YData)), 'Drawn once.');
            testCase.verifyTrue(any(string(ax.Legend.String) == "new rows"));
            view.setPrompt("wait");
            testCase.verifyEqual(string(upright.Visible), "off");
            view.setPrompt("");
            testCase.verifyEqual(string(upright.Visible), "on");
            view.setSecondCurve([1 3 1], [1 3 4], "curve");
            testCase.verifyEqual(string(upright.Visible), "off");
            testCase.verifyEqual(curve.YData, [1 3 4]);
            view.setSecondCurve([2 2], [0 1], "new rows");
            view.setSecondCurve();
            testCase.verifyEqual(string(upright.Visible), "off");
            testCase.verifyFalse(any(string(ax.Legend.String) == "new rows"));
        end

        function theLegendLeavesAVerticalLimit(testCase)
            % Samples in every corner and a limit near the right frame: the
            % room is made for the upper left corner, which the limit misses.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, LegendLocation="corner", LegendRow=0.05);
            testCase.addTeardown(@() delete(view));
            view.setPoints(repelem((0:4).', 5), repmat((0:4).', 5, 1), repmat("Calibration", 25, 1));
            view.setLimitLines(3.5, NaN, "limits");
            testCase.verifyEqual(string(ax.Legend.Location), "northwest");
            verifyClear(testCase, view, "vertical limit");
        end

        function theLegendLeavesTheLimitItNames(testCase)
            % An ellipse through every corner of its box: room above it.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, LegendLocation="corner", LegendRow=0.05);
            testCase.addTeardown(@() delete(view));
            t = linspace(0, 2 * pi, 200);
            view.setPoints([-1; 0; 1], [0.5; 0; -0.5], repmat("Calibration", 3, 1));
            view.setLimitCurve(3 * cos(t), 2 * sin(t), "T² 95 %");
            box = view.LegendBox;
            u = (3 * cos(t) - ax.XLim(1)) / diff(ax.XLim);
            v = (2 * sin(t) - ax.YLim(1)) / diff(ax.YLim);
            testCase.verifyTrue(startsWith(string(ax.Legend.Location), "north"));
            if endsWith(string(ax.Legend.Location), "west")
                u = 1 - u;
            end
            testCase.verifyFalse(any(u > 0.98 - box(1) & v > 0.98 - box(2)));
            testCase.verifyGreaterThan(ax.YLim(2), 2);
            testCase.verifyLessThan(ax.YLim(2), 4.5);
            % Without the curve the limits are automatic again.
            view.setLimitCurve();
            testCase.verifyEqual(string(ax.YLimMode), "auto");
        end

        function aLayoutLegendRunsUnderEveryTile(testCase)
            % LegendLocation "layout": the south tile of the tiled layout,
            % two rows when the entries do not fit in one; a selected
            % sample does not change the rows.
            fig = uifigure(Visible="off", Position=[50 50 1024 768]);
            testCase.addTeardown(@() delete(fig));
            layout = tiledlayout(uipanel(fig, Position=[340 0 684 768]), 1, 2);
            nexttile(layout);
            view = patworks.app.internal.ScatterView(nexttile(layout), Title="Model", FixedHeader=true, ...
                LegendLocation="layout");
            testCase.addTeardown(@() delete(view));
            view.setPoints([1; 2], [1; 2], ["A"; "B"]);
            legends = findall(fig, 'Type', 'legend');
            testCase.assertNumElements(legends, 1);
            testCase.verifyEqual(string(legends.Layout.Tile), "south");
            testCase.verifyEqual(string(legends.Orientation), "horizontal");
            testCase.verifyEqual(string(legends.NumColumnsMode), "auto");
            cohorts = ["Versicolor and its cohort, calibration"; "Virginica and its cohort, calibration"; ...
                "Versicolor and its cohort, test"; "Virginica and its cohort, test"];
            view.setPoints((1:4).', (1:4).', cohorts);
            testCase.verifyEqual(string(legends.NumColumnsMode), "manual");
            columns = legends.NumColumns;
            testCase.verifyEqual(columns, 3, 'Four entries and room for the selected sample, in two rows.');
            view.highlight(2);
            testCase.verifyEqual(legends.NumColumns, columns);
            testCase.verifyNumElements(legends.String, 5);
            box = getpixelposition(legends);
            patworks.app.internal.AppTheme.measureLegend(legends);
            again = getpixelposition(legends);
            testCase.verifyEqual(box(3:4), again(3:4), AbsTol=1.5, 'It has the size of its new entries.');
        end

        function noSampleLiesUnderTheLegend(testCase)
            % Samples in all four corners: room is made above them, and
            % given back when a corner is free again. A zoom is kept.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, LegendLocation="corner", LegendRow=0.05);
            testCase.addTeardown(@() delete(view));
            x = repelem((0:4).', 5);
            y = repmat((0:4).', 5, 1);
            cohort = repmat("Calibration", 25, 1);
            view.setPoints(x, x, cohort);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
            plain = ax.YLim;
            verifyClear(testCase, view, "diagonal");
            view.setPoints(x, y, cohort);
            roomy = ax.YLim;
            testCase.verifyEqual(roomy(1), plain(1), AbsTol=1e-9);
            testCase.verifyGreaterThan(roomy(2), plain(2));
            testCase.verifyLessThan(roomy(2), plain(2) + 0.35 * diff(plain), 'No more room than the legend takes.');
            verifyClear(testCase, view, "grid");
            % Another entry: more room, from the same start.
            view.highlight(1);
            verifyClear(testCase, view, "grid, one selected");
            view.highlight(zeros(1, 0));
            testCase.verifyEqual(ax.YLim, roomy, AbsTol=1e-9);
            drawnow;
            testCase.verifyEqual(ax.YLim, roomy, 'The new limits start no other round.', AbsTol=1e-9);
            % A zoom stays after new points, until resetView.
            ax.YLim = [1 3];
            view.setPoints(x + 0.1, y, cohort);
            testCase.verifyEqual(ax.YLim, [1 3]);
            view.resetView();
            testCase.verifyEqual(ax.YLim, roomy, AbsTol=1e-9);
            % Restore View after a zoom sets these limits as fixed limits:
            % new points still get limits of their own.
            view.setPoints(x, y, cohort);
            restored = ax.YLim;
            ax.YLim = [1 3];
            drawnow;
            ax.YLim = restored;
            view.setPoints(x, 10 * y, cohort);
            testCase.verifyGreaterThan(ax.YLim(2), 40);
            verifyClear(testCase, view, "restored, then new points");
            % New points while zoomed: Restore View brings back the limits
            % of the old ones, and the view replaces them.
            restored = ax.YLim;
            ax.YLim = [1 3];
            view.setPoints(x, y, cohort);
            testCase.verifyEqual(ax.YLim, [1 3]);
            ax.YLim = restored;
            feval(ax.YAxis.LimitsChangedFcn, ax.YAxis, []);
            testCase.verifyEqual(ax.YLim, roomy, AbsTol=1e-9);
            drawnow;
            testCase.verifyEqual(ax.YLim, roomy, AbsTol=1e-9);
            % A free corner: the automatic limits again.
            view.setPoints(x, x, cohort);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
            testCase.verifyEqual(ax.YLim, plain, AbsTol=1e-9);
            verifyClear(testCase, view, "diagonal again");
            % Fixed limits get no room.
            view.setPoints(x, y, cohort);
            view.setAxisLimits([-1 5], [-0.1 4.1]);
            testCase.verifyEqual(ax.YLim, [-0.1 4.1]);
        end

        function noRoomIsMadeFromLimitsBeforeTheLayout(testCase)
            % Axes report the limits [-1 1] until their window is laid out
            % (here: tight limits of these points). Room made from them
            % would keep them; the real limits get it.
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, LegendLocation="corner", LegendRow=0.05);
            testCase.addTeardown(@() delete(view));
            ax.YLimitMethod = 'tight';
            view.setPoints(repelem((0:4).', 5), repmat((-1:0.5:1).', 5, 1), repmat("Calibration", 25, 1));
            testCase.assertEqual(ax.YLim, [-1 1]);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
            ax.YLimitMethod = 'padded';
            feval(ax.YAxis.LimitsChangedFcn, ax.YAxis, []);
            testCase.verifyEqual(string(ax.YLimMode), "manual");
            testCase.verifyLessThan(ax.YLim(1), -1);
            verifyClear(testCase, view, "after the layout");
        end

        function theLegendBoxFollowsItsEntries(testCase)
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            plain = patworks.app.internal.ScatterView(axes(fig), LegendLocation="corner");
            testCase.addTeardown(@() delete(plain));
            testCase.verifyEqual(plain.LegendBox, [0.48 0.34]);
            view = patworks.app.internal.ScatterView(axes(fig), LegendLocation="corner", LegendRow=0.05);
            testCase.addTeardown(@() delete(view));
            view.setPoints([1; 2; 3], [1; 2; 3], ["Test"; "Validation"; "Test"], ["a"; "b"; "sample 12 of batch 3"]);
            testCase.verifyEqual(view.LegendBox, [0.40 0.12], AbsTol=1e-12);
            view.highlight(3);
            testCase.verifyEqual(view.LegendBox, [0.60 0.17], AbsTol=1e-12);
            view.highlight(1);
            view.setCohortLabel("Test", "Calibration (CV)");
            testCase.verifyEqual(view.LegendBox, [(28 + 4.7 * 20) / 240, 0.17], AbsTol=1e-12);
        end

        function limitLinesStayInView(testCase)
            % A limit beyond every point lies inside the axes, off the
            % frame, and the axis limits stay automatic.
            [view, ax] = testCase.openView();
            view.setPoints([0; 0.5; 1], [0; 1; 0.5], repmat("Calibration", 3, 1));
            plain = [ax.XLim, ax.YLim];
            view.setLimitLines(5, 7, "limits");
            testCase.verifyGreaterThan(ax.XLim(2), 5.2);
            testCase.verifyGreaterThan(ax.YLim(2), 7.2);
            testCase.verifyEqual([string(ax.XLimMode), string(ax.YLimMode)], ["auto", "auto"]);
            testCase.verifyEqual(string(ax.Legend.String), ["Calibration · 3", "limits"]);
            % A zoom, then resetView: inside again.
            ax.XLim = [0 1];
            view.resetView();
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            % Below the points, on one axis only.
            view.setLimitLines(-3, NaN, "limits");
            testCase.verifyLessThan(ax.XLim(1), -3);
            testCase.verifyEqual(ax.YLim, plain(3:4), AbsTol=1e-12);
            % None, or among the points: the limits of the points alone.
            view.setLimitLines(0.5, 0.25, "limits");
            testCase.verifyEqual([ax.XLim, ax.YLim], plain, AbsTol=1e-12);
            view.setLimitLines(5, 7, "limits");
            view.setLimitLines(NaN, NaN);
            testCase.verifyEqual([ax.XLim, ax.YLim], plain, AbsTol=1e-12);
            % New points beyond the limit, and back.
            view.setLimitLines(5, 7, "limits");
            view.setPoints([0; 0.5; 6], [0; 1; 0.5], repmat("Calibration", 3, 1));
            testCase.verifyGreaterThan(ax.XLim(2), 6);
            view.setPoints([0; 0.5; 1], [0; 1; 0.5], repmat("Calibration", 3, 1));
            testCase.verifyGreaterThan(ax.XLim(2), 5);

            % A prompt hides the lines; the 1:1 line and fixed limits set
            % what is shown themselves.
            lines = [findall(ax, 'Tag', 'PATworksLimitX'), findall(ax, 'Tag', 'PATworksLimitY')];
            view.setPrompt("Wait");
            testCase.verifyEqual(string({lines.Visible}), ["off" "off"]);
            view.setPrompt("");
            testCase.verifyEqual(string({lines.Visible}), ["on" "on"]);
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            view.setDiagonal(true);
            testCase.verifyEqual(ax.XLim, [-0.05 1.05], AbsTol=1e-9);
            view.setDiagonal(false);
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            view.setAxisLimits([-1 2], [-1 2]);
            testCase.verifyEqual([ax.XLim, ax.YLim], [-1 2 -1 2]);
            % One axis fixed: the other one is automatic and holds its limit.
            view.setAxisLimits([-1 2], []);
            testCase.verifyEqual(ax.XLim, [-1 2]);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
            testCase.verifyGreaterThan(ax.YLim(2), 7);
            view.setAxisLimits([], [-1 2]);
            testCase.verifyEqual(ax.YLim, [-1 2]);
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            view.setAxisLimits();
            testCase.verifyGreaterThan(ax.XLim(2), 5);

            % Log axes; a limit that is not on them is left out.
            view.setLimitLines(NaN, NaN);
            view.setPoints([1; 10; 100], [1; 10; 100], repmat("Calibration", 3, 1));
            view.setAxisScale("log");
            plain = [ax.XLim, ax.YLim];
            view.setLimitLines(5000, 0.02, "limits");
            testCase.verifyGreaterThan(ax.XLim(2), 5000);
            testCase.verifyLessThan(ax.YLim(1), 0.02);
            testCase.verifyGreaterThan(ax.YLim(1), 0);
            view.setLimitLines(0, -1, "limits");
            testCase.verifyEqual(string({lines.Visible}), ["off" "off"]);
            testCase.verifyEqual([ax.XLim, ax.YLim], plain, RelTol=1e-12);
            view.setAxisScale("linear");
            testCase.verifyEqual(string({lines.Visible}), ["on" "on"]);
        end

        function aClickActsOnReleaseWithoutMoving(testCase)
            [view, ax] = testCase.openView();
            view.setPoints([1; 2; 3], [1; 2; 3], repmat("Calibration", 3, 1));
            ax.XLim = [0 4];
            ax.YLim = [0 4];
            picked = {};
            handle = addlistener(view, 'PointsClicked', @(~, data) record(data));
            testCase.addTeardown(@() delete(handle));
            view.simulateGesture("normal", [2 2], Moved=true);
            testCase.verifyEmpty(picked, 'A drag pans; it picks nothing.');
            view.simulateGesture("normal", [2 2]);
            testCase.verifyEqual(picked{end}.Indices, 2);
            view.simulateGesture("normal", [2 2], Release=false);
            testCase.verifyNumElements(picked, 1, 'Nothing happens on the press.');

            function record(data)
                picked{end+1} = data;
            end
        end
    end

    methods (Test)
        function roomForALegendComesFromThePointsAlone(testCase)
            room = @patworks.app.internal.legendRoom;
            [growth, covered] = room([0.1; 0.9; 0.9], [0.9; 0.9; 0.1], [0.4 0.2]);
            testCase.verifyEqual(growth, 0);
            testCase.verifyEqual(covered, [true true true false]);
            % A point in every corner: the points move down until an upper
            % corner is free (0.9/1.15 < 0.96 - 0.17 < 0.9/1.10).
            u = [0.1; 0.9; 0.1; 0.9];
            v = [0.9; 0.9; 0.1; 0.1];
            testCase.verifyEqual(room(u, v, [0.4 0.17]), 0.15, AbsTol=1e-12);
            testCase.verifyEqual(room(u, v, [0.4 0.17], 0.1), NaN);
            testCase.verifyEqual(room(zeros(0, 1), zeros(0, 1), [0.4 0.2]), 0);
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            [x, y] = patworks.app.internal.linePoints([line(ax, [0 1 NaN 3 5], [2 2 NaN 4 4]), line(ax, NaN, NaN)]);
            testCase.verifyEqual([min(x(y == 2)), max(x(y == 2)), nnz(y == 2)], [0 1 40]);
            testCase.verifyEqual([min(x(y == 4)), max(x(y == 4)), nnz(y == 4)], [3 5 40]);
        end

        function logTicksCoverEveryRange(testCase)
            % Powers of ten (MATLAB's labels); within two decades 1, 2 and 5
            % times them; within half a decade round steps.
            logTicks = @patworks.app.internal.logTicks;
            [ticks, labels] = logTicks([0.5 2000]);
            testCase.verifyEqual(ticks, [1 10 100 1000], RelTol=1e-12);
            testCase.verifyEmpty(labels);
            ticks = logTicks([1e-9 1e6]);
            testCase.verifyLessThanOrEqual(numel(ticks), 8);
            testCase.verifyEqual(diff(log10(ticks)), 3 * ones(1, numel(ticks) - 1), AbsTol=1e-9);
            [ticks, labels] = logTicks([0.03 0.6]);
            testCase.verifyEqual(ticks, [0.05 0.1 0.2 0.5], RelTol=1e-12);
            testCase.verifyEqual(labels, ["0.05" "0.1" "0.2" "0.5"]);
            [ticks, labels] = logTicks([2.1 2.9]);
            testCase.verifyEqual(ticks, [2.2 2.4 2.6 2.8], RelTol=1e-12);
            testCase.verifyEqual(labels, ["2.2" "2.4" "2.6" "2.8"]);
            for limits = [0 1; -1 10; 3 3; 1 Inf; NaN 1].'
                testCase.verifyEmpty(logTicks(limits.'));
            end
            % Always at least two ticks, inside the limits.
            for low = [0.0012 0.3 1 4.7 930]
                for ratio = [1.05 1.4 2.2 4 9 11 95 1e4]
                    limits = [low, low * ratio];
                    ticks = logTicks(limits);
                    where = sprintf('%g to %g', limits);
                    testCase.verifyGreaterThanOrEqual(numel(ticks), 2, where);
                    testCase.verifyGreaterThanOrEqual(ticks(1), limits(1) * (1 - 1e-8), where);
                    testCase.verifyLessThanOrEqual(ticks(end), limits(2) * (1 + 1e-8), where);
                end
            end
        end

        function aBiasOfRoundingNoiseIsShownAsZero(testCase)
            % Relative to the response, so a real small bias is not hidden.
            shownBias = @patworks.app.internal.shownBias;
            reference = [4.2; NaN; 18.8];
            testCase.verifyEqual(shownBias([-2.5e-16; 1.8e-14; 3e-10; -0.02], reference), [0; 0; 3e-10; -0.02]);
            testCase.verifyEqual(shownBias(3e-16, 1e-12 * reference), 3e-16, ...
                'A response of small numbers has small biases.');
            testCase.verifyEqual(shownBias(2.5e-16, zeros(0, 1)), 2.5e-16);
            testCase.verifyEqual(shownBias(NaN, reference), NaN);
        end
    end

    methods (Access = private)
        function [view, ax] = openView(testCase)
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, Title="Map", Tag="V");
            testCase.addTeardown(@() delete(view));
        end
    end
end

function verifyClear(testCase, view, note)
    % No sample inside the box of the legend (shares of the axes).
    ax = view.Axes;
    box = view.LegendBox;
    u = (view.X - ax.XLim(1)) / diff(ax.XLim);
    v = (view.Y - ax.YLim(1)) / diff(ax.YLim);
    where = string(ax.Legend.Location);
    if endsWith(where, "east")
        beside = u >= 0.98 - box(1);
    else
        beside = u <= 0.02 + box(1);
    end
    if startsWith(where, "north")
        level = v >= 0.98 - box(2);
    else
        level = v <= 0.02 + box(2);
    end
    testCase.verifyFalse(any(beside & level), note + ": " + where);
end

function axesShown = zeroLines(ax)
    % The intercept axes of the visible zero lines ("x": the line x = 0).
    lines = findall(ax, 'Tag', 'PATworksZeroLine');
    lines = lines(arrayfun(@(l) l.Visible == "on", lines));
    axesShown = strings(1, 0);
    for k = 1:numel(lines)
        axesShown(end+1) = string(lines(k).InterceptAxis); %#ok<AGROW>
    end
end

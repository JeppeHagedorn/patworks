classdef AppScatterViewTest < matlab.unittest.TestCase
    %AppScatterViewTest - The shared sample scatter view: 1:1 line, zero line, log axes, cohort labels, click rule
    %   The drawing basics (cohorts, keys, limits, prompts) are covered in
    %   AppExploreTest; this class covers what Model and Classification
    %   use the view for.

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
            view = patworks.app.internal.ScatterView(ax, Title="Map", Tag="V", FixedHeader=true);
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
                "3 SPC · T² on the full score covariance · limits from 400 calibration · 120 beyond a limit"];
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

        function limitLinesStayInView(testCase)
            % MATLAB's automatic limits ignore constant lines: a limit
            % beyond every point must still lie inside the axes, with the
            % limits left automatic.
            [view, ax] = testCase.openView();
            view.setPoints([0; 0.5; 1], [0; 1; 0.5], repmat("Calibration", 3, 1));
            anchor = findall(ax, 'Tag', 'PATworksLimitAnchor');
            testCase.assertNumElements(anchor, 1);
            plain = [ax.XLim, ax.YLim];
            view.setLimitLines(5, 7, "limits");
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            testCase.verifyGreaterThan(ax.YLim(2), 7);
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
            testCase.verifyTrue(all(isnan(anchor.XData)));
            view.setLimitLines(5, 7, "limits");
            view.setLimitLines(NaN, NaN);
            testCase.verifyEqual([ax.XLim, ax.YLim], plain, AbsTol=1e-12);
            % New points that reach the limit need no help.
            view.setLimitLines(5, NaN, "limits");
            view.setPoints([0; 0.5; 6], [0; 1; 0.5], repmat("Calibration", 3, 1));
            testCase.verifyTrue(all(isnan(anchor.XData)));
            view.setPoints([0; 0.5; 1], [0; 1; 0.5], repmat("Calibration", 3, 1));
            testCase.verifyGreaterThan(ax.XLim(2), 5);

            % Under a prompt, with the 1:1 line and with fixed limits there
            % is no anchor: those set what is shown themselves.
            view.setPrompt("Wait");
            testCase.verifyTrue(all(isnan(anchor.XData)));
            view.setPrompt("");
            testCase.verifyFalse(all(isnan(anchor.XData)));
            view.setDiagonal(true);
            testCase.verifyTrue(all(isnan(anchor.XData)));
            testCase.verifyEqual(ax.XLim, [-0.05 1.05], AbsTol=1e-9);
            view.setDiagonal(false);
            testCase.verifyGreaterThan(ax.XLim(2), 5);
            view.setAxisLimits([-1 2], [-1 2]);
            testCase.verifyTrue(all(isnan(anchor.XData)));
            testCase.verifyEqual([ax.XLim, ax.YLim], [-1 2 -1 2]);
            % One axis fixed: the other one is automatic and holds its limit.
            view.setAxisLimits([-1 2], []);
            testCase.verifyEqual(ax.XLim, [-1 2]);
            testCase.verifyLessThan(max(anchor.XData), 5);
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
            testCase.verifyTrue(all(isnan(anchor.XData)));
            testCase.verifyEqual([ax.XLim, ax.YLim], plain, RelTol=1e-12);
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

function axesShown = zeroLines(ax)
    % The intercept axes of the visible zero lines ("x": the line x = 0).
    lines = findall(ax, 'Tag', 'PATworksZeroLine');
    lines = lines(arrayfun(@(l) l.Visible == "on", lines));
    axesShown = strings(1, 0);
    for k = 1:numel(lines)
        axesShown(end+1) = string(lines(k).InterceptAxis); %#ok<AGROW>
    end
end

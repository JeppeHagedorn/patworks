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

            % InfoLines=2: two blank subtitle lines reserve the room once;
            % a long info line is broken at its " · " separators (here two
            % lines cannot keep 30 characters: the longest is as short as
            % it can be); a short one takes the first line, under the title.
            ax = axes(fig);
            wide = patworks.app.internal.ScatterView(ax, Title="Map", Tag="W", FixedHeader=true, ...
                InfoLines=2, InfoWidth=30);
            testCase.addTeardown(@() delete(wide));
            testCase.verifyEqual(reshape(string(ax.Subtitle.String), 1, []), [" " " "]);
            title = findall(ax, 'Tag', 'WTitle');
            testCase.verifyEqual(reshape(string(title.String), 1, []), ["Map" string(char(160)) string(char(160))]);
            info = findall(ax, 'Tag', 'WInfo');
            long = "PC1 vs PC2 · mean-centred · fitted on 40 calibration · 20 projected";
            wide.setInfo(long);
            testCase.verifyEqual(wide.InfoString, long);
            testCase.verifyEqual(reshape(string(info.String), 1, []), ...
                ["PC1 vs PC2 · mean-centred", "fitted on 40 calibration · 20 projected"]);
            wide.setInfo("PLS · 4 LV");
            testCase.verifyEqual(reshape(string(info.String), 1, []), ["PLS · 4 LV" string(char(160))]);
            breakInfo = @patworks.app.internal.TileHeader.breakInfo;
            testCase.verifyEqual(breakInfo("a · b · c", 3, 1), ["a" "b" "c"]);
            testCase.verifyEqual(breakInfo("a · b · c", 2, 100), "a · b · c");
            testCase.verifyEqual(breakInfo("one long part without separators", 2, 5), ...
                "one long part without separators");
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 2, 5), ["aaaa · b", "c · dddd"]);
            % The fewest lines that keep every line within the width.
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 3, 8), ["aaaa · b", "c · dddd"]);
            testCase.verifyEqual(breakInfo("aaaa · b · c · dddd", 3, 7), ["aaaa", "b · c", "dddd"]);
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

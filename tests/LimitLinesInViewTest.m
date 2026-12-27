classdef LimitLinesInViewTest < matlab.unittest.TestCase
    %LimitLinesInViewTest - Limit lines beyond the data stay off the frame
    %   MATLAB's automatic limits end at an xline or yline beyond the data,
    %   so the line lies on the frame. patworks.plotting.internal.
    %   includeInLimits widens them. Expected limits are closed forms: with
    %   span S of data and lines together, an outermost line at V that is
    %   closer to the frame than 0.04*S moves the end of its axis to
    %   V + 0.08*S.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Static)
        function include(varargin)
            patworks.plotting.internal.includeInLimits(varargin{:});
        end
    end

    methods
        function ax = tightAxes(testCase, x, y)
            % Axes whose automatic limits are the range of the data.
            fig = figure('Visible', 'off');
            testCase.addTeardown(@close, fig);
            ax = axes(fig);
            hold(ax, 'on');
            set(ax, 'XLimitMethod', 'tight', 'YLimitMethod', 'tight');
            plot(ax, x, y);
        end
    end

    methods (Test)
        function widensATightAxisByTheMargin(testCase)
            ax = testCase.tightAxes([0 1], [0 1]);
            limit = yline(ax, 2);
            testCase.include(ax, limit);
            testCase.verifyEqual(ax.YLim, [0 2.16], AbsTol=1e-12);
            testCase.verifyEqual(ax.XLim, [0 1], AbsTol=1e-12);
            testCase.verifyEqual(string(ax.YLimMode), "manual");
            testCase.verifyEqual(string(ax.XLimMode), "auto");

            % A second call with the same line changes nothing.
            testCase.include(ax, limit);
            testCase.verifyEqual(ax.YLim, [0 2.16], AbsTol=1e-12);

            testCase.include(ax, limit, Margin=0);
            testCase.verifyEqual(ax.YLim, [0 2], AbsTol=1e-12);
        end

        function widensBothEnds(testCase)
            ax = testCase.tightAxes([0 1], [-1 1]);
            limits = [yline(ax, -1.32); yline(ax, 1.32)];
            testCase.include(ax, limits);
            testCase.verifyEqual(ax.YLim, [-1.5312 1.5312], AbsTol=1e-12);
        end

        function keepsClearance(testCase)
            % Just inside the frame: moved off the edge. Well inside: the
            % axis keeps its automatic limits.
            near = testCase.tightAxes([0 1], [0 1]);
            testCase.include(near, yline(near, 0.97));
            testCase.verifyEqual(near.YLim, [0 1.05], AbsTol=1e-12);

            inside = testCase.tightAxes([0 1], [0 1]);
            testCase.include(inside, yline(inside, 0.5));
            testCase.verifyEqual(inside.YLim, [0 1], AbsTol=1e-12);
            testCase.verifyEqual(string(inside.YLimMode), "auto");
        end

        function xLines(testCase)
            ax = testCase.tightAxes([0 1], [0 1]);
            testCase.include(ax, xline(ax, 2));
            testCase.verifyEqual(ax.XLim, [0 2.16], AbsTol=1e-12);
            testCase.verifyEqual(ax.YLim, [0 1], AbsTol=1e-12);
            testCase.verifyEqual(string(ax.XLimMode), "manual");
            testCase.verifyEqual(string(ax.YLimMode), "auto");
        end

        function laterDataExtendTheAxes(testCase)
            % A later draw is not clipped by the frame of the first one, and
            % the lines of the first one stay in view.
            ax = testCase.tightAxes([0 1], [0 1]);
            testCase.include(ax, yline(ax, 2));
            plot(ax, [0 1], [0 1.5]);
            testCase.include(ax, yline(ax, -1));
            testCase.verifyEqual(ax.YLim, [-1.24 2.24], AbsTol=1e-12);

            plot(ax, [0 1], [-5 5]);
            testCase.include(ax, gobjects(0));
            testCase.verifyEqual(ax.YLim, [-5 5], AbsTol=1e-12);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
        end

        function callersLimitsWin(testCase)
            ax = testCase.tightAxes([0 1], [0 1]);
            ylim(ax, [0 1.5]);
            limit = yline(ax, 2);
            testCase.include(ax, limit);
            testCase.verifyEqual(ax.YLim, [0 1.5]);

            % Also when they replace limits the helper has set.
            ylim(ax, 'auto');
            testCase.include(ax, limit);
            testCase.assertEqual(ax.YLim, [0 2.16], AbsTol=1e-12);
            ylim(ax, [0.2 0.4]);
            testCase.include(ax, limit);
            testCase.verifyEqual(ax.YLim, [0.2 0.4]);
        end

        function deletedLinesAreForgotten(testCase)
            ax = testCase.tightAxes([0 1], [0 1]);
            limit = yline(ax, 2);
            testCase.include(ax, limit);
            testCase.assertEqual(ax.YLim, [0 2.16], AbsTol=1e-12);
            delete(limit);
            testCase.include(ax, limit);
            testCase.verifyEqual(ax.YLim, [0 1], AbsTol=1e-12);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
        end

        function onlyConstantLinesOfTheAxesCount(testCase)
            ax = testCase.tightAxes([0 1], [0 1]);
            other = testCase.tightAxes([0 1], [0 1]);
            testCase.include(ax, yline(other, 2));
            testCase.include(ax, ax.Children);
            testCase.include(ax, []);
            testCase.verifyEqual(ax.YLim, [0 1], AbsTol=1e-12);
            testCase.verifyEqual(string([ax.XLimMode, "", ax.YLimMode]), ["auto" "" "auto"]);
        end

        function logAxis(testCase)
            ax = testCase.tightAxes([0 1], [1 10]);
            ax.YScale = 'log';
            testCase.include(ax, yline(ax, 100));
            testCase.verifyEqual(ax.YLim, [1 10^2.16], RelTol=1e-12);
            % A line at a negative value has no place on this axis.
            testCase.include(ax, yline(ax, -1));
            testCase.verifyEqual(ax.YLim, [1 10^2.16], RelTol=1e-12);
        end

        function datetimeAxisIsLeftAlone(testCase)
            fig = figure('Visible', 'off');
            testCase.addTeardown(@close, fig);
            ax = axes(fig);
            start = datetime(2026, 1, 1);
            plot(ax, start + days(0:1), [0 1]);
            hold(ax, 'on');
            ax.YLimitMethod = 'tight';
            limits = [xline(ax, start + days(9)); yline(ax, 2)];
            before = ax.XLim;
            testCase.include(ax, limits);
            testCase.verifyEqual(ax.XLim, before);
            testCase.verifyEqual(string(ax.XLimMode), "auto");
            testCase.verifyEqual(ax.YLim, [0 2.16], AbsTol=1e-12);
        end

        function paddedAxesStayAutomatic(testCase)
            % The padding, 7 % of the span at each end, is room enough.
            fig = figure('Visible', 'off');
            testCase.addTeardown(@close, fig);
            ax = axes(fig);
            hold(ax, 'on');
            patworks.plotting.internal.styleAxes(ax, Mode="scatter");
            plot(ax, [0 1], [0 1]);
            testCase.include(ax, yline(ax, 2));
            testCase.verifyEqual(ax.YLim, [-0.14 2.14], AbsTol=1e-12);
            testCase.verifyEqual(string(ax.YLimMode), "auto");
        end

        function laterDataBeyondBothAxesAreInView(testCase)
            % Points beyond both frames of the first draw: with one axis
            % still fixed, MATLAB would leave them out of the other one.
            ax = testCase.tightAxes([0 1], [0 1]);
            testCase.include(ax, [xline(ax, 2); yline(ax, 2)]);
            testCase.assertEqual([ax.XLim ax.YLim], [0 2.16 0 2.16], AbsTol=1e-12);
            scatter(ax, [0.5 4], [0.5 9]);
            testCase.include(ax, gobjects(0));
            testCase.verifyEqual([ax.XLim ax.YLim], [0 4 0 9], AbsTol=1e-12);
            testCase.verifyEqual(string([ax.XLimMode, "", ax.YLimMode]), ["auto" "" "auto"]);
        end

        function uiaxesAreAccepted(testCase)
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@delete, fig);
            ax = uiaxes(fig);
            plot(ax, [0 1], [0 1]);
            ax.YLimitMethod = 'tight';
            testCase.include(ax, yline(ax, 2));
            testCase.verifyEqual(ax.YLim, [0 2.16], AbsTol=1e-12);
        end
    end
end

classdef AppPlotTextTest < matlab.unittest.TestCase
    %AppPlotTextTest - The text in the plots of the app windows has its size in pixels on every system
    %   Controls take a text size in pixels; axes, texts, legends and colour
    %   bars take it in points, which are a third larger on Windows (96
    %   pixels per inch) and the same on Linux (72). Every window converts
    %   its sizes (patworks.app.internal.AppTheme.points). One or two app
    %   gallery states of each window are opened hidden, and no text of a
    %   plot may be larger or smaller than it is meant to be. On Windows a
    %   size that was not converted is too large, and one that was converted
    %   twice, or that was in pixels already (uiaxes), is too small.

    properties (TestParameter)
        State = {"data-curated", "preprocessing-default", "cv-kfold", "vs-runs-heatmap", ...
            "explore-pca-scores", "model-pls-cv", "model-lssvm-2d", "class-plsda-cv", "compare-ranked", ...
            "diagnostics-pls-scores", "validation-prediction", "validation-classifier-compare", ...
            "validation-method-performance", "predict-flagged", "workbench-summary", ...
            "experiment-held", "experiment-mixture", "surface-model", "surface-ternary"}
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test)
        function pixelsBecomePoints(testCase)
            T = patworks.app.internal.AppTheme;
            testCase.verifyEqual(T.points([9 10 11 12], 72), [9 10 11 12]);
            testCase.verifyEqual(T.points([12 16], 96), [9 12]);
            testCase.verifyEqual(T.points(12) * get(groot, 'ScreenPixelsPerInch') / 72, 12, RelTol=1e-12);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function bothKindsOfAxesGetPixels(testCase)
            % uiaxes have their size in pixels, axes in points.
            T = patworks.app.internal.AppTheme;
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            plots = {uiaxes(fig), axes(fig)};
            for k = 1:numel(plots)
                ax = plots{k};
                heading = title(ax, 'Title');
                T.styleAxes(ax, "scatter");
                testCase.verifyEqual(pixelsOf(ax), 12, AbsTol=0.05);
                testCase.verifyEqual(pixelsOf(heading, ax, ax.TitleFontSizeMultiplier), 13.2, AbsTol=0.05);
                T.styleAxes(ax, "scatter");   % a second call changes nothing
                testCase.verifyEqual(pixelsOf(ax), 12, AbsTol=0.05);

                % As drawing code shared with the figures leaves them.
                patworks.plotting.internal.styleAxes(ax, Mode="scatter", Compact=true);
                note = text(ax, 0.5, 0.5, 'Note', 'FontSize', 10);
                T.plotInPixels(ax);
                testCase.verifyEqual(pixelsOf(ax), 12, AbsTol=0.05);
                testCase.verifyEqual(pixelsOf(note), 10, AbsTol=0.05);
            end
        end

        function everyTextHasItsPixelSize(testCase, State)
            states = appGalleryStates();
            state = states([states.Name] == State);
            testCase.assertNumElements(state, 1);
            app = state.Build(state.Data(), [80 60 1024 768]);
            testCase.addTeardown(@() delete(app));
            fig = app.Figure;
            if isa(app, 'patworks.app.Workbench')
                % It draws the Summary plots after the first frame, or when the tab is shown again.
                showView(app, "script");
                showView(app, "summary");
            end
            testCase.assertNotEmpty(findall(fig, 'Type', 'axes'));
            wrong = wrongSizes(fig);
            testCase.verifyEmpty(wrong, State + ": text without its size in pixels:" + newline + ...
                strjoin(wrong, newline));
        end
    end
end

function wrong = wrongSizes(fig)
    % One line for every text of a plot in FIG that is larger or smaller
    % than it is meant to be, on this system. The lower limits are the
    % smallest sizes the windows use: tick labels 11 (the terms of the
    % effects plot), titles, info lines, texts, legends and colour bars 10,
    % the shares in the CV map 9.
    wrong = strings(1, 0);
    plots = findall(fig, 'Type', 'axes');
    for k = 1:numel(plots)
        ax = plots(k);
        where = "axes " + string(ax.Tag);
        base = 12;
        if isempty(ax.Children)
            base = 14;   % nothing drawn yet (Validation before Assess): the figure's default
        end
        wrong = [wrong, compared(pixelsOf(ax), [11 base], where), ...
            compared(pixelsOf(ax.XAxis, ax), [11 base], where + " x ticks"), ...
            compared(pixelsOf(ax.YAxis, ax), [11 base], where + " y ticks")]; %#ok<AGROW>
        titles = [ax.Title, ax.Subtitle];
        names = [ax.XLabel, ax.YLabel];   % a flat plot never draws the z label, which keeps MATLAB's 10 points
        factor = ax.TitleFontSizeMultiplier;
        for t = titles
            wrong = [wrong, compared(pixelsOf(t, ax, factor), [10 base * factor], where + " title")]; %#ok<AGROW>
        end
        factor = ax.LabelFontSizeMultiplier;
        for t = names
            wrong = [wrong, compared(pixelsOf(t, ax, factor), [11 base * factor], where + " axis label")]; %#ok<AGROW>
        end
        texts = findall(ax, 'Type', 'text');
        for j = 1:numel(texts)
            if any(texts(j) == titles) || any(texts(j) == [names, ax.ZLabel])
                continue
            end
            limits = [10 12];
            if strcmp(texts(j).Tag, 'ShareLabel')
                limits = [9 9];
            end
            wrong = [wrong, compared(pixelsOf(texts(j)), limits, where + " text " + string(texts(j).Tag))]; %#ok<AGROW>
        end
        lines = findall(ax, 'Type', 'constantline');
        for j = 1:numel(lines)
            if any(strlength(string(lines(j).Label)) > 0)
                wrong = [wrong, compared(pixelsOf(lines(j)), [9 12], where + " line label")]; %#ok<AGROW>
            end
        end
    end
    legends = findall(fig, 'Type', 'legend');
    for k = 1:numel(legends)
        wrong = [wrong, compared(pixelsOf(legends(k)), [10 11], "legend")]; %#ok<AGROW>
    end
    bars = findall(fig, 'Type', 'colorbar');
    for k = 1:numel(bars)
        wrong = [wrong, compared(pixelsOf(bars(k)), [10 12], "colour bar " + string(bars(k).Tag)), ...
            compared(pixelsOf(bars(k).Label), [10 13.2], "label of colour bar " + string(bars(k).Tag))]; %#ok<AGROW>
    end
    layouts = findall(fig, 'Type', 'tiledlayout');
    for k = 1:numel(layouts)
        if any(strlength(string(layouts(k).Title.String)) > 0)
            wrong = [wrong, compared(pixelsOf(layouts(k).Title), [10 12], "title of a tiled layout")]; %#ok<AGROW>
        end
    end
end

function pixels = pixelsOf(handle, ax, factor)
    % Height in pixels of the text of HANDLE on this system. A ruler, title
    % or axis name of AX whose size is FACTOR (1) times that of the axes
    % follows the axes, so it has the unit of the axes (pixels for uiaxes).
    if nargin < 3
        factor = 1;
    end
    unit = "points";   % legends, colour bars, rulers and constant lines have no FontUnits
    if isprop(handle, 'FontUnits')
        unit = string(handle.FontUnits);
    end
    if nargin > 1 && abs(handle.FontSize - factor * ax.FontSize) < 1e-6
        unit = string(ax.FontUnits);
    end
    pixels = handle.FontSize;
    if unit ~= "pixels"
        pixels = pixels * get(groot, 'ScreenPixelsPerInch') / 72;
    end
end

function note = compared(pixels, limits, what)
    % What is wrong with a text PIXELS high; empty within LIMITS [smallest largest].
    note = strings(1, 0);
    if pixels > limits(2) + 0.05 || pixels < limits(1) - 0.05
        note = sprintf("%s: %.1f px, not within %.1f to %.1f", what, pixels, limits);
    end
end

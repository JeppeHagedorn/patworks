classdef AppPlotTextTest < matlab.unittest.TestCase
    %AppPlotTextTest - The text in the plots of the app windows has its size in pixels on every system
    %   Controls take a text size in pixels; axes, texts, legends and colour
    %   bars take it in points, which are a third larger on Windows (96
    %   pixels per inch) and the same on Linux (72). Every window converts
    %   its sizes (patworks.app.internal.AppTheme.points). One or two app
    %   gallery states of each window are opened hidden, and no text of a
    %   plot may be larger than it is meant to be. A size that was not
    %   converted fails this test on Windows.

    properties (TestParameter)
        State = {"data-curated", "preprocessing-default", "cv-kfold", "vs-runs-heatmap", ...
            "explore-pca-scores", "model-pls-cv", "model-lssvm-2d", "class-plsda-cv", "compare-ranked", ...
            "diagnostics-pls-scores", "validation-prediction", "validation-classifier-compare", ...
            "validation-method-performance", "predict-flagged", "workbench-regression", ...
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
        function noTextIsLargerThanItsPixelSize(testCase, State)
            states = appGalleryStates();
            state = states([states.Name] == State);
            testCase.assertNumElements(state, 1);
            app = state.Build(state.Data(), [80 60 1024 768]);
            testCase.addTeardown(@() delete(app));
            fig = app.Figure;
            testCase.assertNotEmpty(findall(fig, 'Type', 'axes'));
            large = tooLarge(fig);
            testCase.verifyEmpty(large, State + ": text larger than its size in pixels:" + newline + ...
                strjoin(large, newline));
        end
    end
end

function large = tooLarge(fig)
    % One line for every text of a plot in FIG that is larger than it is
    % meant to be, on this system.
    large = strings(1, 0);
    plots = findall(fig, 'Type', 'axes');
    for k = 1:numel(plots)
        ax = plots(k);
        where = "axes " + string(ax.Tag);
        base = 12;
        if isempty(ax.Children)
            base = 14;   % nothing drawn yet (Validation before Assess): the figure's default
        end
        large = [large, compared(ax, base, where), compared(ax.XAxis, base, where + " x ticks"), ...
            compared(ax.YAxis, base, where + " y ticks")]; %#ok<AGROW>
        titles = [ax.Title, ax.Subtitle];
        names = [ax.XLabel, ax.YLabel, ax.ZLabel];
        for t = titles
            large = [large, compared(t, base * ax.TitleFontSizeMultiplier, where + " title")]; %#ok<AGROW>
        end
        for t = names
            large = [large, compared(t, base * ax.LabelFontSizeMultiplier, where + " axis label")]; %#ok<AGROW>
        end
        texts = findall(ax, 'Type', 'text');
        for j = 1:numel(texts)
            if any(texts(j) == titles) || any(texts(j) == names)
                continue
            end
            limit = 12;
            if strcmp(texts(j).Tag, 'ShareLabel')
                limit = 9;
            end
            large = [large, compared(texts(j), limit, where + " text " + string(texts(j).Tag))]; %#ok<AGROW>
        end
        lines = findall(ax, 'Type', 'constantline');
        for j = 1:numel(lines)
            if any(strlength(string(lines(j).Label)) > 0)
                large = [large, compared(lines(j), 12, where + " line label")]; %#ok<AGROW>
            end
        end
    end
    legends = findall(fig, 'Type', 'legend');
    for k = 1:numel(legends)
        large = [large, compared(legends(k), 11, "legend")]; %#ok<AGROW>
    end
    bars = findall(fig, 'Type', 'colorbar');
    for k = 1:numel(bars)
        large = [large, compared(bars(k), 12, "colour bar " + string(bars(k).Tag)), ...
            compared(bars(k).Label, 13.2, "label of colour bar " + string(bars(k).Tag))]; %#ok<AGROW>
    end
    layouts = findall(fig, 'Type', 'tiledlayout');
    for k = 1:numel(layouts)
        if any(strlength(string(layouts(k).Title.String)) > 0)
            large = [large, compared(layouts(k).Title, 12, "title of a tiled layout")]; %#ok<AGROW>
        end
    end
end

function note = compared(handle, limit, what)
    % What is wrong with the text of HANDLE; empty when it has at most LIMIT pixels.
    pixels = handle.FontSize * get(groot, 'ScreenPixelsPerInch') / 72;
    if isprop(handle, 'FontUnits') && strcmp(handle.FontUnits, 'pixels')
        pixels = handle.FontSize;
    end
    note = strings(1, 0);
    if pixels > limit + 0.05
        note = sprintf("%s: %.1f px instead of %.1f", what, pixels, limit);
    end
end

classdef AppLayoutStabilityTest < matlab.unittest.TestCase
    %AppLayoutStabilityTest - A window opened at its size lays out as one resized to it
    %   The app gallery's resize check, many times over: the Model,
    %   Classification, Diagnostics, VariableSelection and Explore (tiled
    %   plots whose titles change; the VariableSelection heat map since the
    %   iPad check of 2026-12-12; Explore since its titles follow the
    %   method, rotated and sparse PCA; the 2-D tuning heatmaps of Model
    %   and Classification, whose colour bar comes and goes)
    %   gallery states are opened hidden at 1024x768 again
    %   and again (tools/probeAppLayout), each compared with itself after a
    %   resize to 1280x800 and back (900x650 and 800x600 on Windows). The layout of a window must not depend
    %   on how it got its size. A failure prints what moved.
    %
    %   Before the titles and info lines that change were drawn by
    %   TileHeader, about one open in four differed by 4.6 % (a band of
    %   about 30 px under a tile title); 60 opens in a row then matched.
    %   On Windows, about one Diagnostics open in 140 still differs by
    %   7-11 % with every MATLAB-side property the same: after the
    %   resize the browser drew legends, tile text and axes toolbars
    %   where they were at the detour size (docs/design/PHASE3_STATUS.md,
    %   section 8). App legends are now placed in MATLAB (no "best"); the
    %   captures include the toolbars, as users see them. A failing open
    %   lists every property of the window that differs and saves its
    %   captures (opened, detour, resized) to the CI job's artifact
    %   (layout/). Explore's selection
    %   state covers its wrapped selection text. The Validation prediction
    %   and classifier states (a clicked sample adds a legend entry after
    %   the first frame) are here since the wave 5 review: the gallery
    %   caught their outside-legend band in about one run in five. The
    %   Experiment states (a held plan with its own legend entry, a triangle
    %   without axes, the fullest side bar page) and the Response surface
    %   states (a map and a triangle with a legend below them; the page Next
    %   runs with several small plots in one tile, before anything is
    %   suggested, which is quick) are here since those windows were added.

    properties (TestParameter)
        State = {"model-pls-cv", "model-lssvm-2d", "class-plsda-cv", "class-svmda-2d", ...
            "diagnostics-pls-triage", "diagnostics-simca", ...
            "diagnostics-pls-scores", "diagnostics-pls-qq", "vs-vip-stability", "vs-runs-heatmap", ...
            "explore-sparse-pca", "explore-selection", "validation-prediction", "validation-classifier", ...
            "experiment-held", "experiment-mixture", "experiment-split-plot", "surface-goals", "surface-ternary", ...
            "surface-next-ready"}
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function openedAndResizedLayoutsMatch(testCase, State)
            % The Windows runner clamps hidden windows to its 1024x768
            % screen (a window opened at that size there gets another
            % height than one resized to it), so there both sizes fit on
            % the screen.
            sizes = {[1024 768], [1280 800]};
            if ispc
                sizes = {[900 650], [800 600]};
                % For the record: at 1024x768 the runner's screen clamps
                % the window, and the log shows the figure sizes differ.
                probeAppLayout(State, Count=1);
            end
            report = probeAppLayout(State, Count=6, Size=sizes{1}, Detour=sizes{2}, Save=captureFolder());
            bad = report(report.Changed > 0.02, :);
            moves = strjoin(compose("open %d: %.1f %%%s", bad.Open, 100 * bad.Changed, bad.Moves), newline);
            testCase.verifyEmpty(bad, State + ": the layout depends on how the window got its size:" + ...
                newline + moves);
        end
    end
end

function folder = captureFolder()
    % Where a failing open leaves its two captures: the CI job's artifact
    % folder (artifacts/ci/<profile>/layout), else artifacts/layout.
    root = fileparts(fileparts(mfilename('fullpath')));
    profile = string(getenv('PATWORKS_CI_PROFILE'));
    if strlength(profile) > 0
        folder = fullfile(root, 'artifacts', 'ci', profile, 'layout');
    else
        folder = fullfile(root, 'artifacts', 'layout');
    end
end

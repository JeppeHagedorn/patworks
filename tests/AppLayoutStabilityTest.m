classdef AppLayoutStabilityTest < matlab.unittest.TestCase
    %AppLayoutStabilityTest - A window opened at its size lays out as one resized to it
    %   The app gallery's resize check, many times over: the Model,
    %   Classification, Diagnostics and VariableSelection (tiled plots
    %   whose titles change; the VariableSelection heat map since the
    %   iPad check of 2026-12-12)
    %   gallery states are opened hidden at 1024x768 again
    %   and again (tools/probeAppLayout), each compared with itself after a
    %   resize to 1280x800 and back (900x650 and 800x600 on Windows). The layout of a window must not depend
    %   on how it got its size. A failure prints what moved.
    %
    %   Before the titles and info lines that change were drawn by
    %   TileHeader, about one open in four differed by 4.6 % (a band of
    %   about 30 px under a tile title); 60 opens in a row then matched.
    %   On Windows, 7 of 972 Diagnostics opens (one job in 8) still
    %   differed by 7-11 % with every axes in place: the wrapped model
    %   text sat in a 'fit' sidebar row, measured while the hidden window
    %   got its size, so the rows under it could move at the resize.
    %   Wrapped text now has a fixed row height (AppTheme.wrappedHeight).
    %   A failing open lists every property of the window that differs
    %   and saves both captures to the CI job's artifact. Explore's
    %   selection state covers its wrapped selection text.

    properties (TestParameter)
        State = {"model-pls-cv", "class-plsda-cv", "diagnostics-pls-triage", "diagnostics-simca", ...
            "diagnostics-pls-scores", "diagnostics-pls-qq", "vs-vip-stability", "vs-runs-heatmap", ...
            "explore-selection"}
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

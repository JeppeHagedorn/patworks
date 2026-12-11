classdef AppLayoutStabilityTest < matlab.unittest.TestCase
    %AppLayoutStabilityTest - A window opened at its size lays out as one resized to it
    %   The app gallery's resize check, many times over: the Model and
    %   Classification gallery states are opened hidden at 1024x768 again
    %   and again (tools/probeAppLayout), each compared with itself after a
    %   resize to 1280x800 and back. The layout of a window must not depend
    %   on how it got its size. A failure prints what moved.

    properties (TestParameter)
        State = {"model-pls-cv", "class-plsda-cv"}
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
            report = probeAppLayout(State, Count=24, Variants=["none" "nudge" "touch" "legends"]);
            for variant = unique(report.Variant).'
                rows = report.Variant == variant;
                fprintf("%s %s: %d of %d opens differ\n", State, variant, nnz(report.Changed(rows) > 0.02), nnz(rows));
            end
            report = report(report.Variant == "none", :);
            bad = report(report.Changed > 0.02, :);
            moves = strjoin(compose("open %d: %.1f %%%s", bad.Open, 100 * bad.Changed, bad.Moves), newline);
            testCase.verifyEmpty(bad, State + ": the layout depends on how the window got its size:" + ...
                newline + moves);
        end
    end
end

classdef ReadmeExamplesTest < matlab.unittest.TestCase
    %ReadmeExamplesTest - The quick starts in README.md run
    %   The ```matlab blocks of README.md run in order in one fresh
    %   workspace, serially, in a temporary folder and with invisible
    %   figures, as in GuideExamplesTest. A block directly after an HTML
    %   comment that starts "not run" is skipped (the Testing section, which
    %   runs the whole suite). The Workbench quick start opens its window
    %   with Visible="off" and closes it after its last block, as the app
    %   tests do headless; the script quick start runs as written, and its
    %   results are then checked.
    %
    %   See also GuideExamplesTest, SkillExamplesTest, testSupport.markdownBlocks

    properties
        Root
    end

    methods (TestClassSetup)
        function setupPath(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            oldPath = path;
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            oldSteps = getenv("PATWORKS_DEMO_STEPS");
            set(groot, 'DefaultFigureVisible', 'off');
            setenv("PATWORKS_DEMO_STEPS", "off");
            testCase.addTeardown(@() restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState, oldSteps));
            % Examples write figures and reports to the current folder.
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
        end
    end

    methods (Test, TestTags = {'Graphics', 'GuideExamples'})
        function quickStartsRun(testCase)
            [code, numbers, skipped] = testSupport.markdownBlocks(fullfile(testCase.Root, "README.md"));
            testCase.assertNotEmpty(code, "README.md has no runnable ```matlab block");
            testCase.verifyGreaterThanOrEqual(skipped, 1, ...
                "The README's Testing block (it runs the whole suite) must be marked <!-- not run -->");

            % The Workbench quick start: the window opens hidden and closes
            % after the last block that uses it.
            opens = contains(code, "patworks.app.Workbench(d)");
            testCase.assertEqual(nnz(opens), 1, ...
                "README.md should open the Workbench once, as patworks.app.Workbench(d)");
            code(opens) = replace(code(opens), "patworks.app.Workbench(d)", ...
                "patworks.app.Workbench(d, Visible=""off"")");
            last = find(contains(code, "wb"), 1, 'last');
            code(last) = code(last) + newline + "close(wb)" + newline;

            % The script quick start: check what it computed.
            testCase.assertTrue(any(contains(code, "crossValidate(")), ...
                "README.md has no script quick start with crossValidate");
            code(end + 1) = join([ ...
                "assert(isa(ws, ""patworks.app.WorkflowState""))"
                "assert(any(strlength(string(code)) > 0))"
                "assert(isscalar(cv.Score) && isfinite(cv.Score) && cv.Score > 0)"
                "assert(numel(yhat) == test.NumSamples && all(isfinite(yhat)))"], newline);
            numbers(end + 1) = max(numbers) + 1;

            [failures, seconds] = testSupport.runMarkdownBlocks(code, numbers);
            fprintf("README.md: ran %d blocks in %.0f s, skipped %d, %d failed\n", ...
                numel(code), sum(seconds), skipped, numel(failures));
            testCase.verifyEmpty(failures, "README.md:" + newline + strjoin(failures, newline));
        end
    end
end

function restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState, oldSteps)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
    setenv("PATWORKS_DEMO_STEPS", oldSteps);
    path(oldPath);
end

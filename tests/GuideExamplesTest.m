classdef GuideExamplesTest < matlab.unittest.TestCase
    %GuideExamplesTest - The code examples in the docs/ guides run
    %   Each guide's ```matlab blocks run in order in one fresh workspace,
    %   serially, in a temporary folder and with invisible figures. A block
    %   directly after an HTML comment that starts "not run" is skipped: a
    %   template for the user's own data, or a block that runs a demo that
    %   DemoSmokeTest already runs. A block after "<!-- needs Statistics -->"
    %   runs only where the Statistics and Machine Learning Toolbox is
    %   licensed (the optional-toolbox CI profile). Every block runs even
    %   after an earlier one fails, so one run reports every broken example.
    %   A line that opens a report with web(file) checks instead that the
    %   file exists. Guides with no runnable block get no test.
    %   The concept pages have their own test (ConceptPagesTest).

    properties (Constant)
        % Contributor guides whose code is not for users.
        Excluded = ["CI.md" "METHODS_COVERAGE.md" "README.md" "VISUAL_STYLE.md"]
    end

    properties (TestParameter)
        Guide = GuideExamplesTest.guides()
    end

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
        function examplesRun(testCase, Guide)
            [code, numbers, skipped] = guideBlocks(fullfile(testCase.Root, "docs", Guide));
            [failures, seconds] = runBlocks(code, numbers);
            fprintf("%s: ran %d blocks in %.0f s (slowest %.0f s), skipped %d, %d failed\n", ...
                Guide, numel(code), sum(seconds), max(seconds), skipped, numel(failures));
            testCase.verifyEmpty(failures, Guide + ":" + newline + strjoin(failures, newline));
        end
    end

    methods (Test)
        function everyPublicNameAppearsInAGuide(testCase)
            % The method catalogue lists everything; each name should also
            % be placed in context by at least one guide or concept page.
            files = [dir(fullfile(testCase.Root, "docs", "*.md")); ...
                dir(fullfile(testCase.Root, "docs", "concepts", "*.md"))];
            files = files(~strcmp({files.name}, 'METHODS_COVERAGE.md'));
            text = strjoin(string(arrayfun(@(f) fileread(fullfile(f.folder, f.name)), files, ...
                UniformOutput=false)), newline);
            sources = dir(fullfile(testCase.Root, "+patworks", "**", "*.m"));
            folders = string({sources.folder});
            keep = ~contains(folders, "+internal") & ~contains(folders, "@") & ...
                ~strcmp({sources.name}, 'Contents.m');
            names = erase(string({sources(keep).name}), ".m");
            missing = names(arrayfun(@(n) isempty(regexp(text, "\<" + n + "\>", 'once')), names));
            testCase.verifyEmpty(missing, "Public names no guide mentions: " + strjoin(missing, ", "));
        end

        function everyMarkerIsFollowedByAnExample(testCase)
            files = dir(fullfile(testCase.Root, "docs", "*.md"));
            for k = 1:numel(files)
                text = regexprep(fileread(fullfile(files(k).folder, files(k).name)), '\r\n', '\n');
                markers = numel(regexp(text, '<!--\s*(not run|needs )', 'start'));
                attached = numel(regexp(text, '<!--\s*(not run|needs )[^\n]*-->[ \t]*\n[ \t]*```matlab\n', 'start'));
                testCase.verifyEqual(attached, markers, files(k).name + ...
                    ": a not run or needs marker must sit on the line just before a ```matlab block");
            end
        end
    end

    methods (Static)
        function guides = guides()
            root = fileparts(fileparts(mfilename('fullpath')));
            files = dir(fullfile(root, 'docs', '*.md'));
            names = string({files.name});
            names = names(~ismember(names, GuideExamplesTest.Excluded));
            % A guide whose examples are all templates has nothing to run.
            runnable = arrayfun(@(n) ~isempty(guideBlocks(fullfile(root, 'docs', n))), names);
            names = names(runnable);
            stems = matlab.lang.makeValidName(erase(names, ".md"));
            guides = cell2struct(cellstr(names), cellstr(stems), 2);
        end
    end
end

function [code, numbers, skipped] = guideBlocks(file)
    % The blocks to run, in order, their numbers in the guide, and the
    % number marked not run.
    text = regexprep(fileread(file), '\r\n', '\n');
    tokens = regexp(text, '(<!--[^\n]*-->[ \t]*\n)?[ \t]*```matlab\n(.*?)```', 'tokens');
    code = strings(0, 1);
    numbers = zeros(0, 1);
    skipped = 0;
    hasStatistics = license('test', 'Statistics_Toolbox') && ~isempty(which('candexch'));
    for k = 1:numel(tokens)
        marker = tokens{k}{1};
        if ~isempty(regexp(marker, '<!--\s*not run', 'once')) || ...
                (~hasStatistics && ~isempty(regexp(marker, '<!--\s*needs Statistics', 'once')))
            skipped = skipped + 1;
            continue
        end
        block = string(tokens{k}{2});
        % Open no browser: check that the report the block wrote exists.
        block = regexprep(block, '(?m)^(\s*)web\((.*)\)\s*$', '$1assert(isfile($2), "The report file was not written.")');
        code(end + 1, 1) = block; %#ok<AGROW>
        numbers(end + 1, 1) = k; %#ok<AGROW>
    end
end

function [zzFailures, zzSeconds] = runBlocks(zzCode, zzNumbers)
    % Runs the blocks in this function's workspace, so later blocks see the
    % variables of earlier ones, and collects every failure.
    zzScope = patworks.internal.serialExecutionScope(1); %#ok<NASGU>
    zzFailures = strings(0, 1);
    zzSeconds = zeros(numel(zzCode), 1);
    for zzK = 1:numel(zzCode)
        zzStart = tic;
        try
            evalc(char(zzCode(zzK)));
        catch zzError
            zzLines = splitlines(strtrim(zzCode(zzK)));
            zzFailures(end + 1, 1) = sprintf("  block %d (%s): %s [%s]", zzNumbers(zzK), ...
                zzLines(1), zzError.message, zzError.identifier); %#ok<AGROW>
        end
        zzSeconds(zzK) = toc(zzStart);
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

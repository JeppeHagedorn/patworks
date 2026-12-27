classdef AppGalleryTest < matlab.unittest.TestCase
    %AppGalleryTest - tools/renderAppGallery captures registered app states and survives a failing one
    %   Small windows into a temporary folder: one real registry state (the
    %   preprocessing app as it opens), and a made-up registry with an app,
    %   a classic figure and a state that throws.

    properties
        Folder
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (TestMethodSetup)
        function makeFolder(testCase)
            testCase.Folder = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() closeNewFigures(before));
        end
    end

    methods (Test)
        function registryNamesAreUniqueFileStems(testCase)
            states = appGalleryStates();
            names = [states.Name];
            testCase.verifyEqual(numel(unique(names)), numel(names));
            testCase.verifyTrue(all(matches(names, regexpPattern("[a-z0-9]+(-[a-z0-9]+)*"))));
            testCase.verifyTrue(all(ismember([states.Kind], ["app", "figures"])));
            testCase.verifyTrue(all(arrayfun(@(s) isa(s.Data, 'function_handle') && ...
                isa(s.Build, 'function_handle'), states)));
            testCase.verifyTrue(all(strlength([states.Description]) > 0));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function rendersARegisteredState(testCase)
            report = renderAppGallery(OutputFolder=testCase.Folder, ...
                States="preprocessing-default", Sizes=[900 600], Warmup=false);

            testCase.verifyEqual(report.Name, "preprocessing-default");
            testCase.verifyEqual(report.Status, "ok", report.Message);
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "preprocessing-default_900x600.png")));
            for file = ["timings.csv", "window-timings.csv", "manifest.json", "index.html"]
                testCase.verifyTrue(isfile(fullfile(testCase.Folder, file)), file);
            end
            manifest = jsondecode(fileread(fullfile(testCase.Folder, "manifest.json")));
            testCase.verifyEqual(manifest.NumStates, 1);
            testCase.verifyEqual(manifest.NumFailed, 0);
            testCase.verifyNotEmpty(manifest.Environment.MATLAB);
            testCase.verifyGreaterThan(report.BuildMs, 0);
            testCase.verifyGreaterThan(report.StartupMs, 0);
            timings = readtable(fullfile(testCase.Folder, "window-timings.csv"), TextType="string");
            testCase.verifyTrue(all(timings.State == "preprocessing-default"));
        end

        function aFailingStateIsRecordedAndTheRestRun(testCase)
            registry = [ ...
                galleryState("plain-window", "app", @plainWindow)
                galleryState("broken", "app", @brokenWindow)
                galleryState("classic-figure", "figures", @classicFigure)];

            % The resize check runs on the plain window; its threshold is
            % lifted here: a plain axes may lay out differently after a
            % resize on some runners (Windows: 3.5 %), and this test is
            % about the tool, not that window.
            report = renderAppGallery(OutputFolder=testCase.Folder, Registry=registry, ...
                Sizes=[640 480; 500 400], Warmup=false, ThrowOnFailure=false, ResizeThreshold=1);

            testCase.verifyEqual(report.Status.', ["ok", "failed", "ok"]);
            testCase.verifySubstring(report.Message(2), "Broken on purpose.");
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "plain-window_640x480.png")));
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "plain-window_500x400.png")));
            % Each file holds an image of the size in its name.
            for file = ["plain-window_640x480.png", "plain-window_500x400.png"]
                info = imfinfo(fullfile(testCase.Folder, file));
                testCase.verifyEqual(sprintf("plain-window_%dx%d.png", info.Width, info.Height), file);
            end
            classic = dir(fullfile(testCase.Folder, "classic-figure_01-*.png"));
            testCase.verifyNumElements(classic, 1);
            manifest = jsondecode(fileread(fullfile(testCase.Folder, "manifest.json")));
            testCase.verifyEqual(manifest.NumFailed, 1);
            html = string(fileread(fullfile(testCase.Folder, "index.html")));
            testCase.verifySubstring(html, "FAILED");
            testCase.verifySubstring(html, "plain-window_640x480.png");
            % Resize check: the plain window opened at 640x480 and resized
            % to 500x400, compared with the one opened at 500x400.
            testCase.verifyTrue(isfile(fullfile(testCase.Folder, "plain-window_resized_500x400.png")));
            states = manifest.States;
            if iscell(states)
                first = states{1};
            else
                first = states(1);
            end
            testCase.verifyEqual(string(first.Resize.Status), "ok");
            % A capture is called stable only after four matching
            % comparisons and 3 s without a change, and lists them all.
            windows = captureList(first.Captures);
            windows = windows(cellfun(@(c) string(c.What) == "window", windows));
            testCase.verifyNumElements(windows, 2);
            for k = 1:numel(windows)
                shares = windows{k}.ChangedPercent;
                times = windows{k}.CheckedMs;
                testCase.verifyEqual(numel(times), numel(shares));
                testCase.verifyGreaterThanOrEqual(numel(shares), 4);
                if windows{k}.Stable
                    testCase.verifyLessThanOrEqual(max(shares(end-3:end)), 0.5);
                    testCase.verifyGreaterThanOrEqual(times(end), 3000);
                end
            end
            testCase.verifyGreaterThanOrEqual(first.Resize.ChangedShare, 0);
            testCase.verifyLessThanOrEqual(first.Resize.ChangedShare, 1);
            testCase.verifyEqual(first.Resize.Threshold, 1);
            testCase.verifySubstring(html, "Resize check 640x480");

            testCase.verifyError(@() renderAppGallery(OutputFolder=testCase.Folder, ...
                Registry=registry(2), Warmup=false), 'patworks:tools:AppGalleryFailed');
        end
    end
end

function captures = captureList(captures)
    % The Captures of a manifest state as a cell row (jsondecode gives a
    % struct array when every capture has the same fields).
    if isstruct(captures)
        captures = num2cell(captures);
    end
    captures = reshape(captures, 1, []);
end

function state = galleryState(name, kind, build)
    state = struct('Name', string(name), 'Description', "Test state " + name, ...
        'Kind', string(kind), 'Data', @() [], 'Build', build);
end

function fig = plainWindow(~, position)
    % Built at the position the gallery asks for.
    fig = uifigure('Visible', 'off', 'Name', 'Plain', 'Position', position);
    grid = uigridlayout(fig, [2 1]);
    uilabel(grid, 'Text', 'A plain window');
    ax = axes(uipanel(grid));
    plot(ax, 1:5, [1 4 9 16 25]);
end

function fig = brokenWindow(~)
    fig = [];
    error('test:broken', 'Broken on purpose.');
end

function fig = classicFigure(~)
    fig = figure('Visible', 'off', 'Name', 'Classic view', 'Position', [100 100 400 300]);
    plot(axes(fig), 1:5, [2 3 5 7 11]);
end

function closeNewFigures(before)
    leftover = setdiff(findall(groot, 'Type', 'figure'), before);
    if ~isempty(leftover)
        delete(leftover);
    end
end

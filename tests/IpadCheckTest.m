classdef IpadCheckTest < matlab.unittest.TestCase
    %IpadCheckTest - examples/ipadCheck opens, times and closes every window
    %   The owner runs ipadCheck by hand in MATLAB Online on an iPad. This
    %   class only checks that it runs headless (Visible="off", no pauses),
    %   returns one timing row per window and leaves no window open. The
    %   timings themselves are not asserted: the app timing tests do that.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
        end
    end

    methods (Test, TestTags = {'Graphics', 'Demos'})
        function opensEveryWindowHeadlessAndClosesIt(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            report = ipadCheck(Visible="off", PauseBetweenSteps=false);
            expected = ["Data" "Preprocessing" "CVScheme" "VariableSelection" "Model" "Compare" ...
                "Explore" "Classification" "Diagnostics" "Validation" "Predict" ...
                "Experiment" "ResponseSurface" "Workbench"];
            testCase.verifyClass(report, 'table');
            testCase.verifyEqual(report.Window, expected(:));
            testCase.verifyTrue(all(isfinite(report.OpenSeconds) & report.OpenSeconds > 0));
            testCase.verifyTrue(all(isfinite(report.StartupSeconds)));
            testCase.verifyEqual(report.Budget, repmat(3, numel(expected), 1));
            testCase.verifyEqual(report.WithinBudget, report.OpenSeconds <= 3);
            testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before), ...
                'ipadCheck should close every window it opened.');
        end

        function keyProbeListsWhatTheWindowReceived(testCase)
            % The probe of 2026-12-12: what a keyboard sends (Cmd as
            % "command"), headless with one simulated key.
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            report = ipadCheck(Windows="Keys", Visible="off", PauseBetweenSteps=false);
            testCase.verifyEqual(report.Window, "Keys");
            testCase.verifySubstring(report.Note, "key z (modifiers command");
            testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before));
        end

        function echoModePrintsChecklistAndTableWithoutWaiting(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            output = evalc('ipadCheck(Windows="Diagnostics", Visible="off", PauseBetweenSteps="echo");');
            testCase.verifySubstring(output, '[ ] F flags it');
            testCase.verifySubstring(output, 'Paste this table back');
            testCase.verifySubstring(output, 'budget 3 s');
        end
    end
end

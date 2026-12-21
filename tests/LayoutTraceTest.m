classdef LayoutTraceTest < matlab.unittest.TestCase
    %LayoutTraceTest - exportAppRetrying retries, logs and traces as documented
    %   A synthetic export function stands in for exportapp, so no window
    %   or display is needed: it fails with the transient
    %   MATLAB:ui:figure:ExportUnsuccessful a chosen number of times, or
    %   with an unrelated error.
    properties
        Attempts = 0
    end
    methods (TestClassSetup)
        function toolsPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end
    methods (TestMethodSetup)
        function resetAttempts(testCase)
            testCase.Attempts = 0;
        end
    end
    methods (Test)
        function twoFailuresThenSuccessAreLoggedPerAttempt(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "attempts.csv");
            exportFcn = @(~, ~) testCase.export(2);
            output = evalc('exportAppRetrying([], "opened-01.png", AttemptLog=file, ExportFcn=exportFcn)');
            testCase.verifyEqual(testCase.Attempts, 3);
            testCase.verifyEqual(count(string(output), "exportAppRetrying:"), 2);
            testCase.verifySubstring(string(output), "retry 1 of 2");
            testCase.verifySubstring(string(output), "retry 2 of 2");
            t = readtable(file, TextType="string", Delimiter=",");
            testCase.verifyEqual(string(t.Properties.VariableNames), ["Frame" "Attempt" "Seconds" "Status"]);
            testCase.verifyEqual(t.Attempt, (1:3)');
            testCase.verifyEqual(string(t.Frame), repmat("opened-01", 3, 1));
            testCase.verifyEqual(t.Status, [repmat("MATLAB:ui:figure:ExportUnsuccessful", 2, 1); "ok"]);
            testCase.verifyGreaterThanOrEqual(t.Seconds, zeros(3, 1));
        end
        function withoutAttemptLogNothingIsWritten(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(folder));
            exportFcn = @(~, ~) testCase.export(0);
            output = evalc('exportAppRetrying([], fullfile(folder, "a.png"), ExportFcn=exportFcn)');
            testCase.verifyEqual(testCase.Attempts, 1);
            testCase.verifyEqual(strtrim(string(output)), "");
            listing = dir(folder);
            testCase.verifyEmpty(setdiff(string({listing.name}), [".", ".."]));
        end
        function lastTransientFailurePropagatesAfterTwoRetries(testCase)
            testCase.verifyError(@() exportAppRetrying([], "a.png", ExportFcn=@(~, ~) testCase.export(3)), ...
                'MATLAB:ui:figure:ExportUnsuccessful');
            testCase.verifyEqual(testCase.Attempts, 3);
        end
        function otherFailurePropagatesImmediately(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "attempts.csv");
            testCase.verifyError(@() exportAppRetrying([], "a.png", AttemptLog=file, ...
                ExportFcn=@(~, ~) testCase.export(-1)), 'patworks:tools:Unexpected');
            testCase.verifyEqual(testCase.Attempts, 1);
            t = readtable(file, TextType="string", Delimiter=",");
            testCase.verifyEqual(t.Status, "patworks:tools:Unexpected");
        end
    end
    methods (Test)
        function unwritableLogWarnsAndKeepsRetrySemantics(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "missing", "attempts.csv");   % its folder does not exist
            % One transient failure: retried and then exported, with warnings only.
            testCase.verifyWarning(@() exportAppRetrying([], "a.png", AttemptLog=file, ...
                ExportFcn=@(~, ~) testCase.export(1)), 'patworks:tools:TraceWrite');
            testCase.verifyEqual(testCase.Attempts, 2);
            % Another error: the original identifier still propagates at once.
            testCase.Attempts = 0;
            testCase.verifyError(@() quietly(@() exportAppRetrying([], "a.png", AttemptLog=file, ...
                ExportFcn=@(~, ~) testCase.export(-1))), 'patworks:tools:Unexpected');
            testCase.verifyEqual(testCase.Attempts, 1);
            testCase.verifyFalse(isfile(file));
        end
    end
    methods (Access = private)
        function export(testCase, failures)
            testCase.Attempts = testCase.Attempts + 1;
            if failures < 0
                error('patworks:tools:Unexpected', 'Synthetic error')
            elseif testCase.Attempts <= failures
                error('MATLAB:ui:figure:ExportUnsuccessful', 'Synthetic capture failure')
            end
        end
    end
end

function quietly(action)
    % Run ACTION with the trace-write warning silenced (restored after).
    state = warning('off', 'patworks:tools:TraceWrite');
    restore = onCleanup(@() warning(state));
    action();
end

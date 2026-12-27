classdef LayoutVerdictTest < matlab.unittest.TestCase
    %LayoutVerdictTest - When the galleries call a layout settled
    %   layoutVerdict judges made-up series of comparisons, and
    %   exportSettled gets an export function that writes made-up pictures,
    %   so no window or display is needed.
    properties
        Exports = 0
    end
    methods (TestClassSetup)
        function toolsPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end
    methods (Test)
        function fourMatchesAndThreeSecondsOfQuietAreStable(testCase)
            testCase.verifyEqual(layoutVerdict([0.1 0 0 0 0], 1:5), "stable");
            testCase.verifyEqual(layoutVerdict([0 0 0 0], [1 2 3 4]), "stable");
            % Differences of antialiasing count as a match.
            testCase.verifyEqual(layoutVerdict([0.1 0.005 0.004 0 0.001], 1:5), "stable");
            [verdict, matches, lastChange] = layoutVerdict([0.1 0 0.2 0 0 0 0], 1:7);
            testCase.verifyEqual(verdict, "stable");
            testCase.verifyEqual(matches, 4);
            testCase.verifyEqual(lastChange, 3);
        end
        function aPlaceholderLayoutIsNotStable(testCase)
            % Three captures in a row within 1.5 s: four pictures were
            % saved as stable with the legend box at its placeholder size.
            testCase.verifyEqual(layoutVerdict([0 0], [0.8 1.6]), "waiting");
            % Four matches, but on a fast runner within 3 s.
            testCase.verifyEqual(layoutVerdict([0.1 0 0 0 0], 0.5:0.5:2.5), "waiting");
            % 3 s of quiet, but in two comparisons only.
            testCase.verifyEqual(layoutVerdict([0.1 0 0], [2 4 6]), "waiting");
            testCase.verifyEqual(layoutVerdict(zeros(1, 0), zeros(1, 0)), "waiting");
        end
        function timeAloneDoesNotGiveUp(testCase)
            % A loaded runner: 5 s for one comparison, then the final
            % layout. A limit of 4 s called these windows unstable.
            changes = [0.14 0 0 0 0];
            seconds = 5:5:25;
            for k = 1:4
                testCase.verifyEqual(layoutVerdict(changes(1:k), seconds(1:k)), "waiting");
            end
            testCase.verifyEqual(layoutVerdict(changes, seconds), "stable");
            % One that keeps changing stops at 20 s, or at 40 s when even
            % six comparisons take longer.
            testCase.verifyEqual(layoutVerdict(0.1 * ones(1, 19), 1:19), "waiting");
            [verdict, matches] = layoutVerdict(0.1 * ones(1, 20), 1:20);
            testCase.verifyEqual(verdict, "stopped");
            testCase.verifyEqual(matches, 0);
            testCase.verifyEqual(layoutVerdict([0.1 0.1 0.1], [12 25 39]), "waiting");
            testCase.verifyEqual(layoutVerdict([0.1 0.1 0.1], [12 25 41]), "stopped");
        end
        function theShorterRuleOfTheProbe(testCase)
            judge = @(changes, seconds) layoutVerdict(changes, seconds, Matches=2, Quiet=0, ...
                MinSeconds=1.5, GiveUp=[4 6], MaxSeconds=20);
            testCase.verifyEqual(judge([0 0], [0.7 1.4]), "waiting");
            testCase.verifyEqual(judge([0 0 0], [0.7 1.4 2.1]), "stable");
            testCase.verifyEqual(judge([0.115 0], [2 4.4]), "waiting");   % given up before
            testCase.verifyEqual(judge([0.115 0 0], [2 4.4 6.6]), "stable");
            testCase.verifyEqual(judge(0.1 * ones(1, 6), 1:6), "stopped");
        end
        function oneTimePerComparison(testCase)
            testCase.verifyError(@() layoutVerdict([0 0], 1), 'patworks:tools:LayoutVerdict');
        end
        function theLastOfThreeEqualExportsIsKept(testCase)
            file = testCase.pictureFile();
            % Two intermediate pictures, then the final one.
            [settled, settleMs, exportMs] = exportSettled([], file, 72, ...
                ExportFcn=@(~, name, ~) testCase.export(name, 3));
            testCase.verifyTrue(settled);
            testCase.verifyGreaterThanOrEqual(testCase.Exports, 5);
            testCase.verifyEqual(imread(file), uint8(3 * ones(4)));
            testCase.verifyGreaterThan(settleMs, 0);
            testCase.verifyGreaterThanOrEqual(exportMs, 0);
        end
        function aPictureThatKeepsChangingIsReported(testCase)
            [settled, settleMs] = exportSettled([], testCase.pictureFile(), 72, MaxSeconds=1, ...
                ExportFcn=@(~, name, ~) testCase.export(name, Inf));
            testCase.verifyFalse(settled);
            testCase.verifyTrue(isnan(settleMs));
            testCase.verifyGreaterThanOrEqual(testCase.Exports, 5);
        end
    end
    methods (Access = private)
        function file = pictureFile(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(string(folder), "picture.png");
        end
        function export(testCase, file, final)
            % A picture whose grey level is the number of the export, up to FINAL.
            testCase.Exports = testCase.Exports + 1;
            imwrite(uint8(min(testCase.Exports, final) * ones(4)), file);
        end
    end
end

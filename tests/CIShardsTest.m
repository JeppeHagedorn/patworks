classdef CIShardsTest < matlab.unittest.TestCase
    %CIShardsTest - tools/ciShards partitions the test classes for the CI shards
    %   Every class lands in exactly one shard, the partition is
    %   deterministic and balanced by the timing file, a class without a
    %   time does not move the listed ones, and the repository's own test
    %   classes are all covered by the shards CI runs.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test)
        function longestFirstOnTheLightestShard(testCase)
            file = testCase.timesFile(["A" "B" "C" "D" "E"], [50 40 30 20 10]);
            [shard, estimate] = ciShards(["E" "D" "C" "B" "A"], 2, TimesFile=file);
            % A->1, B->2, C->2 (40<50), D->1 (50<70), E->1 (70=70, lowest).
            testCase.verifyEqual(shard, [1; 1; 2; 2; 1]);
            testCase.verifyEqual(estimate, [80 70]);
        end

        function unlistedClassesTakeTheMedianAndDoNotMoveListedOnes(testCase)
            file = testCase.timesFile(["A" "B" "C"], [30 20 10]);
            before = ciShards(["A" "B" "C"], 2, TimesFile=file);
            [after, estimate] = ciShards(["A" "B" "C" "New"], 2, TimesFile=file);
            testCase.verifyEqual(after(1:3), before);
            testCase.verifyEqual(sum(estimate), 30 + 20 + 10 + 20);
        end

        function missingTimingFileStillPartitions(testCase)
            names = "T" + (1:7);
            shard = ciShards(names, 3, TimesFile=fullfile(tempdir, "noSuchTimes.json"));
            testCase.verifyEqual(sort(shard).', [1 1 1 2 2 3 3]);
        end

        function namesMustBeUnique(testCase)
            testCase.verifyError(@() ciShards(["A" "A"], 2), 'patworks:ci:InvalidShardNames');
        end

        function repositoryClassesArePartitioned(testCase)
            % The partition ciValidate uses on CI: every class in one shard,
            % the same answer twice, and no shard over 60 % of the total.
            root = fileparts(fileparts(mfilename('fullpath')));
            files = dir(fullfile(root, 'tests', '**', '*Test.m'));
            [~, names] = fileparts(string({files.name}));
            for count = 2:4
                [shard, estimate] = ciShards(names, count);
                testCase.verifyEqual(ciShards(names, count), shard);
                testCase.verifyTrue(all(ismember(shard, 1:count)));
                testCase.verifyEqual(numel(shard), numel(names));
                testCase.verifyLessThanOrEqual(max(estimate), 0.6 * sum(estimate));
            end
        end

        function theRunningTestIsNamed(testCase)
            % ciValidate's note for a run that hangs: while a test runs,
            % the file has its name.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            note = fullfile(folder, 'running-test.txt');
            seen = fullfile(folder, 'seen.txt');
            writelines(["function tests = noteTest"
                "tests = functiontests(localfunctions);"
                "end"
                "function testCopiesTheNote(~)"
                "copyfile('" + note + "', '" + seen + "');"
                "end"], fullfile(folder, 'noteTest.m'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
            runner = matlab.unittest.TestRunner.withNoPlugins();
            runner.addPlugin(RunningTestPlugin(note));
            result = runner.run(matlab.unittest.TestSuite.fromFile(fullfile(folder, 'noteTest.m')));
            testCase.assertTrue(result.Passed);
            lines = readlines(seen);
            testCase.verifyEqual(lines(1), "noteTest/testCopiesTheNote");
            testCase.verifySubstring(lines(2), "started ");
        end
    end

    methods (Access = private)
        function file = timesFile(testCase, names, seconds)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, 'times.json');
            classes = struct('name', cellstr(names), 'seconds', num2cell(seconds));
            writelines(jsonencode(struct('classes', classes)), file);
        end
    end
end

classdef SeedSweepTest < matlab.unittest.TestCase
    %SeedSweepTest - tools/seedSweep.m names the failing check of a flaky test
    %   The sweep runs on a scratch test class whose second test passes at
    %   seed offset 0 and fails at offset 1.

    properties
        Folder
        ClassName
    end

    methods (TestClassSetup)
        function writeScratchClass(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
            % Under artifacts, not the system folder: on the Windows runner
            % that one has a short 8.3 name, which test discovery may not
            % match with the resolved path of the class.
            parent = fullfile(root, 'artifacts');
            if ~isfolder(parent), mkdir(parent); end
            folder = tempname(parent);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            [~, token] = fileparts(folder);
            testCase.ClassName = "Sweep" + replace(string(token), "-", "_") + "Test";
            testCase.Folder = string(folder);
            writelines([ ...
                "classdef " + testCase.ClassName + " < matlab.unittest.TestCase"
                "    methods (Test, TestTags = {'Stochastic'})"
                "        function holdsForEverySeed(testCase)"
                "            testCase.verifyTrue(true);"
                "        end"
                "        function holdsForOneSeed(testCase)"
                "            testCase.log(1, 'a logged line is no failure');"
                "            offset = str2double(getenv('PATWORKS_TEST_SEED_OFFSET'));"
                "            testCase.verifyLessThan(offset, 1, 'the draw was not lucky');"
                "        end"
                "    end"
                "end"], fullfile(testCase.Folder, testCase.ClassName + ".m"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Folder));
        end
    end

    methods (Test)
        function failingCheckIsReportedWithItsOffset(testCase)
            before = getenv('PATWORKS_TEST_SEED_OFFSET');
            output = fullfile(testCase.Folder, "summary"); %#ok<NASGU> used in evalc
            [text, report] = evalc(['seedSweep(Offsets=0:1, FailOnFlaky=false, ', ...
                'Folder=testCase.Folder, OutputFolder=output)']);

            flaky = testCase.ClassName + "/holdsForOneSeed";
            testCase.assertEqual(report.Flaky, flaky);
            testCase.verifyEqual(report.NumTests, 2);
            names = string({report.Tests.Name});
            failures = report.Tests(names == flaky).Failures;
            testCase.assertNumElements(failures, 1);
            testCase.verifyEqual(failures.Offset, 1);
            testCase.verifyEqual(failures.Event, "VerificationFailed");
            testCase.verifySubstring(failures.Report, "the draw was not lucky");
            testCase.verifySubstring(failures.Report, "verifyLessThan");
            testCase.verifyEmpty(report.Tests(names ~= flaky).Failures);

            testCase.verifySubstring(text, "Offset 1, VerificationFailed:");
            testCase.verifySubstring(text, 'the draw was not lucky');
            saved = jsondecode(fileread(fullfile(output, 'summary.json')));
            saved = saved.Tests(string({saved.Tests.Name}) == flaky);
            testCase.verifySubstring(saved.Failures.Report, 'the draw was not lucky');
            testCase.verifyEqual(getenv('PATWORKS_TEST_SEED_OFFSET'), before);
        end

        function flakyTestFailsTheSweep(testCase)
            output = fullfile(testCase.Folder, "error");
            sweep = @() seedSweep(Offsets=1, Folder=testCase.Folder, OutputFolder=output);
            testCase.verifyError(sweep, "patworks:ci:SeedSweepFailed");
        end
    end
end

classdef SpeedupReferenceTest < matlab.unittest.TestCase
    %SpeedupReferenceTest - The stored 1.2.0 results, their generator and the speed-up benchmark
    %   Results of version 1.2.0 are stored in
    %   tests/fixtures/speedup_reference.json and compared with the current
    %   code in the tests of each speed-up
    %   (testSupport.verifySpeedupReference). This class checks the file and
    %   the tools around it: where the stored values come from, that the
    %   format keeps every number, that the generator refuses any code but
    %   1.2.0, and that every benchmark workload runs. No time is asserted.

    properties (TestParameter)
        Block = {'RobustPLS', 'VSN', 'StepwiseCLS', 'DesignSpace'};
    end

    methods (TestClassSetup)
        function addTools(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test)
        function storedFileComesFromRelease120(testCase, Block)
            % Raises patworks:test:MissingSpeedupReference, with what to do,
            % while the file has not been made yet.
            cases = testSupport.speedupCases();
            origin = testSupport.speedupReference("Provenance");
            testCase.verifyEqual(origin.Commit, cases.BaselineCommit);
            stored = testSupport.speedupReference(Block);
            testCase.verifyNotEmpty(fieldnames(stored));
        end

        function inputsAreFiniteAndRepeatable(testCase, Block)
            cases = testSupport.speedupCases();
            testCase.verifyEqual(cases.Blocks, ["RobustPLS" "VSN" "StepwiseCLS" "DesignSpace"]);
            again = testSupport.speedupCases();
            input = cases.(Block);
            testCase.verifyEqual(again.(Block), input);
            testCase.verifyTrue(all(isfinite(input.InputCheck)));
            testCase.verifySize(input.InputCheck, [1 3]);
        end

        function resultsSurviveTheFile(testCase, Block)
            % Write the results of the current code in the format of the
            % fixture and read them back: same fields, classes and sizes.
            % 17 digits identify a double; 4 eps allows for the reader.
            [reference, file] = testCase.writeReference(Block);
            stored = testSupport.speedupReference(Block, File=file);
            testCase.verifySameValues(stored, reference.(Block).Values, string(Block));
        end

        function theBlocksExerciseWhatTheyStore(testCase)
            % The inputs are only useful if both outcomes occur.
            robust = testSupport.speedupResults("RobustPLS");
            testCase.verifyFalse(any(robust.Robust.InlierMask([7 19 33])));
            testCase.verifyGreaterThan(nnz(robust.Robust.InlierMask), 25);
            testCase.verifyEqual(robust.Classical.NumComponentsFitted, int32(3));
            vsn = testSupport.speedupResults("VSN");
            testCase.verifySize(vsn.Default.Score, [1 7]);
            testCase.verifySize(vsn.Automatic.Score, [1 35]);
            testCase.verifyGreaterThan(std(vsn.Default.Weights), 0.05);
            mixtures = testSupport.speedupResults("StepwiseCLS");
            testCase.verifyTrue(any(mixtures.Unconstrained.Concentrations < 0, 'all'));
            testCase.verifyTrue(any(mixtures.Mixed.Concentrations < 0, 'all'));
            testCase.verifyGreaterThanOrEqual(min(mixtures.Nonnegative.Concentrations, [], 'all'), -1e-12);
            testCase.verifyFalse(all(mixtures.Nonnegative.Selected, 'all'));
            space = testSupport.speedupResults("DesignSpace");
            counts = space.Predictive.JointCounts;
            testCase.verifySize(counts, [41 41]);
            testCase.verifyGreaterThan(mean(counts(:) > 0 & counts(:) < 5000), 0.3);
        end

        function readerNamesWhatIsWrong(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            absent = string(fullfile(folder, 'absent.json'));
            testCase.verifyError(@() testSupport.speedupReference("VSN", File=absent), ...
                'patworks:test:MissingSpeedupReference');

            [reference, file] = testCase.writeReference("StepwiseCLS");
            testCase.verifyError(@() testSupport.speedupReference("VSN", File=file), ...
                'patworks:test:MissingSpeedupBlock');

            changed = reference;
            changed.StepwiseCLS.InputCheck(2) = changed.StepwiseCLS.InputCheck(2) * (1 + 1e-9);
            writelines(testSupport.encodeSpeedupReference(changed), file);
            testCase.verifyError(@() testSupport.speedupReference("StepwiseCLS", File=file), ...
                'patworks:test:ChangedSpeedupInputs');

            changed = reference;
            changed.Provenance.Commit = "0000000000000000000000000000000000000000";
            writelines(testSupport.encodeSpeedupReference(changed), file);
            testCase.verifyError(@() testSupport.speedupReference("StepwiseCLS", File=file), ...
                'patworks:test:WrongSpeedupBaseline');
        end

        function formatKeepsShapesAndRefusesInfinities(testCase)
            value = struct('Row', [0.1 -2 1e-300], 'Column', [1/3; pi], 'Scalar', 5, ...
                'Flags', [true false; false true], 'Counts', int32([7; -2]), 'Text', "a ""b""");
            decoded = jsondecode(testSupport.encodeSpeedupReference(value));
            testCase.verifyEqual(decoded.Row.Class, 'double');
            testCase.verifyEqual(decoded.Row.Size, [1; 3]);
            testCase.verifyEqual(decoded.Row.Values, value.Row.', 'RelTol', 4 * eps);
            testCase.verifyEqual(decoded.Column.Size, [2; 1]);
            testCase.verifyEqual(decoded.Scalar.Values, 5);
            testCase.verifyEqual(decoded.Flags.Class, 'logical');
            testCase.verifyEqual(decoded.Flags.Values, [1; 0; 0; 1]);
            testCase.verifyEqual(decoded.Counts.Class, 'int32');
            testCase.verifyEqual(decoded.Counts.Values, [7; -2]);
            testCase.verifyEqual(decoded.Text, 'a "b"');
            testCase.verifyError(@() testSupport.encodeSpeedupReference(struct('A', [1 Inf])), ...
                'patworks:benchmark:NonfiniteValue');
            testCase.verifyError(@() testSupport.encodeSpeedupReference(struct('A', {{1}})), ...
                'patworks:benchmark:UnsupportedValue');
        end

        function generatorRefusesAnyOtherCode(testCase)
            % This checkout is not the 1.2.0 commit: it holds this test.
            root = fileparts(fileparts(mfilename('fullpath')));
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            output = string(fullfile(folder, 'reference.json'));
            before = path;
            testCase.verifyError(@() makeSpeedupFixture(Root=root, Output=output), ...
                'patworks:benchmark:WrongBaseline');
            testCase.verifyFalse(isfile(output));
            testCase.verifyError(@() makeSpeedupFixture(Output=output), 'patworks:benchmark:Options');
            testCase.verifyError(@() makeSpeedupFixture(Root=folder, Output=output), ...
                'patworks:benchmark:NoCheckout');
            testCase.verifyEqual(path, before);
        end

        function secondCheckoutIsRefused(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            mkdir(fullfile(folder, '+patworks'));
            writelines("function setup", fullfile(folder, '+patworks', 'setup.m'));
            before = path;
            restore = onCleanup(@() path(before));
            % The repository root is on the path already.
            testCase.verifyError(@() useCheckout(folder), 'patworks:benchmark:SeveralCheckouts');
            clear restore
        end

        function benchmarkRunsEveryWorkload(testCase)
            folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            before = path;
            baseline = benchmarkAuditSpeedups(Label="baseline", Folder=folder, Quick=true);
            testCase.verifyEqual([baseline.Results.Error], strings(1, numel(baseline.Results)));
            testCase.verifyTrue(all([baseline.Results.Seconds] > 0));
            testCase.verifyTrue(all(arrayfun(@(entry) ~isempty(entry.Result) && ...
                all(isfinite(entry.Result), 'all'), baseline.Results)));
            testCase.verifyEqual(path, before);

            % The same code twice: no difference beyond rounding, also where
            % the draws of two versions may differ.
            benchmarkAuditSpeedups(Label="head", Folder=folder, Quick=true);
            report = benchmarkAuditSpeedups(Summarize=folder);
            testCase.verifyEqual(height(report), numel(baseline.Results));
            difference = str2double(regexp(report.("Max numerical diff"), ...
                '\d\.\de[+-]\d+', 'match', 'once'));
            testCase.verifyLessThan(difference, 1e-12);
            testCase.verifyEqual(report.Speedup, report.("Baseline ms") ./ report.("Optimized ms"), ...
                'RelTol', 1e-12);
            testCase.verifyTrue(isfile(fullfile(folder, 'benchmarkAuditSpeedups.csv')));
        end

        function benchmarkReportsAWorkloadThatFailed(testCase)
            folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            testCase.verifyError(@() benchmarkAuditSpeedups(Summarize=folder), ...
                'patworks:benchmark:NoRounds');
            testCase.verifyError(@() benchmarkAuditSpeedups(Cases="other", Folder=folder), ...
                'patworks:benchmark:UnknownCase');
            % Three rounds with ratios 2, 4 and 3; the head fails in one case.
            times = [2 4 3];
            for k = 1:3
                testCase.writeRound(folder, "baseline", k, [times(k) 1], ["" ""], {1, 1});
                testCase.writeRound(folder, "head", k, [1 NaN], ["" "id: message"], {1, []});
            end
            testCase.verifyError(@() benchmarkAuditSpeedups(Summarize=folder), ...
                'patworks:benchmark:CaseFailed');
            written = testCase.readReport(folder);
            testCase.verifyEqual(written.Speedup(1), 3);
            testCase.verifyEqual(written.("Smallest ratio")(1), 2);
            testCase.verifyEqual(written.("Largest ratio")(1), 4);
            testCase.verifyEqual(written.("Baseline ms")(1), 3000);
            testCase.verifyEqual(written.Rounds, [3; 3]);
            testCase.verifyEqual(written.Note(2), "head failed: id: message");
        end

        function benchmarkComparesTheResultsOfAllRounds(testCase)
            folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            % The first case differs most in round 2 (by 1, largest baseline
            % value 2); the baseline of the second fails in round 1 and the
            % results differ in round 3 only (by 1 from 4).
            shift = [0 1 0.5];
            testCase.writeRound(folder, "baseline", 1, [1 NaN], ["" "id: message"], {[1 2], []});
            testCase.writeRound(folder, "baseline", 2, [1 1], ["" ""], {[1 2], 4});
            testCase.writeRound(folder, "baseline", 3, [1 1], ["" ""], {[1 2], 4});
            for k = 1:3
                testCase.writeRound(folder, "head", k, [1 1], ["" ""], ...
                    {[1 + shift(k), 2], 4 + (k == 3)});
            end
            testCase.verifyError(@() benchmarkAuditSpeedups(Summarize=folder), ...
                'patworks:benchmark:CaseFailed');
            written = testCase.readReport(folder);
            testCase.verifyEqual(double(written.("Max numerical diff")), [0.5; 0.25]);

            testCase.writeRound(folder, "head", 3, [1 1], ["" ""], {[1 2 3], [5 5]});
            testCase.verifyError(@() benchmarkAuditSpeedups(Summarize=folder), ...
                'patworks:benchmark:CaseFailed');
            written = testCase.readReport(folder);
            testCase.verifyEqual(written.("Max numerical diff"), ["sizes differ"; "sizes differ"]);
        end
    end

    methods (Access = private)
        function [reference, file] = writeReference(testCase, name)
            % A file as the generator writes it, with values of this code.
            cases = testSupport.speedupCases();
            reference = struct('Provenance', struct('Commit', cases.BaselineCommit));
            reference.(name) = struct('InputCheck', cases.(name).InputCheck, ...
                'Values', testSupport.speedupResults(name));
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, 'reference.json'));
            writelines(testSupport.encodeSpeedupReference(reference), file);
        end

        function verifySameValues(testCase, actual, expected, label)
            if isstruct(expected)
                testCase.assertEqual(fieldnames(actual), fieldnames(expected), label);
                fields = fieldnames(expected);
                for k = 1:numel(fields)
                    testCase.verifySameValues(actual.(fields{k}), expected.(fields{k}), ...
                        label + "." + fields{k});
                end
            elseif isa(expected, 'double')
                testCase.verifyEqual(actual, expected, label, 'RelTol', 4 * eps);
            else
                testCase.verifyEqual(actual, expected, label);
            end
        end

        function written = readReport(~, folder)
            written = readtable(fullfile(folder, 'benchmarkAuditSpeedups.csv'), ...
                FileType="text", Delimiter=",", TextType="string", VariableNamingRule="preserve", ...
                ReadVariableNames=true);
        end

        function writeRound(~, folder, label, number, seconds, problems, values)
            % Two workloads; VALUES is a cell with the result of each.
            results = struct('Name', {"first", "second"}, 'Target', "code", 'Workload', "data", ...
                'NewDraws', false, 'Seconds', num2cell(seconds), 'Result', values, ...
                'Error', cellstr(problems));
            for k = 1:numel(results)
                results(k).Error = string(results(k).Error);
            end
            record = struct('Label', label, 'Round', number, 'Commit', "unknown", ...
                'Release', "R2026b", 'Threads', 1, 'Quick', true, 'Results', results);
            save(fullfile(folder, label + "-round" + number + ".mat"), 'record');
        end
    end
end

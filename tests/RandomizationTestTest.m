classdef RandomizationTestTest < matlab.unittest.TestCase
    %RandomizationTestTest - Paired randomisation test of two models' errors
    %   Small cases whose sign-flip distribution can be counted by hand.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function enumeratesEverySignPatternForFewUnits(testCase)
            % Squared-error differences 1, 2, 3, 4: the signed sums are
            % -10:2:10 with 1 1 1 2 2 2 2 2 1 1 1 patterns each.
            y = zeros(4, 1);
            predictionA = zeros(4, 1);
            predictionB = sqrt([1; 2; 3; 4]);

            R = patworks.metrics.randomizationTest(y, predictionA, predictionB);

            testCase.verifyTrue(R.Exact);
            testCase.verifyEqual(R.NumUnits, 4);
            testCase.verifyEqual(R.NumSamples, 4);
            testCase.verifyEqual(R.NumPermutations, 16);
            testCase.verifyEqual(R.Difference, 2.5, AbsTol=1e-12);
            testCase.verifyEqual(R.ScoreA, 0);
            testCase.verifyEqual(R.ScoreB, sqrt(2.5), AbsTol=1e-12);
            testCase.verifyEqual(R.PValue, 2/16, AbsTol=1e-12);
            expectedNull = repelem(-10:2:10, [1 1 1 2 2 2 2 2 1 1 1]).' / 4;
            testCase.verifyEqual(sort(R.Null), expectedNull, AbsTol=1e-12);
        end

        function pValueDoesNotDependOnTheUnits(testCase)
            % B is worse on all six samples: two of the 64 sign patterns are
            % as extreme. Squared errors that overflowed gave p = 0 and
            % those that vanished p = 1.
            units = [1 1e-200 1e154 1e200];
            zero = zeros(6, numel(units));

            R = patworks.metrics.randomizationTest(zero, zero, repmat(units, 6, 1));

            testCase.verifyEqual(R.PValue, repmat(2/64, size(units)));
            testCase.verifyEqual(R.ScoreB, units, RelTol=1e-14);
            testCase.verifyEqual(R.Difference(3), 1e308, RelTol=1e-14);
        end

        function tailsCountOneSideOnly(testCase)
            y = zeros(4, 1);
            predictionA = zeros(4, 1);
            predictionB = sqrt([1; 2; 3; 4]);                 % B is worse

            worse = patworks.metrics.randomizationTest(y, predictionA, predictionB, Tail="right");
            better = patworks.metrics.randomizationTest(y, predictionA, predictionB, Tail="left");
            swapped = patworks.metrics.randomizationTest(y, predictionB, predictionA, Tail="left");

            testCase.verifyEqual(worse.PValue, 1/16, AbsTol=1e-12);
            testCase.verifyEqual(better.PValue, 1, AbsTol=1e-12);
            testCase.verifyEqual(swapped.PValue, 1/16, AbsTol=1e-12);
            testCase.verifyEqual(swapped.Difference, -2.5, AbsTol=1e-12);
        end

        function absoluteLossComparesMeanAbsoluteErrors(testCase)
            y = zeros(4, 1);
            R = patworks.metrics.randomizationTest(y, zeros(4, 1), [1; -2; 3; -4], Loss="absolute");

            testCase.verifyEqual(R.ScoreB, 2.5, AbsTol=1e-12);
            testCase.verifyEqual(R.Difference, 2.5, AbsTol=1e-12);
            testCase.verifyEqual(R.PValue, 2/16, AbsTol=1e-12);
            testCase.verifyEqual(R.Loss, "absolute");
        end

        function groupsFlipReplicatesTogether(testCase)
            % Six scans of three specimens: as six independent samples the
            % smallest two-sided p is 2/64; as three specimens it is 2/8.
            y = zeros(6, 1);
            predictionA = zeros(6, 1);
            predictionB = sqrt([1; 1; 2; 2; 3; 3]);
            specimen = ["a"; "a"; "b"; "b"; "c"; "c"];

            independent = patworks.metrics.randomizationTest(y, predictionA, predictionB);
            grouped = patworks.metrics.randomizationTest(y, predictionA, predictionB, Groups=specimen);
            numeric = patworks.metrics.randomizationTest(y, predictionA, predictionB, Groups=[7 7 2 2 5 5]);

            testCase.verifyEqual(independent.PValue, 2/64, AbsTol=1e-12);
            testCase.verifyEqual(grouped.NumUnits, 3);
            testCase.verifyEqual(grouped.PValue, 2/8, AbsTol=1e-12);
            testCase.verifyEqual(grouped.Difference, 2, AbsTol=1e-12);
            testCase.verifyEqual(numeric.PValue, 2/8, AbsTol=1e-12);
        end

        function identicalPredictionsGiveNoEvidence(testCase)
            y = (1:5).';
            prediction = y + [0.1; -0.2; 0.3; 0; -0.1];
            for tail = ["both", "left", "right"]
                R = patworks.metrics.randomizationTest(y, prediction, prediction, Tail=tail);
                testCase.verifyEqual(R.PValue, 1);
                testCase.verifyEqual(R.Difference, 0);
            end
        end

        function testsEachResponseColumn(testCase)
            y = zeros(4, 2);
            predictionA = zeros(4, 2);
            predictionB = [sqrt([1; 2; 3; 4]), zeros(4, 1)];

            R = patworks.metrics.randomizationTest(y, predictionA, predictionB);
            asRows = patworks.metrics.randomizationTest(zeros(1, 4), zeros(1, 4), sqrt(1:4));

            testCase.verifyEqual(R.PValue, [2/16, 1], AbsTol=1e-12);
            testCase.verifySize(R.Null, [16 2]);
            testCase.verifyEqual(asRows.PValue, 2/16, AbsTol=1e-12);
            testCase.verifyEqual(asRows.NumSamples, 4);
        end

        function randomPatternsForManyUnits(testCase)
            % 30 units: 2^30 patterns are sampled, not enumerated. A beats B
            % on every sample, so only an all-equal sign pattern (chance
            % 2^-29 per draw) is as extreme: p = 1/(1999 + 1).
            y = zeros(30, 1);
            before = rng;
            R = patworks.metrics.randomizationTest(y, zeros(30, 1), ones(30, 1));
            again = patworks.metrics.randomizationTest(y, zeros(30, 1), ones(30, 1));
            other = patworks.metrics.randomizationTest(y, zeros(30, 1), ones(30, 1), ...
                Seed=7, NumPermutations=499);
            after = rng;

            testCase.verifyFalse(R.Exact);
            testCase.verifyEqual(R.NumPermutations, 1999);
            testCase.verifySize(R.Null, [1999 1]);
            testCase.verifyEqual(R.PValue, 1/2000, AbsTol=1e-15);
            testCase.verifyEqual(again.Null, R.Null);
            testCase.verifyEqual(other.PValue, 1/500, AbsTol=1e-15);
            testCase.verifyEqual(after, before);              % global stream untouched
            % Sign flips of equal differences: mean 0, variance 1/30.
            testCase.verifyEqual(mean(R.Null), 0, AbsTol=0.02);
            testCase.verifyEqual(var(R.Null), 1/30, RelTol=0.15);
        end

        function rejectsInconsistentInputs(testCase)
            y = zeros(4, 1);
            testCase.verifyError(@() patworks.metrics.randomizationTest(y, zeros(4, 1), zeros(3, 1)), ...
                'patworks:metrics:RandomizationSize');
            testCase.verifyError(@() patworks.metrics.randomizationTest(y, y, y, Groups=[1 2 3]), ...
                'patworks:metrics:RandomizationGroups');
            testCase.verifyError(@() patworks.metrics.randomizationTest(y, y, y, Groups=struct('a', 1)), ...
                'patworks:metrics:RandomizationGroups');
            testCase.verifyError(@() patworks.metrics.randomizationTest(y, y, y, Groups=[1 NaN 2 2]), ...
                'patworks:metrics:RandomizationGroups');
            testCase.verifyError(@() patworks.metrics.randomizationTest(y, y, y, Groups=ones(4, 1)), ...
                'patworks:metrics:RandomizationUnits');
        end
    end
end

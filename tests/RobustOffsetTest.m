classdef RobustOffsetTest < matlab.unittest.TestCase
    %RobustOffsetTest - A common baseline must not change ROBPCA decisions
    %   The rounding of entries stored on a constant baseline is of size
    %   eps(baseline), not eps of the centred spread, so the initial rank
    %   reduction of patworks.internal.robust.robpca counted it as extra
    %   dimensions and FAST-MCD standardised their scatter: score distances
    %   and flags changed with the baseline. The reduction now drops those
    %   dimensions when every column's discarded part is at its rounding
    %   level, and keeps a weak genuine direction beside a large channel.
    methods (TestClassSetup)
        function project(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function translationPreservesScoresAndFlagsOnAnExactPlane(testCase)
            % Exact rank 2, variation about 0.01. Before the fix, offset 2
            % changed score distances by up to 0.58 and flipped row 5;
            % offset 10 changed them by up to 1.19 and flipped rows 5, 6.
            stream = RandStream('mt19937ar', 'Seed', 901);
            x = 0.01 * (randn(stream, 40, 2) .* [2 1]) * randn(stream, 2, 50);
            model = patworks.decomposition.RobustPCA(NumComponents=2, Seed=1);
            reference = fit(model, x);
            d = diagnostics(reference, x);
            for offset = [2 10]
                label = sprintf('offset %g', offset);
                shifted = fit(model, x + offset);
                changed = diagnostics(shifted, x + offset);
                testCase.verifyEqual(shifted.Rank, 2, label);
                testCase.verifyEqual(shifted.InlierMask, reference.InlierMask, label);
                testCase.verifyEqual(changed.ScoreDistance, d.ScoreDistance, label, AbsTol=1e-10);
                testCase.verifyEqual(shifted.OrthogonalCutoff, 0, label);
            end
        end

        function genuineThirdDirectionSurvivesLargeUnrelatedBaseline(testCase)
            % A 1e-7 contrast beside a 1e10 constant channel: below the
            % rounding bound of the whole matrix (about 1e-4), far above
            % that of its own column, so it stays.
            t = (0:39)' * pi / 20;
            x = [cos(t), sin(t), 1e-7 * cos(2 * t), 1e10 * ones(40, 1)];
            p = patworks.internal.robust.robpca(x, 2, 0.75, 0.975, 30, true, ...
                RandStream('mt19937ar', 'Seed', 1));
            testCase.verifyEqual(p.Rank, 3);
        end

        function weakBandIsKeptWhenAnOffsetAlsoAddsRounding(testCase)
            % Rank-2 spectra on offset 10 (rounding adds dimensions) with a
            % 1e10 constant channel. Without the weak column the rank is
            % reduced to 2; with a genuine 1e-7 band in its own column the
            % reduction is refused (that column's discarded part is far
            % above its rounding), so the rank stays above 2.
            t = (0:39)' * pi / 20;
            shape = [linspace(1, 2, 8); linspace(-1, 1, 8)] * 0.01;
            signal = 10 + [cos(t), sin(t)] * shape;
            constant = 1e10 * ones(40, 1);
            plain = patworks.internal.robust.robpca([signal, constant], 2, 0.75, ...
                0.975, 30, true, RandStream('mt19937ar', 'Seed', 1));
            testCase.verifyEqual(plain.Rank, 2);
            weak = patworks.internal.robust.robpca([signal, 1e-7 * cos(2 * t), constant], ...
                2, 0.75, 0.975, 30, true, RandStream('mt19937ar', 'Seed', 1));
            testCase.verifyGreaterThanOrEqual(weak.Rank, 3);
        end
    end
end

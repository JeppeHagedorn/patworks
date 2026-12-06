classdef MovingBlockSDTest < matlab.unittest.TestCase
    %MovingBlockSDTest - Moving-block standard deviation and the blend end point
    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'Monitoring'})
        function blockValuesMatchDirectStandardDeviations(t)
            X = [1 4; 2 1; 4 3; 8 9; 16 2; 32 5];
            r = patworks.monitoring.movingBlockSD(X, BlockSize=3);
            expected = zeros(4, 2);
            for block = 1:4
                expected(block, :) = std(X(block:block + 2, :), 0, 1);
            end
            t.verifyEqual(r.VariableSD, expected, AbsTol=1e-12);
            t.verifyEqual(r.Value, mean(expected, 2), AbsTol=1e-12);
            t.verifyEqual(r.Block, [(1:4).' (3:6).']);
            t.verifyEqual(r.Index, (3:6).');
            t.verifyEqual(r.Time, (3:6).');
            t.verifyEmpty(r.BelowThreshold);
            t.verifyTrue(isnan(r.EndPoint) && isnan(r.EndPointBlock) && isnan(r.EndPointTime));
            t.verifyEqual(r.BlockSize, 3);
            t.verifyEqual(r.Statistic, "mean");
        end

        function statisticsOfARampHaveClosedForms(t)
            % Three consecutive integers have SD 1; the second column doubles it.
            X = (1:6).' * [1 2];
            byMean = patworks.monitoring.movingBlockSD(X, BlockSize=3);
            pooled = patworks.monitoring.movingBlockSD(X, BlockSize=3, Statistic="pooled");
            worst = patworks.monitoring.movingBlockSD(X, BlockSize=3, Statistic="max");
            t.verifyEqual(byMean.VariableSD, repmat([1 2], 4, 1), AbsTol=1e-12);
            t.verifyEqual(byMean.Value, 1.5 * ones(4, 1), AbsTol=1e-12);
            t.verifyEqual(pooled.Value, sqrt(2.5) * ones(4, 1), AbsTol=1e-12);
            t.verifyEqual(worst.Value, 2 * ones(4, 1), AbsTol=1e-12);
            % B consecutive integers: variance B*(B+1)/12.
            wide = patworks.monitoring.movingBlockSD((1:9).', BlockSize=5);
            t.verifyEqual(wide.Value, sqrt(5 * 6 / 12) * ones(5, 1), AbsTol=1e-12);
        end

        function relativeGivesPercentOfTheAbsoluteBlockMean(t)
            x = 4 * (1:6).';
            r = patworks.monitoring.movingBlockSD(x, BlockSize=3, Relative=true);
            negative = patworks.monitoring.movingBlockSD(-x, BlockSize=3, Relative=true);
            % SD 4, block means 4*(2:5).
            t.verifyEqual(r.Value, 100 ./ (2:5).', AbsTol=1e-12);
            t.verifyEqual(negative.Value, r.Value, AbsTol=1e-12);
            t.verifyTrue(r.Relative);
            t.verifyError(@() patworks.monitoring.movingBlockSD([-1; 0; 1; 2], ...
                BlockSize=3, Relative=true), 'patworks:monitoring:MovingBlockZeroMean');
        end

        function endPointIsTheLastScanOfTheFirstQualifyingRun(t)
            % Pairs: |difference|/sqrt(2) = 2.83 for four blocks, then 0.
            x = [0 4 0 4 0 0 0 0 0 0].';
            stamps = datetime(2026, 1, 1) + minutes(0:9);
            r = patworks.monitoring.movingBlockSD(x, BlockSize=2, Threshold=1, ...
                Consecutive=3, Time=stamps);
            t.verifyEqual(r.Value, [repmat(4 / sqrt(2), 4, 1); zeros(5, 1)], AbsTol=1e-12);
            t.verifyEqual(r.BelowThreshold, [false(4, 1); true(5, 1)]);
            t.verifyEqual(r.EndPointBlock, 7);
            t.verifyEqual(r.EndPoint, 8);
            t.verifyEqual(r.EndPointTime, stamps(8));
            t.verifyEqual(r.Time, stamps(2:10).');
            single = patworks.monitoring.movingBlockSD(x, BlockSize=2, Threshold=1, ...
                Time=0.5 * (0:9));
            t.verifyEqual([single.EndPointBlock single.EndPoint single.EndPointTime], [5 6 2.5]);
            t.verifyEqual(single.Consecutive, 1);
            t.verifyEqual(single.Threshold, 1);
        end

        function anIsolatedLowBlockDoesNotEndTheBlend(t)
            x = [0 0 4 0 0 0 0].';     % differences 0 4 4 0 0 0
            r = patworks.monitoring.movingBlockSD(x, BlockSize=2, Threshold=1, Consecutive=2);
            t.verifyEqual(r.BelowThreshold, logical([1 0 0 1 1 1]).');
            t.verifyEqual([r.EndPointBlock r.EndPoint], [5 6]);
        end

        function noEndPointIsMissingInTheClassOfTime(t)
            x = [0 4 0 4 0 0 0 0 0 0].';
            never = patworks.monitoring.movingBlockSD(x, BlockSize=2, Threshold=1, ...
                Consecutive=6, Time=datetime(2026, 1, 1) + minutes(0:9));
            t.verifyTrue(isnan(never.EndPoint) && isnan(never.EndPointBlock));
            t.verifyTrue(isnat(never.EndPointTime));
            longer = patworks.monitoring.movingBlockSD(x, BlockSize=2, Threshold=1, ...
                Consecutive=20, Time=seconds(0:9));
            t.verifyTrue(isnan(longer.EndPoint));
            t.verifyClass(longer.EndPointTime, 'duration');
            t.verifyTrue(isnan(longer.EndPointTime));
            t.verifyEqual(longer.Time, seconds(1:9).');
        end

        function spectralDataGivesTheMatrixResult(t)
            X = [1 4 2; 2 1 0; 4 3 5; 8 9 1; 16 2 7];
            d = patworks.SpectralData(X, Axis=[1100 1200 1300]);
            fromMatrix = patworks.monitoring.movingBlockSD(X, BlockSize=4);
            fromData = patworks.monitoring.movingBlockSD(d, BlockSize=4);
            t.verifyEqual(fromData.Value, fromMatrix.Value);
            t.verifyEqual(fromMatrix.Value, [mean(std(X(1:4, :), 0, 1)); ...
                mean(std(X(2:5, :), 0, 1))], AbsTol=1e-12);
        end

        function invalidInputsAreRejected(t)
            X = [1 4; 2 1; 4 3];
            t.verifyError(@() patworks.monitoring.movingBlockSD(X, BlockSize=4), ...
                'patworks:monitoring:MovingBlockLength');
            t.verifyError(@() patworks.monitoring.movingBlockSD(X, BlockSize=2, Time=1:2), ...
                'patworks:monitoring:MovingBlockTime');
            t.verifyError(@() patworks.monitoring.movingBlockSD(X, BlockSize=2, ...
                Time=["a" "b" "c"]), 'patworks:monitoring:MovingBlockTime');
            t.verifyError(@() patworks.monitoring.movingBlockSD([1 2; NaN 3; 4 5], BlockSize=2), ...
                'MATLAB:validators:mustBeFinite');
            t.verifyError(@() patworks.monitoring.movingBlockSD(X, BlockSize=1), ...
                'MATLAB:validators:mustBeGreaterThanOrEqual');
        end
    end
end

classdef MCDObjectiveTest < matlab.unittest.TestCase
    %MCDObjectiveTest - FAST-MCD finds the exhaustive optimum; reweighting matches closed forms
    %   The contaminated two-variable set of tests/fixtures/
    %   independent_grid.json has 13 rows, so all C(13,8) = 1287 subsets of
    %   h = 8 rows can be enumerated: the raw MCD support is the subset
    %   with the smallest covariance determinant, and it must be unique.
    %   FAST-MCD (500 starts, fixed seed 319) must return that support and
    %   determinant. A randomized third-party search (scikit-learn
    %   MinCovDet) is not the reference: it can stop in a local minimum.
    %   The consistency factors and the reweighting step are then checked
    %   with closed forms for two dimensions and an explicit 2-by-2
    %   quadratic form (no shared Cholesky code). Comparisons are relative
    %   to the largest entry of each reference (1e-12, direct arithmetic).
    %
    %   See also IndependentGridTest, patworks.internal.robust.fastMCD

    methods (Test)
        function minimumAndCorrectedScatterAreReproducible(testCase)
            data = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures', 'independent_grid.json')));
            x = data.mcd.x;
            testCase.assertSize(x, [13 2]);
            indices = nchoosek(1:13, 8);
            a = reshape(x(indices(:), 1), size(indices));
            b = reshape(x(indices(:), 2), size(indices));
            a = a - mean(a, 2);
            b = b - mean(b, 2);
            determinants = mean(a.^2, 2) .* mean(b.^2, 2) - mean(a.*b, 2).^2;
            [ordered, ranked] = sort(determinants);
            testCase.assertGreaterThan(ordered(2), ordered(1), 'The optimum must be unique.');
            best = indices(ranked(1), :);
            testCase.verifyEqual(best(:), data.mcd.subset);

            estimate = patworks.internal.robust.fastMCD(x, 8, 500, RandStream('mt19937ar', 'Seed', 319));
            testCase.verifyEqual(sort(estimate.Subset(:)), best(:));
            testCase.verifyFalse(estimate.ExactFit);
            testCase.verifyEqual(exp(estimate.LogDeterminant), ordered(1), RelTol=1e-12);

            % For p = 2, F4(F2^-1(alpha)) = alpha + (1-alpha)*log(1-alpha).
            correction = @(alpha) alpha / (alpha + (1-alpha)*log1p(-alpha));
            center = mean(x(best, :), 1);
            raw = x(best, :) - center;
            covariance = (raw.' * raw / 8) * correction(8/13);
            verifyScaled(testCase, estimate.RawCenter, center);
            verifyScaled(testCase, estimate.RawCenter(:), data.mcd.center);
            verifyScaled(testCase, estimate.RawCovariance, covariance);

            % The chi-square(2) 0.975 quantile is -2*log(0.025) exactly.
            weights = squaredDistances(x - center, covariance) <= -2*log(0.025);
            testCase.verifyEqual(estimate.Weights(:), weights);
            inliers = x(weights, :);
            testCase.assertEqual(size(inliers, 1), 9);
            center = mean(inliers, 1);
            residual = inliers - center;
            covariance = (residual.' * residual / (size(inliers, 1) - 1)) * correction(0.975);
            verifyScaled(testCase, estimate.Center, center);
            verifyScaled(testCase, estimate.Covariance, covariance);
            verifyScaled(testCase, estimate.Distances(:), sqrt(squaredDistances(x - center, covariance)));
        end
    end
end

function verifyScaled(testCase, actual, expected)
    % Relative to the largest reference entry, as in IndependentGridTest.
    testCase.verifyEqual(actual, expected, AbsTol=1e-12 * max(abs(expected), [], 'all'));
end

function d = squaredDistances(z, c)
    d = (c(2,2)*z(:,1).^2 - 2*c(1,2)*z(:,1).*z(:,2) + c(1,1)*z(:,2).^2) ...
        / (c(1,1)*c(2,2) - c(1,2)^2);
end

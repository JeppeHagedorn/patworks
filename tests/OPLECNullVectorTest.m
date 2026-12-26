classdef OPLECNullVectorTest < matlab.unittest.TestCase
    %OPLECNullVectorTest - The path-length coefficients of OPLEC solve their equations
    %   OPLEC takes the last right singular vector of [T, -y.*T] from an
    %   economy-size SVD when there are enough samples and from a full SVD
    %   otherwise. Both routes are checked against the full SVD or the
    %   defining equation, formed here from the fitted Loadings.
    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'Preprocessing'})
        function economyFormGivesTheFullNullVector(t)
            [X, y] = scatteredMixture(40);
            fitted = fit(patworks.preprocessing.OPLEC(NumComponents=3), X, y);
            scores = X * fitted.Loadings;
            [~, singular, V] = svd([scores, -y .* scores]);
            singular = diag(singular);
            % The deterministic noise keeps the smallest singular value away
            % from zero, and it is well separated from the next one.
            t.assertGreaterThan(singular(6), 1e-8 * singular(1));
            t.assertGreaterThan(singular(5), 2 * singular(6));
            factors = scores * V(4:6, 6);
            t.verifyEqual(fitted.PathLengths, factors / mean(factors), RelTol=1e-10);
            t.verifyEqual(fitted.Alpha, V(4:6, 6) / mean(factors), RelTol=1e-10);
            t.verifyEqual(fitted.Beta, V(1:3, 6) / mean(factors), RelTol=1e-10);
        end

        function asManySamplesAsColumns(t)
            % Six samples and six columns: the economy form is the full one.
            [X, y] = scatteredMixture(6);
            fitted = fit(patworks.preprocessing.OPLEC(NumComponents=3), X, y);
            scores = X * fitted.Loadings;
            [~, ~, V] = svd([scores, -y .* scores]);
            factors = scores * V(4:6, 6);
            t.verifyEqual(fitted.PathLengths, factors / mean(factors), RelTol=1e-10);
        end

        function fewSamplesKeepTheNullSpace(t)
            % Five samples and six columns: an exact solution exists, and the
            % economy form would not return it.
            [X, y] = scatteredMixture(5);
            fitted = fit(patworks.preprocessing.OPLEC(NumComponents=3), X, y);
            scores = X * fitted.Loadings;
            equations = [scores, -y .* scores];
            solution = [fitted.Beta; fitted.Alpha];
            t.verifyLessThanOrEqual(norm(equations * solution), ...
                1e-12 * norm(equations) * norm(solution));
            [~, ~, economy] = svd(equations, 'econ');
            t.verifyGreaterThan(norm(equations * economy(:, end)), 1e-8 * norm(equations));
        end
    end
end

function [X, y] = scatteredMixture(n)
    % Three bands, a closed mixture, one path length per sample and a small
    % deterministic disturbance.
    row = (1:n).';
    channel = 1:120;
    bands = exp(-((channel - [30; 60; 90]) / 12).^2) + 0.1;
    amounts = 1 + 0.8 * sin(row * [1.3 2.1 0.7] + [0 1 2]);
    amounts = amounts ./ sum(amounts, 2);
    lengths = 1 + 0.35 * sin(2.9 * row + 0.4);
    X = lengths .* (amounts * bands) + 1e-3 * sin(0.37 * row .* channel + row.^2);
    y = amounts(:, 1);
end

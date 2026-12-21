classdef LatentGeometryTest < matlab.unittest.TestCase
    %LatentGeometryTest - Multi-response PLS and robust planes against independent geometry
    %   Two responses and three components on every regime of
    %   tests/fixtures/independent_grid.json, compared by predictions so
    %   that component signs never matter, each solver against the
    %   reference for its own definition: SIMPLS (de Jong 1993) against
    %   directions that maximize the covariance with Y subject to
    %   orthogonal scores (a constrained SVD at each step); IKPLS
    %   (algorithms 1 and 2) and DSPLS against NIPALS PLS2 on deflated X
    %   (the weight is the dominant left singular vector of Xa'*Y). With
    %   several responses the two definitions differ, so each solver only
    %   meets its own reference. A known exact plane with off-plane
    %   anomalies checks RobustPCA and RobustPLS at partial coverage.
    %   Tolerance: 1e-10 relative to the largest reference entry (latent
    %   models and solves, as in IndependentGridTest).
    %
    %   See also IndependentGridTest, patworks.regression.PLS

    properties (TestParameter)
        nipalsAlgorithm = struct('ikpls1', 1, 'ikpls2', 2, 'dspls', "dspls");
    end

    methods (Test)
        function threeComponentSimplsMaximizesConstrainedCovariance(testCase)
            for c = gridCases()
                [x, y] = twoResponses(c);
                expected = constrainedPredictions(x, y, c.z, 3);
                model = fit(patworks.regression.PLS(NumComponents=3, Algorithm="simpls"), x, y);
                verifyScaled(testCase, predict(model, c.z), expected, c.name);
            end
        end

        function threeComponentKernelSolversMatchNipals(testCase, nipalsAlgorithm)
            for c = gridCases()
                [x, y] = twoResponses(c);
                expected = nipalsPredictions(x, y, c.z, 3);
                model = fit(patworks.regression.PLS(NumComponents=3, Algorithm=nipalsAlgorithm), x, y);
                verifyScaled(testCase, predict(model, c.z), expected, c.name);
            end
        end

        function partialCoverageFindsAnExactPlaneAndRejectsOffPlaneRows(testCase)
            t = (0:39)'*pi/20;
            u = 2*cos(t);
            v = sin(t);
            anomalies = repmat([9 -5 12 8], 6, 1) + [zeros(6, 2), (1:6)', -(1:6)'];
            x = [u, v, zeros(40, 2); anomalies];
            y = [4 + 2*u - v; (-51:-46)'];
            clean = [true(40, 1); false(6, 1)];
            pca = fit(patworks.decomposition.RobustPCA(NumComponents=2, Alpha=0.75, Seed=0), x);
            pls = fit(patworks.regression.RobustPLS(NumComponents=2, RobustComponents=2, ...
                Alpha=0.75, Seed=0), x, y);
            testCase.verifyEqual(pca.InlierMask, clean);
            testCase.verifyEqual(pls.InlierMask, clean);
            queries = [0 0 1 -1; 1 1 0 2; -1 2 -5 2; 0.2 -0.5 0 0; 1.4 -1.2 1 1];
            projected = queries;
            projected(:, 3:4) = 0;
            verifyScaled(testCase, inverseTransform(pca, transform(pca, queries)), projected, "RobustPCA");
            verifyScaled(testCase, predict(pls, projected), 4 + 2*projected(:, 1) - projected(:, 2), "RobustPLS");
        end
    end
end

function cases = gridCases()
    data = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ...
        'fixtures', 'independent_grid.json')));
    cases = reshape(data.cases, 1, []);
end

function [x, y] = twoResponses(c)
    % A second, exactly linear response so the two PLS2 definitions differ.
    x = c.x;
    y = [c.y, 0.7*x(:, 3) + x(:, 6) - 0.4*x(:, 5)];
end

function verifyScaled(testCase, actual, expected, label)
    testCase.verifyEqual(actual, expected, 'AbsTol', 1e-10 * max(abs(expected), [], 'all'), string(label));
end

function predictions = constrainedPredictions(x, y, z, k)
    % A new X direction r must satisfy T' X r = 0. Solve the original
    % covariance problem in this null space at each step. Finish by least
    % squares on all scores. No recurrence for loadings or coefficients.
    xc = x - mean(x, 1);
    yc = y - mean(y, 1);
    directions = zeros(size(x, 2), k);
    free = eye(size(x, 2));
    for j = 1:k
        [u, ~, ~] = svd((xc*free)'*yc, 'econ');
        directions(:, j) = free*u(:, 1);
        if j < k
            free = null((xc*directions(:, 1:j))'*xc);
        end
    end
    predictions = ((z - mean(x, 1))*directions)*((xc*directions)\yc) + mean(y, 1);
end

function predictions = nipalsPredictions(x, y, z, k)
    % NIPALS PLS2 at convergence: deflate X by each score; the weight is
    % the dominant left singular vector of Xa'*Y (Y need not be deflated).
    % Query scores follow the same deflation, then least squares of Y on
    % the scores.
    mu = mean(x, 1);
    xa = x - mu;
    za = z - mu;
    yc = y - mean(y, 1);
    scores = zeros(size(x, 1), k);
    queryScores = zeros(size(z, 1), k);
    for j = 1:k
        [u, ~, ~] = svd(xa'*yc, 'econ');
        w = u(:, 1);
        t = xa*w;
        tz = za*w;
        p = xa'*t / (t'*t);
        xa = xa - t*p';
        za = za - tz*p';
        scores(:, j) = t;
        queryScores(:, j) = tz;
    end
    predictions = queryScores*(scores\yc) + mean(y, 1);
end

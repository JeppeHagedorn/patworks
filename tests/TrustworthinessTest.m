classdef TrustworthinessTest < matlab.unittest.TestCase
    %TrustworthinessTest - Neighbourhood scores of low-dimensional maps
    %   A four-point case computed by hand, the limits (an exact copy scores
    %   1, a random map about 0.5), and a literal loop-and-setdiff version of
    %   Venna and Kaski's formula on random data.

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function fourPointsByHand(testCase)
            % Points 0, 1, 3, 7 on a line; the map swaps the 2nd and 3rd.
            % With k = 1 every sample's map neighbour is its 2nd true
            % neighbour (cost 1 each), and every true neighbour is 2nd in the
            % map: T = C = 1 - 2/(4*1*4) * 4 = 0.5.
            [t, details] = patworks.metrics.trustworthiness([0; 1; 3; 7], [0; 3; 1; 7], NumNeighbors=1);
            testCase.verifyEqual(t, 0.5, AbsTol=1e-14);
            testCase.verifyEqual(details.Continuity, 0.5, AbsTol=1e-14);
        end

        function aCopyIsPerfectAndARandomMapIsAboutAHalf(testCase)
            stream = RandStream('mt19937ar', 'Seed', 11);
            X = randn(stream, 200, 6);
            [rotation, ~] = qr(randn(stream, 6));
            % A rotated, scaled copy keeps every distance ordering.
            [t, details] = patworks.metrics.trustworthiness(X, 3*X*rotation, NumNeighbors=[1 5 20]);
            testCase.verifyEqual(t, [1 1 1], AbsTol=1e-12);
            testCase.verifyEqual(details.Continuity, [1 1 1], AbsTol=1e-12);
            % A map unrelated to X: expected value (n - k)/(2n - 3k - 1) = 0.508.
            t = patworks.metrics.trustworthiness(X, randn(stream, 200, 2), NumNeighbors=5);
            testCase.verifyEqual(t, 0.508, AbsTol=0.04);
        end

        function matchesTheLiteralDefinition(testCase)
            stream = RandStream('mt19937ar', 'Seed', 5);
            X = randn(stream, 40, 8);
            map = X(:, 1:2) + 0.5*randn(stream, 40, 2);   % a noisy projection
            for k = [3 7]
                [t, details] = patworks.metrics.trustworthiness(X, map, NumNeighbors=k);
                testCase.verifyEqual(t, literal(X, map, k), AbsTol=1e-12);
                testCase.verifyEqual(details.Continuity, literal(map, X, k), AbsTol=1e-12);
            end
            both = patworks.metrics.trustworthiness(X, map, NumNeighbors=[3 7]);
            testCase.verifyEqual(both, [literal(X, map, 3), literal(X, map, 7)], AbsTol=1e-12);
        end

        function aFittedMapIsScoredInItsOwnSpace(testCase)
            % With Standardize=true the map saw autoscaled data; scoring the
            % fitted object must equal scoring the coordinates against the
            % autoscaled matrix.
            stream = RandStream('mt19937ar', 'Seed', 2);
            X = randn(stream, 60, 5) .* [1 10 100 1000 0.1];
            umap = fit(patworks.decomposition.UMAP(NumNeighbors=10, Standardize=true, ...
                Seed=3, NJobs=1, MaxIterations=50), X);
            fromObject = patworks.metrics.trustworthiness(X, umap, NumNeighbors=5);
            fromNumbers = patworks.metrics.trustworthiness((X - mean(X)) ./ std(X), ...
                umap.Embedding, NumNeighbors=5);
            testCase.verifyEqual(fromObject, fromNumbers, AbsTol=1e-12);
        end

        function invalidInputsGiveClearErrors(testCase)
            X = randn(RandStream('mt19937ar', 'Seed', 1), 10, 3);
            testCase.verifyError(@() patworks.metrics.trustworthiness(X, X(1:9, 1:2)), ...
                'patworks:metrics:TrustworthinessRows');
            testCase.verifyError(@() patworks.metrics.trustworthiness(X, X(:, 1:2), NumNeighbors=5), ...
                'patworks:metrics:TrustworthinessNeighbors');
            testCase.verifyError(@() patworks.metrics.trustworthiness(X, ...
                patworks.decomposition.UMAP()), 'patworks:metrics:TrustworthinessUnfitted');
        end
    end
end

function t = literal(X, map, k)
    % Venna and Kaski (2001), term by term.
    n = size(X, 1);
    total = 0;
    for i = 1:n
        dX = sqrt(sum((X - X(i, :)).^2, 2));
        dMap = sqrt(sum((map - map(i, :)).^2, 2));
        dX(i) = Inf;
        dMap(i) = Inf;
        [~, orderX] = sort(dX);
        [~, orderMap] = sort(dMap);
        falseNeighbours = setdiff(orderMap(1:k), orderX(1:k));
        for j = falseNeighbours(:).'
            total = total + (find(orderX == j) - k);
        end
    end
    t = 1 - 2/(n*k*(2*n - 3*k - 1)) * total;
end

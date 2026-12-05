classdef OSC < patworks.Transformer
    %OSC - Remove target-orthogonal spectral components
    %   OBJ = OSC(NumComponents=K, Method=METHOD) removes K components
    %   orthogonal to calibration responses Y using "wold", "sjoblom", or
    %   the noniterative "fearn" algorithm. MaxIterations (default 500) and
    %   Tolerance (default 1e-6) control iterative convergence; transform
    %   uses only X and restores MeanX.
    %
    %   See also DirectOrthogonalization, OPLSFilter

    properties (SetAccess = private)
        NumComponents = 2
        Method = "wold"
        MaxIterations = 500
        Tolerance = 1e-6
        MeanX = []
        MeanY = []
        Scores = []
        Weights = []
        Loadings = []
        Iterations = []
        RetainedVarianceRatio = []
        RemovedVarianceRatio = []
    end

    methods
        function obj = OSC(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.Method {mustBeTextScalar, ...
                    mustBeMember(options.Method, ["wold", "sjoblom", "fearn"])} = "wold"
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 500
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeNonnegative} = 1e-6
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Method = string(options.Method);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            Y = patworks.decomposition.internal.response(X, Y);
            obj.MeanX = mean(X, 1);
            obj.MeanY = mean(Y, 1);
            Xc = X - obj.MeanX;
            Yc = Y - obj.MeanY;
            total = sum(Xc.^2, 'all');
            if obj.Method == "fearn"
                [obj.Scores, obj.Weights, obj.Loadings, ...
                    obj.Iterations, residual] = obj.fearn(Xc, Yc);
            else
                [obj.Scores, obj.Weights, obj.Loadings, ...
                    obj.Iterations, residual] = obj.iterativeDeflation( ...
                    Xc, Yc, obj.Method == "wold");
            end
            obj.RetainedVarianceRatio = sum(residual.^2, 'all') / total;
            obj.RemovedVarianceRatio = 1 - obj.RetainedVarianceRatio;
        end

        function Y = transformCore(obj, X)
            Xc = X - obj.MeanX;
            for component = 1:obj.NumComponents
                scores = Xc * obj.Weights(:, component);
                Xc = Xc - scores * obj.Loadings(:, component).';
            end
            Y = Xc + obj.MeanX;
        end
    end

    methods (Access = private)
        function [scores, weights, loadings, iterations, Xk] = iterativeDeflation(obj, X, Y, isWold)
            Xk = X;
            yInverse = patworks.decomposition.internal.pseudoInverse(Y);
            nComponents = obj.NumComponents;
            scores = zeros(size(X, 1), nComponents);
            weights = zeros(size(X, 2), nComponents);
            loadings = zeros(size(X, 2), nComponents);
            iterations = zeros(1, nComponents);
            label = "Sjoblom";
            if isWold
                label = "Wold";
            end

            for component = 1:nComponents
                [~, ~, directions] = patworks.decomposition.internal.svdParts(Xk);
                current = Xk * directions(:, 1);
                if isWold
                    current = current - Y * (yInverse * current);
                end
                converged = false;
                for iteration = 1:obj.MaxIterations
                    if isWold
                        orthScores = current;
                    else
                        orthScores = orthogonalizeCentered(current, Y, yInverse);
                    end
                    weight = normalizedWeight(Xk, orthScores, label);
                    candidate = Xk * weight;
                    if isWold
                        candidate = candidate - Y * (yInverse * candidate);
                    end
                    relChange = norm(candidate - current) / max(norm(current), eps);
                    if relChange < obj.Tolerance
                        if isWold
                            current = candidate;
                        end
                        converged = true;
                        break
                    end
                    current = candidate;
                end
                if ~converged
                    warning('patworks:projection:Convergence', ...
                        '%s method did not converge after %d iterations.', ...
                        label, obj.MaxIterations);
                end

                if isWold
                    finalScores = current;
                    scoreSquare = finalScores.' * finalScores;
                    requireNonzero(scoreSquare, 'Wold final orthogonal score');
                    weight = Xk.' * finalScores / scoreSquare;
                    weightNorm = norm(weight);
                    requireNonzero(weightNorm, 'Wold final weight');
                    weight = weight / weightNorm;
                else
                    orthScores = orthogonalizeCentered(current, Y, yInverse);
                    weight = Xk.' * orthScores;
                    weight = weight / norm(weight);
                    finalScores = Xk * weight;
                    scoreSquare = finalScores.' * finalScores;
                    requireNonzero(scoreSquare, 'Sjoblom final score');
                end
                loading = Xk.' * finalScores / scoreSquare;
                scores(:, component) = finalScores;
                weights(:, component) = weight;
                loadings(:, component) = loading;
                Xk = Xk - finalScores * loading.';
                iterations(component) = iteration;
            end
        end

        function [scores, weights, loadings, iterations, Xk] = fearn(obj, X, Y)
            W = X.' * Y;
            inverse = patworks.decomposition.internal.pseudoInverse(W.' * W);
            Z = X - (X * W) * (inverse * W.');
            [~, ~, directions] = patworks.decomposition.internal.svdParts(Z);
            count = min(obj.NumComponents, size(directions, 2));
            weights = directions(:, 1:count);
            weightNorms = sqrt(sum(weights.^2, 1));
            if any(abs(weightNorms) <= 1e-8)
                error('patworks:projection:ZeroNorm', ...
                    'Fearn method encountered a zero-norm weight vector.');
            end
            weights = weights ./ weightNorms;
            scores = X * weights;
            scoreGram = scores.' * scores;
            if any(abs(diag(scoreGram)) <= 1e-8)
                error('patworks:projection:ZeroNorm', ...
                    'Fearn method encountered a zero-norm score vector.');
            end
            loadings = X.' * scores * patworks.decomposition.internal.pseudoInverse(scoreGram);
            Xk = X - scores * loadings.';
            iterations = ones(1, obj.NumComponents);
        end
    end
end

function orthScores = orthogonalizeCentered(scores, Y, yInverse)
    scoreMean = mean(scores);
    centered = scores - scoreMean;
    orthScores = centered - Y * (yInverse * centered) + scoreMean;
end

function weight = normalizedWeight(Xk, orthScores, label)
    scoreSquare = orthScores.' * orthScores;
    requireNonzero(scoreSquare, sprintf('%s orthogonal score', label));
    weight = Xk.' * orthScores / scoreSquare;
    weightNorm = norm(weight);
    requireNonzero(weightNorm, sprintf('%s weight', label));
    weight = weight / weightNorm;
end

function requireNonzero(value, label)
    if abs(value) <= 1e-8
        error('patworks:projection:ZeroNorm', ...
            '%s has zero or near-zero norm.', label);
    end
end

classdef OSC < patworks.Transformer
    %OSC - Remove spectral components orthogonal to the response
    %   OBJ = patworks.preprocessing.OSC(NumComponents=K, Method=M) removes K
    %   components of the centered spectra that are (nearly) orthogonal to the
    %   calibration responses (orthogonal signal correction). Fit needs
    %   responses; transform needs only spectra. Use it to remove large
    %   variation unrelated to the response before PLS; OPLSFilter and
    %   DirectOrthogonalization are alternatives.
    %
    %   Options:
    %       NumComponents - components removed (default 2)
    %       Method        - "wold" (default; Wold et al. 1998), "sjoblom"
    %                       (Sjoblom et al. 1998) or "fearn" (Fearn 2000,
    %                       not iterative)
    %       MaxIterations - iteration limit per component (default 500)
    %       Tolerance     - convergence tolerance (default 1e-6)
    %
    %   Properties:
    %       MeanX, MeanY          - calibration means
    %       Weights, Loadings     - p-by-K weights and loadings of removed components
    %       Scores                - their calibration scores
    %       NumIterations         - iterations used per component
    %       RemovedVarianceRatio  - fraction of centered calibration variance removed
    %       RetainedVarianceRatio - 1 - RemovedVarianceRatio
    %
    %   Notes:
    %       It learns from the responses: fit it inside the cross-validation
    %       folds (in a Pipeline), or the CV error is optimistic.
    %       Iterations (property) is a deprecated alias of NumIterations.
    %       XLoadings is the same as Loadings (the name of the other two-way models).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.OSC(NumComponents=1, Method="fearn"), cal);
    %       disp(fitted.RemovedVarianceRatio)
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also DirectOrthogonalization, OPLSFilter, EPO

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
        NumIterations = []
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
                    obj.NumIterations, residual] = obj.fearn(Xc, Yc);
            else
                [obj.Scores, obj.Weights, obj.Loadings, ...
                    obj.NumIterations, residual] = obj.iterativeDeflation( ...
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
            total = sum(X.^2, 'all');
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
                    weight = normalizedWeight(Xk, orthScores, label, total);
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
                    warning('patworks:preprocessing:Convergence', ...
                        '%s method did not converge after %d iterations.', ...
                        label, obj.MaxIterations);
                end

                if isWold
                    finalScores = current;
                    scoreSquare = finalScores.' * finalScores;
                    requireNonzero(scoreSquare, 'Wold final orthogonal score', total);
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
                    requireNonzero(scoreSquare, 'Sjoblom final score', total);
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
                error('patworks:preprocessing:ZeroNorm', ...
                    'Fearn method encountered a zero-norm weight vector.');
            end
            weights = weights ./ weightNorms;
            scores = X * weights;
            scoreGram = scores.' * scores;
            if any(diag(scoreGram) <= 1e-12 * sum(X.^2, 'all'))
                error('patworks:preprocessing:ZeroNorm', ...
                    'Fearn method encountered a zero-norm score vector.');
            end
            loadings = X.' * scores * patworks.decomposition.internal.pseudoInverse(scoreGram);
            Xk = X - scores * loadings.';
            iterations = ones(1, obj.NumComponents);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Iterations % deprecated: use NumIterations
    end

    methods
        function value = get.Iterations(obj)
            value = obj.NumIterations;
        end

        function obj = set.Iterations(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumIterations = value;
        end
    end

    properties (Dependent)
        XLoadings
    end

    methods
        function value = get.XLoadings(obj)
            value = obj.Loadings;
        end
    end

end

function orthScores = orthogonalizeCentered(scores, Y, yInverse)
    scoreMean = mean(scores);
    centered = scores - scoreMean;
    orthScores = centered - Y * (yInverse * centered) + scoreMean;
end

function weight = normalizedWeight(Xk, orthScores, label, total)
    scoreSquare = orthScores.' * orthScores;
    requireNonzero(scoreSquare, sprintf('%s orthogonal score', label), total);
    weight = Xk.' * orthScores / scoreSquare;
    weightNorm = norm(weight);
    requireNonzero(weightNorm, sprintf('%s weight', label));
    weight = weight / weightNorm;
end

function requireNonzero(value, label, total)
    % Score sums of squares carry the squared units of X: they are compared
    % with the total sum of squares TOTAL so the check does not depend on the
    % units. Weight norms are scale-free and keep the absolute 1e-8.
    if nargin < 3
        total = 1e4;
    end
    if abs(value) <= 1e-12 * total
        error('patworks:preprocessing:ZeroNorm', ...
            '%s has zero or near-zero norm.', label);
    end
end

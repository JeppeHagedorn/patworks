classdef PredictorEnvelope < patworks.Transformer
    %PredictorEnvelope - Fit a Cook predictor envelope for a scalar response.
    %   M = PredictorEnvelope(Dimension=2,NumBasis=24) represents spectra
    %   on an orthonormal cosine basis, removes numerical null directions,
    %   and minimizes Gaussian envelope likelihood in the retained space.

    properties (SetAccess = private)
        Dimension
        NumBasis
        MaxIterations
        Center = []
        Intercept = []
        Basis = []
        Coefficients = []
        ObjectivePath = []
        TrainingRank = []
    end

    methods
        function obj = PredictorEnvelope(opts)
            arguments
                opts.Dimension (1,1) double {mustBePositive,mustBeInteger} = 2
                opts.NumBasis (1,1) double {mustBePositive,mustBeInteger} = 24
                opts.MaxIterations (1,1) double {mustBePositive,mustBeInteger} = 100
            end
            obj.Dimension = opts.Dimension;
            obj.NumBasis = opts.NumBasis;
            obj.MaxIterations = opts.MaxIterations;
        end

        function y = predict(obj, X, options)
            arguments
                obj
                X
                options.Metadata (1,1) struct = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validateTransformInput(X);
            y = obj.Intercept + (X - obj.Center) * obj.Coefficients;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, ~)
            y = patworks.regression.internal.responseMatrix(y, size(X, 1));
            if size(y, 2) ~= 1 || all(y == y(1))
                error('patworks:envelope:Response', 'Supply a varying scalar response.');
            end
            obj.Center = mean(X, 1);
            obj.Intercept = mean(y);
            y = y - obj.Intercept;

            [n, p] = size(X);
            k = min(p, obj.NumBasis);
            if k == p
                mapping = eye(p);
            else
                mapping = cos((0.5:p-0.5)' * ((pi / p) * (0:k-1))) * sqrt(2 / p);
                mapping(:, 1) = 1 / sqrt(p);
            end

            [left, sigma, right] = svd((X - obj.Center) * mapping, 'econ');
            singular = diag(sigma);
            keep = singular > sqrt(max(n, k) * eps) * max(singular);
            obj.TrainingRank = nnz(keep);
            if obj.Dimension > obj.TrainingRank
                error('patworks:envelope:Rank', ...
                    'Envelope dimension exceeds the training spectral rank.');
            end

            mapping = mapping * right(:, keep);
            scores = left(:, keep) .* singular(keep)';
            variance = singular(keep).^2 / n;
            cross = scores' * y / n;
            beta = cross ./ variance;

            residual = scores - y * (y \ scores);
            conditional = residual' * residual / n + eye(numel(variance)) * max(variance) * 1e-12;
            inverse = diag(1 ./ variance);

            [basis, obj.ObjectivePath] = fitSpace( ...
                conditional, inverse, beta, cross, obj.Dimension, obj.MaxIterations);
            obj.Basis = mapping * basis;
            obj.Coefficients = obj.Basis * ((basis' * (variance .* basis)) \ (basis' * cross));
            obj.NumFeaturesOut = obj.Dimension;
        end

        function scores = transformCore(obj, X)
            scores = (X - obj.Center) * obj.Basis;
        end
    end
end

function [basis, history] = fitSpace(M, N, beta, cross, u, iterations)
    r = size(M, 1);
    if u == r
        basis = eye(r);
        history = objective(basis, M, N);
        return
    end

    best = Inf;
    for start = [beta, cross]
        [q, ~] = qr([start, eye(r)], 0);
        q = q(:, 1:u);
        loss = objective(q, M, N);
        if loss < best
            best = loss;
            basis = q;
        end
    end

    history = best;
    for iteration = 1:iterations
        grad = 2 * ((M * basis) / (basis' * M * basis) + (N * basis) / (basis' * N * basis));
        grad = grad - basis * (basis' * grad);
        magnitude = norm(grad, 'fro');
        if magnitude < 1e-8
            break
        end
        step = min(1, 1 / magnitude);
        improved = false;
        for trial = 1:32
            [candidate, ~] = qr(basis - step * grad, 0);
            loss = objective(candidate, M, N);
            if loss < best - 1e-4 * step * magnitude^2
                improved = true;
                break
            end
            step = step / 2;
        end
        if ~improved
            break
        end
        basis = candidate;
        best = loss;
        history(end + 1, 1) = loss; %#ok<AGROW>
    end
end

function f = objective(q, M, N)
    a = q' * M * q;
    b = q' * N * q;
    f = 2 * sum(log(diag(chol((a + a') / 2)))) + ...
        2 * sum(log(diag(chol((b + b') / 2))));
end

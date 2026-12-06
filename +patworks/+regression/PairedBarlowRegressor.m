classdef PairedBarlowRegressor < patworks.regression.internal.PairedRegressor
    %PairedBarlowRegressor - Regression on an encoder learned from paired spectra
    %   OBJ = patworks.regression.PairedBarlowRegressor(Dimension=D) creates
    %   an unfitted model. FITTED = fitPaired(OBJ,X1,X2,Y) takes two views of
    %   the same specimens (rows paired) and a response with NaN for
    %   specimens without a reference. It learns a linear map to D
    %   variables on which the two views of a specimen agree and that are
    %   uncorrelated with each other (Barlow Twins loss, Zbontar et al.
    %   2021), plus a regression on them from the assayed pairs.
    %   predict(FITTED,X) predicts either view. Use it when many specimens
    %   are measured in both views but few are assayed; ConsistencyRegressor
    %   is simpler and faster, PLS needs every specimen assayed.
    %
    %   Options:
    %       Dimension        - size of the learned encoding (5)
    %       NumBasis         - leading principal components of both views fed
    %                          to the encoder (24)
    %       Epochs           - gradient steps (80)
    %       Redundancy       - weight on decorrelating the encoding (0.05)
    %       SupervisedWeight - weight of the regression loss on assayed
    %                          pairs (1)
    %
    %   Properties (after fit):
    %       Coefficients, Intercept, Center - y = Intercept + (X - Center)*Coefficients
    %       Encoder       - p-by-D map from centred spectra to the encoding
    %       Loss          - loss after each accepted step
    %       LabeledCount, PairCount
    %
    %   Notes:
    %       One response only. Call fitPaired, not fit.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       a = d.role("test").where("Instrument", 1);
    %       b = d.role("test").where("Instrument", 2);   % same tablets, same order
    %       y = a.Y;
    %       y(41:end) = NaN;                             % only 40 tablets assayed
    %       model = fitPaired(patworks.regression.PairedBarlowRegressor(), a.X, b.X, y);
    %       fprintf("RMSEP %.2f mg\n", patworks.metrics.rmse(b.Y(41:end), predict(model, b.X(41:end, :))));
    %
    %   See also patworks.regression.ConsistencyRegressor, patworks.regression.PLS

    properties (SetAccess = private)
        Dimension
        NumBasis
        Epochs
        Redundancy
        SupervisedWeight
        Encoder = []
        Loss = []
    end

    methods
        function obj = PairedBarlowRegressor(opts)
            arguments
                opts.Dimension (1,1) double {mustBeInteger,mustBePositive} = 5
                opts.NumBasis (1,1) double {mustBeInteger,mustBePositive} = 24
                opts.Epochs (1,1) double {mustBeInteger,mustBePositive} = 80
                opts.Redundancy (1,1) double {mustBeNonnegative,mustBeFinite} = 0.05
                opts.SupervisedWeight (1,1) double {mustBeNonnegative,mustBeFinite} = 1
            end
            obj.Dimension = opts.Dimension;
            obj.NumBasis = opts.NumBasis;
            obj.Epochs = opts.Epochs;
            obj.Redundancy = opts.Redundancy;
            obj.SupervisedWeight = opts.SupervisedWeight;
        end
    end

    methods (Access = protected)
        function obj = trainPaired(obj, x, v, y)
            stacked = [x; v];
            obj.Center = mean(stacked, 1);
            [~, s, V] = svd(stacked - obj.Center, 'econ');
            singular = diag(s);
            r = min(obj.NumBasis, nnz(singular > max(size(stacked)) * eps(max(singular))));
            if obj.Dimension > r
                error('patworks:regression:Rank', ...
                    'Embedding dimension exceeds the retained spectral rank.');
            end

            projection = V(:, 1:r) .* (sqrt(size(stacked, 1) - 1) ./ singular(1:r))';
            a = (x - obj.Center) * projection;
            b = (v - obj.Center) * projection;

            label = isfinite(y);
            pairLabels = [y(label); y(label)];
            h = [a(label, :); b(label, :)];
            hMean = mean(h, 1);
            h = h - hMean;

            scale = std(pairLabels);
            meanY = mean(pairLabels);
            target = (pairLabels - meanY) / scale;

            W = eye(r, obj.Dimension);
            a = a - mean(a, 1);
            b = b - mean(b, 1);
            [loss, g, head] = evaluate(W, a, b, h, target, obj);
            obj.Loss = loss;

            for epoch = 1:obj.Epochs
                step = 1 / max(1, norm(g, 'fro'));
                accepted = false;
                for trial = 1:20
                    candidate = W - step * g;
                    [next, ng, nh] = evaluate(candidate, a, b, h, target, obj);
                    if next < loss - 1e-12
                        accepted = true;
                        break
                    end
                    step = step / 2;
                end
                if ~accepted
                    break
                end
                W = candidate;
                g = ng;
                head = nh;
                loss = next;
                obj.Loss(end + 1, 1) = loss;
            end

            obj.Encoder = projection * W;
            obj.Coefficients = obj.Encoder * head * scale;
            obj.Intercept = meanY - hMean * W * head * scale;
        end
    end
end

function [loss, grad, head] = evaluate(w, a, b, h, y, obj)
    za = a * w;
    zb = b * w;
    na = max(vecnorm(za), eps);
    nb = max(vecnorm(zb), eps);
    za = za ./ na;
    zb = zb ./ nb;

    d = size(w, 2);
    c = za' * zb - eye(d);
    penalty = obj.Redundancy * ones(d) + (1 - obj.Redundancy) * eye(d);
    weighted = c .* penalty;
    da = 2 * zb * weighted';
    db = 2 * za * weighted;
    grad = a' * ((da - za .* sum(za .* da, 1)) ./ na) + ...
           b' * ((db - zb .* sum(zb .* db, 1)) ./ nb);

    features = h * w;
    n = numel(y);
    ridge = 1e-6;
    head = (features' * features / n + ridge * eye(d)) \ (features' * y / n);
    e = features * head - y;
    loss = sum(c .* weighted, 'all') + obj.SupervisedWeight * (mean(e.^2) + ridge * sum(head.^2));
    grad = grad + obj.SupervisedWeight * (2 / n) * (h' * e) * head';
end

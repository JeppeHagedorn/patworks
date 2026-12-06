classdef KNN < patworks.regression.internal.NativeRegressorBase
    %KNN - Predict a response as the average of the nearest calibration samples
    %   OBJ = patworks.regression.KNN(NumNeighbors=K) creates an unfitted
    %   k-nearest-neighbour regressor; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D)
    %   for SpectralData D) stores the calibration set, and
    %   predict(FITTED,XNEW) returns the (weighted) mean response of the K
    %   nearest calibration samples. Use it as a simple nonlinear baseline,
    %   for library-style prediction from close matches, or on PCA/PLS
    %   scores; LocallyWeightedPLS fits a local PLS model instead of an
    %   average and usually predicts better on spectra, PLS when the
    %   relation is linear.
    %
    %   Options:
    %       NumNeighbors   - K (5); reduced to the calibration size if larger
    %       Distance       - "euclidean" (default), "cosine" (1 - cosine
    %                        similarity) or "mahalanobis" (calibration
    %                        covariance, shrunk as in classification.KNN)
    %       DistanceWeight - weight of a neighbour at distance d: "equal"
    %                        (default), "inverse" (1/d) or "squaredinverse"
    %                        (1/d²); zero distances take all the weight
    %       Scale          - divide every variable by its calibration SD
    %                        before distances (false)
    %       Regularization - Mahalanobis only: covariance shrinkage gamma
    %                        towards (trace/p)*I (0; raised automatically
    %                        when singular)
    %
    %   Properties (after fit):
    %       TrainingX      - calibration rows in the distance space
    %       TrainingY      - calibration responses
    %       XMean, XScale, Whitening, AppliedRegularization - the distance
    %                        space, as in classification.KNN
    %
    %   Methods: predict; [IDX,D] = findNeighbors(FITTED,X); diagnostics;
    %   score(X,Y,SampleWeights=W) (R²). Methods take SpectralData or a
    %   matrix; fit and predict take Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Neighbours at equal distance are taken in calibration row order.
    %       Predictions never leave the range of the calibration responses.
    %       Reference: Cover & Hart (1967) IEEE Trans. Inf. Theory 13, 21-27.
    %       Guide: docs/MODELS.md (k-NN and discriminant analysis).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       template = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=5), ...
    %           patworks.regression.KNN(NumNeighbors=3, DistanceWeight="inverse")});
    %       model = fit(template, d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.classification.KNN, patworks.regression.LocallyWeightedPLS,
    %   patworks.regression.PLS

    properties (SetAccess = private)
        NumNeighbors = 5 % Number of neighbours
        Distance = "euclidean" % "euclidean", "cosine" or "mahalanobis"
        DistanceWeight = "equal" % "equal", "inverse" or "squaredinverse"
        Scale = false % Divide variables by their SD
        Regularization = 0 % Mahalanobis covariance shrinkage
        TrainingX = [] % Calibration rows in the distance space
        TrainingY = [] % Calibration responses
        XMean = [] % Centring of the distance space
        XScale = [] % Scaling of the distance space
        Whitening = [] % Cholesky factor of the shrunk covariance
        AppliedRegularization = 0 % Shrinkage used
    end

    methods
        function obj = KNN(options)
            arguments
                options.NumNeighbors (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 5
                options.Distance {mustBeTextScalar,mustBeMember(options.Distance,["euclidean","cosine","mahalanobis"])} = "euclidean"
                options.DistanceWeight {mustBeTextScalar,mustBeMember(options.DistanceWeight,["equal","inverse","squaredinverse"])} = "equal"
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.Regularization (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeLessThanOrEqual(options.Regularization,1)} = 0
            end
            obj.NumNeighbors = double(options.NumNeighbors);
            obj.Distance = string(options.Distance);
            obj.DistanceWeight = string(options.DistanceWeight);
            obj.Scale = options.Scale;
            obj.Regularization = double(options.Regularization);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Store the calibration set in the distance space
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            [geometry, obj.TrainingX] = patworks.internal.neighborSpace(X, obj.Scale, ...
                obj.Distance, obj.Regularization);
            obj.XMean = geometry.Mean;
            obj.XScale = geometry.Scale;
            obj.Whitening = geometry.Whitening;
            obj.AppliedRegularization = geometry.AppliedRegularization;
            obj.TrainingY = Y;
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Weighted mean response of the nearest neighbours
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [index, distance] = obj.findNeighbors(X);
            [m, k] = size(index);
            switch obj.DistanceWeight
                case "equal"
                    weights = ones(m, k);
                case "inverse"
                    weights = 1 ./ distance;
                otherwise
                    weights = 1 ./ distance.^2;
            end
            if obj.DistanceWeight ~= "equal"
                % A distance weight is infinite at zero distance: an exact
                % calibration match then decides alone. Equal weights keep
                % every neighbour.
                exact = distance == 0 | ~isfinite(weights);
                hasExact = any(exact, 2);
                weights(hasExact, :) = double(exact(hasExact, :));
            end
            weights = weights ./ sum(weights, 2);
            q = obj.NumResponses;
            Y = zeros(m, q);
            for r = 1:q
                values = reshape(obj.TrainingY(index, r), m, k);
                Y(:, r) = sum(weights .* values, 2);
            end
        end

        function [index, distance] = findNeighbors(obj, X)
            %findNeighbors - Indices and distances of the nearest calibration rows
            X = obj.predictorMatrix(X);
            Z = (X - obj.XMean) ./ obj.XScale;
            if ~isempty(obj.Whitening)
                Z = Z / obj.Whitening;
            end
            metric = "euclidean";
            if obj.Distance == "cosine"
                metric = "cosine";
            end
            [index, distance] = patworks.internal.neighborSearch(Z, obj.TrainingX, ...
                obj.NumNeighbors, metric);
        end
    end
end

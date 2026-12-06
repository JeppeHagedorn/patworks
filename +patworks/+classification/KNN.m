classdef KNN < patworks.classification.internal.NativeClassifierBase
    %KNN - Classify a sample by the classes of its nearest calibration samples
    %   OBJ = patworks.classification.KNN(NumNeighbors=K) creates an
    %   unfitted k-nearest-neighbour classifier; FITTED = fit(OBJ,X,LABELS)
    %   (or fit(OBJ,D) for SpectralData D with a class column) stores the
    %   calibration set, and predict(FITTED,XNEW) returns the class most
    %   common (or most heavily weighted) among the K nearest calibration
    %   samples. Use it as a simple, assumption-free baseline, for classes
    %   that form several separate clusters, or on PCA/PLS scores; use
    %   PLSDA or DiscriminantAnalysis for full spectra (distances over
    %   hundreds of noisy variables are dominated by noise) and SIMCA when
    %   a sample may belong to no class.
    %
    %   Options:
    %       NumNeighbors   - K (5); reduced to the calibration size if larger
    %       Distance       - "euclidean" (default), "cosine" (1 - cosine
    %                        similarity; insensitive to intensity) or
    %                        "mahalanobis" (calibration covariance, shrunk,
    %                        see Notes)
    %       DistanceWeight - vote weight of a neighbour at distance d:
    %                        "equal" (default), "inverse" (1/d) or
    %                        "squaredinverse" (1/d²)
    %       Scale          - divide every variable by its calibration SD
    %                        before distances (false)
    %       Regularization - Mahalanobis only: shrinkage gamma of the
    %                        covariance towards (trace/p)*I (0; raised
    %                        automatically when the covariance is singular)
    %
    %   Properties (after fit):
    %       Classes        - sorted class labels
    %       TrainingX      - calibration rows in the distance space
    %       TrainingCodes  - their class index into Classes
    %       XMean, XScale  - centring and scaling of the distance space
    %       Whitening      - Cholesky factor of the shrunk covariance
    %                        (Mahalanobis; [] otherwise)
    %       AppliedRegularization - shrinkage actually used
    %
    %   Methods: predict (labels); predictProba (weighted vote shares);
    %   [IDX,D] = findNeighbors(FITTED,X) (indices into the calibration rows
    %   and distances, nearest first); score(X,LABELS,SampleWeights=W)
    %   (accuracy). Methods take SpectralData or a matrix; fit and predict
    %   take Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Ties: neighbours at equal distance are taken in calibration row
    %       order; classes with equal votes are decided by the nearest
    %       neighbour among them, then by Classes order.
    %       A neighbour at distance 0 with inverse weights takes all the
    %       weight (shared equally with other zero-distance neighbours).
    %       With more variables than samples the Mahalanobis covariance is
    %       singular: it is shrunk, (1-g)*S + g*trace(S)/p*I (Friedman 1989),
    %       with g the smallest of Regularization, 1e-10, 1e-8, ..., 1 that
    %       makes it well conditioned (AppliedRegularization). Prefer PCA or
    %       PLS scores as input in that case (a Pipeline).
    %       Distances are computed in blocks; predict costs O(m*n*p).
    %       Reference: Cover & Hart (1967) IEEE Trans. Inf. Theory 13, 21-27.
    %       Guide: docs/MODELS.md (k-NN and discriminant analysis).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.KNN(NumNeighbors=5, Scale=true), d);
    %       fprintf("Accuracy %.3f\n", score(model, d));
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.regression.KNN, patworks.classification.DiscriminantAnalysis,
    %   patworks.classification.PLSDA, patworks.classification.RandomForest

    properties (SetAccess = private)
        NumNeighbors = 5 % Number of neighbours
        Distance = "euclidean" % "euclidean", "cosine" or "mahalanobis"
        DistanceWeight = "equal" % "equal", "inverse" or "squaredinverse"
        Scale = false % Divide variables by their SD
        Regularization = 0 % Mahalanobis covariance shrinkage
        TrainingX = [] % Calibration rows in the distance space
        TrainingCodes = [] % Calibration class indices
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

        function obj = fit(obj, X, y, options)
            %FIT - Store the calibration set in the distance space
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, codes] = obj.beginFit(X, y);
            [geometry, obj.TrainingX] = patworks.internal.neighborSpace(X, obj.Scale, ...
                obj.Distance, obj.Regularization);
            obj.XMean = geometry.Mean;
            obj.XScale = geometry.Scale;
            obj.Whitening = geometry.Whitening;
            obj.AppliedRegularization = geometry.AppliedRegularization;
            obj.TrainingCodes = codes;
            obj.IsFitted = true;
        end

        function labels = predict(obj, X, options)
            %PREDICT - Weighted majority vote of the nearest neighbours
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [index, distance] = obj.findNeighbors(X);
            [votes, firstRank] = obj.tally(index, distance);
            best = max(votes, [], 2);
            tied = votes >= best - 1e-12 * max(best, 1);
            firstRank(~tied) = Inf;
            [~, chosen] = min(firstRank, [], 2);
            labels = obj.Classes(chosen);
            labels = labels(:);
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

    methods (Access = protected)
        function probabilities = classProbabilities(obj, X)
            [index, distance] = obj.findNeighbors(X);
            votes = obj.tally(index, distance);
            probabilities = votes ./ sum(votes, 2);
        end
    end

    methods (Access = private)
        function [votes, firstRank] = tally(obj, index, distance)
            % Weighted votes per class and the rank of each class's nearest neighbour.
            [m, k] = size(index);
            classes = numel(obj.Classes);
            weights = neighborWeights(distance, obj.DistanceWeight);
            codes = reshape(obj.TrainingCodes(index), m, k);
            rows = repmat((1:m).', 1, k);
            votes = accumarray([rows(:), codes(:)], weights(:), [m, classes]);
            firstRank = inf(m, classes);
            for j = k:-1:1
                firstRank(sub2ind([m, classes], (1:m).', codes(:, j))) = j;
            end
        end
    end
end

function weights = neighborWeights(distance, kind)
    % Equal, 1/d or 1/d^2 weights; zero distances take all the weight.
    switch kind
        case "equal"
            weights = ones(size(distance));
            return
        case "inverse"
            weights = 1 ./ distance;
        otherwise
            weights = 1 ./ distance.^2;
    end
    exact = distance == 0 | ~isfinite(weights);
    hasExact = any(exact, 2);
    weights(hasExact, :) = double(exact(hasExact, :));
end

classdef PLSDA < patworks.regression.PLS
    %PLSDA - Classify spectra by nearest centroid in IKPLS score space
    %   OBJ = PLSDA(NumComponents=A,Scale=FLAG,Algorithm=K,Copy=TF,DType=DT)
    %   encodes sorted class labels as indicator responses, fits PLS
    %   regression, and learns each class centroid in predictor-score space.
    %
    %   See also patworks.regression.PLS, patworks.Pipeline

    properties (SetAccess = private)
        Classes = []   % Sorted distinct class labels in their original type
        Centroids = [] % Class score means, classes by components
    end

    methods
        function obj = PLSDA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = true
                options.Algorithm (1,1) {mustBeNumeric,mustBeReal,mustBeMember(options.Algorithm,[1 2])} = 1
                options.Copy (1,1) {mustBeA(options.Copy,'logical')} = true
                options.DType {mustBeTextScalar,mustBeMember(options.DType,["double","single"])} = "double"
            end
            obj@patworks.regression.PLS( ...
                NumComponents=options.NumComponents, Scale=options.Scale, ...
                Algorithm=options.Algorithm, Copy=options.Copy, DType=options.DType);
        end

        function T = transform(obj, X, y, options)
            %TRANSFORM - Return predictor scores and ignore optional labels
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            T = transform@patworks.regression.PLS(obj, X, Metadata=options.Metadata);
        end

        function [T, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Fit class labels and return predictor scores
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                y
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            T = obj.transform(X, Metadata=options.Metadata);
        end

        function labels = predict(obj, X, options)
            %PREDICT - Assign the nearest class centroid in score space
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [~, indices] = min(scoreDistances(obj.transform(X), obj.Centroids), [], 2);
            labels = obj.Classes(indices);
        end

        function probabilities = predictProba(obj, X, options)
            %predictProba - Return softmax pseudo-probabilities from distances
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            probabilities = distancesToProba(scoreDistances(obj.transform(X), obj.Centroids));
        end

        function [labels, probabilities, decisions] = predictClassPath(obj, X, options)
            %predictClassPath - Classify at every leading component count
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            scores = obj.transform(X, Metadata=options.Metadata);
            n = size(scores, 1);
            counts = obj.NumComponents;
            classes = numel(obj.Classes);
            decisionColumns = classes - (classes == 2);

            indices = zeros(n, counts);
            probabilities = zeros(n, classes * (nargout > 1), counts, 'like', scores);
            decisions = zeros(n, decisionColumns * (nargout > 2), counts, 'like', scores);
            for count = 1:counts
                distances = scoreDistances(scores(:, 1:count), obj.Centroids(:, 1:count));
                [~, indices(:, count)] = min(distances, [], 2);
                if nargout > 1
                    probabilities(:, :, count) = distancesToProba(distances);
                end
                if nargout > 2
                    decisions(:, :, count) = distancesToDecision(distances, classes);
                end
            end
            labels = reshape(obj.Classes(indices(:)), n, counts);
        end

        function scores = decisionFunction(obj, X, options)
            %decisionFunction - Return confidence scores from class distances
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            distances = scoreDistances(obj.transform(X), obj.Centroids);
            scores = distancesToDecision(distances, numel(obj.Classes));
        end

        function accuracy = score(obj, X, y, options)
            %SCORE - Calculate classification accuracy
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                y
                options.SampleWeights = []
            end
            predicted = obj.predict(X);
            y = validateLabels(y, numel(predicted));
            weights = patworks.regression.internal.sampleWeights(options.SampleWeights, numel(predicted));
            if isnumeric(predicted) || islogical(predicted)
                correct = predicted == y;
            else
                correct = string(predicted) == string(y);
            end
            accuracy = sum(weights .* correct) / sum(weights);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of the latent class components
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.regression.PLS(obj, inputFeatures);
            names = "plsda" + string(0:obj.NumComponents-1);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            n = size(X, 1);
            y = validateLabels(y, n);
            if iscategorical(y)
                [names, ~, group] = unique(string(y));
                classes = categorical(names, categories(y), 'Ordinal', isordinal(y));
            else
                [classes, ~, group] = unique(y);
            end
            count = numel(classes);
            indicator = zeros(n, count);
            if count > 1
                indicator(sub2ind([n, count], (1:n).', group)) = 1;
            end
            obj = fitWithContextCore@patworks.regression.PLS(obj, X, indicator, metadata);
            obj.Classes = classes(:);
            obj.Centroids = zeros(count, obj.NumComponents, 'like', obj.XScores);
            for classIndex = 1:count
                obj.Centroids(classIndex, :) = mean(obj.XScores(group == classIndex, :), 1);
            end
        end
    end
end

function distances = scoreDistances(scores, centroids)
    squared = sum(scores.^2, 2) + sum(centroids.^2, 2).' - 2 * (scores * centroids.');
    distances = sqrt(max(squared, 0));
end

function probabilities = distancesToProba(distances)
    negDist = -distances;
    values = exp(negDist - max(negDist, [], 2));
    probabilities = values ./ sum(values, 2);
end

function scores = distancesToDecision(distances, numClasses)
    if numClasses == 2
        scores = distances(:, 1) - distances(:, 2);
    else
        scores = -distances;
    end
end

function labels = validateLabels(labels, count)
    accepted = isnumeric(labels) || islogical(labels) || ...
        isstring(labels) || iscellstr(labels) || iscategorical(labels);
    if ~accepted || ~isvector(labels) || numel(labels) ~= count || isempty(labels)
        error('patworks:classification:InvalidLabels', 'Supply one discrete class label per sample.');
    end
    if isnumeric(labels)
        if ~isreal(labels) || any(~isfinite(labels)) || any(fix(labels) ~= labels)
            error('patworks:classification:InvalidLabels', 'Numeric class labels must be finite integers.');
        end
    elseif (isstring(labels) && any(ismissing(labels))) || ...
            (iscategorical(labels) && any(isundefined(labels)))
        error('patworks:classification:InvalidLabels', 'Class labels cannot be missing.');
    end
    labels = labels(:);
end

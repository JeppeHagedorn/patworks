classdef MultiwayPCA
    %MultiwayPCA - Apply native PCA through an explicit tensor unfolding
    %   OBJ = MultiwayPCA(NumComponents=K, SampleMode=3) unfolds N-way
    %   arrays with samples along SampleMode and fits mean-centered PCA.
    %   transform returns per-sample scores; inverseTransform folds
    %   reconstructed features back into the original tensor mode order.
    %
    %   See also patworks.decomposition.PCA, PARAFAC, Tucker

    properties (SetAccess = private)
        NumComponents = 2
        SampleMode = 3
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        NumModes = 0
        FeatureShape = []
        ModeOrder = []
        Mean = []
        Loadings = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        MatrixModel = []
    end

    methods
        function obj = MultiwayPCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 3
            end
            obj.NumComponents = double(options.NumComponents);
            obj.SampleMode = double(options.SampleMode);
        end

        function obj = fit(obj, X)
            %FIT - Calibrate PCA on the stated sample-mode unfolding
            validateTensor(X);
            obj.IsFitted = false;
            obj.NumModes = max(ndims(X), obj.SampleMode);
            obj.ModeOrder = [obj.SampleMode, setdiff(1:obj.NumModes, obj.SampleMode, 'stable')];
            shape = arrayfun(@(dimension) size(X, dimension), 1:obj.NumModes);
            obj.FeatureShape = shape(obj.ModeOrder(2:end));
            obj.NumSamples = size(X, obj.SampleMode);
            if obj.NumSamples < 2
                error('patworks:projection:TooFewSamples', ...
                    'At least two tensor samples are needed.');
            end
            matrix = reshape(permute(double(X), obj.ModeOrder), obj.NumSamples, []);
            obj.NumFeaturesIn = size(matrix, 2);
            if obj.NumComponents > min(size(matrix, 1) - 1, size(matrix, 2))
                error('patworks:projection:TooManyComponents', ...
                    'Requested components exceed centered tensor sample/feature dimensions.');
            end
            obj.MatrixModel = fit(patworks.decomposition.PCA(NumComponents=obj.NumComponents), matrix);
            obj.Mean = obj.MatrixModel.Mean;
            obj.Loadings = obj.MatrixModel.XLoadings;
            obj.ExplainedVariance = obj.MatrixModel.ExplainedVariance;
            obj.ExplainedVarianceRatio = obj.MatrixModel.ExplainedVarianceRatio;
            obj.NumFeaturesOut = obj.NumComponents;
            obj.IsFitted = true;
        end

        function scores = transform(obj, X)
            %TRANSFORM - Project new tensor samples through fitted factors
            matrix = obj.unfold(X);
            scores = obj.MatrixModel.transform(matrix);
        end

        function tensor = inverseTransform(obj, scores)
            %inverseTransform - Restore reconstructed features to mode order
            obj.requireFitted();
            matrix = obj.MatrixModel.inverseTransform(scores);
            arranged = reshape(matrix, [size(matrix, 1), obj.FeatureShape]);
            tensor = ipermute(arranged, obj.ModeOrder);
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Return per-sample scores and reconstructed tensor
            matrix = obj.unfold(X);
            scores = obj.MatrixModel.transform(matrix);
            residual = matrix - obj.MatrixModel.inverseTransform(scores);
            data = struct( ...
                'Scores', scores, ...
                'QResiduals', sum(residual.^2, 2), ...
                'HotellingT2', sum(scores.^2 ./ obj.ExplainedVariance(:).', 2), ...
                'Reconstruction', obj.inverseTransform(scores), ...
                'SampleMode', obj.SampleMode, ...
                'FeatureShape', obj.FeatureShape);
        end
    end

    methods (Access = private)
        function matrix = unfold(obj, X)
            obj.requireFitted();
            validateTensor(X);
            shape = arrayfun(@(dimension) size(X, dimension), obj.ModeOrder(2:end));
            if ~isequal(shape, obj.FeatureShape) || ndims(X) > obj.NumModes
                error('patworks:projection:TensorShapeMismatch', ...
                    'Every non-sample tensor dimension must match calibration.');
            end
            matrix = reshape(permute(double(X), obj.ModeOrder), size(X, obj.SampleMode), []);
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit the tensor model first.');
            end
        end
    end
end

function validateTensor(X)
    if ~isnumeric(X) || ~isreal(X) || isempty(X) || issparse(X) || any(~isfinite(X), 'all')
        error('patworks:projection:InvalidTensor', ...
            'Supply a finite dense real numeric array.');
    end
end

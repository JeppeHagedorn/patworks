classdef MultiwayPCA
    %MultiwayPCA - PCA of three-way data after unfolding each sample into one row
    %   OBJ = patworks.multiway.MultiwayPCA(NumComponents=A,SampleMode=M)
    %   creates an unfitted model; FITTED = fit(OBJ,X) unfolds the array X so
    %   that each sample (a batch, a landscape) becomes one long row, and fits
    %   a centred PCA. transform(FITTED,XNEW) returns scores of new samples.
    %   Use it for batch process monitoring (batch x variable x time) and as
    %   a flexible baseline for EEM data; use PARAFAC or Tucker when the
    %   three-way structure should be kept (fewer parameters, interpretable
    %   profiles).
    %
    %   Options:
    %       NumComponents - number of components (2)
    %       SampleMode    - which dimension of X holds the samples (1)
    %
    %   Properties (after fit):
    %       Loadings               - (unfolded variables)-by-A loadings
    %       ExplainedVarianceRatio - share of variance per component
    %       ExplainedVariance, Mean, FeatureShape (size of one sample),
    %       ModeOrder, MatrixModel (the underlying PCA)
    %
    %   Methods: transform (scores), inverseTransform (array from scores),
    %   diagnostics(X) (Scores, QResiduals, HotellingT2, Reconstruction).
    %
    %   Notes:
    %       Centred, not scaled; every non-sample mode must keep its size.
    %       SampleMode defaults to 1 (samples first, as in dorrit).
    %       Guide: docs/MODELS.md (multiway).
    %       XLoadings is the same as Loadings (the name of the other two-way models).
    %
    %   References:
    %       Wold, S., Geladi, P., Esbensen, K. and Ohman, J. (1987). Multi-way
    %         principal components- and PLS-analysis. J. Chemometrics 1, 41-56.
    %       Nomikos, P. and MacGregor, J.F. (1994). Monitoring batch processes
    %         using multiway principal component analysis. AIChE J. 40, 1361-1375.
    %       Nomikos and MacGregor also scale each unfolded column to unit
    %       variance; here the columns are only centred.
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       model = fit(patworks.multiway.MultiwayPCA(NumComponents=3, SampleMode=s.SampleMode), s.Tensor);
    %       disp(model.ExplainedVarianceRatio)
    %
    %   See also patworks.multiway.PARAFAC, patworks.multiway.Tucker,
    %   patworks.decomposition.PCA

    properties (SetAccess = private)
        NumComponents = 2
        SampleMode = 1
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
                options.SampleMode (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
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
                error('patworks:multiway:TooFewSamples', ...
                    'At least two tensor samples are needed.');
            end
            matrix = reshape(permute(double(X), obj.ModeOrder), obj.NumSamples, []);
            obj.NumFeaturesIn = size(matrix, 2);
            if obj.NumComponents > min(size(matrix, 1) - 1, size(matrix, 2))
                error('patworks:multiway:TooManyComponents', ...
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
                error('patworks:multiway:TensorShapeMismatch', ...
                    'Every non-sample tensor dimension must match calibration.');
            end
            matrix = reshape(permute(double(X), obj.ModeOrder), size(X, obj.SampleMode), []);
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the tensor model first.');
            end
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

function validateTensor(X)
    if ~isnumeric(X) || ~isreal(X) || isempty(X) || issparse(X) || any(~isfinite(X), 'all')
        error('patworks:multiway:InvalidTensor', ...
            'Supply a finite dense real numeric array.');
    end
end

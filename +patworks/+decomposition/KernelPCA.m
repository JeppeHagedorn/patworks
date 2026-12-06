classdef KernelPCA < patworks.Transformer
    %KernelPCA - Nonlinear principal components from a kernel matrix
    %   OBJ = patworks.decomposition.KernelPCA(NumComponents=A, Kernel="rbf")
    %   creates an unfitted model; FITTED = fit(OBJ,X) (or fit(OBJ,D) for
    %   SpectralData D) finds the A leading principal components of the
    %   calibration spectra in a kernel feature space (Scholkopf, Smola &
    %   Muller 1998), and transform(FITTED,XNEW) returns the scores of new
    %   samples. Use it to map curved or clustered structure that linear
    %   PCA spreads over many components, or as nonlinear features before a
    %   classifier; with Kernel="linear" it gives the PCA scores. Use PCA
    %   for loadings you can read as spectra and for T²/Q limits, and
    %   UMAP/TSNE for pictures only (they cannot map new samples exactly).
    %
    %   Options:
    %       NumComponents - number of components (2)
    %       Kernel        - "rbf" (default; exp(-|x-z|²/(2s²))),
    %                       "polynomial" ((x'z/s² + Offset)^Degree) or
    %                       "linear" (x'z)
    %       KernelScale   - width s: "auto" (default; rbf: median pairwise
    %                       distance/sqrt(2), polynomial: RMS row norm, of
    %                       the centred calibration spectra) or a positive
    %                       number
    %       Degree        - polynomial degree (2)
    %       Offset        - polynomial offset (1)
    %       Scale         - false (default) centres the spectra only; true
    %                       also divides each variable by its SD
    %
    %   Properties (after fit):
    %       XScores           - n-by-A calibration scores
    %       Eigenvalues       - 1-by-A eigenvalues of the centred kernel
    %       ExplainedVarianceRatio - 1-by-A share of the kernel's total
    %                           (feature-space) variance
    %       DualCoefficients  - n-by-A alpha, scores of new samples = Kc*alpha
    %       TrainingX, XMean, XScale - stored (centred, scaled) calibration data
    %       KernelColumnMean, KernelMean - training kernel means used to
    %                           centre the kernel of new samples
    %       FittedKernelScale - width s used (1 for linear)
    %
    %   Methods: transform, fitTransform; take SpectralData (scores come
    %   back as a matrix named kpca0, kpca1, ...) or a matrix, and
    %   Metadata=M from a pipeline.
    %
    %   Notes:
    %       The kernel is evaluated on the centred (Scale=true: autoscaled)
    %       spectra and centred in feature space; new samples are centred
    %       with the calibration kernel means. The eigenvectors v of the
    %       centred kernel are scaled to alpha = v/sqrt(lambda), so the
    %       calibration scores are v*sqrt(lambda); the sign of each
    %       component makes its largest calibration score positive.
    %       There is no exact way back to spectra (pre-image), so no
    %       inverseTransform, and no Q residuals.
    %       Fit stores the calibration spectra and costs O(n^2*p + n^3).
    %       Guide: docs/MODELS.md (local and kernel models).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       [scores, model] = fitTransform(patworks.decomposition.KernelPCA(NumComponents=2, Scale=true), d);
    %       groups = findgroups(d.classLabels());
    %       scatter(scores(:, 1), scores(:, 2), 24, groups, "filled");
    %       fprintf("Share of kernel variance: %.2f %.2f\n", model.ExplainedVarianceRatio);
    %
    %   See also patworks.decomposition.PCA, patworks.regression.KernelPLS,
    %   patworks.decomposition.UMAP, patworks.decomposition.TSNE

    properties (SetAccess = private)
        NumComponents = 2 % Requested number of components
        Kernel = "rbf" % "rbf", "polynomial" or "linear"
        KernelScale = "auto" % Kernel width s or "auto"
        Degree = 2 % Polynomial degree
        Offset = 1 % Polynomial offset
        Scale = false % Autoscale the spectra before the kernel
        FittedKernelScale = [] % Kernel width used
        TrainingX = [] % Centred (and scaled) calibration spectra
        XMean = [] % Calibration means
        XScale = [] % Calibration SDs or ones
        KernelColumnMean = [] % Column means of the training kernel
        KernelMean = [] % Mean of all training kernel entries
        Eigenvalues = [] % Leading eigenvalues of the centred kernel
        ExplainedVarianceRatio = [] % Share of the total kernel variance
        DualCoefficients = [] % Eigenvectors divided by sqrt(eigenvalues)
        XScores = [] % Calibration scores
        NumSamples = 0 % Calibration rows
    end

    methods
        function obj = KernelPCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Kernel {mustBeTextScalar,mustBeMember(options.Kernel,["rbf","polynomial","linear"])} = "rbf"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Offset (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 1
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
            end
            obj.NumComponents = double(options.NumComponents);
            obj.Kernel = string(options.Kernel);
            if isnumeric(options.KernelScale)
                obj.KernelScale = double(options.KernelScale);
            else
                obj.KernelScale = "auto";
            end
            obj.Degree = double(options.Degree);
            obj.Offset = double(options.Offset);
            obj.Scale = options.Scale;
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of the kernel components
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("kpca", obj.NumComponents);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace the spectral axis with component names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            n = size(X, 1);
            if n < 2
                error('patworks:decomposition:TooFewSamples', ...
                    'KernelPCA requires at least two calibration samples.');
            end
            obj.XMean = mean(X, 1);
            obj.XScale = ones(1, size(X, 2));
            if obj.Scale
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end
            Z = (X - obj.XMean) ./ obj.XScale;
            obj.TrainingX = Z;
            if isnumeric(obj.KernelScale)
                obj.FittedKernelScale = obj.KernelScale;
            else
                obj.FittedKernelScale = patworks.internal.kernelScale(Z, obj.Kernel);
            end
            [K, obj.KernelColumnMean, obj.KernelMean] = ...
                patworks.internal.centerKernel(patworks.internal.kernelMatrix(Z, Z, obj.kernelSpec()));
            [vectors, values] = eig(K, 'vector');
            [values, order] = sort(real(values), 'descend');
            vectors = real(vectors(:, order));
            tolerance = max(n * eps(max(abs(values))), realmin);
            positive = values > tolerance;
            count = obj.NumComponents;
            if count > nnz(positive)
                error('patworks:decomposition:TooManyComponents', ...
                    'The centred kernel has %d positive eigenvalues; NumComponents is %d.', ...
                    nnz(positive), count);
            end
            values = values(:).';
            vectors = vectors(:, 1:count);
            scores = vectors .* sqrt(values(1:count));
            [~, position] = max(abs(scores), [], 1);
            signs = sign(scores(sub2ind(size(scores), position, 1:count)));
            signs(signs == 0) = 1;
            obj.NumSamples = n;
            obj.NumFeaturesOut = count;
            obj.Eigenvalues = values(1:count);
            obj.ExplainedVarianceRatio = values(1:count) / sum(values(positive));
            obj.XScores = scores .* signs;
            obj.DualCoefficients = (vectors .* signs) ./ sqrt(values(1:count));
        end

        function scores = transformCore(obj, X)
            Z = (X - obj.XMean) ./ obj.XScale;
            K = patworks.internal.centerKernel( ...
                patworks.internal.kernelMatrix(Z, obj.TrainingX, obj.kernelSpec()), ...
                obj.KernelColumnMean, obj.KernelMean);
            scores = K * obj.DualCoefficients;
        end
    end

    methods (Access = private)
        function spec = kernelSpec(obj)
            spec = struct('Kind', obj.Kernel, 'Scale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Offset', obj.Offset);
        end
    end
end

function mustBeKernelScale(value)
    %mustBeKernelScale - Accept "auto" or one positive finite number
    isAuto = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "auto");
    isWidth = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value > 0;
    if ~(isAuto || isWidth)
        error('patworks:decomposition:KernelScale', ...
            'KernelScale must be "auto" or a positive finite number.');
    end
end

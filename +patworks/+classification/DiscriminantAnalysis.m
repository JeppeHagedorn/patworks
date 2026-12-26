classdef DiscriminantAnalysis < patworks.classification.internal.NativeClassifierBase
    %DiscriminantAnalysis - Gaussian class models: LDA, QDA and regularised DA
    %   OBJ = patworks.classification.DiscriminantAnalysis(Type="linear")
    %   creates an unfitted discriminant analysis; FITTED = fit(OBJ,X,LABELS)
    %   (or fit(OBJ,D) for SpectralData D with a class column) models every
    %   class as a normal distribution (class mean, shared covariance for
    %   Type="linear" = LDA, own covariance for "quadratic" = QDA), and
    %   predict(FITTED,XNEW) returns the class with the largest posterior
    %   probability. Use it on a few variables or on PCA/PLS scores (a
    %   Pipeline): LDA for roughly equal class spreads, QDA when the classes
    %   differ in spread or orientation and are well sampled, Pooling and
    %   Regularization (Friedman's RDA) in between. For full spectra use
    %   PLSDA, or put PCA in front.
    %
    %   Options:
    %       Type           - "linear" (default, LDA) or "quadratic" (QDA)
    %       Pooling        - quadratic only: lambda in [0,1] blending each
    %                        class covariance with the pooled one,
    %                        (1-lambda)*S_k + lambda*S (0; 1 is LDA)
    %       Regularization - gamma in [0,1] shrinking every covariance
    %                        towards (trace/p)*I, (1-gamma)*S + gamma*
    %                        trace(S)/p*I (0); raised automatically when a
    %                        covariance is singular (see Notes)
    %       Priors         - "empirical" (default; class shares of the
    %                        calibration set), "uniform", or one positive
    %                        number per sorted class (normalised to sum 1)
    %
    %   Properties (after fit):
    %       Classes        - sorted class labels
    %       Means          - K-by-p class means
    %       Priors         - 1-by-K prior probabilities used
    %       CovarianceFactors - 1-by-K cell of upper Cholesky factors R
    %                        (R'R the regularised covariance; one shared
    %                        factor repeated for "linear")
    %       LogDeterminants - 1-by-K log det of those covariances
    %       AppliedRegularization - 1-by-K gamma actually used
    %       Coefficients, Constants - linear only: p-by-K and 1-by-K with
    %                        class score X*Coefficients + Constants (the
    %                        log posterior up to a common term)
    %
    %   Methods: predict (labels); predictProba (posterior probabilities);
    %   decisionFunction (log posterior up to a common constant, n-by-K);
    %   diagnostics (Posteriors, SquaredMahalanobis to every class mean,
    %   Labels); score(X,LABELS,SampleWeights=W) (accuracy). Methods take
    %   SpectralData or a matrix; fit and predict take Metadata=M from a
    %   pipeline and ignore it.
    %
    %   Notes:
    %       Discriminant score of class k: log(prior_k) - log(det(S_k))/2 -
    %       (x-m_k)'inv(S_k)(x-m_k)/2; posteriors are its softmax.
    %       Covariances: class covariances with n_k-1 divisor, pooled with
    %       n-K divisor (unbiased). Regularised DA follows Friedman (1989)
    %       J. Am. Stat. Assoc. 84, 165-175 (his lambda is Pooling and his
    %       gamma Regularization).
    %       Singular covariances (more variables than samples, constant or
    %       collinear variables, a class with one sample): gamma is raised
    %       to the smallest of 1e-10, 1e-8, ..., 1 that makes the Cholesky
    %       factor well conditioned; AppliedRegularization reports it. With
    %       spectra (p > n) use PCA or PLS scores as inputs instead.
    %       Two-class LDA is Fisher's discriminant: Coefficients(:,1) -
    %       Coefficients(:,2) = inv(S)*(m_1 - m_2) (Fisher 1936).
    %       Ties of the largest posterior go to the first class.
    %       Guide: docs/MODELS.md (k-NN and discriminant analysis).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.DiscriminantAnalysis(Type="quadratic"), d);
    %       P = predictProba(model, d);
    %       fprintf("Accuracy %.3f\n", score(model, d));
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.PLSDA, patworks.classification.KNN,
    %   patworks.classification.SIMCA, patworks.decomposition.PCA

    properties (SetAccess = private)
        Type = "linear" % "linear" (LDA) or "quadratic" (QDA)
        Pooling = 0 % lambda: blend class covariances with the pooled one
        Regularization = 0 % gamma: shrinkage towards (trace/p)*I
        PriorOption = "empirical" % Priors as requested
        Priors = [] % Prior probabilities used
        Means = [] % Class means, classes by variables
        CovarianceFactors = {} % Upper Cholesky factors of the covariances
        LogDeterminants = [] % log det of the covariances
        AppliedRegularization = [] % gamma used per class
        Coefficients = [] % Linear discriminant coefficients, variables by classes
        Constants = [] % Linear discriminant constants
    end

    methods
        function obj = DiscriminantAnalysis(options)
            arguments
                options.Type {mustBeTextScalar,mustBeMember(options.Type,["linear","quadratic"])} = "linear"
                options.Pooling (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeLessThanOrEqual(options.Pooling,1)} = 0
                options.Regularization (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeLessThanOrEqual(options.Regularization,1)} = 0
                options.Priors = "empirical"
            end
            priors = options.Priors;
            isText = (ischar(priors) || isstring(priors)) && isscalar(string(priors)) && ...
                any(string(priors) == ["empirical", "uniform"]);
            isVector = isnumeric(priors) && isreal(priors) && isvector(priors) && ...
                all(isfinite(priors) & priors > 0);
            if ~(isText || isVector)
                error('patworks:classification:Priors', ...
                    'Priors must be "empirical", "uniform" or positive values, one per class.');
            end
            obj.Type = string(options.Type);
            obj.Pooling = double(options.Pooling);
            obj.Regularization = double(options.Regularization);
            if isText
                obj.PriorOption = string(priors);
            else
                obj.PriorOption = double(priors(:).');
            end
        end

        function obj = fit(obj, X, y, options)
            %FIT - Estimate class means, covariances and priors
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, codes] = obj.beginFit(X, y);
            [n, p] = size(X);
            K = numel(obj.Classes);
            if K < 2
                error('patworks:classification:Classes', ...
                    'DiscriminantAnalysis needs at least two observed classes.');
            end
            counts = accumarray(codes, 1, [K, 1]).';
            if isnumeric(obj.PriorOption)
                if numel(obj.PriorOption) ~= K
                    error('patworks:classification:Priors', ...
                        'Supply one prior per observed class (%d).', K);
                end
                priors = obj.PriorOption / sum(obj.PriorOption);
            elseif obj.PriorOption == "uniform"
                priors = ones(1, K) / K;
            else
                priors = counts / n;
            end
            means = zeros(K, p);
            scatterSum = zeros(p, p);
            classCov = cell(1, K);
            for k = 1:K
                rows = X(codes == k, :);
                means(k, :) = mean(rows, 1);
                centred = rows - means(k, :);
                crossProducts = centred.' * centred;
                scatterSum = scatterSum + crossProducts;
                classCov{k} = crossProducts / max(counts(k) - 1, 1);
            end
            pooled = scatterSum / max(n - K, 1);
            pooledScale = trace(pooled) / p;
            factors = cell(1, K);
            logDet = zeros(1, K);
            applied = zeros(1, K);
            if obj.Type == "linear"
                [R, g, ld] = patworks.internal.shrinkCovariance(pooled, obj.Regularization);
                factors(:) = {R};
                logDet(:) = ld;
                applied(:) = g;
                % Linear scores: x*inv(S)*m_k' - m_k*inv(S)*m_k'/2 + log(prior_k)
                whitenedMeans = means / R;           % m_k * inv(R)
                coefficients = (whitenedMeans / R.').';   % inv(S)*m_k', p-by-K
                obj.Coefficients = coefficients;
                obj.Constants = -0.5 * sum(whitenedMeans.^2, 2).' + log(priors);
            else
                for k = 1:K
                    blended = (1 - obj.Pooling) * classCov{k} + obj.Pooling * pooled;
                    [factors{k}, applied(k), logDet(k)] = ...
                        patworks.internal.shrinkCovariance(blended, obj.Regularization, pooledScale);
                end
                obj.Coefficients = [];
                obj.Constants = [];
            end
            obj.Priors = priors;
            obj.Means = means;
            obj.CovarianceFactors = factors;
            obj.LogDeterminants = logDet;
            obj.AppliedRegularization = applied;
            obj.IsFitted = true;
        end

        function scores = decisionFunction(obj, X, options)
            %decisionFunction - Log posterior up to a common constant
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            scores = obj.discriminants(obj.predictorMatrix(X));
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Posteriors, labels and squared Mahalanobis distances
            %   Labels Y are accepted (as from a Pipeline) and ignored.
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = obj.predictorMatrix(X);
            [scores, distances] = obj.discriminants(X);
            posteriors = softmaxRows(scores);
            [~, index] = max(posteriors, [], 2);
            data = struct('Posteriors', posteriors, 'Labels', {obj.Classes(index)}, ...
                'SquaredMahalanobis', distances, 'Scores', scores, 'Classes', {obj.Classes});
        end
    end

    methods (Access = protected)
        function probabilities = classProbabilities(obj, X)
            probabilities = softmaxRows(obj.discriminants(X));
        end
    end

    methods (Access = private)
        function [scores, distances] = discriminants(obj, X)
            m = size(X, 1);
            K = numel(obj.Classes);
            distances = zeros(m, K);
            for k = 1:K
                whitened = (X - obj.Means(k, :)) / obj.CovarianceFactors{k};
                distances(:, k) = sum(whitened.^2, 2);
            end
            scores = log(obj.Priors) - 0.5 * obj.LogDeterminants - 0.5 * distances;
        end
    end
end

function probabilities = softmaxRows(scores)
    shifted = exp(scores - max(scores, [], 2));
    probabilities = shifted ./ sum(shifted, 2);
end

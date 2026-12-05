classdef HotellingT2 < patworks.outliers.internal.ModelResiduals
    %HotellingT2 - Compare score magnitudes with fitted latent variances
    %   OBJ = HotellingT2(MODEL, Confidence=0.95) calibrates an F-based
    %   Hotelling T2 threshold around a fitted PCA, RotatedPCA, SparsePCA,
    %   PLS, or RotatedPredictor model, using ScoreWhitening when correlated
    %   latent coordinates are present.
    %
    %   See also DModX, QResiduals

    methods
        function obj = HotellingT2(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence, 0), ...
                    mustBeLessThan(options.Confidence, 1)} = 0.95
            end
            obj@patworks.outliers.internal.ModelResiduals(model, options.Confidence);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, ~, ~)
            dofResidual = obj.NumSamples - obj.NumComponents;
            quantile = patworks.outliers.internal.fQuantile( ...
                obj.Confidence, obj.NumComponents, dofResidual);
            obj.CriticalValue = quantile * obj.NumComponents * ...
                (obj.NumSamples - 1) / dofResidual;
        end

        function values = computeResidualsCore(obj, X, ~)
            estimator = obj.Estimator;
            if ismethod(estimator, 'transformLatent')
                scores = estimator.transformLatent(X);
            else
                scores = estimator.transform(X);
            end
            if isprop(estimator, 'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
                whitened = (scores - estimator.ScoreMean) * estimator.ScoreWhitening;
                values = sum(whitened.^2, 2);
                return
            end
            if patworks.outliers.internal.modelKind(estimator) == "pca"
                variances = estimator.ExplainedVariance(:).';
            else
                variances = var(estimator.XScores, 1, 1);
            end
            values = sum(scores.^2 ./ variances, 2);
        end
    end
end

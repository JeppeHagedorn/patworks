classdef OPLSFilter < patworks.Transformer
    %OPLSFilter - Remove target-orthogonal variation with OPLS
    %   OBJ = OPLSFilter(NumComponents=K) removes K sequential target-
    %   orthogonal components via SVD and deflation on centered (X, Y).
    %   Prediction uses only X and restores MeanX.
    %
    %   See also DirectOrthogonalization, OSC

    properties (SetAccess = private)
        NumComponents = 1
        MeanX = []
        MeanY = []
        XWeights = []
        XLoadings = []
        XScores = []
        XWeightsOrth = []
        XLoadingsOrth = []
        XScoresOrth = []
        RetainedVarianceRatio = []
        RemovedVarianceRatio = []
    end

    methods
        function obj = OPLSFilter(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 1
            end
            obj.NumComponents = double(options.NumComponents);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            Y = patworks.decomposition.internal.response(X, Y);
            [nSamples, nFeatures] = size(X);
            if obj.NumComponents > min(nSamples - 1, nFeatures)
                error('patworks:projection:TooManyComponents', ...
                    'NumComponents cannot exceed min(number of samples minus one, variables).');
            end
            obj.MeanX = mean(X, 1);
            obj.MeanY = mean(Y, 1);
            Xk = X - obj.MeanX;
            Yc = Y - obj.MeanY;
            total = sum(Xk.^2, 'all');
            if total == 0
                error('patworks:projection:ZeroVariance', ...
                    'X has zero variance after mean centering.');
            end
            obj.XWeights = zeros(nFeatures, obj.NumComponents);
            obj.XLoadings = zeros(nFeatures, obj.NumComponents);
            obj.XScores = zeros(nSamples, obj.NumComponents);
            obj.XWeightsOrth = zeros(nFeatures, obj.NumComponents);
            obj.XLoadingsOrth = zeros(nFeatures, obj.NumComponents);
            obj.XScoresOrth = zeros(nSamples, obj.NumComponents);
            for component = 1:obj.NumComponents
                [left, ~, ~] = patworks.decomposition.internal.svdParts(Xk.'*Yc);
                weight = left(:, 1);
                weight = weight / norm(weight);
                scores = Xk*weight / (weight.'*weight);
                loading = (scores.'*Xk).' / (scores.'*scores);
                orthogonalWeight = loading - ...
                    (weight.'*loading / (weight.'*weight))*weight;
                orthogonalWeight = orthogonalWeight / norm(orthogonalWeight);
                orthogonalScores = Xk*orthogonalWeight / ...
                    (orthogonalWeight.'*orthogonalWeight);
                orthogonalLoading = (orthogonalScores.'*Xk).' / ...
                    (orthogonalScores.'*orthogonalScores);
                Xk = Xk - orthogonalScores*orthogonalLoading.';
                obj.XWeights(:, component) = weight;
                obj.XLoadings(:, component) = loading;
                obj.XScores(:, component) = scores;
                obj.XWeightsOrth(:, component) = orthogonalWeight;
                obj.XLoadingsOrth(:, component) = orthogonalLoading;
                obj.XScoresOrth(:, component) = orthogonalScores;
            end
            obj.RetainedVarianceRatio = sum(Xk.^2, 'all') / total;
            obj.RemovedVarianceRatio = 1 - obj.RetainedVarianceRatio;
        end

        function Y = transformCore(obj, X)
            Xc = X - obj.MeanX;
            for component = 1:obj.NumComponents
                scores = Xc*obj.XWeightsOrth(:, component);
                Xc = Xc - scores*obj.XLoadingsOrth(:, component).';
            end
            Y = Xc + obj.MeanX;
        end
    end
end

classdef OPLSFilter < patworks.Transformer
    %OPLSFilter - Remove variation orthogonal to the response with OPLS
    %   OBJ = patworks.preprocessing.OPLSFilter(NumComponents=K) finds K
    %   components of the centered spectra that are orthogonal to the
    %   response, one at a time (orthogonal projections to latent structures,
    %   Trygg and Wold 2002), and removes them from every spectrum. Fit needs
    %   responses; transform needs only spectra. Use it before PLS to make
    %   the model need fewer latent variables and to inspect what was removed;
    %   DirectOrthogonalization and OSC are alternatives.
    %
    %   Options:
    %       NumComponents - orthogonal components removed (default 1); at most
    %                       min(n - 1, p)
    %
    %   Properties:
    %       MeanX, MeanY          - calibration means
    %       XWeightsOrth          - p-by-K weights of the removed components
    %       XLoadingsOrth         - p-by-K loadings of the removed components
    %       XScoresOrth           - their calibration scores
    %       XWeights, XLoadings, XScores - the predictive part at each step
    %       RemovedVarianceRatio  - fraction of centered calibration variance removed
    %       RetainedVarianceRatio - 1 - RemovedVarianceRatio
    %
    %   Notes:
    %       It learns from the responses: fit it inside the cross-validation
    %       folds (in a Pipeline), or the CV error is optimistic.
    %       fit raises patworks:preprocessing:ZeroNorm when no variation
    %       orthogonal to the response is left for a component (for example
    %       with a single variable).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.OPLSFilter(NumComponents=2), cal);
    %       disp(fitted.RemovedVarianceRatio)
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also DirectOrthogonalization, OSC, patworks.regression.PLS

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
                error('patworks:preprocessing:TooManyComponents', ...
                    'NumComponents cannot exceed min(number of samples minus one, variables).');
            end
            obj.MeanX = mean(X, 1);
            obj.MeanY = mean(Y, 1);
            Xk = X - obj.MeanX;
            Yc = Y - obj.MeanY;
            total = sum(Xk.^2, 'all');
            if total == 0
                error('patworks:preprocessing:ZeroVariance', ...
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
                requireVariation(norm(scores)^2 > 1e-12 * total, component);
                loading = (scores.'*Xk).' / (scores.'*scores);
                orthogonalWeight = loading - ...
                    (weight.'*loading / (weight.'*weight))*weight;
                % One variable, or nothing left orthogonal to y: the
                % orthogonal direction is undefined (0/0 would give NaN).
                requireVariation(norm(orthogonalWeight) > 1e-8 * norm(loading), component);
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

function requireVariation(enough, component)
    % The tolerances are relative (to the centred calibration variance, or
    % to the loading), so the check does not depend on the units of X.
    if ~enough
        error('patworks:preprocessing:ZeroNorm', ...
            'Component %d has no variation orthogonal to the response; use fewer components.', component);
    end
end

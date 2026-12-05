classdef SRSelector < patworks.featureSelection.internal.Selector
    %SRSelector - Select variables by the PLS selectivity ratio
    %   OBJ = SRSelector(MODEL, Threshold=1) projects X onto the normalized
    %   coefficient target projection of a fitted PLS, PLSDA, or Pipeline
    %   ending in one, selecting selectivity ratios strictly above Threshold
    %   without refitting MODEL. Use FoldPLSSelector inside CV.
    %
    %   See also VIPSelector, FoldPLSSelector, patworks.regression.PLS

    properties (SetAccess = private)
        Model
        Estimator
        Threshold = 1
        FeatureScores = []
    end

    methods
        function obj = SRSelector(model,options)
            arguments
                model
                options.Threshold (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative} = 1
            end
            if isnan(options.Threshold)
                error('patworks:selection:InvalidThreshold','Threshold must be nonnegative.');
            end
            obj.Estimator = patworks.featureSelection.internal.fittedPLS(model);
            obj.Model = model;
            obj.Threshold = double(options.Threshold);
        end
    end

    methods (Access=protected)
        function obj = fitCore(obj,X)
            if size(X,2)~=obj.Estimator.NumFeaturesIn
                error('patworks:FeatureMismatch','X must have the final PLS model predictor width.');
            end
            coefficients = double(obj.Estimator.Coef);
            directions = coefficients.'/norm(coefficients,'fro');
            scores = X*directions;
            loadings = X.'*patworks.featureSelection.internal.numpyPinv(scores).';
            reconstructed = scores*loadings.';
            totalSS = vecnorm(X,2,1).^2;
            explainedSS = vecnorm(reconstructed,2,1).^2;
            obj.FeatureScores = explainedSS./(totalSS-explainedSS+1e-12);
            obj = obj.setMask(obj.FeatureScores>obj.Threshold);
        end
    end
end

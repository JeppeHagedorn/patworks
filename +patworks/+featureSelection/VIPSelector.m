classdef VIPSelector < patworks.featureSelection.internal.Selector
    %VIPSelector - Select variables by PLS importance in projection
    %   OBJ = VIPSelector(MODEL, Threshold=1) computes Variable Importance
    %   in Projection (VIP) from a fitted native PLS, PLSDA, or Pipeline
    %   ending in one, selecting scores strictly above Threshold without
    %   refitting MODEL. Use FoldPLSSelector inside CV pipelines.
    %
    %   See also SRSelector, FoldPLSSelector, patworks.regression.PLS

    properties (SetAccess = private)
        Model
        Estimator
        Threshold = 1
        FeatureScores = []
    end

    methods
        function obj = VIPSelector(model,options)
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
            model = obj.Estimator;
            if size(X,2)~=model.NumFeaturesIn
                error('patworks:FeatureMismatch','X must have the final PLS model predictor width.');
            end
            responseSS = vecnorm(double(model.YLoadings),2,1).^2;
            scoreSS = vecnorm(double(model.XScores),2,1).^2;
            componentSS = responseSS.*scoreSS;
            numerator = model.NumFeaturesIn * ...
                sum(componentSS.*double(model.XWeights).^2,2);
            obj.FeatureScores = reshape(sqrt(numerator/sum(componentSS)),1,[]);
            obj = obj.setMask(obj.FeatureScores>obj.Threshold);
        end
    end
end

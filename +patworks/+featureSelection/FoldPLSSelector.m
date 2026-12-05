classdef FoldPLSSelector < patworks.featureSelection.internal.Selector
    %FoldPLSSelector - Select variables using a training-fold PLS model
    %   OBJ = FoldPLSSelector(Method="vip"|"sr"|"coefficient", Threshold=T,
    %   TopK=K, ModelFactory=F) constructs and fits a fresh supporting PLS
    %   model via zero-input F() inside every fit(OBJ, X, Y) call so CV and
    %   grid searches remain leakage-free. Method="coefficient" also accepts
    %   RobustPLS and HuberPLS supporting models.
    %
    %   See also VIPSelector, SRSelector, patworks.Pipeline

    properties (SetAccess = private)
        Method = "vip"
        Threshold = 1
        TopK = []
        ModelFactory
        Model = []
        FeatureScores = []
    end

    methods
        function obj = FoldPLSSelector(options)
            arguments
                options.Method {mustBeTextScalar, ...
                    mustBeMember(options.Method, ["vip", "sr", "coefficient"])} = "vip"
                options.Threshold {mustBeNumeric, mustBeReal, mustBeNonnegative} = []
                options.TopK double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
                options.ModelFactory (1,1) ...
                    {mustBeA(options.ModelFactory, 'function_handle')} = ...
                    @() patworks.regression.PLS()
            end
            if ~isempty(options.Threshold) && (~isscalar(options.Threshold) || isnan(options.Threshold))
                error('patworks:selection:InvalidThreshold', ...
                    'Threshold must be nonnegative.');
            end
            if nargin(options.ModelFactory) > 0
                error('patworks:selection:InvalidModelFactory', ...
                    'ModelFactory must accept zero inputs.');
            end
            if ~isempty(options.TopK) && (~isscalar(options.TopK) || ~isempty(options.Threshold))
                error('patworks:selection:InvalidTopK', ...
                    'Choose one TopK value or one threshold.');
            end
            obj.Method = string(options.Method);
            obj.TopK = options.TopK;
            if ~isempty(options.Threshold)
                obj.Threshold = double(options.Threshold);
            end
            obj.ModelFactory = options.ModelFactory;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            if isempty(y)
                error('patworks:selection:MissingResponse', ...
                    'Supply training responses or class labels to fit.');
            end
            model = obj.ModelFactory();
            ordinary = isa(model, 'patworks.regression.PLS');
            robust = isa(model, 'patworks.regression.RobustPLS') || ...
                isa(model, 'patworks.regression.HuberPLS');
            if ~(ordinary || (obj.Method == "coefficient" && robust)) || ...
                    ~isscalar(model) || isa(model, 'handle')
                error('patworks:selection:InvalidSupportingModel', ...
                    'ModelFactory must return a scalar native PLS model suitable for the selection method.');
            end
            if model.IsFitted
                error('patworks:selection:FittedSupportingModel', ...
                    'ModelFactory must return an unfitted supporting model.');
            end
            if obj.Method == "coefficient" && isa(model, 'patworks.classification.PLSDA')
                error('patworks:selection:InvalidSupportingModel', ...
                    'Use a regression model for coefficient selection.');
            end

            model = model.fit(X, y, Metadata=metadata);
            obj.Model = model;

            if obj.Method == "coefficient"
                if isvector(y)
                    y = y(:);
                end
                responseSD = std(double(y), 0, 1);
                responseSD(responseSD == 0) = 1;
                effects = double(model.Coef) .* std(X, 0, 1) ./ responseSD(:);
                obj.FeatureScores = vecnorm(effects, 2, 1);
            elseif obj.Method == "vip"
                selector = patworks.featureSelection.VIPSelector(model, Threshold=obj.Threshold).fit(X);
                obj.FeatureScores = selector.FeatureScores;
            else
                selector = patworks.featureSelection.SRSelector(model, Threshold=obj.Threshold).fit(X);
                obj.FeatureScores = selector.FeatureScores;
            end

            mask = patworks.featureSelection.internal.scoreSupportMask( ...
                obj.FeatureScores, obj.Threshold, obj.TopK);
            obj = obj.setMask(mask);
        end
    end
end

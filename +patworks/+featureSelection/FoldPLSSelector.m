classdef FoldPLSSelector < patworks.featureSelection.internal.Selector
    %FoldPLSSelector - Keep the variables most important to a PLS model fitted on the same data
    %   OBJ = patworks.featureSelection.FoldPLSSelector(Method=M,ModelFactory=F)
    %   fits a fresh supporting PLS model F() on the data it is fitted on, scores
    %   every variable with that model (VIP, selectivity ratio or scaled
    %   coefficient) and keeps the variables above Threshold or the TopK best.
    %   Put it in a Pipeline before the final model: in crossValidate and the
    %   searches it is then refitted on every training fold, so the selection
    %   never sees the held-out samples. Use it instead of VIPSelector or
    %   SRSelector, which reuse a model fitted on all data.
    %
    %   Options:
    %       Method       - "vip" (default), "sr" (selectivity ratio) or
    %                      "coefficient" (norm over responses of coefficients times
    %                      predictor SD over response SD)
    %       Threshold    - keep scores strictly above it (default 1 for "vip"
    %                      when TopK is empty; required, or TopK, for "sr"
    %                      and "coefficient"); give Threshold or TopK, not both
    %       TopK         - keep the K best variables (default [])
    %       ModelFactory - @() returning an unfitted PLS or PLSDA (default
    %                      @() patworks.regression.PLS(): 2 LVs, Scale=false);
    %                      RobustPLS and HuberPLS are accepted with "coefficient"
    %
    %   Properties:
    %       Model         - the supporting model fitted on the last fit's data
    %       FeatureScores - 1-by-p scores
    %       SupportMask   - kept variables; getSupport(FITTED) returns it
    %
    %   Notes:
    %       Threshold=1 is the usual rule for VIP (scores average 1 in square).
    %       Selectivity ratios and scaled coefficients have no such scale, so
    %       Method="sr" or "coefficient" without Threshold or TopK raises
    %       patworks:featureSelection:ThresholdRequired (up to 0.18 they silently
    %       used 1). "sr" centres the data
    %       first (see SRSelector). An empty selection makes
    %       transform warn (patworks:featureSelection:NoFeaturesSelected) and the next step fail.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       support = @() patworks.regression.PLS(NumComponents=3);
    %       template = patworks.Pipeline({patworks.featureSelection.FoldPLSSelector(ModelFactory=support), patworks.regression.PLS(NumComponents=3)});
    %       splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       cv = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=splits, NJobs=1);
    %       rmsecv = cv.Score
    %       patworks.plot.regions(fit(template, cal), cal);
    %
    %   See also VIPSelector, SRSelector, patworks.Pipeline,
    %   patworks.modelSelection.crossValidate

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
                error('patworks:featureSelection:InvalidThreshold', ...
                    'Threshold must be nonnegative.');
            end
            if nargin(options.ModelFactory) > 0
                error('patworks:featureSelection:InvalidModelFactory', ...
                    'ModelFactory must accept zero inputs.');
            end
            if ~isempty(options.TopK) && (~isscalar(options.TopK) || ~isempty(options.Threshold))
                error('patworks:featureSelection:InvalidTopK', ...
                    'Choose one TopK value or one threshold.');
            end
            if options.Method ~= "vip" && isempty(options.Threshold) && isempty(options.TopK)
                error('patworks:featureSelection:ThresholdRequired', ...
                    ['Method="%s" has no standard cut-off: give Threshold (e.g. an ' ...
                    'F-test limit for selectivity ratios) or TopK.'], options.Method);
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
                error('patworks:featureSelection:MissingResponse', ...
                    'Supply training responses or class labels to fit.');
            end
            model = obj.ModelFactory();
            ordinary = isa(model, 'patworks.regression.PLS');
            robust = isa(model, 'patworks.regression.RobustPLS') || ...
                isa(model, 'patworks.regression.HuberPLS');
            if ~(ordinary || (obj.Method == "coefficient" && robust)) || ...
                    ~isscalar(model) || isa(model, 'handle')
                error('patworks:featureSelection:InvalidSupportingModel', ...
                    'ModelFactory must return a scalar native PLS model suitable for the selection method.');
            end
            if model.IsFitted
                error('patworks:featureSelection:FittedSupportingModel', ...
                    'ModelFactory must return an unfitted supporting model.');
            end
            if obj.Method == "coefficient" && isa(model, 'patworks.classification.PLSDA')
                error('patworks:featureSelection:InvalidSupportingModel', ...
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

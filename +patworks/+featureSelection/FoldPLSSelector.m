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
    %       SupportModel - the unfitted supporting model itself, instead of
    %                      ModelFactory (e.g. patworks.regression.PLS(
    %                      NumComponents=3)); give one or the other. A
    %                      value object, so two selectors made with equal
    %                      models are equal (isequal), which anonymous
    %                      ModelFactory handles never are. ModelFactory is
    %                      then [].
    %
    %   Properties:
    %       ModelFactory, SupportModel - as given (one of them is [])
    %       Model         - the supporting model fitted on the last fit's data
    %       FeatureScores - 1-by-p scores
    %       SupportMask   - kept variables; getSupport(FITTED) returns it
    %
    %   Notes:
    %       Threshold=1 is the usual rule for VIP (scores average 1 in square).
    %       Selectivity ratios and scaled coefficients have no such scale, so
    %       Method="sr" or "coefficient" without Threshold or TopK raises
    %       patworks:featureSelection:ThresholdRequired. "sr" centres the
    %       data first (see SRSelector). An empty selection makes transform
    %       warn (patworks:featureSelection:NoFeaturesSelected) and the next
    %       step fail.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   References:
    %       Chong, I.-G. and Jun, C.-H. (2005). Performance of some variable
    %         selection methods when multicollinearity is present. Chemom. Intell.
    %         Lab. Syst. 78, 103-112 (VIP).
    %       Rajalahti, T., Arneberg, R., Berven, F.S., Myhr, K.-M., Ulvik, R.J.
    %         and Kvalheim, O.M. (2009). Biomarker discovery in mass spectral
    %         profiles by means of selectivity ratio plot. Chemom. Intell. Lab.
    %         Syst. 95, 35-48 (selectivity ratio).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       support = patworks.regression.PLS(NumComponents=3);
    %       template = patworks.Pipeline({patworks.featureSelection.FoldPLSSelector(SupportModel=support), patworks.regression.PLS(NumComponents=3)});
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
        SupportModel = []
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
                options.ModelFactory = []
                options.SupportModel = []
            end
            if ~isempty(options.Threshold) && (~isscalar(options.Threshold) || isnan(options.Threshold))
                error('patworks:featureSelection:InvalidThreshold', ...
                    'Threshold must be nonnegative.');
            end
            if ~isempty(options.ModelFactory) && ~isempty(options.SupportModel)
                error('patworks:featureSelection:InvalidModelFactory', ...
                    'Give ModelFactory or SupportModel, not both.');
            end
            if ~isempty(options.ModelFactory)
                if ~(isscalar(options.ModelFactory) && isa(options.ModelFactory, 'function_handle'))
                    error('patworks:featureSelection:InvalidModelFactory', ...
                        'ModelFactory must be a function handle that returns an unfitted PLS model.');
                end
                if nargin(options.ModelFactory) > 0
                    error('patworks:featureSelection:InvalidModelFactory', ...
                        'ModelFactory must accept zero inputs.');
                end
            end
            if ~isempty(options.SupportModel)
                checkSupportModel(options.SupportModel);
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
            if ~isempty(options.SupportModel)
                obj.SupportModel = options.SupportModel;
                obj.ModelFactory = [];
            elseif isempty(options.ModelFactory)
                obj.ModelFactory = @() patworks.regression.PLS();
            else
                obj.ModelFactory = options.ModelFactory;
            end
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            if isempty(y)
                error('patworks:featureSelection:MissingResponse', ...
                    'Supply training responses or class labels to fit.');
            end
            if isempty(obj.SupportModel)
                model = obj.ModelFactory();
            else
                model = obj.SupportModel;
            end
            ordinary = isa(model, 'patworks.regression.PLS');
            robust = isa(model, 'patworks.regression.RobustPLS') || ...
                isa(model, 'patworks.regression.HuberPLS');
            if ~(ordinary || (obj.Method == "coefficient" && robust)) || ...
                    ~isscalar(model) || isa(model, 'handle')
                error('patworks:featureSelection:InvalidSupportingModel', ...
                    'The supporting model (ModelFactory or SupportModel) must be a scalar native PLS model suitable for the selection method.');
            end
            if model.IsFitted
                error('patworks:featureSelection:FittedSupportingModel', ...
                    'The supporting model (ModelFactory or SupportModel) must be unfitted.');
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

function checkSupportModel(model)
    % A scalar unfitted value-class model; fit checks the kind for the method.
    if ~(isobject(model) && isscalar(model)) || isa(model, 'handle') || ...
            ~isprop(model, 'IsFitted') || model.IsFitted
        error('patworks:featureSelection:InvalidSupportingModel', ...
            'SupportModel must be an unfitted PLS model (for example patworks.regression.PLS(NumComponents=3)).');
    end
end

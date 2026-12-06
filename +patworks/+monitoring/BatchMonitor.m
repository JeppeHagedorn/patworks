classdef BatchMonitor
    %BatchMonitor - Check whether a new batch of spectra still looks like the calibration
    %   MONITOR = fit(patworks.monitoring.BatchMonitor(), XCAL) learns, from
    %   the calibration spectra only, an optional preprocessing step,
    %   per-variable means and SDs, a PCA model of the standardized data,
    %   histogram bins and Q and T² limits. REPORT = compare(MONITOR, XNEW)
    %   applies them unchanged to a new batch and returns per-spectrum Q and
    %   T² with flags, plus per-variable shift statistics (population
    %   stability index, PSI, and standardized mean shift). Use it to decide
    %   whether a new batch is inside the calibration domain; use
    %   patworks.plot.outlierMap for a per-spectrum view against a model, and
    %   kernelTwoSampleTest to test whether the whole distribution changed.
    %
    %   Inputs:
    %       XCAL, XNEW - spectra (matrix or SpectralData) on the same variables
    %
    %   Options:
    %       Preprocessing      - unfitted, deterministic transformer or
    %                            Pipeline fitted on XCAL inside fit ([])
    %       NumComponents      - PCA components (3; capped at n-1 and p)
    %       Confidence         - calibration percentile used as the Q and T²
    %                            limit (0.99)
    %       NumBins            - histogram bins per variable for PSI (10)
    %       PSIThreshold       - PSIFlag is set when any PSI exceeds it (0.2)
    %       MeanShiftThreshold - MeanShiftFlag is set when any |mean shift|,
    %                            in calibration SDs, exceeds it (3)
    %       PseudoCount        - added to every histogram bin, in calibration
    %                            samples, so empty bins do not inflate PSI (0.5)
    %   Options of fit and compare:
    %       Metadata           - XAxis (the axis) or FeatureNames, recorded at fit and
    %                            checked at compare (struct())
    %
    %   REPORT (struct):
    %       Q, T2                 - per-spectrum distances (standardized units)
    %       QExceeded, T2Exceeded - per-spectrum flags against QLimit,
    %                               T2Limit
    %       PSI, StandardizedMeanShift - one value per (preprocessed) variable
    %       PSIFlag, MeanShiftFlag - batch-level flags
    %       QLimit, T2Limit (also as QThreshold, T2Threshold), Samples,
    %       ReferenceSamples, DefinedT2, BatchBinCounts, Axis (also as XAxis),
    %       ThresholdMethod, DistanceUnits, Interpretation, Metadata
    %
    %   Notes:
    %       The limits are empirical calibration percentiles and the PSI and
    %       mean-shift thresholds are descriptive; none is a p-value or a
    %       guaranteed false-alarm rate. PSI depends on the batch size. Nothing
    %       is corrected or updated. Guide: docs/MONITORING.md.
    %       QThreshold and T2Threshold (properties) are deprecated aliases of QLimit and T2Limit.
    %       XAxis (property) is a deprecated alias of Axis, the axis of the
    %       preprocessed variables.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       monitor = fit(patworks.monitoring.BatchMonitor(Preprocessing=patworks.preprocessing.SNV()), d.role("calibration"));
    %       report = compare(monitor, d.role("test"));
    %       fprintf("Q exceeded: %d of %d, max PSI %.2f, PSI flag %d, mean-shift flag %d\n", sum(report.QExceeded), report.Samples, max(report.PSI), report.PSIFlag, report.MeanShiftFlag);
    %
    %   See also patworks.monitoring.kernelTwoSampleTest, patworks.plot.outlierMap,
    %   patworks.outliers.QResiduals, patworks.decomposition.PCA
    properties (SetAccess=private)
        NumComponents = 3
        NumBins = 10
        Confidence = .99
        PseudoCount = .5
        PSIThreshold = .2
        MeanShiftThreshold = 3
        Preprocessing = []
        IsFitted = false
        NumFeaturesIn = 0
        NumModelFeatures = 0
        NumSamples = 0
        ReferenceMean = []
        ReferenceScale = []
        BinEdges = {}
        ReferenceBinCounts = {}
        Model = []
        CalibrationQ = []
        CalibrationT2 = []
        QLimit = NaN
        T2Limit = NaN
        DefinedT2 = false
        ThresholdMethod = "empirical-calibration"
        Axis = []
        ModelMetadata = struct()
        Schema = []
    end
    methods
        function obj=BatchMonitor(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=3
                options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumBins,2)}=10
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)}=.99
                options.PseudoCount (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=.5
                options.PSIThreshold (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}=.2
                options.MeanShiftThreshold (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}=3
                options.Preprocessing = []
            end
            prefix=options.Preprocessing;
            if ~isempty(prefix) && (~isa(prefix,'patworks.Transformer') || ~isscalar(prefix) || prefix.IsFitted)
                error('patworks:monitoring:Prefix','Supply an unfitted scalar native transformer prefix.');
            end
            rejectStochastic(prefix);
            names=fieldnames(options);
            for index=1:numel(names)
                value=options.(names{index});
                if isnumeric(value), value=double(value); end
                obj.(names{index})=value;
            end
        end
        function obj=fit(obj,X,options)
            %FIT - Learn reference summaries from calibration spectra only
            %   FITTED = FIT(OBJ,X,Metadata=M) retains the fitted value.
            arguments
                obj (1,1) patworks.monitoring.BatchMonitor
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
            end
            [X,~,options.Metadata]=patworks.internal.unwrapData(X,[],options.Metadata);
            mustBeFinite(X);
            X=patworks.internal.matrix(X); n=size(X,1);
            if n<2, error('patworks:monitoring:Samples','Calibration needs at least two rows.'); end
            obj.IsFitted=false; obj.NumFeaturesIn=size(X,2); obj.NumSamples=n;
            if patworks.internal.hasExplicitAxis(options.Metadata)
                obj.Schema=fit(patworks.io.FeatureSchema(),X,Metadata=options.Metadata);
            else
                obj.Schema=[];
            end
            metadata=options.Metadata;
            if ~isempty(obj.Preprocessing)
                [X,obj.Preprocessing]=obj.Preprocessing.fitTransform(X,[],Metadata=metadata);
                metadata=obj.Preprocessing.transformMetadata(metadata);
            end
            X=patworks.internal.matrix(X);
            if size(X,1)~=n || any(~isfinite(X),'all')
                error('patworks:monitoring:Prefix','Preprocessing must retain finite calibration rows.');
            end
            p=size(X,2); obj.NumModelFeatures=p; obj.ModelMetadata=metadata;
            obj.Axis=1:p;
            if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
                if ~isvector(metadata.XAxis) || numel(metadata.XAxis)~=p
                    error('patworks:monitoring:Axis','Transformed axis must match processed features.');
                end
                obj.Axis=reshape(metadata.XAxis,1,[]);
            end
            obj.ReferenceMean=mean(X,1); obj.ReferenceScale=std(X,0,1);
            obj.ReferenceScale(obj.ReferenceScale==0)=1;
            Z=(X-obj.ReferenceMean)./obj.ReferenceScale;
            count=min([double(obj.NumComponents),n-1,p]);
            obj.Model=fit(patworks.decomposition.PCA(NumComponents=count),Z);
            [obj.CalibrationQ,obj.CalibrationT2,obj.DefinedT2]=distances(obj.Model,Z);
            obj.QLimit=orderStatistic(obj.CalibrationQ,obj.Confidence);
            if obj.DefinedT2, obj.T2Limit=orderStatistic(obj.CalibrationT2,obj.Confidence);
            else, obj.T2Limit=NaN; end
            obj.BinEdges=cell(1,p); obj.ReferenceBinCounts=cell(1,p);
            for feature=1:p
                values=sort(X(:,feature));
                if values(1)==values(end), edges=[-Inf Inf];
                else
                    positions=1+(n-1)*(1:obj.NumBins-1)/obj.NumBins;
                    lower=floor(positions); fraction=positions-lower;
                    interior=values(lower).'+fraction.*(values(ceil(positions)).'-values(lower).');
                    interior=unique(interior(interior>values(1) & interior<values(end)));
                    edges=[-Inf interior Inf];
                end
                obj.BinEdges{feature}=edges;
                obj.ReferenceBinCounts{feature}=histcounts(X(:,feature),edges);
            end
            obj.IsFitted=true;
        end
        function result=compare(obj,X,options)
            %COMPARE - Evaluate a future batch against the fixed reference
            %   REPORT = COMPARE(OBJ,X,Metadata=M) retains every new row.
            arguments
                obj (1,1) patworks.monitoring.BatchMonitor
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
            end
            [X,~,options.Metadata]=patworks.internal.unwrapData(X,[],options.Metadata);
            mustBeFinite(X);
            if ~obj.IsFitted, error('patworks:estimator:NotFitted','Fit the batch monitor first.'); end
            X=patworks.internal.matrix(X); n=size(X,1);
            if size(X,2)~=obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch','Batch width differs from calibration.');
            end
            if ~isempty(obj.Schema), X=obj.Schema.transform(X,Metadata=options.Metadata); end
            if ~isempty(obj.Preprocessing), X=obj.Preprocessing.transform(X,Metadata=options.Metadata); end
            if ~ismatrix(X) || size(X,1)~=n || size(X,2)~=obj.NumModelFeatures || any(~isfinite(X),'all')
                error('patworks:monitoring:Prefix','Fitted preprocessing changed the expected shape or domain.');
            end
            Z=(X-obj.ReferenceMean)./obj.ReferenceScale;
            [q,t2,defined]=distances(obj.Model,Z);
            p=obj.NumModelFeatures; psi=zeros(1,p); counts=cell(1,p);
            for feature=1:p
                counts{feature}=histcounts(X(:,feature),obj.BinEdges{feature});
                prior=obj.PseudoCount/obj.NumSamples;
                reference=double(obj.ReferenceBinCounts{feature})/obj.NumSamples+prior;
                incoming=double(counts{feature})/n+prior;
                reference=reference/max(reference); incoming=incoming/max(incoming);
                reference=reference/sum(reference); incoming=incoming/sum(incoming);
                psi(feature)=max(0,sum((incoming-reference).*log(incoming./reference)));
            end
            shift=(mean(X,1)-obj.ReferenceMean)./obj.ReferenceScale;
            result=struct('Samples',n,'ReferenceSamples',obj.NumSamples, ...
                'Q',q,'T2',t2,'DefinedT2',defined,'QExceeded',q>obj.QLimit, ...
                'T2Exceeded',t2>obj.T2Limit,'QThreshold',obj.QLimit, ...
                'T2Threshold',obj.T2Limit,'QLimit',obj.QLimit,'T2Limit',obj.T2Limit, ...
                'ThresholdMethod',obj.ThresholdMethod, ...
                'PSI',psi,'BatchBinCounts',{counts},'PSIFlag',any(psi>obj.PSIThreshold), ...
                'StandardizedMeanShift',shift,'MeanShiftFlag',any(abs(shift)>obj.MeanShiftThreshold), ...
                'Axis',obj.Axis,'XAxis',obj.Axis,'Metadata',obj.ModelMetadata, ...
                'DistanceUnits',"standardized calibration-prefix outputs", ...
                'Interpretation',"Descriptive calibration-based applicability and shift diagnostics; no p-value or future false-alarm guarantee.");
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        QThreshold % deprecated: use QLimit
    end

    methods
        function value = get.QThreshold(obj)
            value = obj.QLimit;
        end

        function obj = set.QThreshold(obj, value)
            % Lets objects saved before the rename load their value.
            obj.QLimit = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        T2Threshold % deprecated: use T2Limit
    end

    methods
        function value = get.T2Threshold(obj)
            value = obj.T2Limit;
        end

        function obj = set.T2Threshold(obj, value)
            % Lets objects saved before the rename load their value.
            obj.T2Limit = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        XAxis % deprecated: use Axis
    end

    methods
        function value = get.XAxis(obj)
            value = obj.Axis;
        end

        function obj = set.XAxis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Axis = value;
        end
    end
end

function rejectStochastic(prefix)
    if isa(prefix,'patworks.augmentation.Augmenter')
        error('patworks:monitoring:StochasticPrefix','Monitoring requires a deterministic fitted prefix.');
    elseif isa(prefix,'patworks.Pipeline')
        for index=1:numel(prefix.Steps), rejectStochastic(prefix.Steps{index}); end
    end
end
function [q,t2,defined]=distances(model,X)
    scores=model.transform(X); residual=X-model.inverseTransform(scores);
    q=sum(residual.^2,2); variances=model.ExplainedVariance(:).';
    tolerance=max(size(model.XScores))*eps(max([variances 1]));
    defined=all(isfinite(variances) & variances>tolerance);
    if defined, t2=sum(scores.^2./variances,2); else, t2=NaN(size(X,1),1); end
end
function threshold=orderStatistic(values,confidence)
    values=sort(values); threshold=values(max(1,ceil(double(confidence)*numel(values))));
end

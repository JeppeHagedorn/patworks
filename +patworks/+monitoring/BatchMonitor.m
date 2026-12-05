classdef BatchMonitor
    %BatchMonitor - Fit the reference geometry for batch-shift monitoring
    %   OBJ = BatchMonitor creates an unfitted native monitor. FIT retains
    %   calibration means/scales, histogram bins and a full-SVD PCA model.
    %   COMPARE evaluates new spectra without updating those quantities.
    %
    %   OBJ = BatchMonitor(Preprocessing=P,NumComponents=A,NumBins=B)
    %   fits a fresh deterministic prefix P on calibration only. Q and T2
    %   use standardized prefix-output units; feature PSI and standardized
    %   mean shifts describe that same feature space.
    %
    %   Confidence chooses an empirical calibration order-statistic
    %   threshold. PSIThreshold and MeanShiftThreshold are descriptive
    %   flag settings, not p-values or guaranteed future false-alarm rates.
    %
    %   See also patworks.decomposition.PCA,
    %       patworks.inspector.modelContributions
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
        QThreshold = NaN
        T2Threshold = NaN
        DefinedT2 = false
        ThresholdMethod = "empirical-calibration"
        XAxis = []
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
            if isfield(options.Metadata,'XAxis') || isfield(options.Metadata,'FeatureNames')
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
            obj.XAxis=1:p;
            if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
                if ~isvector(metadata.XAxis) || numel(metadata.XAxis)~=p
                    error('patworks:monitoring:Axis','Transformed axis must match processed features.');
                end
                obj.XAxis=reshape(metadata.XAxis,1,[]);
            end
            obj.ReferenceMean=mean(X,1); obj.ReferenceScale=std(X,0,1);
            obj.ReferenceScale(obj.ReferenceScale==0)=1;
            Z=(X-obj.ReferenceMean)./obj.ReferenceScale;
            count=min([double(obj.NumComponents),n-1,p]);
            obj.Model=fit(patworks.decomposition.PCA(NumComponents=count),Z);
            [obj.CalibrationQ,obj.CalibrationT2,obj.DefinedT2]=distances(obj.Model,Z);
            obj.QThreshold=orderStatistic(obj.CalibrationQ,obj.Confidence);
            if obj.DefinedT2, obj.T2Threshold=orderStatistic(obj.CalibrationT2,obj.Confidence);
            else, obj.T2Threshold=NaN; end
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
            if ~obj.IsFitted, error('patworks:NotFitted','Fit the batch monitor first.'); end
            X=patworks.internal.matrix(X); n=size(X,1);
            if size(X,2)~=obj.NumFeaturesIn
                error('patworks:FeatureMismatch','Batch width differs from calibration.');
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
                'Q',q,'T2',t2,'DefinedT2',defined,'QExceeded',q>obj.QThreshold, ...
                'T2Exceeded',t2>obj.T2Threshold,'QThreshold',obj.QThreshold, ...
                'T2Threshold',obj.T2Threshold,'ThresholdMethod',obj.ThresholdMethod, ...
                'PSI',psi,'BatchBinCounts',{counts},'PSIFlag',any(psi>obj.PSIThreshold), ...
                'StandardizedMeanShift',shift,'MeanShiftFlag',any(abs(shift)>obj.MeanShiftThreshold), ...
                'XAxis',obj.XAxis,'Metadata',obj.ModelMetadata, ...
                'DistanceUnits',"standardized calibration-prefix outputs", ...
                'Interpretation',"Descriptive calibration-based applicability and shift diagnostics; no p-value or future false-alarm guarantee.");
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

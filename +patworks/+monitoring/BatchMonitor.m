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
    %       Confidence         - coverage of the Q and T² limits (0.99)
    %       LimitMethod        - "crossvalidated" (default): the limits are
    %                            order statistics of cross-validated
    %                            distances, each from a standardisation and
    %                            PCA fitted without that row (leave-one-out
    %                            up to 200 rows, else 20 interleaved folds);
    %                            "resubstitution": order statistics of the
    %                            in-sample distances (the rule before 1.0)
    %       NumBins            - histogram bins per variable for PSI (10)
    %       PSIThreshold       - PSIFlag is set when any PSI exceeds it (0.2);
    %                            see Notes for small samples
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
    %   Properties (after fit):
    %       QLimit, T2Limit, ThresholdMethod, LimitMethod
    %       CalibrationQ, CalibrationT2 - in-sample distances of the rows
    %       LimitQ, LimitT2             - the distances the limits are taken
    %                                     from (held-out, or in-sample)
    %
    %   Notes:
    %       Cross-validated limits are the ceil(Confidence*(n+1))-th smallest
    %       of the n held-out distances (capped at the largest): an
    %       empirical rank, not a conformal guarantee. Each row is scored by
    %       its own held-out fit while compare uses the model fitted on all
    %       rows, the jackknife/cross-validation scheme, which has no
    %       finite-sample coverage guarantee (Barber, Candes, Ramdas and
    %       Tibshirani 2021, Ann. Stat. 49, 486-507). The false-alarm rate of
    %       new in-control spectra is approximately 1 - Confidence when the
    %       PCA is stable across the held-out fits (about 4% at a nominal 5%
    %       in a simulation). A held-out fit with a degenerate component
    %       leaves its rows out of the T2 limit, with a warning and a note
    %       in ThresholdMethod. In-sample distances are smaller than a
    %       new spectrum's, so resubstitution limits are too tight (with
    %       n = 20, 3 PCs and Confidence 0.99, about 13% of new in-control
    %       spectra exceed T2Limit). With cross-validated limits the
    %       Preprocessing step is refitted on the training rows of every
    %       held-out fit, so the held-out row does not shape it (before 1.0
    %       it was fitted once on all rows); compare uses the Preprocessing
    %       fitted on all calibration rows. When NumComponents leaves no residual in a
    %       held-out fit (n < components + 2) the limits fall back to
    %       resubstitution, with a warning and ThresholdMethod saying so.
    %       The PSI and mean-shift thresholds are descriptive; none of the
    %       flags is a p-value. PSI depends on the batch size: without any
    %       shift its mean is about (NumBins-1)*(1/n + 1/m) for n calibration
    %       and m batch rows (independent rows, continuous variables), and
    %       PSIFlag takes the largest over all variables. With n = 60 and
    %       m = 128 that mean is 0.22 and PSIFlag is set for almost every
    %       batch. Set PSIThreshold from stable batches of the size you will
    %       monitor. Nothing is corrected or updated.
    %       Guide: docs/MONITORING.md.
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
        LimitMethod = "resubstitution" % monitors saved before 1.0 used it; the constructor default is "crossvalidated"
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
        LimitQ = []
        LimitT2 = []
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
                options.LimitMethod (1,1) string {mustBeMember(options.LimitMethod, ...
                    ["crossvalidated","resubstitution"])}="crossvalidated"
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
            raw=X; template=obj.Preprocessing; rawMetadata=metadata;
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
            method=obj.LimitMethod;
            if method=="crossvalidated" && count>n-2
                warning('patworks:monitoring:LimitFallback', ...
                    ['%d calibration rows leave no residual for %d components in a held-out fit; ' ...
                     'the Q and T2 limits use in-sample distances.'],n,count);
                method="resubstitution";
            end
            if method=="crossvalidated"
                % The preprocessing is refitted on the training rows of
                % every held-out fit, so it learns nothing from the row
                % being scored.
                [obj.LimitQ,obj.LimitT2]=heldOutDistances(raw,template,rawMetadata,count,obj.DefinedT2);
                position=min(n,patworks.internal.coverageRank(n,obj.Confidence));
                obj.ThresholdMethod="empirical-crossvalidated";
            else
                obj.LimitQ=obj.CalibrationQ; obj.LimitT2=obj.CalibrationT2;
                position=patworks.internal.coverageRank(n-1,obj.Confidence);
                obj.ThresholdMethod="empirical-calibration";
                if obj.LimitMethod=="crossvalidated"
                    obj.ThresholdMethod="empirical-calibration (cross-validation fallback)";
                end
            end
            obj.QLimit=orderStatistic(obj.LimitQ,position);
            if ~obj.DefinedT2
                obj.T2Limit=NaN;
            elseif all(isfinite(obj.LimitT2))
                obj.T2Limit=orderStatistic(obj.LimitT2,position);
            else
                % A held-out fit with a degenerate component gives no T2
                % for its rows (NaN). Rank the other rows; with none left,
                % use the in-sample T2.
                valid=isfinite(obj.LimitT2); m=nnz(valid);
                if m>0
                    obj.T2Limit=orderStatistic(obj.LimitT2(valid), ...
                        min(m,patworks.internal.coverageRank(m,obj.Confidence)));
                    note=sprintf("T2 limit from %d of %d held-out rows",m,n);
                else
                    obj.T2Limit=orderStatistic(obj.CalibrationT2,patworks.internal.coverageRank(n-1,obj.Confidence));
                    note="T2 limit from in-sample distances";
                end
                warning('patworks:monitoring:LimitFallback', ...
                    ['%d held-out fit(s) had a degenerate component, so their rows have no ' ...
                     'held-out T2; %s.'],n-m,note);
                obj.ThresholdMethod=obj.ThresholdMethod+" ("+note+")";
            end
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
function threshold=orderStatistic(values,position)
    values=sort(values); threshold=values(position);
end
function [q,t2]=heldOutDistances(X,template,metadata,count,definedT2)
    % Q and T2 of each calibration row from a preprocessing, standardisation
    % and PCA fitted without it: leave-one-out up to 200 rows, else 20
    % interleaved folds. X holds the raw calibration rows; TEMPLATE (the
    % unfitted Preprocessing, or []) is refitted on each fold's training rows.
    % Per-row metadata (SampleIDs from a SpectralData, and any column with
    % one entry per row) is sliced to each fold's rows, as crossValidate
    % does; axis and external fields reach every fold whole.
    n=size(X,1);
    if n<=200, folds=(1:n).'; else, folds=mod((0:n-1).',20)+1; end
    q=zeros(n,1); t2=zeros(n,1);
    hasPrefix=~isempty(template);
    [~,~,wholeMetadata,rowMetadata]= ...
        patworks.modelSelection.internal.splitRowMetadata(X,[],metadata);
    rowFields=fieldnames(rowMetadata);
    for fold=1:max(folds)
        out=folds==fold; train=X(~out,:); test=X(out,:);
        if hasPrefix
            trainMetadata=patworks.modelSelection.internal.sliceMetadata( ...
                wholeMetadata,rowMetadata,find(~out),rowFields);
            testMetadata=patworks.modelSelection.internal.sliceMetadata( ...
                wholeMetadata,rowMetadata,find(out),rowFields);
            [train,prefix]=template.fitTransform(train,[],Metadata=trainMetadata);
            test=prefix.transform(test,Metadata=testMetadata);
            train=patworks.internal.matrix(train); test=patworks.internal.matrix(test);
            if any(~isfinite(train),'all') || any(~isfinite(test),'all') || size(test,2)~=size(train,2)
                error('patworks:monitoring:Prefix', ...
                    'Preprocessing refitted in a held-out fit must retain finite rows.');
            end
        end
        center=mean(train,1); scale=std(train,0,1); scale(scale==0)=1;
        model=fit(patworks.decomposition.PCA(NumComponents=min(count,size(train,2))),(train-center)./scale);
        [q(out),t2(out),defined]=distances(model,(test-center)./scale);
        if definedT2 && ~defined
            % A held-out fit with a degenerate component cannot score
            % these rows: they are left out of the T2 limit (see fit).
            t2(out)=NaN;
        end
    end
end

function result=accumulatedLocalEffects(model,X,options)
    %accumulatedLocalEffects - Local effect of one variable on the prediction (ALE)
    %   R = patworks.explain.accumulatedLocalEffects(MODEL, X, Feature=J) bins
    %   variable J of the reference spectra X, measures within each bin how
    %   much the prediction changes from the lower to the upper bin edge (for
    %   the samples in that bin only), and accumulates these changes into a
    %   curve centred on zero. Use it instead of partialDependence when
    %   variables are correlated, as neighbouring wavelengths are: it only
    %   evaluates spectra close to observed ones.
    %
    %   Inputs:
    %       MODEL - fitted model or Pipeline, or a PredictionGateway
    %       X     - raw reference spectra (numeric)
    %
    %   Options:
    %       Feature        - column index J (1)
    %       NumBins        - number of quantile bins, ties merged, at most 128 (10)
    %       Edges          - increasing bin edges covering X(:,J) ([] = quantiles)
    %       VariableGroups - declared multi-column groups; J may not lie in one
    %       Response, ClassLabel, Metadata - choose the output and pass
    %                        metadata, as in PredictionGateway
    %       MaxEvaluations - limit on predicted rows (100000)
    %
    %   Result (struct):
    %       Effects          - centred accumulated effect at each bin centre
    %                          (NaN for empty bins)
    %       BinCenters, Edges, BinCounts, LocalDifferences
    %       Segment, HasGaps - runs of occupied bins separated by empty ones
    %       ConstantFeature, Feature, Method, Work, Provenance
    %
    %   Notes:
    %       Runs of occupied bins separated by empty bins are centred
    %       separately; their relative level is not estimated. The curve
    %       describes the fitted model, not a causal effect, and has no
    %       confidence interval. Guide: docs/EXPLAINABILITY.md.
    %       TargetIndex= is a deprecated alias of Response= (warns once per session).
    %       Groups= is a deprecated alias of VariableGroups= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       [~, j] = max(std(cal.X));
    %       R = patworks.explain.accumulatedLocalEffects(model, cal.X, Feature=j, NumBins=8);
    %       disp(table(R.BinCenters, R.BinCounts, R.Effects))
    %
    %   See also patworks.explain.partialDependence,
    %   patworks.explain.PredictionGateway, patworks.explain.permutationImportance
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Feature=1
        options.Edges=[]
        options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=10
        options.VariableGroups = []
        options.Groups   % deprecated alias of VariableGroups
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.Response = []
        options.TargetIndex   % deprecated alias of Response
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.explain.accumulatedLocalEffects", []);
    options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.explain.accumulatedLocalEffects", []);
    X=patworks.internal.matrix(X);
    binCount=double(options.NumBins);
    feature=patworks.explain.internal.singleFeature(options.Feature,size(X,2),options.VariableGroups);
    values=X(:,feature); constant=all(values==values(1));
    if isempty(options.Edges)
        if binCount>128, error('patworks:explain:Limits','Use at most 128 bins.'); end
        edges=unique(patworks.explain.internal.quantiles(values,linspace(0,1,binCount+1)));
        edges=edges(:);
    else
        edges=options.Edges;
        if ~isnumeric(edges) || ~isreal(edges) || ~isvector(edges) || numel(edges)<2 || ...
                numel(edges)>129 || any(~isfinite(edges)) || any(diff(edges(:))<=0) || ...
                edges(1)>min(values) || edges(end)<max(values)
            error('patworks:explain:Grid','Edges must increase, cover observed data and define at most 128 bins.');
        end
        edges=double(edges(:));
    end
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.Response,options.ClassLabel);
    patworks.explain.internal.continuous(gateway);
    if gateway.NumFeaturesIn>0 && size(X,2)~=gateway.NumFeaturesIn
        error('patworks:explain:FeatureWidth','Raw predictor width differs from the fitted model.');
    end
    evaluator=patworks.explain.internal.Evaluator(gateway,options.MaxEvaluations,2*size(X,1)*double(~constant));
    if constant
        edges=values(1); centers=values(1); counts=numel(values);
        effects=0; segments=1; increments=0;
    else
        membership=discretize(values,edges); k=numel(edges)-1;
        counts=accumarray(membership,1,[k 1]);
        centers=edges(1:end-1)/2+edges(2:end)/2;
        increments=NaN(k,1);
        for bin=1:k
            if counts(bin)==0, continue; end
            block=X(membership==bin,:); lower=block; upper=block;
            lower(:,feature)=edges(bin); upper(:,feature)=edges(bin+1);
            increments(bin)=mean(evaluator.predict(upper)-evaluator.predict(lower));
        end
        if any(~isfinite(increments(counts>0)))
            error('patworks:explain:Numerics','Local prediction differences overflowed; rescale the target.');
        end
        effects=NaN(k,1); segments=zeros(k,1); segment=0; bin=1;
        while bin<=k
            if counts(bin)==0, bin=bin+1; continue; end
            first=bin;
            while bin<=k && counts(bin)>0, bin=bin+1; end
            indices=first:bin-1; segment=segment+1; segments(indices)=segment;
            raw=cumsum(increments(indices))-.5*increments(indices);
            center=sum(raw.*(counts(indices)/sum(counts(indices))));
            centered=raw-center;
            if any(~isfinite(raw)) || ~isfinite(center) || any(~isfinite(centered))
                error('patworks:explain:Numerics','Accumulated or centered local effects overflowed; rescale the selected response.');
            end
            effects(indices)=centered;
        end
    end
    result=struct('Method',"one-dimensional-binned-ale",'Feature',feature, ...
        'Edges',edges,'BinCenters',centers,'BinCounts',counts,'LocalDifferences',increments, ...
        'Effects',effects,'Segment',segments,'HasGaps',any(counts==0), ...
        'ConstantFeature',constant,'Work',evaluator.work(),'Provenance',gateway.Provenance);
end

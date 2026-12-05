function result=accumulatedLocalEffects(model,X,options)
    %accumulatedLocalEffects - Calculate one-dimensional binned local effects
    %   R = accumulatedLocalEffects(MODEL,X,Feature=J) evaluates the fitted
    %   model at each occupied bin's lower and upper raw-column coordinate.
    %   Quantile edges use NumBins intervals with duplicate edges collapsed.
    %   Effects are accumulated at bin midpoints and count-weight centered.
    %
    %   R = accumulatedLocalEffects(...,Edges=E) supplies explicit edges
    %   covering X. Empty bins have NaN Effects and Segment zero. Occupied
    %   segments separated by empty bins are centered independently: their
    %   relative levels across an unsupported gap are not estimated.
    %   Constant features have a single zero effect and need no predictions.
    %
    %   This is a discretized local-effect description of the fitted model,
    %   not a causal effect or confidence interval. Singleton effects cannot
    %   split a declared multichannel group. At most 128 bins are allowed.
    %   MaxEvaluations budgets predicted rows before evaluation begins.
    %
    %   See also partialDependence, PredictionGateway
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Feature=1
        options.Edges=[]
        options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=10
        options.Groups=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TargetIndex=[]
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    X=patworks.internal.matrix(X);
    binCount=double(options.NumBins);
    feature=patworks.explain.internal.singleFeature(options.Feature,size(X,2),options.Groups);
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
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.TargetIndex,options.ClassLabel);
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

function result=partialDependence(model,X,options)
    %partialDependence - Evaluate raw-coordinate PDP and individual curves
    %   R = partialDependence(MODEL,X,Feature=J) replaces raw column J
    %   across reference rows X and evaluates the complete fitted pipeline.
    %   R.ICE contains rows-by-grid predictions; PartialDependence averages
    %   those rows. These are interventional, not causal effects.
    %
    %   R = partialDependence(...,Grid=V) supplies increasing distinct
    %   coordinates. Otherwise NumGridPoints empirical quantiles are used,
    %   collapsing ties. A constant feature gives one grid point. Declared
    %   multichannel Groups cannot be split by a singleton intervention.
    %   Up to 128 grid points and MaxEvaluations predicted rows are allowed.
    %
    %   Metadata is static raw-space context. TargetIndex or ClassLabel
    %   chooses a single output as described by PredictionGateway.
    %
    %   See also accumulatedLocalEffects, PredictionGateway
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Feature=1
        options.Grid=[]
        options.NumGridPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumGridPoints,2)}=15
        options.Groups=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TargetIndex=[]
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    X=patworks.internal.matrix(X);
    gridCount=double(options.NumGridPoints);
    feature=patworks.explain.internal.singleFeature(options.Feature,size(X,2),options.Groups);
    if isempty(options.Grid)
        if gridCount>128, error('patworks:explain:Limits','Use at most 128 grid points.'); end
        grid=unique(patworks.explain.internal.quantiles(X(:,feature),linspace(0,1,gridCount))).';
        grid=grid(:);
    else
        grid=options.Grid;
        if ~isnumeric(grid) || ~isreal(grid) || ~isvector(grid) || ...
                any(~isfinite(grid)) || any(diff(grid(:))<=0) || numel(grid)>128
            error('patworks:explain:Grid','Grid must contain at most 128 finite increasing coordinates.');
        end
        grid=double(grid(:));
    end
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.TargetIndex,options.ClassLabel);
    patworks.explain.internal.continuous(gateway);
    evaluator=patworks.explain.internal.Evaluator(gateway,options.MaxEvaluations,size(X,1)*numel(grid));
    curves=zeros(size(X,1),numel(grid));
    for index=1:numel(grid)
        changed=X; changed(:,feature)=grid(index);
        curves(:,index)=evaluator.predict(changed);
    end
    result=struct('Method',"raw-interventional-pdp-ice",'Feature',feature,'Grid',grid, ...
        'ICE',curves,'PartialDependence',mean(curves,1).','ReferenceCount',size(X,1), ...
        'Work',evaluator.work(),'Provenance',gateway.Provenance);
end

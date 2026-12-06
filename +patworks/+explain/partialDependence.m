function result=partialDependence(model,X,options)
    %partialDependence - How the prediction changes as one variable is varied (PDP and ICE)
    %   R = patworks.explain.partialDependence(MODEL, X, Feature=J) sets raw
    %   variable J of every row of X to each value of a grid, predicts with
    %   the complete fitted model and returns one curve per row (individual
    %   conditional expectation, ICE) and their mean (partial dependence).
    %   Use it to see the shape of the model's response to one variable; use
    %   accumulatedLocalEffects when variables are strongly correlated, as
    %   neighbouring wavelengths are, because the PDP then evaluates spectra
    %   that never occur.
    %
    %   Inputs:
    %       MODEL - fitted model or Pipeline, or a PredictionGateway
    %       X     - raw reference spectra (numeric)
    %
    %   Options:
    %       Feature        - column index J (1)
    %       Grid           - increasing values of variable J, at most 128
    %                        ([] = NumGridPoints quantiles of X(:,J))
    %       NumGridPoints  - number of quantile grid points, ties merged (15)
    %       VariableGroups - declared multi-column groups; J may not lie in one
    %       Response, ClassLabel, Metadata - choose the output and pass
    %                        metadata, as in PredictionGateway
    %       MaxEvaluations - limit on predicted rows (100000)
    %
    %   Result (struct):
    %       Grid              - the values of variable J
    %       PartialDependence - mean prediction at each grid value
    %       ICE               - rows-by-grid predictions
    %       Feature, ReferenceCount, Method, Work, Provenance
    %
    %   Notes:
    %       The curves describe the fitted model under intervention, not causal
    %       effects. Guide: docs/EXPLAINABILITY.md.
    %       TargetIndex= is a deprecated alias of Response= (warns once per session).
    %       Groups= is a deprecated alias of VariableGroups= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       [~, j] = max(std(cal.X));
    %       R = patworks.explain.partialDependence(model, cal.X, Feature=j, NumGridPoints=10);
    %       plot(R.Grid, R.ICE.', Color=[0.7 0.7 0.7]); hold on
    %       plot(R.Grid, R.PartialDependence, LineWidth=2); hold off
    %       close(gcf);
    %
    %   See also patworks.explain.accumulatedLocalEffects,
    %   patworks.explain.PredictionGateway, patworks.explain.permutationImportance
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Feature=1
        options.Grid=[]
        options.NumGridPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumGridPoints,2)}=15
        options.VariableGroups = []
        options.Groups   % deprecated alias of VariableGroups
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.Response = []
        options.TargetIndex   % deprecated alias of Response
        options.ClassLabel=[]
        options.MaxEvaluations=100000
    end
    options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.explain.partialDependence", []);
    options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.explain.partialDependence", []);
    X=patworks.internal.matrix(X);
    gridCount=double(options.NumGridPoints);
    feature=patworks.explain.internal.singleFeature(options.Feature,size(X,2),options.VariableGroups);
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
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.Response,options.ClassLabel);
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

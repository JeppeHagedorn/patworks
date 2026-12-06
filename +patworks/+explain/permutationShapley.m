function result=permutationShapley(model,X,background,options)
    %permutationShapley - Shapley values: how each spectral region moves one prediction
    %   R = patworks.explain.permutationShapley(MODEL, X, BACKGROUND) explains
    %   each prediction for the rows of X as a sum of contributions of the
    %   variable groups, relative to the mean prediction over the reference
    %   spectra BACKGROUND: BaseValue + sum(Values, 2) equals Prediction. The
    %   values are estimated by replacing groups in random orders. Use it to
    %   see why one sample got its prediction; use permutationImportance for
    %   what the model relies on over a whole test set.
    %
    %   Inputs:
    %       MODEL      - fitted model or Pipeline, or a PredictionGateway
    %       X          - raw spectra to explain (at most 32 rows)
    %       BACKGROUND - reference spectra that define "absent" (at most 64
    %                    rows); choose a relevant set, e.g. calibration samples
    %
    %   Options:
    %       VariableGroups  - cell array of column-index vectors that together
    %                         cover every column once, e.g. bands (at most 32;
    %                         [] = each column, so only for few variables)
    %       VariableGroupNames - one label per group ("group_1", ...)
    %       NumPermutations - random group orders, at most 512 (64)
    %       Seed            - seed of the orders; the global stream is not
    %                         changed (2300)
    %       Response, ClassLabel, Metadata - choose the output and pass
    %                         metadata, as in PredictionGateway
    %       MaxEvaluations  - limit on predicted rows (200000)
    %
    %   Result (struct):
    %       Values            - rows-by-groups signed contributions
    %       BaseValue         - mean prediction over BACKGROUND
    %       Prediction        - prediction of each row of X
    %       StandardDeviation - spread over the random orders
    %       MeanAbsoluteValue - groups-by-1 mean |Values|
    %       VariableGroups, VariableGroupNames (also as Groups, GroupNames),
    %       GroupOrders, NumPermutations, Seed, Work, Provenance
    %
    %   Notes:
    %       Replaced groups take background values independently of the other
    %       groups (interventional, not conditional SHAP), so values describe
    %       the model, not causes. Group correlated variables. Spectra with
    %       many variables must be grouped explicitly; nothing is subsampled.
    %       Guide: docs/EXPLAINABILITY.md.
    %       TargetIndex= is a deprecated alias of Response= (warns once per session).
    %       Groups= is a deprecated alias of VariableGroups= (warns once per session).
    %       GroupNames= is a deprecated alias of VariableGroupNames= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       edges = round(linspace(1, d.NumVariables + 1, 9));
    %       bands = arrayfun(@(k) edges(k):edges(k+1)-1, 1:8, UniformOutput=false);
    %       R = patworks.explain.permutationShapley(model, test.X(1:2, :), cal.X(1:20, :), VariableGroups=bands, NumPermutations=8);
    %       disp([R.BaseValue + sum(R.Values, 2), R.Prediction])
    %       [fig, ~] = patworks.explain.plotImportance(R, SampleIndex=1, Visible="off");
    %       close(fig);
    %
    %   See also patworks.explain.plotImportance, patworks.explain.permutationImportance,
    %   patworks.explain.mathworksExplain, patworks.explain.PredictionGateway
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        background {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.VariableGroups = []
        options.Groups   % deprecated alias of VariableGroups
        options.VariableGroupNames = []
        options.GroupNames   % deprecated alias of VariableGroupNames
        options.NumPermutations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=64
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.Response = []
        options.TargetIndex   % deprecated alias of Response
        options.ClassLabel=[]
        options.MaxEvaluations=200000
    end
    options = patworks.internal.deprecatedOption(options, "GroupNames", "VariableGroupNames", "patworks.explain.permutationShapley", []);
    options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.explain.permutationShapley", []);
    options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.explain.permutationShapley", []);
    X=patworks.internal.matrix(X); background=patworks.internal.matrix(background);
    if size(X,2)~=size(background,2)
        error('patworks:explain:FeatureWidth','Query and background raw widths must agree.');
    end
    [groups,names]=patworks.explain.internal.groups(options.VariableGroups,size(X,2),options.VariableGroupNames,true);
    n=size(X,1); m=size(background,1); g=numel(groups); b=double(options.NumPermutations);
    if n>32 || m>64 || g>32 || b>512
        error('patworks:explain:Limits','Use at most 32 query rows, 64 background rows, 32 groups and 512 permutations.');
    end
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.Response,options.ClassLabel);
    patworks.explain.internal.continuous(gateway);
    evaluator=patworks.explain.internal.Evaluator(gateway,options.MaxEvaluations,m+n+n*b*(g-1)*m);
    base=mean(evaluator.predict(background)); prediction=evaluator.predict(X);
    draws=zeros(n,g,b); stream=RandStream('mt19937ar','Seed',double(options.Seed));
    orders=zeros(b,g);
    for repeat=1:b
        order=randperm(stream,g); orders(repeat,:)=order;
        for row=1:n
            coalition=background; previous=base;
            for step=1:g
                group=order(step); coalition(:,groups{group})=repmat(X(row,groups{group}),m,1);
                if step==g, current=prediction(row); else, current=mean(evaluator.predict(coalition)); end
                delta=current-previous;
                if ~isfinite(current) || ~isfinite(delta)
                    error('patworks:explain:Numerics','Shapley marginal differences overflowed; rescale the selected response.');
                end
                draws(row,group,repeat)=delta; previous=current;
            end
        end
    end
    values=mean(draws,3);
    if ~isfinite(base) || any(~isfinite(values),'all')
        error('patworks:explain:Numerics','Shapley aggregation overflowed; rescale the selected response.');
    end
    result=struct('Method',"empirical-interventional-group-permutation",'Conditional',false, ...
        'Groups',{groups},'GroupNames',names,'VariableGroups',{groups}, ...
        'VariableGroupNames',names,'BaseValue',base,'Prediction',prediction, ...
        'Values',values,'MeanAbsoluteValue',mean(abs(values),1).', ...
        'StandardDeviation',std(draws,0,3),'VariabilityKind',"permutation-path-standard-deviation", ...
        'NumPermutations',b,'BackgroundCount',m,'QueryCount',n,'GroupOrders',orders, ...
        'Seed',double(options.Seed),'Work',evaluator.work(),'Provenance',gateway.Provenance);
end

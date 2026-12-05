function result=permutationShapley(model,X,background,options)
    %permutationShapley - Estimate an empirical interventional group game
    %   R = permutationShapley(MODEL,X,BACKGROUND) explains query rows X
    %   relative to the mean prediction over explicit BACKGROUND.
    %   Groups partition every raw feature; default groups are singletons.
    %   Coalition replacements preserve columns within each declared group.
    %
    %   R = permutationShapley(...,Groups=G,NumPermutations=B,Seed=S)
    %   averages marginal increments along B locally seeded group orders.
    %   BaseValue+sum(Values,2) equals Prediction up to roundoff. Values
    %   are signed, StandardDeviation describes sampled group orders.
    %
    %   This empirical interventional value function breaks dependence
    %   between replaced and background groups. It is not conditional SHAP
    %   and does not identify causal effects. Correlated spectra benefit
    %   from scientifically justified groups and a relevant background.
    %
    %   Work is bounded to 32 groups, 64 background rows, 32 query rows
    %   and 512 permutations. MaxEvaluations is a hard predicted-row budget.
    %   Large spectra must be grouped explicitly; no silent subsampling.
    %
    %   See also PredictionGateway, permutationImportance
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        background {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Groups=[]
        options.GroupNames=[]
        options.NumPermutations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=64
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TargetIndex=[]
        options.ClassLabel=[]
        options.MaxEvaluations=200000
    end
    X=patworks.internal.matrix(X); background=patworks.internal.matrix(background);
    if size(X,2)~=size(background,2)
        error('patworks:explain:FeatureWidth','Query and background raw widths must agree.');
    end
    [groups,names]=patworks.explain.internal.groups(options.Groups,size(X,2),options.GroupNames,true);
    n=size(X,1); m=size(background,1); g=numel(groups); b=double(options.NumPermutations);
    if n>32 || m>64 || g>32 || b>512
        error('patworks:explain:Limits','Use at most 32 query rows, 64 background rows, 32 groups and 512 permutations.');
    end
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.TargetIndex,options.ClassLabel);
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
        'Groups',{groups},'GroupNames',names,'BaseValue',base,'Prediction',prediction, ...
        'Values',values,'MeanAbsoluteValue',mean(abs(values),1).', ...
        'StandardDeviation',std(draws,0,3),'VariabilityKind',"permutation-path-standard-deviation", ...
        'NumPermutations',b,'BackgroundCount',m,'QueryCount',n,'GroupOrders',orders, ...
        'Seed',double(options.Seed),'Work',evaluator.work(),'Provenance',gateway.Provenance);
end

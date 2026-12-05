function result=permutationImportance(model,X,y,options)
    %permutationImportance - Measure prediction score degradation
    %   R = permutationImportance(MODEL,X,Y) permutes each raw column of
    %   held-out X, retaining the complete fitted preprocessing pipeline.
    %   Positive importance means worse prediction after permutation.
    %
    %   R = permutationImportance(...,Groups=G,NumRepeats=B,Seed=S)
    %   moves each cell's columns jointly, sharing row permutations across
    %   groups. RowBlocks limits exchanges to rows within each block.
    %   Groups can cover a subset; overlapping groups are rejected.
    %
    %   Metric defaults to RMSE for numeric targets and accuracy for
    %   PredictionType="labels", which retains original class labels.
    %   Class scores need a compatible numeric target/loss, not accuracy.
    %   Named metrics provide their direction;
    %   callbacks require Direction="minimize" or "maximize". Callbacks
    %   receive (truth,prediction), or a third SampleWeights argument.
    %   StandardDeviation describes repeated permutations, not confidence.
    %   MaxEvaluations budgets predicted rows and is checked before work.
    %
    %   This perturbs predictors of a calibrated model. Response permutation
    %   testing of a refitted workflow is a separate model-selection API.
    %
    %   See also PredictionGateway, permutationShapley
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        y
        options.Groups=[]
        options.GroupNames=[]
        options.NumRepeats (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=10
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.RowBlocks=[]
        options.Metric="auto"
        options.Direction {mustBeTextScalar,mustBeMember(options.Direction,["auto","minimize","maximize"])}="auto"
        options.SampleWeights=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.TargetIndex=[]
        options.ClassLabel=[]
        options.PredictionType {mustBeTextScalar,mustBeMember(options.PredictionType,["numeric","labels"])}="numeric"
        options.MaxEvaluations=100000
    end
    originalStream=RandStream.getGlobalStream(); originalState=originalStream.State;
    cleanup=onCleanup(@() restoreStream(originalStream,originalState)); %#ok<NASGU>
    X=patworks.internal.matrix(X); n=size(X,1);
    repeats=double(options.NumRepeats);
    [groups,names]=patworks.explain.internal.groups(options.Groups,size(X,2),options.GroupNames,false);
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.TargetIndex,options.ClassLabel,options.PredictionType);
    labels=gateway.Provenance.OutputKind=="class-label";
    if labels
        valid=isnumeric(y) || islogical(y) || isstring(y) || iscellstr(y) || iscategorical(y);
        if ~valid || ~isvector(y) || numel(y)~=n || any(ismissing(y)) || ...
                isnumeric(y) && (~isreal(y) || any(~isfinite(y)))
            error('patworks:explain:Response','Classification targets need one finite/nonmissing original-type class label per row.');
        end
        y=y(:);
    else
        if ~isnumeric(y) || ~isreal(y) || ~isvector(y) || numel(y)~=n || any(~isfinite(y))
            error('patworks:explain:Response','Y must be one finite numeric target per evaluation row.');
        end
        y=double(y(:));
    end
    weights=options.SampleWeights;
    if ~isempty(weights), weights=patworks.metrics.internal.weights(weights,n); end
    evaluator=patworks.explain.internal.Evaluator(gateway,options.MaxEvaluations,n*(1+numel(groups)*repeats));
    direction=string(options.Direction);
    metric=options.Metric;
    if isa(metric,'function_handle')
        if direction=="auto", error('patworks:explain:Direction','A metric callback needs an explicit ranking direction.'); end
        metricName="callback";
    else
        if string(metric)=="auto"
            metric="rmse"; if labels, metric="accuracy"; end
        end
        definition=patworks.metrics.definition(metric); metricName=definition.Name;
        if (definition.Task=="classification")~=labels
            error('patworks:explain:Metric','Use classification metrics with explicit label mode; numeric responses/class scores require a numeric-target metric or callback.');
        end
        if direction=="auto", direction=definition.Direction; end
    end
    blocks=blockCodes(options.RowBlocks,n);
    permutations=zeros(n,repeats);
    stream=RandStream('mt19937ar','Seed',double(options.Seed));
    for repeat=1:repeats
        order=(1:n).';
        for block=1:max(blocks)
            members=find(blocks==block); order(members)=members(randperm(stream,numel(members)));
        end
        permutations(:,repeat)=order;
    end
    baseline=score(y,evaluator.predict(X),metric,weights);
    perturbed=zeros(numel(groups),repeats);
    for group=1:numel(groups)
        for repeat=1:repeats
            changed=X; changed(:,groups{group})=X(permutations(:,repeat),groups{group});
            perturbed(group,repeat)=score(y,evaluator.predict(changed),metric,weights);
        end
    end
    importance=perturbed-baseline;
    if direction=="maximize", importance=-importance; end
    result=struct('Method',"group-predictor-permutation",'Groups',{groups}, ...
        'GroupNames',names,'BaselineScore',baseline,'PermutedScores',perturbed, ...
        'Importance',importance,'MeanImportance',mean(importance,2), ...
        'StandardDeviation',std(importance,0,2),'VariabilityKind',"repeat-standard-deviation", ...
        'Metric',metricName,'Direction',direction,'RowPermutations',permutations, ...
        'Seed',double(options.Seed),'Work',evaluator.work(),'Provenance',gateway.Provenance);
end
function value=score(y,prediction,metric,weights)
    if isa(metric,'function_handle')
        if isempty(weights), value=metric(y,prediction); else, value=metric(y,prediction,weights); end
    else
        value=patworks.metrics.evaluate(y,prediction,Metric=metric,SampleWeights=weights);
    end
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value)
        error('patworks:explain:Metric','The metric must return a finite real numeric scalar.');
    end
    value=double(value);
end
function blocks=blockCodes(value,n)
    if isempty(value), blocks=ones(n,1); return; end
    if ~(isnumeric(value) || islogical(value) || isstring(value) || iscellstr(value) || iscategorical(value)) || ...
            ~isvector(value) || numel(value)~=n || any(ismissing(value)) || ...
            isnumeric(value) && (~isreal(value) || any(~isfinite(value)))
        error('patworks:explain:RowBlocks','RowBlocks needs one finite/nonmissing block label per row.');
    end
    [~,~,blocks]=unique(value(:));
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end

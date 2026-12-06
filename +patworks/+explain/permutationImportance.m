function result=permutationImportance(model,X,y,options)
    %permutationImportance - How much a model's error grows when spectral regions are shuffled
    %   R = patworks.explain.permutationImportance(MODEL, X, Y) shuffles each
    %   variable (or each group of variables) of the held-out spectra X between
    %   samples, predicts again with the complete fitted model and reports how
    %   much the score worsens. A large positive value means the model relies
    %   on that region; near zero means it does not. Use it on a test set to
    %   see which regions a fitted model needs; use permutationShapley for why
    %   one sample got its prediction, and patworks.plot.importance for the
    %   fast PLS-specific VIP and selectivity ratio.
    %
    %   Inputs:
    %       MODEL - fitted model or Pipeline, or a PredictionGateway
    %       X, Y  - held-out raw spectra (numeric) and their responses (or
    %               class labels with PredictionType="labels")
    %
    %   Options:
    %       VariableGroups  - cell array of column-index vectors shuffled
    %                         together, e.g. one per band; may cover part of
    %                         the spectrum, no overlaps ([] = each column)
    %       VariableGroupNames - one label per group ("group_1", ...)
    %       NumRepeats      - shuffles per group (10)
    %       Seed            - seed of the shuffles; the global stream is not
    %                         changed (2300)
    %       Scoring         - "auto" (default: "rmse", or "accuracy" for
    %                         labels), a patworks.metrics name, or @(y, yhat)
    %       Direction       - "auto" (from the metric), "minimize" or
    %                         "maximize"; required for a callback Scoring
    %       SampleWeights   - weights passed to the metric ([])
    %       RowBlocks       - one block label per row; shuffles stay within a
    %                         block, e.g. a batch ([] = one block)
    %       PredictionType  - "numeric" (default) or "labels"
    %       Response, ClassLabel, Metadata - choose the output and pass
    %                         metadata, as in PredictionGateway
    %       MaxEvaluations  - limit on predicted rows, checked before any work
    %                         (100000)
    %
    %   Result (struct):
    %       MeanImportance    - groups-by-1 mean score change (positive = worse)
    %       StandardDeviation - spread over the repeats (not a confidence interval)
    %       Importance        - groups-by-NumRepeats changes
    %       BaselineScore, PermutedScores, Scoring (also as Metric), Direction,
    %       VariableGroups, VariableGroupNames (also as Groups, GroupNames),
    %       RowPermutations, Seed, Work, Provenance
    %
    %   Notes:
    %       Correlated variables share importance: shuffling one wavelength
    %       of a broad band changes little. Shuffle whole bands with VariableGroups.
    %       Guide: docs/EXPLAINABILITY.md.
    %       TargetIndex= is a deprecated alias of Response= (warns once per session).
    %       Groups= is a deprecated alias of VariableGroups= (warns once per session).
    %       GroupNames= is a deprecated alias of VariableGroupNames= (warns once per session).
    %       Metric= is a deprecated alias of Scoring= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       edges = round(linspace(1, d.NumVariables + 1, 9));
    %       bands = arrayfun(@(k) edges(k):edges(k+1)-1, 1:8, UniformOutput=false);
    %       R = patworks.explain.permutationImportance(model, test.X, test.Y, VariableGroups=bands, NumRepeats=5);
    %       disp(table(R.VariableGroupNames, R.MeanImportance, R.StandardDeviation))
    %       [fig, ~] = patworks.explain.plotImportance(R, Visible="off");
    %       close(fig);
    %
    %   See also patworks.explain.plotImportance, patworks.explain.permutationShapley,
    %   patworks.explain.PredictionGateway, patworks.plot.importance
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        y
        options.VariableGroups = []
        options.Groups   % deprecated alias of VariableGroups
        options.VariableGroupNames = []
        options.GroupNames   % deprecated alias of VariableGroupNames
        options.NumRepeats (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=10
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)}=2300
        options.RowBlocks=[]
        options.Scoring = "auto"
        options.Metric   % deprecated alias of Scoring
        options.Direction {mustBeTextScalar,mustBeMember(options.Direction,["auto","minimize","maximize"])}="auto"
        options.SampleWeights=[]
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
        options.Response = []
        options.TargetIndex   % deprecated alias of Response
        options.ClassLabel=[]
        options.PredictionType {mustBeTextScalar,mustBeMember(options.PredictionType,["numeric","labels"])}="numeric"
        options.MaxEvaluations=100000
    end
    options = patworks.internal.deprecatedOption(options, "Metric", "Scoring", "patworks.explain.permutationImportance", "auto");
    options = patworks.internal.deprecatedOption(options, "GroupNames", "VariableGroupNames", "patworks.explain.permutationImportance", []);
    options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.explain.permutationImportance", []);
    options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.explain.permutationImportance", []);
    originalStream=RandStream.getGlobalStream(); originalState=originalStream.State;
    cleanup=onCleanup(@() restoreStream(originalStream,originalState)); %#ok<NASGU>
    X=patworks.internal.matrix(X); n=size(X,1);
    repeats=double(options.NumRepeats);
    [groups,names]=patworks.explain.internal.groups(options.VariableGroups,size(X,2),options.VariableGroupNames,false);
    gateway=patworks.explain.internal.gateway(model,options.Metadata,options.Response,options.ClassLabel,options.PredictionType);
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
    metric=options.Scoring;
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
        'GroupNames',names,'VariableGroups',{groups},'VariableGroupNames',names, ...
        'BaselineScore',baseline,'PermutedScores',perturbed, ...
        'Importance',importance,'MeanImportance',mean(importance,2), ...
        'StandardDeviation',std(importance,0,2),'VariabilityKind',"repeat-standard-deviation", ...
        'Metric',metricName,'Scoring',metricName,'Direction',direction,'RowPermutations',permutations, ...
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

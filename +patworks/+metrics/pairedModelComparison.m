function result = pairedModelComparison(a,b,options)
    %pairedModelComparison - Compare two models on the same held-out samples
    %   R = patworks.metrics.pairedModelComparison(A, B) pairs the held-out
    %   predictions of a baseline A and a candidate B sample by sample and
    %   split by split, and reports both models' RMSE, MAE, bias, SEP, Syx and
    %   slope with the differences B - A. Use it to decide whether a new model
    %   (more LVs, other preprocessing) is really better than the current one;
    %   comparing two separately computed RMSECVs ignores that both were
    %   measured on the same samples.
    %
    %   Inputs:
    %       A, B - two completed crossValidate or nestedValidate results on the
    %              same splits (same Splits/FoldIDs), or two tables with columns
    %              SampleID, Observed and Predicted (optional SpecimenID, Batch,
    %              Weight; row order may differ)
    %
    %   Options:
    %       ModelNames          - names of A and B (default ["Baseline" "Candidate"])
    %       ResponseNames       - one name per response (default "Response 1", ...)
    %       SampleInfo          - table with one row per original sample: unique
    %                             SampleID, optional SpecimenID and Batch (default:
    %                             identical row order assumed)
    %       CandidateSampleInfo - the same for B when its rows are in another order
    %       NumBootstraps       - cluster-bootstrap draws for intervals of the
    %                             differences (default 0: none)
    %       BootstrapUnit       - "specimen" or "batch": the independent unit that
    %                             is resampled; required with NumBootstraps
    %       Confidence          - interval level (default 0.95)
    %       Seed                - seed of the local bootstrap stream (default 2300)
    %
    %   Result:
    %       Summary      - one row per response: Pairs, RMSE_A, RMSE_B, DeltaRMSE,
    %                      MAE_A, MAE_B, DeltaMAE, Bias_A, Bias_B, DeltaBias, SEP_*,
    %                      Syx_*, Slope_*, MissingPairs, ZeroWeightPairs
    %       BySpecimen, ByBatch - the same per specimen / batch (when given)
    %       Intervals    - percentile limits of DeltaRMSE, DeltaMAE, DeltaBias
    %       Appearances  - every paired held-out prediction (Observed,
    %                      PredictionA, PredictionB, Weight, Included)
    %       Coverage     - every original sample with its number of test appearances
    %
    %   Notes:
    %       Negative DeltaRMSE and DeltaMAE favour B. Bias is prediction minus
    %       reference. RMSE here pools all held-out predictions, like
    %       crossValidate's default Score (pooled RMSECV); it differs from a
    %       Score with Aggregation="mean-fold". Intervals are conditional on
    %       these two fitted models; resample
    %       the unit that is really independent (specimen or batch).
    %       See docs/PAIRED_MODEL_COMPARISON.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       pls3 = patworks.regression.PLS(NumComponents=3);
    %       pls5 = patworks.regression.PLS(NumComponents=5);
    %       a = patworks.modelSelection.crossValidate(pls3, cal.X, cal.Y, FoldIDs=folds, NJobs=1);
    %       b = patworks.modelSelection.crossValidate(pls5, cal.X, cal.Y, FoldIDs=folds, NJobs=1);
    %       r = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV" "5 LV"]);
    %       patworks.plot.comparison(r);
    %
    %   See also regressionStatistics, patworks.plot.comparison,
    %       patworks.modelSelection.crossValidate, patworks.validation.writePairedModelReport
    arguments
        a
        b
        options.SampleInfo table = table()
        options.CandidateSampleInfo table = table()
        options.ModelNames string = ["Baseline","Candidate"]
        options.ResponseNames string = strings(0,1)
        options.NumBootstraps (1,1) double {mustBeInteger,mustBeNonnegative,mustBeFinite} = 0
        options.BootstrapUnit (1,1) string {mustBeMember(options.BootstrapUnit,["","specimen","batch"])} = ""
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    external = istable(a) && istable(b);
    if external
        if width(options.SampleInfo)>0 || width(options.CandidateSampleInfo)>0
            error('patworks:metrics:PairIdentity','Put the row identities in each external prediction table.');
        end
        baseline = externalEvidence(a);
        candidate = externalEvidence(b);
        source = "external predictions";
        identity = "SampleID";
    elseif isstruct(a) && isscalar(a) && isstruct(b) && isscalar(b)
        infoB = options.CandidateSampleInfo;
        if width(infoB)==0
            infoB = options.SampleInfo;
        elseif width(options.SampleInfo)==0
            error('patworks:metrics:PairIdentity','CandidateSampleInfo requires the baseline SampleInfo.');
        end
        baseline = validationEvidence(a,options.SampleInfo);
        candidate = validationEvidence(b,infoB);
        identity = "SampleID";
        if width(options.SampleInfo)==0, identity = "original row indices"; end
        source = "cross-validation";
    else
        error('patworks:metrics:PairEvidence','Supply two validation results or two external prediction tables.');
    end
    rowBinA = matchSamples(baseline.Info,candidate.Info);
    splitBinA = matchSplits(baseline.Splits,candidate.Splits,rowBinA);
    keysA = [baseline.Fold baseline.Rows];
    keysB = [splitBinA(candidate.Fold) rowBinA(candidate.Rows)];
    [found,order] = ismember(keysA,keysB,'rows');
    if ~all(found) || size(keysA,1)~=size(keysB,1)
        error('patworks:metrics:PairAlignment','The runs contain different held-out appearances.');
    end
    if ~isequaln(baseline.Y,candidate.Y(order,:)) || ~isequal(baseline.W,candidate.W(order))
        error('patworks:metrics:PairAlignment','Paired references and evaluation weights must agree.');
    end
    names = options.ResponseNames(:);
    q = size(baseline.Y,2);
    if isempty(names), names = "Response "+(1:q)'; end
    names = distinctNames(names,q,"responses");
    models = distinctNames(options.ModelNames,2,"models");
    rows = baseline.Rows;
    count = numel(rows);
    rowAinB = zeros(height(baseline.Info),1);
    rowAinB(rowBinA) = (1:numel(rowBinA))';
    coverage = addvars(baseline.Info,(1:height(baseline.Info))',rowAinB, ...
        accumarray(rows,1,[height(baseline.Info) 1]),'NewVariableNames', ...
        {'OriginalRowA','OriginalRowB','TestAppearances'});
    entries = coverage(rows,:);
    entries.TestAppearances = [];
    entries.Split = baseline.Fold;
    entries.CandidateSplit = candidate.Fold(order);
    if isfield(baseline.Splits,'Repeat'), entries.Repeat=reshape([baseline.Splits(baseline.Fold).Repeat],[],1); end
    if isfield(baseline.Splits,'Fold'), entries.FoldInRepeat=reshape([baseline.Splits(baseline.Fold).Fold],[],1); end
    entries = repmat(entries,q,1);
    entries.Response = reshape(repelem(names,count),[],1);
    entries.Observed = baseline.Y(:);
    entries.PredictionA = baseline.P(:);
    aligned = candidate.P(order,:);
    entries.PredictionB = aligned(:);
    entries.Weight = repmat(baseline.W,q,1);
    entries.Included = isfinite(entries.Observed) & isfinite(entries.PredictionA) & ...
        isfinite(entries.PredictionB) & entries.Weight>0;

    result = struct('ModelNames',models,'ResponseNames',names,'Source',source, ...
        'Identity',identity,'Coverage',coverage,'Appearances',entries, ...
        'Summary',groupSummary(entries,""),'BySpecimen',groupSummary(entries,"SpecimenID"), ...
        'ByBatch',groupSummary(entries,"Batch"),'Intervals',table(), ...
        'NumBootstraps',options.NumBootstraps,'BootstrapUnit',options.BootstrapUnit, ...
        'Confidence',options.Confidence,'Seed',options.Seed);
    if options.NumBootstraps>0 || options.BootstrapUnit~=""
        result.Intervals = pairedIntervals(entries,result.Summary,options);
    end
end

function e = externalEvidence(t)
    required = ["SampleID","Observed","Predicted"];
    if height(t)==0 || ~all(ismember(required,t.Properties.VariableNames))
        error('patworks:metrics:PairEvidence','An external table needs SampleID, Observed and Predicted.');
    end
    n = height(t);
    e.Info = sampleInfo(t,n);
    e.Rows = (1:n)';
    e.Fold = ones(n,1);
    e.Splits = [];
    e.Y = responseMatrix(t.Observed,n);
    e.P = responseMatrix(t.Predicted,n);
    if ~isequal(size(e.Y),size(e.P))
        error('patworks:metrics:PairEvidence','Each observation needs one prediction per response.');
    end
    w = [];
    if ismember('Weight',t.Properties.VariableNames), w=t.Weight; end
    e.W = weights(w,n);
end

function e = validationEvidence(cv,info)
    required = {'TestCounts','PooledSampleIndices','PooledTruth','PooledPredictions'};
    if ~all(isfield(cv,required)) || ...
            ~(isfield(cv,'OuterSplits') || isfield(cv,'Splits'))
        error('patworks:metrics:PairEvidence', ...
            'Supply a completed run retaining outer splits, references and held-out predictions.');
    end
    if isfield(cv,'Scoring') && scoringTask(cv.Scoring)=="classification"
        error('patworks:metrics:PairEvidence', ...
            'Supply continuous regression results (compare classifiers with pairedClassifierComparison).');
    end
    n = numel(cv.TestCounts);
    if isfield(cv,'OuterSplits'), splits=cv.OuterSplits; else, splits=cv.Splits; end
    [e.Splits,counts] = patworks.modelSelection.internal.validateSplits(splits,n);
    e.Rows = vertcat(e.Splits.TestIndices);
    if ~isequal(counts,double(cv.TestCounts(:))) || ...
            ~isequal(e.Rows,double(cv.PooledSampleIndices(:)))
        error('patworks:metrics:PairAlignment','Pooled row indices or coverage disagree with the retained split.');
    end
    for field = ["TrainIndices","TestIndices"]
        if isfield(cv,field) && ~isempty(cv.(field))
            stored = cv.(field);
            if ~iscell(stored) || ~isequal(reshape(stored,1,[]),{e.Splits.(field)})
                error('patworks:metrics:PairAlignment','Stored %s disagree with the split memberships.',field);
            end
        end
    end
    e.Info = sampleInfo(info,n);
    if isfield(cv,'Groups') && ~isempty(cv.Groups)
        e.Info.Group = idColumn(cv.Groups,n,"Groups");
    end
    lengths = arrayfun(@(s)numel(s.TestIndices),e.Splits);
    e.Fold = reshape(repelem(1:numel(lengths),lengths),[],1);
    m = numel(e.Rows);
    e.Y = responseMatrix(cv.PooledTruth,m);
    e.P = responseMatrix(cv.PooledPredictions,m);
    if ~isequal(size(e.Y),size(e.P))
        error('patworks:metrics:PairEvidence','Prediction and reference matrices must have the same size.');
    end
    if isfield(cv,'OutOfFoldPredictions') && ~isempty(cv.OutOfFoldPredictions)
        ordered=responseMatrix(cv.OutOfFoldPredictions,n);
        if any(counts~=1) || ~isequaln(ordered(e.Rows,:),e.P)
            error('patworks:metrics:PairAlignment','Out-of-fold and pooled predictions disagree.');
        end
    end
    if isfield(cv,'SplitPredictions') && ~isempty(cv.SplitPredictions)
        if ~iscell(cv.SplitPredictions) || numel(cv.SplitPredictions)~=numel(e.Splits)
            error('patworks:metrics:PairAlignment','Expected one prediction array per split.');
        end
        parts = cellfun(@(p)size(p,1),cv.SplitPredictions);
        if ~isequal(parts(:),lengths(:)) || ~isequaln(e.P,double(vertcat(cv.SplitPredictions{:})))
            error('patworks:metrics:PairAlignment','Pooled and per-split predictions disagree.');
        end
    end
    w = [];
    if isfield(cv,'PooledWeights'), w=cv.PooledWeights; end
    e.W = weights(w,m);
    % Every appearance of one physical scan comes from the same Y and W.
    if any(counts>1)
        [~,first,scan] = unique(e.Rows);
        if ~isequaln(e.Y,e.Y(first(scan),:)) || ~isequal(e.W,e.W(first(scan)))
            error('patworks:metrics:PairAlignment','A repeated scan has inconsistent references or weights.');
        end
    end
end

function values = responseMatrix(values,n)
    if ~isnumeric(values) || ~isreal(values) || ~ismatrix(values) || ...
            issparse(values) || isempty(values) || size(values,1)~=n || any(isinf(values),'all')
        error('patworks:metrics:PairEvidence','Use a dense real response matrix with finite values or NaNs.');
    end
    values = double(values);
end

function value = weights(value,n)
    if isempty(value)
        value = ones(n,1);
    elseif ~isnumeric(value) || ~isreal(value) || ~isvector(value) || numel(value)~=n || ...
            any(~isfinite(value) | value<0)
        error('patworks:metrics:PairAlignment','Expected one finite nonnegative weight per appearance.');
    else
        value = double(value(:));
    end
end

function names = distinctNames(names,n,kind)
    names = names(:);
    if numel(names)~=n || any(ismissing(names) | strlength(strtrim(names))==0) || numel(unique(names))~=n
        error('patworks:metrics:PairNames','Supply %d distinct nonempty names for the %s.',n,kind);
    end
end

function t = sampleInfo(source,n)
    if width(source)==0
        t = table(string((1:n)'),'VariableNames',{'SampleID'});
        return
    end
    if ~ismember('SampleID',source.Properties.VariableNames) || height(source)~=n
        error('patworks:metrics:PairIdentity','Supply a SampleID for each original observation.');
    end
    t = table;
    columns = intersect(["SampleID","SpecimenID","Batch"],source.Properties.VariableNames,'stable');
    for name = reshape(columns,1,[])
        t.(name) = idColumn(source.(name),n,name);
    end
    if numel(unique(t.SampleID))~=n
        error('patworks:metrics:PairIdentity','SampleID must uniquely identify every original scan.');
    end
end

function id = idColumn(value,n,name)
    id = patworks.internal.rowIdentifierStrings(value,n,name,'patworks:metrics:PairIdentity');
end

function map = matchSamples(a,b)
    [found,map] = ismember(b.SampleID,a.SampleID);
    if height(a)~=height(b) || ~all(found) || ~isequal(a.Properties.VariableNames,b.Properties.VariableNames)
        error('patworks:metrics:PairIdentity','Both runs must identify the same original samples and grouping fields.');
    end
    if ~isequal(a(map,:),b)
        error('patworks:metrics:PairIdentity','Specimen, batch or retained group IDs disagree for a matched sample.');
    end
end

function map = matchSplits(a,b,rowsB)
    if isempty(a), map=1; return; end
    if numel(a)~=numel(b) || ~isequal(isfield(a,{'Repeat','Fold'}),isfield(b,{'Repeat','Fold'}))
        error('patworks:metrics:PairSplits','The number of splits or repeat/fold identifiers disagree.');
    end
    rowsA = (1:numel(rowsB))';
    keysA = splitKeys(a,rowsA);
    keysB = splitKeys(b,rowsB);
    if numel(unique(keysA))~=numel(a) || numel(unique(keysB))~=numel(b)
        % Equal test sets can have different history or embargoes.
        keysA = keysA + splitHistory(a,rowsA);
        keysB = keysB + splitHistory(b,rowsB);
    end
    [found,map] = ismember(keysB,keysA);
    if ~all(found) || numel(unique(map))~=numel(a)
        error('patworks:metrics:PairSplits', ...
            'Outer splits differ or are ambiguous. Repeated identical splits need distinct repeat/fold IDs.');
    end
    for j = 1:numel(b)
        left = a(map(j));
        right = b(j);
        if ~isequal(sort(left.TrainIndices),sort(rowsB(right.TrainIndices))) || ...
                ~isequal(gapRows(left,rowsA),gapRows(right,rowsB))
            error('patworks:metrics:PairSplits','Training or embargo memberships differ for the matched test set.');
        end
    end
end

function keys = splitKeys(s,rows)
    keys = strings(numel(s),1);
    for i = 1:numel(s)
        keys(i) = join(string(sort(rows(s(i).TestIndices))),",");
        for field = ["Repeat","Fold"]
            if isfield(s,field)
                id = idColumn(s(i).(field),1,field);
                % Include length so arbitrary user labels cannot collide.
                keys(i) = keys(i)+"|"+strlength(id)+":"+id;
            end
        end
    end
end

function history = splitHistory(s,rows)
    history = strings(numel(s),1);
    for i = 1:numel(s)
        train = sort(rows(s(i).TrainIndices));
        gap = gapRows(s(i),rows);
        history(i) = "|train="+join(string(train),",");
        if ~isempty(gap), history(i)=history(i)+"|gap="+join(string(gap),","); end
    end
end

function gap = gapRows(s,rows)
    gap = zeros(0,1);
    if isfield(s,'GapIndices') && ~isempty(s.GapIndices), gap=sort(rows(s.GapIndices)); end
end

function t = groupSummary(entries,field)
    if field~="" && ~ismember(field,entries.Properties.VariableNames)
        t = table();
        return
    end
    columns = "Response";
    if field~="", columns=[field columns]; end
    [t,~,group] = unique(entries(:,columns),'rows','stable');
    t.Appearances = accumarray(group,1);
    t.UniqueSamples = accumarray(group,entries.OriginalRowA,[],@(x)numel(unique(x)));
    t.Pairs = accumarray(group,double(entries.Included));
    missing = isnan(entries.Observed) | isnan(entries.PredictionA) | isnan(entries.PredictionB);
    t.MissingPairs = accumarray(group,double(missing));
    t.ZeroWeightPairs = t.Appearances-t.MissingPairs-t.Pairs;
    [totals,t.WeightSum] = lossTotals(entries,group,height(t));
    statistics = scores(totals,t.WeightSum);
    t.RMSE_A=statistics(:,1); t.RMSE_B=statistics(:,2); t.DeltaRMSE=t.RMSE_B-t.RMSE_A;
    t.MAE_A=statistics(:,3); t.MAE_B=statistics(:,4); t.DeltaMAE=t.MAE_B-t.MAE_A;
    t.Bias_A=statistics(:,5); t.Bias_B=statistics(:,6); t.DeltaBias=t.Bias_B-t.Bias_A;
    extra = dispersionAndSlope(entries,group,height(t));
    t.SEP_A=extra(:,1); t.SEP_B=extra(:,2); t.DeltaSEP=t.SEP_B-t.SEP_A;
    t.Syx_A=extra(:,3); t.Syx_B=extra(:,4); t.DeltaSyx=t.Syx_B-t.Syx_A;
    t.Slope_A=extra(:,5); t.Slope_B=extra(:,6);
end

function values = dispersionAndSlope(t,group,groupCount)
    values = NaN(groupCount,6);
    keep = t.Included;
    if ~any(keep), return; end
    obs = t.Observed(keep);
    predA = t.PredictionA(keep);
    predB = t.PredictionB(keep);
    w = t.Weight(keep);
    codes = group(keep);
    for g = 1:groupCount
        idx = codes == g;
        if nnz(idx) < 2, continue; end
        yg = obs(idx);
        pa = predA(idx);
        pb = predB(idx);
        wg = w(idx);
        values(g,1) = patworks.metrics.sep(yg,pa,SampleWeights=wg);
        values(g,2) = patworks.metrics.sep(yg,pb,SampleWeights=wg);
        values(g,3) = patworks.metrics.syx(yg,pa,SampleWeights=wg);
        values(g,4) = patworks.metrics.syx(yg,pb,SampleWeights=wg);
        values(g,5) = patworks.metrics.slope(yg,pa,SampleWeights=wg);
        values(g,6) = patworks.metrics.slope(yg,pb,SampleWeights=wg);
    end
end

function [totals,weight] = lossTotals(t,group,groupCount)
    keep = t.Included;
    errA = t.PredictionA(keep)-t.Observed(keep);
    errB = t.PredictionB(keep)-t.Observed(keep);
    w = t.Weight(keep);
    codes = group(keep);
    weight = accumarray(codes,w,[groupCount 1]);
    losses = [errA.^2 errB.^2 abs(errA) abs(errB) errA errB];
    totals = zeros(groupCount,6);
    for j=1:size(losses,2)
        totals(:,j) = accumarray(codes,w.*losses(:,j),[groupCount 1]);
    end
end

function values = scores(totals,weight)
    values = totals./weight;
    values(:,1:2) = sqrt(values(:,1:2));
end

function out = pairedIntervals(entries,summary,options)
    if options.NumBootstraps<2 || options.BootstrapUnit==""
        error('patworks:metrics:PairBootstrap','Specify at least two draws and an independent BootstrapUnit.');
    end
    field = "SpecimenID";
    if options.BootstrapUnit=="batch", field="Batch"; end
    if ~ismember(field,entries.Properties.VariableNames)
        error('patworks:metrics:PairBootstrap','Supply %s identifiers for clustered intervals.',field);
    end
    % A fixed seed gives the same physical-unit draws after reordering.
    [clusters,~,group] = unique(entries.(field));
    k = numel(clusters);
    if k<2, error('patworks:metrics:PairBootstrap','At least two tested independent units are required.'); end
    metrics = ["DeltaRMSE","DeltaMAE","DeltaBias"];
    q = height(summary);
    blocks = zeros(k,7*q);
    represented = zeros(q,1);
    for r=1:q
        subset = entries.Response==summary.Response(r);
        [totals,wsum] = lossTotals(entries(subset,:),group(subset),k);
        blocks(:,7*(r-1)+(1:7)) = [totals wsum];
        represented(r) = nnz(wsum>0);
    end
    B = options.NumBootstraps;
    stream = RandStream('mt19937ar','Seed',options.Seed);
    draws = nan(B,3*q);
    for j=1:B
        % One group multiplicity vector is shared by both models and all
        % responses, carrying repeated holdouts of the same scan together.
        sampled = randi(stream,k,k,1);
        aggregate = reshape(sum(blocks(sampled,:),1),7,q)';
        values = scores(aggregate(:,1:6),aggregate(:,7));
        delta = values(:,2:2:6)-values(:,1:2:5);
        draws(j,:) = delta(:)';
    end
    n = 3*q;
    out = table(repmat(summary.Response,3,1),repelem(metrics',q), ...
        reshape(summary{:,metrics},[],1),nan(n,1),nan(n,1), ...
        repmat(represented,3,1),zeros(n,1),'VariableNames', ...
        {'Response','Metric','Estimate','Lower','Upper','Clusters','ValidReplicates'});
    tail = (1-options.Confidence)/2;
    for i=1:n
        finite = draws(isfinite(draws(:,i)),i);
        if out.Clusters(i)<2, continue; end
        out.ValidReplicates(i) = numel(finite);
        if numel(finite)>=2
            out.Lower(i) = patworks.outliers.internal.linearPercentile(finite,tail);
            out.Upper(i) = patworks.outliers.internal.linearPercentile(finite,1-tail);
        end
    end
end

function task = scoringTask(scoring)
    % The task of a built-in Scoring name, with every alias that
    % patworks.metrics.definition accepts; "" for a custom scorer.
    task = "";
    if ~(ischar(scoring) || (isstring(scoring) && isscalar(scoring)))
        return
    end
    try
        task = patworks.metrics.definition(scoring).Task;
    catch
        task = "";
    end
end

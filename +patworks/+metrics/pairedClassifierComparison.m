function result = pairedClassifierComparison(a,b,options)
    %pairedClassifierComparison - McNemar test of two classifiers on the same held-out samples
    %   R = patworks.metrics.pairedClassifierComparison(A, B) pairs the
    %   held-out class predictions of a baseline A and a candidate B sample
    %   by sample, counts the samples that only one of them classifies
    %   correctly, and tests with McNemar's test whether the two models have
    %   the same error rate. It also reports both models' accuracy, balanced
    %   accuracy and Matthews correlation (MCC) with the differences B - A.
    %   Use it to decide whether a new classifier (other preprocessing, more
    %   LVs, another method) is really better than the current one;
    %   comparing two separately computed accuracies ignores that both were
    %   measured on the same samples. pairedModelComparison is the
    %   counterpart for regression.
    %
    %   Inputs:
    %       A, B - two completed crossValidate (or nestedValidate) results of
    %              classifiers on the same splits, in which every sample is
    %              held out at most once; or two tables with columns
    %              SampleID, Observed and Predicted (optional SpecimenID; one
    %              row per sample, row order may differ)
    %
    %   Options:
    %       SampleInfo - with validation results: a table with one row per
    %                    original sample (the rows of X), a unique SampleID
    %                    and optional SpecimenID, used for both runs (default:
    %                    row numbers, no specimens)
    %       ModelNames - names of A and B (default ["Baseline" "Candidate"])
    %       ClassOrder - class labels in confusion-matrix order (default: the
    %                    sorted union of the labels)
    %
    %   Result:
    %       Summary     - one-row table: Unit ("sample" or "specimen"), Units,
    %                     BothCorrect, OnlyACorrect (b), OnlyBCorrect (c),
    %                     BothWrong, PValueExact, PValueMidP, ChiSquareCC,
    %                     PValueChiSquareCC, Accuracy_A, Accuracy_B,
    %                     DeltaAccuracy, BalancedAccuracy_A, BalancedAccuracy_B,
    %                     DeltaBalancedAccuracy, MCC_A, MCC_B, DeltaMCC
    %       Test        - the same test numbers as a struct (b, c, Discordant,
    %                     PValueExact, PValueMidP, ChiSquareCC,
    %                     PValueChiSquareCC, Method)
    %       Units       - one row per tested unit: ID, Scans, Observed,
    %                     PredictionA, PredictionB, CorrectA, CorrectB
    %       Appearances - every paired held-out scan (SampleID, SpecimenID
    %                     when given, Observed, PredictionA, PredictionB)
    %       ConfusionA, ConfusionB, ClassOrder - unit confusion matrices
    %                     (true classes in rows)
    %       ModelNames, Unit, Source, Identity
    %
    %   Test (McNemar 1947, Psychometrika 12, 153-157):
    %       b = units only A classifies correctly, c = units only B does. Under
    %       the null hypothesis of equal error rates each of the n = b + c
    %       discordant units is equally likely to favour either model, so
    %       min(b, c) ~ Binomial(n, 1/2).
    %       PValueExact = min(1, 2*P(X <= min(b,c))), the exact conditional
    %                     test (two-sided)
    %       PValueMidP  = 2*P(X <= min(b,c)) - P(X = min(b,c)), the mid-p
    %                     variant recommended by Fagerland, Lydersen and Laake
    %                     (2013, BMC Med. Res. Methodol. 13, 91): the exact
    %                     test is conservative, the mid-p test keeps the
    %                     nominal level closely
    %       ChiSquareCC = max(|b - c| - 1, 0)^2 / (b + c) with continuity
    %                     correction (Edwards 1948), and its chi-square (1 df)
    %                     p-value, for reference only (NaN when b + c = 0)
    %       With no discordant unit both exact p-values are 1.
    %
    %   Notes:
    %       Independent units. The test assumes the units are independent.
    %       A sample that is held out several times (repeated or Monte-Carlo
    %       cross-validation) gives correlated predictions, so a validation
    %       result in which any sample is tested more than once is refused
    %       (patworks:metrics:RepeatedAppearances): compare the runs of one
    %       repeat, or aggregate each sample's predictions yourself (e.g. a
    %       majority vote) into a table with SampleID, Observed and
    %       Predicted. Samples that are never held out are left out.
    %       Specimens. When SpecimenID is given, replicate scans of one
    %       specimen are not independent either, so the unit is the
    %       specimen: its prediction is the class most of its scans get (a
    %       tie gives no class and counts as wrong), and accuracy, balanced
    %       accuracy, MCC and the test are computed over specimens. All
    %       scans of a specimen must share one true class.
    %       Not assigned. A missing or empty prediction (a strict SIMCA
    %       model that assigns no class) counts as wrong and as an extra
    %       predicted class with no members in MCC.
    %       Splits. Two validation results must use the same splits (same
    %       training and test rows per fold), so that only the models differ.
    %       The test is conditional on these two fitted model types and
    %       this calibration set; MCC is NaN when it is undefined (see
    %       matthewsCorrelation). See docs/PAIRED_MODEL_COMPARISON.md.
    %
    %   Example:
    %       d = patworks.datasets.load("iris"); y = string(d.classLabels());
    %       folds = mod((0:numel(y)-1).', 5) + 1;
    %       a = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=1), d.X, y, FoldIDs=folds, NJobs=1);
    %       b = patworks.modelSelection.crossValidate(patworks.classification.PLSDA(NumComponents=3), d.X, y, FoldIDs=folds, NJobs=1);
    %       r = patworks.metrics.pairedClassifierComparison(a, b, ModelNames=["1 LV" "3 LV"]);
    %       disp(r.Summary(:, ["OnlyACorrect" "OnlyBCorrect" "PValueMidP" "DeltaAccuracy" "DeltaMCC"]))
    %
    %   See also pairedModelComparison, matthewsCorrelation, accuracy,
    %       balancedAccuracy, patworks.modelSelection.crossValidate
    arguments
        a
        b
        options.SampleInfo table = table()
        options.ModelNames string = ["Baseline","Candidate"]
        options.ClassOrder = []
    end
    names = options.ModelNames(:);
    if numel(names)~=2 || any(ismissing(names) | strlength(strtrim(names))==0) || names(1)==names(2)
        error('patworks:metrics:PairNames','Supply 2 distinct nonempty names for the models.');
    end
    if istable(a) && istable(b)
        if width(options.SampleInfo)>0
            error('patworks:metrics:PairIdentity','Put the row identities in each external prediction table.');
        end
        baseline = externalEvidence(a);
        candidate = externalEvidence(b);
        source = "external predictions";
        identity = "SampleID";
    elseif isstruct(a) && isscalar(a) && isstruct(b) && isscalar(b)
        baseline = validationEvidence(a,options.SampleInfo);
        candidate = validationEvidence(b,options.SampleInfo);
        if ~isequal(baseline.SplitKey,candidate.SplitKey)
            error('patworks:metrics:PairSplits', ...
                'Both runs must use the same splits (the same training and test rows in every fold).');
        end
        source = "cross-validation";
        identity = "SampleID";
        if width(options.SampleInfo)==0, identity = "original row indices"; end
    else
        error('patworks:metrics:PairEvidence','Supply two validation results or two external prediction tables.');
    end
    % Pair the scans by SampleID.
    [found,order] = ismember(baseline.Info.SampleID,candidate.Info.SampleID);
    if ~all(found) || height(baseline.Info)~=height(candidate.Info)
        error('patworks:metrics:PairAlignment','The runs contain different held-out samples.');
    end
    hasSpecimen = ismember('SpecimenID',baseline.Info.Properties.VariableNames);
    if hasSpecimen ~= ismember('SpecimenID',candidate.Info.Properties.VariableNames) || ...
            (hasSpecimen && ~isequal(baseline.Info.SpecimenID,candidate.Info.SpecimenID(order)))
        error('patworks:metrics:PairIdentity','Specimen IDs disagree for a matched sample.');
    end
    if ~isequal(baseline.Observed,candidate.Observed(order))
        error('patworks:metrics:PairAlignment','Paired true classes must agree.');
    end
    scans = baseline.Info;
    scans.Observed = baseline.Observed;
    scans.PredictionA = baseline.Predicted;
    scans.PredictionB = candidate.Predicted(order);

    % The independent unit: the sample, or the specimen.
    if hasSpecimen
        unit = "specimen";
        [ids,~,group] = unique(scans.SpecimenID,'stable');
        count = numel(ids);
        observed = strings(count,1); predA = observed; predB = observed;
        scanCount = accumarray(group,1);
        for k = 1:count
            rows = group==k;
            truth = unique(scans.Observed(rows));
            if ~isscalar(truth)
                error('patworks:metrics:PairIdentity', ...
                    'All scans of specimen %s must have the same true class.',ids(k));
            end
            observed(k) = truth;
            predA(k) = majority(scans.PredictionA(rows));
            predB(k) = majority(scans.PredictionB(rows));
        end
    else
        unit = "sample";
        ids = scans.SampleID;
        observed = scans.Observed;
        predA = scans.PredictionA;
        predB = scans.PredictionB;
        scanCount = ones(numel(ids),1);
    end
    correctA = predA==observed;
    correctB = predB==observed;
    units = table(ids,scanCount,observed,predA,predB,correctA,correctB,'VariableNames', ...
        {'ID','Scans','Observed','PredictionA','PredictionB','CorrectA','CorrectB'});

    test = mcnemar(nnz(correctA & ~correctB),nnz(~correctA & correctB));
    classes = classOrder(options.ClassOrder,[observed;predA;predB]);
    [accA,balA,mccA,confA] = classMetrics(observed,predA,classes);
    [accB,balB,mccB,confB] = classMetrics(observed,predB,classes);
    summary = table(unit,numel(ids),nnz(correctA & correctB),test.b,test.c, ...
        nnz(~correctA & ~correctB),test.PValueExact,test.PValueMidP,test.ChiSquareCC, ...
        test.PValueChiSquareCC,accA,accB,accB-accA,balA,balB,balB-balA,mccA,mccB,mccB-mccA, ...
        'VariableNames',{'Unit','Units','BothCorrect','OnlyACorrect','OnlyBCorrect','BothWrong', ...
        'PValueExact','PValueMidP','ChiSquareCC','PValueChiSquareCC','Accuracy_A','Accuracy_B', ...
        'DeltaAccuracy','BalancedAccuracy_A','BalancedAccuracy_B','DeltaBalancedAccuracy', ...
        'MCC_A','MCC_B','DeltaMCC'});
    result = struct('ModelNames',names,'Unit',unit,'Source',source,'Identity',identity, ...
        'Summary',summary,'Test',test,'Units',units,'Appearances',scans, ...
        'ConfusionA',confA,'ConfusionB',confB,'ClassOrder',classes);
end

function e = externalEvidence(t)
    required = ["SampleID","Observed","Predicted"];
    if height(t)==0 || ~all(ismember(required,t.Properties.VariableNames))
        error('patworks:metrics:PairEvidence','An external table needs SampleID, Observed and Predicted.');
    end
    n = height(t);
    e.Info = sampleInfo(t,n,true);
    e.Observed = labelColumn(t.Observed,n,false);
    e.Predicted = labelColumn(t.Predicted,n,true);
    e.SplitKey = "";
end

function e = validationEvidence(cv,info)
    required = {'TestCounts','PooledSampleIndices','PooledTruth','PooledPredictions'};
    if ~all(isfield(cv,required)) || ~(isfield(cv,'OuterSplits') || isfield(cv,'Splits'))
        error('patworks:metrics:PairEvidence', ...
            'Supply a completed run retaining outer splits, references and held-out predictions.');
    end
    if isfield(cv,'Scoring') && scoringTask(cv.Scoring)=="regression"
        error('patworks:metrics:PairEvidence', ...
            'Supply classification results (compare regression models with pairedModelComparison).');
    end
    n = numel(cv.TestCounts);
    counts = double(cv.TestCounts(:));
    repeated = find(counts>1,1);
    if ~isempty(repeated)
        error('patworks:metrics:RepeatedAppearances', ...
            ['Sample %d is held out %d times (repeated cross-validation). Its predictions are not ' ...
             'independent, so McNemar''s test needs one prediction per sample: compare the runs of ' ...
             'one repeat, or aggregate each sample''s predictions (e.g. majority vote) into a ' ...
             'table with SampleID, Observed and Predicted.'],repeated,counts(repeated));
    end
    if isfield(cv,'OuterSplits'), splits = cv.OuterSplits; else, splits = cv.Splits; end
    [splits,coverage] = patworks.modelSelection.internal.validateSplits(splits,n);
    rows = vertcat(splits.TestIndices);
    if ~isequal(coverage,counts) || ~isequal(rows,double(cv.PooledSampleIndices(:)))
        error('patworks:metrics:PairAlignment','Pooled row indices or coverage disagree with the retained split.');
    end
    m = numel(rows);
    info = sampleInfo(info,n,false);
    e.Info = info(rows,:);
    e.Observed = labelColumn(cv.PooledTruth,m,false);
    e.Predicted = labelColumn(cv.PooledPredictions,m,true);
    % The splits as a canonical key: test and training rows of each fold,
    % in sorted fold order, so relabelled folds still match.
    keys = strings(numel(splits),1);
    for k = 1:numel(splits)
        keys(k) = join(string(sort(splits(k).TestIndices)),",") + "|" + ...
            join(string(sort(splits(k).TrainIndices)),",");
    end
    e.SplitKey = sort(keys);
end

function t = sampleInfo(source,n,external)
    if width(source)==0
        t = table(string((1:n)'),'VariableNames',{'SampleID'});
        return
    end
    if ~ismember('SampleID',source.Properties.VariableNames) || height(source)~=n
        error('patworks:metrics:PairIdentity','Supply a SampleID for each original observation.');
    end
    t = table;
    t.SampleID = idColumn(source.SampleID,n,"SampleID");
    if ismember('SpecimenID',source.Properties.VariableNames)
        t.SpecimenID = idColumn(source.SpecimenID,n,"SpecimenID");
    end
    if numel(unique(t.SampleID))~=n
        if external
            error('patworks:metrics:RepeatedAppearances', ...
                ['Each SampleID may appear once: repeated predictions of one sample are not ' ...
                 'independent. Aggregate them (e.g. majority vote) first.']);
        end
        error('patworks:metrics:PairIdentity','SampleID must uniquely identify every original scan.');
    end
end

function id = idColumn(value,n,name)
    id = patworks.internal.rowIdentifierStrings(value,n,name,'patworks:metrics:PairIdentity');
end

function labels = labelColumn(value,n,allowMissing)
    % Class labels as text; a missing or empty prediction is "" (no class).
    if iscategorical(value) || isstring(value) || iscellstr(value) || ischar(value)
        if ischar(value), value = cellstr(value); end
        if ~isvector(value) || numel(value)~=n
            error('patworks:metrics:PairEvidence','Expected one class label per held-out sample.');
        end
        labels = string(value(:));
    elseif (isnumeric(value) || islogical(value)) && isreal(value) && isvector(value) && numel(value)==n
        labels = string(value(:));
    else
        error('patworks:metrics:PairEvidence', ...
            'Use one numeric, logical, string, cell-string or categorical class label per held-out sample.');
    end
    missing = ismissing(labels) | strlength(labels)==0 | (labels=="NaN" & isnumeric(value));
    if any(missing)
        if ~allowMissing
            error('patworks:metrics:PairEvidence','Every held-out sample needs a true class.');
        end
        labels(missing) = "";
    end
end

function label = majority(labels)
    % The most frequent label; a tie gives "" (no class).
    [values,~,index] = unique(labels);
    votes = accumarray(index,1);
    best = find(votes==max(votes));
    if isscalar(best)
        label = values(best);
    else
        label = "";
    end
end

function classes = classOrder(requested,labels)
    present = unique(labels(strlength(labels)>0),'sorted');
    if isempty(requested)
        classes = present;
    else
        if ~isvector(requested)
            error('patworks:metrics:ClassOrder','ClassOrder must be a vector of class labels.');
        end
        classes = string(requested(:));
        if numel(unique(classes))~=numel(classes)
            error('patworks:metrics:ClassOrder','ClassOrder must contain unique labels.');
        end
        if ~all(ismember(present,classes))
            error('patworks:metrics:UnknownClass','ClassOrder must include every true and predicted label.');
        end
    end
    if any(strlength(labels)==0)
        classes = [classes; ""];     % no class assigned
    end
end

function [acc,balanced,mcc,counts] = classMetrics(truth,predicted,classes)
    [acc,details] = patworks.metrics.evaluate(truth,predicted,Metric="accuracy",ClassOrder=classes);
    counts = details.ConfusionMatrix;
    support = sum(counts,2);
    balanced = mean(diag(counts(support>0,support>0))./support(support>0));
    mcc = patworks.metrics.internal.matthewsFromCounts(counts);
end

function test = mcnemar(b,c)
    n = b + c;
    m = min(b,c);
    x = (0:m).';
    % Binomial(n, 1/2) probabilities in logs, exact enough for any n.
    logPmf = gammaln(n+1) - gammaln(x+1) - gammaln(n-x+1) - n*log(2);
    pmf = exp(logPmf);
    tail = sum(pmf);
    exact = min(1,2*tail);
    midP = min(1,2*tail - pmf(end));
    if n>0
        statistic = max(abs(b-c)-1,0)^2/n;
        chiP = erfc(sqrt(statistic/2));
    else
        statistic = NaN;
        chiP = NaN;
    end
    test = struct('b',b,'c',c,'Discordant',n,'PValueExact',exact,'PValueMidP',midP, ...
        'ChiSquareCC',statistic,'PValueChiSquareCC',chiP, ...
        'Method',"McNemar: exact binomial (two-sided), mid-p (Fagerland et al. 2013) and continuity-corrected chi-square");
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

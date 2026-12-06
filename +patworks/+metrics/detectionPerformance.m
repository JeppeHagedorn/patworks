function result = detectionPerformance(isPositive,scores,options)
    %detectionPerformance - Choose a detection threshold and report sensitivity and specificity
    %   R = patworks.metrics.detectionPerformance(ISPOSITIVE, SCORES) takes
    %   one continuous score per observation (larger = more likely positive)
    %   and the true status (logical or 0/1), chooses the threshold that
    %   maximizes Youden's J (sensitivity + specificity - 1) and reports the
    %   outcome at that threshold with ROC and precision-recall curves. Use it
    %   for presence/absence decisions from a detector score (target
    %   detection, spectral similarity, a classifier's probability); use
    %   confusionMatrix for class labels.
    %
    %   R = detectionPerformance(..., Cohort=C) labels every row
    %   (e.g. "calibration" / "test"); the threshold is chosen on the
    %   CalibrationCohort only and then applied unchanged to every cohort.
    %
    %   Options:
    %       Cohort               - cohort of each row, or one name for all rows
    %                              (default "calibration")
    %       CalibrationCohort    - cohort used to choose the threshold
    %                              (default "calibration")
    %       Threshold            - fixed threshold instead of choosing one (default
    %                              none; +Inf calls nothing positive)
    %       MaxFalsePositiveRate - choose the threshold with the highest
    %                              sensitivity whose calibration false-positive
    %                              rate is at most this (default none: Youden's J)
    %       SpecimenIDs          - specimen of each row; adds specimen-level results
    %                              (max callable score, positive if any row is)
    %       CalibrationUnit      - "row" (default) or "specimen": the unit the
    %                              threshold is chosen on (needs SpecimenIDs)
    %       NoCall               - logical mask of indeterminate rows (score may be
    %                              NaN); reported separately (default none)
    %       OriginalRows         - row identifiers kept in R.Rows (default 1:n)
    %
    %   Result:
    %       Threshold       - the threshold used; score >= Threshold is positive
    %       SelectionMethod - "youden", "max-sensitivity-at-fpr" or "fixed"
    %       Summary         - one row per cohort and unit: TP, FP, TN, FN,
    %                         Sensitivity, Specificity, Precision, Coverage,
    %                         DetectedPerPositive, FalseAlarmsPerBlank, ROCArea,
    %                         AveragePrecision
    %       Rows            - one row per observation with its Outcome
    %                         ("TP", "FP", "TN", "FN" or "no-call")
    %       Specimens       - the same per specimen (with SpecimenIDs)
    %       Curves          - per cohort and unit: Points (threshold, counts,
    %                         Recall, FalsePositiveRate, Precision), ROCArea,
    %                         AveragePrecision
    %
    %   Notes:
    %       The calibration cohort needs both positives and negatives unless
    %       Threshold is given. Ties go to the highest threshold. Sensitivity
    %       and Specificity leave no-calls out; DetectedPerPositive and
    %       FalseAlarmsPerBlank divide by all positives / negatives. Keep all
    %       rows of a specimen in one cohort. See docs/DETECTION_PERFORMANCE.md.
    %
    %   Example:
    %       truth = [false(20, 1); true(20, 1)];
    %       scores = [linspace(0, 1, 20)'; linspace(0.6, 1.6, 20)'];
    %       cohort = repmat(["calibration"; "test"], 20, 1);
    %       r = patworks.metrics.detectionPerformance(truth, scores, Cohort=cohort);
    %       disp(r.Summary(:, ["Cohort" "Sensitivity" "Specificity" "ROCArea"]))
    %
    %   See also confusionMatrix, limitOfDetection,
    %       patworks.plotting.DetectionPerformancePlot
    arguments
        isPositive
        scores {mustBeNumeric,mustBeReal,mustBeNonempty}
        options.Cohort = "calibration"
        options.CalibrationCohort (1,1) string = "calibration"
        options.Threshold = []
        options.MaxFalsePositiveRate = []
        options.CalibrationUnit (1,1) string {mustBeMember(options.CalibrationUnit,["row","specimen"])} = "row"
        options.SpecimenIDs = []
        options.NoCall = []
        options.OriginalRows = []
    end
    if ~isvector(scores) || issparse(scores)
        error('patworks:metrics:DetectionScores','Supply one continuous score per observation.');
    end
    scores = double(scores(:));
    n = numel(scores);
    truth = binaryColumn(isPositive,n,'isPositive');
    noCall = false(n,1);
    if ~isempty(options.NoCall)
        noCall = binaryColumn(options.NoCall,n,'NoCall');
    end
    if any(isinf(scores)) || any(isnan(scores) & ~noCall)
        error('patworks:metrics:DetectionScores','NaN scores require an explicit no-call. Infinite scores are invalid.');
    end
    cohorts = textColumn(options.Cohort,'Cohort');
    if isscalar(cohorts), cohorts = repmat(cohorts,n,1); end
    if numel(cohorts)~=n
        error('patworks:metrics:DetectionIdentity','Supply one cohort per observation.');
    end
    original = options.OriginalRows;
    if isempty(original)
        original = (1:n)';
    else
        validateattributes(original,{'numeric'},{'real','finite','integer','positive','vector','numel',n});
        original = double(original(:));
    end
    rows = table(cohorts,original,truth,scores,noCall,'VariableNames', ...
        {'Cohort','OriginalRow','Truth','Score','NoCall'});
    if height(unique(rows(:,{'Cohort','OriginalRow'})))~=n
        error('patworks:metrics:DetectionIdentity','OriginalRows must be unique within each cohort.');
    end
    specimens = table();
    if ~isempty(options.SpecimenIDs)
        ids = textColumn(options.SpecimenIDs,'SpecimenIDs');
        if numel(ids)~=n
            error('patworks:metrics:DetectionIdentity','Supply one specimen identifier per observation.');
        end
        rows.SpecimenID = ids;
        specimens = aggregateSpecimens(rows);
    elseif options.CalibrationUnit=="specimen"
        error('patworks:metrics:DetectionIdentity','Specimen calibration requires SpecimenIDs.');
    end
    level = rows;
    if options.CalibrationUnit=="specimen", level=specimens; end
    [threshold,method] = selectThreshold(level,options);
    rows.Outcome = decisions(rows,threshold);
    populations = {rows};
    units = "row";
    if ~isempty(specimens)
        specimens.Outcome = decisions(specimens,threshold);
        populations{2} = specimens;
        units(2) = "specimen";
    end
    names = unique(cohorts,'stable');
    count = numel(units)*numel(names);
    summaries = cell(count,1);
    curves = cell(count,1);
    for u = 1:numel(units)
        for g = 1:numel(names)
            population = populations{u};
            subset = population(population.Cohort==names(g),:);
            index = (u-1)*numel(names)+g;
            curve = operatingCurve(subset);
            curve.Cohort = names(g);
            curve.Unit = units(u);
            curves{index} = curve;
            summaries{index} = operatingPoint(subset,curve);
        end
    end
    result = struct('Threshold',threshold,'SelectionMethod',method, ...
        'CalibrationCohort',options.CalibrationCohort,'CalibrationUnit',options.CalibrationUnit, ...
        'MaxFalsePositiveRate',options.MaxFalsePositiveRate,'Rows',rows,'Specimens',specimens, ...
        'Summary',vertcat(summaries{:}),'Curves',vertcat(curves{:}));
end

function value = binaryColumn(value,n,name)
    if ~(islogical(value) || isnumeric(value)) || ~isreal(value) || ...
            ~isvector(value) || numel(value)~=n || any(~ismember(value(:),[0 1]))
        error('patworks:metrics:DetectionLabels','%s must contain one logical or 0/1 value per row.',name);
    end
    value = logical(value(:));
end

function labels = textColumn(input,name)
    if ischar(input) && isrow(input), input = string(input); end
    if isnumeric(input) && isreal(input) && all(isfinite(input(:))) && isvector(input)
        if isfloat(input)
            labels = compose("%.17g",double(input(:)));
        else
            labels = string(input(:));
        end
    elseif (isstring(input) || iscategorical(input) || iscellstr(input) || islogical(input)) && isvector(input)
        labels = string(input(:));
    else
        error('patworks:metrics:DetectionIdentity','%s must be a vector of labels.',name);
    end
    if any(ismissing(labels) | strlength(strtrim(labels))==0) || ...
            (iscategorical(input) && any(isundefined(input(:))))
        error('patworks:metrics:DetectionIdentity','%s contains a missing label.',name);
    end
end

function specimens = aggregateSpecimens(rows)
    [id,first,group] = unique(rows.SpecimenID,'stable');
    if any(rows.Cohort~=rows.Cohort(first(group)))
        error('patworks:metrics:DetectionLeakage','All rows of a specimen must share a cohort.');
    end
    count = accumarray(group,1);
    called = accumarray(group,double(~rows.NoCall));
    positive = logical(accumarray(group,double(rows.Truth),[],@max));
    values = rows.Score;
    values(rows.NoCall) = -Inf;
    scores = accumarray(group,values,[],@max);
    scores(called==0) = NaN;
    specimens = table(rows.Cohort(first),id,positive,scores,called==0,count,called,count-called, ...
        'VariableNames',{'Cohort','SpecimenID','Truth','Score','NoCall','Rows','CalledRows','NoCallRows'});
end

function [threshold,method] = selectThreshold(data,o)
    if ~isempty(o.Threshold)
        if ~isempty(o.MaxFalsePositiveRate)
            error('patworks:metrics:DetectionThreshold','Use a fixed threshold or a calibration false-positive cap.');
        end
        validateattributes(o.Threshold,{'numeric'},{'real','scalar','nonnan'});
        threshold = double(o.Threshold);
        method = "fixed";
        return
    end
    calibration = data(data.Cohort==o.CalibrationCohort,:);
    active = calibration.Truth(~calibration.NoCall);
    if ~any(active) || ~any(~active)
        error('patworks:metrics:DetectionCalibration', ...
            'Threshold selection requires callable positives and negatives in the calibration cohort. Alternatively supply Threshold.');
    end
    curve = operatingCurve(calibration);
    points = curve.Points;
    feasible = true(height(points),1);
    if isempty(o.MaxFalsePositiveRate)
        objective = points.Recall-points.FalsePositiveRate;
        method = "youden";
    else
        validateattributes(o.MaxFalsePositiveRate,{'numeric'},{'scalar','real','>=',0,'<=',1,'finite'});
        feasible = points.FalsePositiveRate<=o.MaxFalsePositiveRate;
        objective = points.Recall;
        method = "max-sensitivity-at-fpr";
    end
    best = max(objective(feasible));
    index = find(feasible & objective>=best-8*eps(max(1,abs(best))),1);
    threshold = points.Threshold(index);
end

function curve = operatingCurve(data)
    callable = ~data.NoCall;
    [score,order] = sort(data.Score(callable),'descend');
    truth = data.Truth(callable);
    truth = truth(order);
    ends = find([diff(score)~=0;~isempty(score)]);
    positives = cumsum(truth);
    tp = [0;positives(ends)];
    fp = [0;ends-positives(ends)];
    levels = [Inf;score(ends)];
    nPos = nnz(truth);
    nNeg = numel(truth)-nPos;
    recall = tp./nPos;
    fpr = fp./nNeg;
    precision = tp./(tp+fp);
    curve.Points = table(levels,tp,fp,recall,fpr,precision,'VariableNames', ...
        {'Threshold','TruePositive','FalsePositive','Recall','FalsePositiveRate','Precision'});
    curve.ROCArea = NaN;
    curve.AveragePrecision = NaN;
    if nPos>0 && nNeg>0
        curve.ROCArea = trapz(fpr,recall);
    end
    if nPos>0
        curve.AveragePrecision = sum(diff(recall).*precision(2:end));
    end
end

function outcome = decisions(data,threshold)
    positive = data.Score>=threshold;
    outcome = repmat("TN",height(data),1);
    outcome(positive & data.Truth) = "TP";
    outcome(positive & ~data.Truth) = "FP";
    outcome(~positive & data.Truth) = "FN";
    outcome(data.NoCall) = "no-call";
end

function point = operatingPoint(data,curve)
    total = height(data);
    pos = nnz(data.Truth); neg = total-pos;
    tp = nnz(data.Outcome=="TP"); fp = nnz(data.Outcome=="FP");
    tn = nnz(data.Outcome=="TN"); fn = nnz(data.Outcome=="FN");
    posNC = nnz(data.NoCall & data.Truth); negNC = nnz(data.NoCall & ~data.Truth);
    point = table(curve.Cohort,curve.Unit,total,pos,neg,tp,fp,tn,fn,posNC,negNC, ...
        (total-posNC-negNC)/total,tp/(tp+fn),tn/(tn+fp),tp/(tp+fp), ...
        tp/pos,fp/neg,curve.ROCArea,curve.AveragePrecision,'VariableNames', ...
        {'Cohort','Unit','Total','Positives','Negatives','TP','FP','TN','FN', ...
        'PositiveNoCalls','NegativeNoCalls','Coverage','Sensitivity','Specificity','Precision', ...
        'DetectedPerPositive','FalseAlarmsPerBlank','ROCArea','AveragePrecision'});
end

function assessment = assessMethodPerformance(study,options)
    %assessMethodPerformance - Assess accuracy, precision and range of an analytical method
    %   A = patworks.validation.assessMethodPerformance(T) reads a study table
    %   (or a CSV/XLSX file) with one row per measurement, a numeric Result and
    %   usually a Reference value, and estimates trueness (bias per level,
    %   slope, intercept, linearity), precision (variance components and SD
    %   for scan, repeatability, intermediate and reproducibility scopes),
    %   sensitivity and detection limits from blanks, and compares them with
    %   the limits you supply. Use it for the method-validation evidence of a
    %   finished PAT method (the characteristics of ICH Q2(R2)); use
    %   patworks.metrics.regressionStatistics for plain prediction errors.
    %
    %   Study table columns (rename with ColumnMap):
    %       Result       - reported value (required)
    %       Reference    - reference value; equal values form a level
    %       ReportID     - scans with the same ReportID are averaged into one report
    %       Preparation, Day, Analyst, Instrument, Lab - precision factors. A
    %                      Preparation label is counted within its level (the
    %                      same label at two levels is two preparations); any
    %                      other label is one effect in the whole study, so
    %                      write "LabA-Day1" when days differ between labs. A
    %                      Preparation label under more than one Day or Lab
    %                      within a level, or a Day label under more than one
    %                      Lab, gives the warning
    %                      patworks:validation:NestedIdentity
    %       Role         - "validation" (default), "blank", "low-level" or
    %                      "system-check"
    %       Signal, Condition, ScanID, Level - instrument signal, separate
    %                      acquisition conditions, scan identity, level label
    %
    %   Options:
    %       Units               - result units for reports (default "result units")
    %       IndependentUnit     - column whose values are independent units (e.g.
    %                             "Batch", "ReportID"); needed for bias intervals,
    %                             prediction intervals and blank SD (default
    %                             none). Its labels must be unique in the whole
    %                             study, Preparation labels too
    %       Scope               - precision used for projected errors and
    %                             PrecisionLimit: "scan", "repeatability" (default),
    %                             "intermediate" or "reproducibility"
    %       ScansPerResult      - scans averaged per reported result; scales the
    %                             scan variance (default 1)
    %       BiasLimit           - limit on |mean bias| per level, result units
    %                             (default NaN: not assessed)
    %       ErrorLimit          - limit on the error of one future report per level
    %                             (default NaN: not assessed)
    %       ProjectedErrorLimit - limit on bias +/- coverage-scaled precision SD
    %                             (default NaN: not assessed)
    %       PrecisionLimit      - limit on the SD at Scope (default NaN: not
    %                             assessed)
    %       LinearityLimit      - limit on the largest level-mean departure from the
    %                             fitted line (default NaN: not assessed)
    %       SlopeLimits, InterceptLimits - [low high] acceptance ranges
    %                             (default [NaN NaN]: not assessed)
    %       CheckLimit          - limit on |error| of each system-check row
    %                             (default NaN: not assessed)
    %       Confidence          - level of the confidence intervals (default 0.95)
    %       Coverage            - fraction of future results inside prediction and
    %                             projected intervals (default 0.95)
    %       PrecisionByLevel    - also estimate precision at each assay level, and
    %                             at each Level label of rows that have no
    %                             reference value (default false)
    %       NumSimulations      - parametric bootstrap draws for the precision
    %                             SD intervals (default 200; 0 = point
    %                             estimates only; 1 is an error)
    %       Seed                - seed of those draws (default 150), on a
    %                             private mt19937ar stream: the global random
    %                             stream is not used or changed
    %       VarianceRatio       - error-variance ratio, PAT result / reference,
    %                             for a Deming fit (default NaN: no Deming fit)
    %       SignalUnits         - units of the Signal column (default "signal units")
    %       ColumnMap           - struct mapping canonical names to your headings,
    %                             e.g. struct('Result', "PAT", 'Reference', "HPLC")
    %       InterruptFcn        - function handle STOP = FCN(DONE, TOTAL) that
    %                             can stop a long assessment (an app's Stop
    %                             button or Esc). It is called before each
    %                             condition (DONE = 0) and after every
    %                             bootstrap draw of each precision study
    %                             (DONE of TOTAL = NumSimulations draws).
    %                             When it returns true the call stops with
    %                             error patworks:validation:Interrupted and
    %                             returns nothing. It changes no number, and
    %                             Options does not hold it (default []:
    %                             never interrupted)
    %
    %   Result:
    %       Version       - PATworks version that produced it (patworks.version)
    %       Conclusion    - "within supplied criteria at tested levels", "outside
    %                       criterion", "insufficient evidence" or "no criteria supplied"
    %       Criteria      - one row per limit and level: EvidenceLower/Upper,
    %                       LimitLower/Upper, Status, Basis
    %       TestedLevels  - status per reference level and the limiting characteristics
    %       Levels        - per level: Reports, Bias with BiasLower/Upper, RMSE, SD,
    %                       RecoveryPercent, FutureLower/Upper, Departure
    %       Agreement     - Slope, Intercept (with intervals), Bias, RMSE,
    %                       MaxDeparture, lack-of-fit F and p, Deming fit
    %       Precision     - SD with Lower/Upper per Scope; Components holds the
    %                       variance components
    %       PrecisionByLevel - with the option: the Precision rows of each level,
    %                       plus Reference and Level. Assay levels come first
    %                       (Level is missing when one Reference carries several
    %                       labels), then one block per Level label over its
    %                       rows without a reference value (Reference is NaN)
    %       Sensitivity, SignalResponse, LowLevels, SystemChecks,
    %       SystemSuitability, Reports, Observations, Design (notes on
    %       confounded factors), Options
    %
    %   Notes:
    %       Errors are Result - Reference. Without IndependentUnit, intervals that
    %       need independent replicates are NaN and the matching criteria report
    %       "insufficient evidence". Limits are absolute, in result units; a
    %       NaN limit is not assessed and adds no row to Criteria. Only
    %       Role "validation" rows enter agreement and precision.
    %
    %       Precision (variance components). Each validation row is modelled
    %       as y = m(level) + sum over factors f of u_f(ID) + e, with fixed
    %       material-level means m, independent zero-mean random effects u_f
    %       (variance s2_f, one per Preparation, Day, Analyst, Instrument and
    %       Lab ID) and scan error e (variance s2_scan). For two rows of the
    %       same level and condition the level mean cancels and
    %           E[(y_i - y_j)^2]/2 = s2_scan + sum of s2_f over the factors
    %       whose IDs differ between the two rows.
    %       Every within-level pair is sorted by which factors it shares;
    %       the mean half squared difference of each sharing pattern is set
    %       equal to that sum, and the components are the nonnegative least
    %       squares solution weighted by the number of pairs per pattern (a
    %       method-of-moments estimator). It handles crossed, nested and
    %       unbalanced layouts; for a balanced nested layout it gives the
    %       classical ANOVA estimates of ISO 5725-2 and ISO 5725-3 (when
    %       none is negative). A component that cannot be separated from
    %       another (aliased factors) is NaN and named in Design.Notes.
    %       Precision SDs are the square roots of the summed variance
    %       components of each Scope: scan = s2_scan/ScansPerResult;
    %       repeatability = scan + Preparation; intermediate =
    %       repeatability + the Day, Analyst and Instrument components that
    %       vary; reproducibility = intermediate + Lab.
    %
    %       Precision intervals (Lower, Upper) are parametric bootstrap
    %       percentile intervals: NumSimulations data sets are drawn on the
    %       observed layout with normal effects of the fitted variances
    %       (Seed), refitted the same way, and the (1-Confidence)/2 and
    %       (1+Confidence)/2 quantiles of each variance are taken, then
    %       square-rooted. They are approximate, conditional on the layout
    %       and on normality, and missing where the estimate is 0 or NaN.
    %
    %       Agreement is an ordinary least-squares line of Result on
    %       Reference. With VarianceRatio = lambda (PAT error variance /
    %       reference error variance) Agreement also holds the Deming
    %       regression slope (Syy - lambda*Sxx + sqrt((Syy - lambda*Sxx)^2
    %       + 4*lambda*Sxy^2))/(2*Sxy) and intercept (Deming 1943; Linnet
    %       1993), with Sxx, Syy, Sxy the centred sums of squares and
    %       products of Reference (x) and Result (y). Use it when the
    %       reference has appreciable error; it has no interval and enters
    %       no criterion.
    %
    %       References: ICH Q2(R2) Validation of analytical procedures
    %       (2023). ISO 5725-2:2019 and ISO 5725-3, Accuracy (trueness and
    %       precision) of measurement methods and results. Deming WE
    %       (1943) Statistical Adjustment of Data, Wiley. Linnet K (1993)
    %       Evaluation of regression procedures for methods comparison
    %       studies, Clin Chem 39:424-432. Guide: docs/UNCERTAINTY.md.
    %
    %   Example:
    %       reference = repelem((10:5:30)', 4);
    %       curvature = repelem([0.36; -0.18; -0.36; -0.18; 0.36], 4);
    %       result = reference + curvature + repmat([-0.06; -0.02; 0.02; 0.06], 5, 1);
    %       study = table(reference, result, (1:20)', VariableNames=["Reference" "Result" "ReportID"]);
    %       a = patworks.validation.assessMethodPerformance(study, Units="mg/mL", IndependentUnit="ReportID", BiasLimit=0.4);
    %       disp(a.TestedLevels)
    %       patworks.validation.plotMethodPerformance(a);
    %
    %   See also plotMethodPerformance, writeMethodPerformanceReport,
    %       methodPerformanceApp, patworks.metrics.regressionStatistics
    arguments
        study
        options.Units (1,1) string = "result units"
        options.SignalUnits (1,1) string = "signal units"
        options.ColumnMap (1,1) struct = struct()
        options.IndependentUnit (1,1) string = ""
        options.ScansPerResult (1,1) double {mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.PrecisionByLevel (1,1) logical = false
        options.Scope (1,1) string {mustBeMember(options.Scope, ...
            ["scan","repeatability","intermediate","reproducibility"])} = "repeatability"
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = .95
        options.Coverage (1,1) double {mustBeGreaterThan(options.Coverage,0),mustBeLessThan(options.Coverage,1)} = .95
        options.NumSimulations (1,1) double {mustBeInteger,mustBeNonnegative,mustBeFinite} = 200
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 150
        options.ErrorLimit (1,1) double = NaN
        options.ProjectedErrorLimit (1,1) double = NaN
        options.BiasLimit (1,1) double = NaN
        options.PrecisionLimit (1,1) double = NaN
        options.LinearityLimit (1,1) double = NaN
        options.SlopeLimits (1,2) double = [NaN NaN]
        options.InterceptLimits (1,2) double = [NaN NaN]
        options.CheckLimit (1,1) double = NaN
        options.VarianceRatio (1,1) double = NaN
        options.InterruptFcn {mustBeInterruptFcn} = []
    end
    % The hook is not a setting: it is kept out of Options (and so out of
    % the result and the reports), and every number is the same without it.
    interrupt = options.InterruptFcn;
    options = rmfield(options,'InterruptFcn');
    if options.NumSimulations==1
        error('patworks:validation:Simulations','Use zero for point estimates or at least two bootstrap draws.');
    end
    limits = [options.ErrorLimit options.ProjectedErrorLimit options.BiasLimit options.PrecisionLimit ...
        options.LinearityLimit options.CheckLimit];
    if ~isreal(limits) || any(isinf(limits) | limits<0) || ...
            ~isnan(options.VarianceRatio) && (~isreal(options.VarianceRatio) || ...
            ~isfinite(options.VarianceRatio) || options.VarianceRatio<=0)
        error('patworks:validation:Limit','Supply nonnegative finite limits and a positive Deming variance ratio.');
    end
    for range = [options.SlopeLimits;options.InterceptLimits]'
        if ~all(isnan(range)) && (~isreal(range) || ~all(isfinite(range)) || range(1)>range(2))
            error('patworks:validation:Limit','Supply ordered finite lower and upper agreement limits.');
        end
    end
    [data,reports,design] = patworks.validation.internal.prepareStudy(study,options);
    conditions = unique(data.Condition,'stable');
    for i = 1:numel(conditions)
        patworks.validation.internal.checkInterrupt(interrupt,0,options.NumSimulations);
        name = conditions(i);
        raw = data(data.Condition==name & data.Role=="validation",:);
        local = reports(reports.Condition==name,:);
        [cohorts(i),notes] = assessCondition(raw,local,design.Factors,name,options,interrupt); %#ok<AGROW>
        design.Notes = [design.Notes;notes];
    end
    checks = reports(reports.Role=="system-check",:);
    checks.Status = repmat("no criterion supplied",height(checks),1);
    if isfinite(options.CheckLimit)
        checks.Status(:) = "insufficient evidence";
        checks.Status(isfinite(checks.Error) & abs(checks.Error)<=options.CheckLimit) = "within criterion";
        checks.Status(isfinite(checks.Error) & abs(checks.Error)>options.CheckLimit) = "outside criterion";
    end
    assessment = struct('Version',patworks.version,'Options',options,'Design',design, ...
        'Reports',reports,'Observations',data,'SystemChecks',checks);
    assessment.SystemSuitability = checkSummary(checks,conditions,options.CheckLimit);
    for field = string(fieldnames(cohorts))'
        assessment.(field) = vertcat(cohorts.(field));
    end
    status = assessment.Criteria.Status;
    if isempty(status)
        assessment.Conclusion = "no criteria supplied";
    elseif any(status=="outside criterion")
        assessment.Conclusion = "outside criterion";
    elseif any(status=="insufficient evidence")
        assessment.Conclusion = "insufficient evidence";
    else
        assessment.Conclusion = "within supplied criteria at tested levels";
    end
end

function [c,notes] = assessCondition(raw,reports,factors,name,options,interrupt)
    [c.Agreement,c.Levels] = patworks.validation.internal.agreementStudy( ...
        reports(reports.Role=="validation",:),name,options);
    [c.Components,c.Precision,notes] = patworks.validation.internal.precisionStudy(raw,factors,name,options,interrupt);
    selected = c.Precision.Scope==options.Scope;
    z = sqrt(2)*erfinv(options.Coverage);
    halfWidth = repmat(z*c.Precision.SD(selected),height(c.Levels),1);
    c.PrecisionByLevel = c.Precision([],:);
    c.PrecisionByLevel.Reference = zeros(0,1);
    c.PrecisionByLevel.Level = strings(0,1);
    if options.PrecisionByLevel
        for k = 1:height(c.Levels)
            ref = c.Levels.Reference(k);
            rows = raw(raw.Reference==ref,:);
            label = unique(rows.Level);
            if ~isscalar(label), label = string(missing); end
            p = levelPrecision(rows,ref,label,factors,name,options,interrupt);
            c.PrecisionByLevel = [c.PrecisionByLevel;p];
            halfWidth(k) = z*p.SD(selected);
        end
        % Material known by its Level label only (no reference value) has
        % no row in Levels: its precision follows the assay levels.
        unassayed = raw(isnan(raw.Reference) & ~ismissing(raw.Level),:);
        labels = unique(unassayed.Level,'stable');
        for k = 1:numel(labels)
            p = levelPrecision(unassayed(unassayed.Level==labels(k),:),NaN,labels(k), ...
                factors,name,options,interrupt);
            c.PrecisionByLevel = [c.PrecisionByLevel;p];
        end
    end
    c.Levels.ProjectedLower = c.Levels.Bias-halfWidth;
    c.Levels.ProjectedUpper = c.Levels.Bias+halfWidth;
    [c.Sensitivity,c.SignalResponse] = signalEvidence(reports,name,options);
    [~,c.LowLevels] = patworks.validation.internal.agreementStudy(reports(reports.Role=="low-level",:),name,options);
    c.Criteria = performanceCriteria(c.Agreement,c.Levels,c.Precision,options);
    c.TestedLevels = testedLevels(c.Levels,c.Criteria);
end

function p = levelPrecision(rows,reference,label,factors,name,options,interrupt)
    % The precision of one level's rows, named by its reference and label.
    [~,p] = patworks.validation.internal.precisionStudy(rows,factors,name,options,interrupt);
    p.Reference = repmat(reference,height(p),1);
    p.Level = repmat(label,height(p),1);
end

function t = testedLevels(levels,criteria)
    t = levels(:,["Condition","Reference","Reports"]);
    t.Status = repmat("no criteria supplied",height(t),1);
    t.LimitingCharacteristics = strings(height(t),1);
    for k = 1:height(t)
        relevant = criteria(criteria.Reference==t.Reference(k) | isnan(criteria.Reference),:);
        if isempty(relevant), continue; end
        failed = relevant.Status=="outside criterion";
        unclear = relevant.Status=="insufficient evidence";
        if any(failed)
            t.Status(k) = "outside criterion";
        elseif any(unclear)
            t.Status(k) = "insufficient evidence";
        else
            t.Status(k) = "within criterion";
        end
        t.LimitingCharacteristics(k) = strjoin(relevant.Characteristic(failed | unclear),", ");
    end
end

function t = checkSummary(checks,conditions,limit)
    count = zeros(size(conditions)); failed = count; missingPairs = count;
    status = repmat("no criterion supplied",size(conditions));
    for k = 1:numel(conditions)
        rows = checks.Condition==conditions(k);
        count(k) = nnz(rows); failed(k) = nnz(rows & checks.Status=="outside criterion");
        missingPairs(k) = nnz(rows & ~isfinite(checks.Error));
        if ~isfinite(limit), continue; end
        if failed(k)>0
            status(k) = "outside criterion";
        elseif count(k)==0 || missingPairs(k)>0
            status(k) = "insufficient evidence";
        else
            status(k) = "within criterion";
        end
    end
    t = table(conditions,count,failed,missingPairs,status,VariableNames=["Condition","Checks","Outside","MissingPairs","Status"]);
end

function [result,response] = signalEvidence(reports,condition,options)
    standards = ismember(reports.Role,["validation","low-level"]) & ...
        isfinite(reports.Signal) & isfinite(reports.Reference);
    x = reports.Reference(standards); y = reports.Signal(standards);
    slope = NaN;
    if numel(unique(x))>=2
        dx = x-mean(x); slope = sum(dx.*(y-mean(y)))/sum(dx.^2);
    end
    blank = reports(reports.Role=="blank" & isfinite(reports.Signal),:);
    noise = NaN;
    if height(blank)>=2 && options.IndependentUnit~="" && ~any(ismissing(blank.IndependentID)) && ...
            numel(unique(blank.IndependentID))==height(blank)
        noise = std(blank.Signal);
    end
    dl = NaN; ql = NaN;
    if isfinite(slope) && slope~=0 && noise>0
        dl = 3.3*noise/abs(slope); ql = 10*noise/abs(slope);
    end
    result = table(condition,numel(x),numel(unique(x)),slope,options.SignalUnits+" / "+options.Units, ...
        height(blank),noise,dl,ql,VariableNames=["Condition","Standards","Levels","Slope","Units", ...
        "Blanks","BlankSD","EstimatedDL","EstimatedQL"]);
    levels = unique(x);
    avg = zeros(size(levels)); counts = avg; spread = nan(size(levels));
    for k = 1:numel(levels)
        signal = y(x==levels(k)); counts(k) = numel(signal); avg(k) = mean(signal);
        if counts(k)>1, spread(k) = std(signal); end
    end
    adjacent = nan(size(levels));
    adjacent(2:end) = diff(avg)./diff(levels);
    response = table(repmat(condition,numel(levels),1),levels,counts,avg,spread,adjacent, ...
        VariableNames=["Condition","Reference","Reports","MeanSignal","SignalSD","AdjacentSlope"]);
end

function criteria = performanceCriteria(fit,levels,precision,o)
    rows = cell(0,8);
    for name = ["Bias","Individual error","Projected error"]
        if name=="Bias"
            bound = o.BiasLimit; low = levels.BiasLower; high = levels.BiasUpper;
            basis = "confidence interval for mean signed error";
        elseif name=="Individual error"
            bound = o.ErrorLimit; low = levels.FutureLower; high = levels.FutureUpper;
            basis = "prediction interval for one independent observed report";
        else
            bound = o.ProjectedErrorLimit; low = levels.ProjectedLower; high = levels.ProjectedUpper;
            basis = "plug-in normal error interval at selected precision scope";
        end
        if isnan(bound), continue; end
        if isempty(levels)
            rows(end+1,:) = {name,NaN,NaN,NaN,-bound,bound,"insufficient evidence",basis};
        end
        for i = 1:height(levels)
            rows(end+1,:) = judged(name,levels.Reference(i),low(i),high(i),-bound,bound,basis);
        end
    end
    if isfinite(o.PrecisionLimit)
        chosen = precision(precision.Scope==o.Scope,:);
        rows(end+1,:) = judged("Precision",NaN,chosen.Lower,chosen.Upper,0,o.PrecisionLimit, ...
            o.Scope+" SD confidence interval. "+chosen.Reason);
    end
    if isfinite(o.LinearityLimit)
        rows(end+1,:) = judged("Linearity",NaN,fit.MaxDeparture,fit.MaxDeparture,0,o.LinearityLimit, ...
            "observed maximum absolute level-mean departure from OLS");
    end
    if all(isfinite(o.SlopeLimits))
        rows(end+1,:) = judged("Slope",NaN,fit.SlopeLower,fit.SlopeUpper,o.SlopeLimits(1),o.SlopeLimits(2),"OLS slope confidence interval");
    end
    if all(isfinite(o.InterceptLimits))
        rows(end+1,:) = judged("Intercept",NaN,fit.InterceptLower,fit.InterceptUpper,o.InterceptLimits(1),o.InterceptLimits(2),"OLS intercept confidence interval");
    end
    criteria = table(repmat(fit.Condition,size(rows,1),1),string(rows(:,1)),cell2mat(rows(:,2)), ...
        cell2mat(rows(:,3)),cell2mat(rows(:,4)),cell2mat(rows(:,5)),cell2mat(rows(:,6)), ...
        string(rows(:,7)),string(rows(:,8)),VariableNames=["Condition","Characteristic","Reference", ...
        "EvidenceLower","EvidenceUpper","LimitLower","LimitUpper","Status","Basis"]);
end

function row = judged(name,level,lo,hi,minValue,maxValue,basis)
    status = "insufficient evidence";
    if isfinite(lo) && isfinite(hi)
        if lo>=minValue && hi<=maxValue
            status = "within criterion";
        elseif hi<minValue || lo>maxValue || ismember(name,["Individual error","Projected error"])
            status = "outside criterion";
        end
    end
    row = {name,level,lo,hi,minValue,maxValue,status,basis};
end

function mustBeInterruptFcn(value)
    % InterruptFcn: [] (never interrupted) or a function handle.
    if ~(isempty(value) && isnumeric(value)) && ~(isa(value,'function_handle') && isscalar(value))
        error('patworks:validation:InterruptFcn', ...
            'InterruptFcn must be a function handle STOP = FCN(DONE, TOTAL), or [] for none.');
    end
end

function assessment = assessMethodPerformance(study,options)
    %assessMethodPerformance - Assess a quantitative analytical procedure
    %   A = assessMethodPerformance(T) assesses a study table or filename
    %   with a numeric Result and optional Reference. ReportID identifies
    %   scans averaged into one result. Supply globally meaningful
    %   Preparation, Day, Analyst, Instrument and Lab identifiers to
    %   estimate precision for the observed experimental design.
    %
    %   A = assessMethodPerformance(T,IndependentUnit="Batch",Units="mg/mL")
    %   declares the independent unit for agreement uncertainty.
    %   ScansPerResult projects precision for a mean on one preparation.
    %   ColumnMap maps canonical names to the supplied table headings.
    %
    %   A = assessMethodPerformance(T,ErrorLimit=E,BiasLimit=B)
    %   evaluates absolute limits in result units at tested levels.
    %   Supply Role to distinguish validation, blank, low-level and
    %   system-check measurements. See the method performance guide for
    %   evidence requirements, interval assumptions and worked examples.
    %
    %   See also patworks.validation.plotMethodPerformance,
    %       patworks.validation.writeMethodPerformanceReport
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
    end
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
        name = conditions(i);
        raw = data(data.Condition==name & data.Role=="validation",:);
        local = reports(reports.Condition==name,:);
        [cohorts(i),notes] = assessCondition(raw,local,design.Factors,name,options); %#ok<AGROW>
        design.Notes = [design.Notes;notes];
    end
    checks = reports(reports.Role=="system-check",:);
    checks.Status = repmat("no criterion supplied",height(checks),1);
    if isfinite(options.CheckLimit)
        checks.Status(:) = "insufficient evidence";
        checks.Status(isfinite(checks.Error) & abs(checks.Error)<=options.CheckLimit) = "within criterion";
        checks.Status(isfinite(checks.Error) & abs(checks.Error)>options.CheckLimit) = "outside criterion";
    end
    assessment = struct('Version',"0.15.0",'Options',options,'Design',design, ...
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

function [c,notes] = assessCondition(raw,reports,factors,name,options)
    [c.Agreement,c.Levels] = patworks.validation.internal.agreementStudy( ...
        reports(reports.Role=="validation",:),name,options);
    [c.Components,c.Precision,notes] = patworks.validation.internal.precisionStudy(raw,factors,name,options);
    selected = c.Precision.Scope==options.Scope;
    z = sqrt(2)*erfinv(options.Coverage);
    halfWidth = repmat(z*c.Precision.SD(selected),height(c.Levels),1);
    c.PrecisionByLevel = c.Precision([],:);
    c.PrecisionByLevel.Reference = zeros(0,1);
    if options.PrecisionByLevel
        for k = 1:height(c.Levels)
            ref = c.Levels.Reference(k);
            [~,p] = patworks.validation.internal.precisionStudy(raw(raw.Reference==ref,:),factors,name,options);
            p.Reference = repmat(ref,height(p),1);
            c.PrecisionByLevel = [c.PrecisionByLevel;p];
            halfWidth(k) = z*p.SD(selected);
        end
    end
    c.Levels.ProjectedLower = c.Levels.Bias-halfWidth;
    c.Levels.ProjectedUpper = c.Levels.Bias+halfWidth;
    [c.Sensitivity,c.SignalResponse] = signalEvidence(reports,name,options);
    [~,c.LowLevels] = patworks.validation.internal.agreementStudy(reports(reports.Role=="low-level",:),name,options);
    c.Criteria = performanceCriteria(c.Agreement,c.Levels,c.Precision,options);
    c.TestedLevels = testedLevels(c.Levels,c.Criteria);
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

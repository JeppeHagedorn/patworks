function [data,reports,design] = prepareStudy(input,options)
    % Preserve physical row identity while constructing one result per report.
    if istable(input)
        data = input;
    elseif isstring(input) && isscalar(input) || ischar(input) && isrow(input)
        data = readtable(input,TextType="string",VariableNamingRule="preserve");
    else
        error('patworks:validation:Input','Supply a study table or a table filename.');
    end
    data = renameColumns(data,options.ColumnMap);
    if isempty(data) || ~ismember("Result",string(data.Properties.VariableNames))
        error('patworks:validation:Result','Supply at least one row and a numeric Result column.');
    end
    n = height(data);
    supplied = string(data.Properties.VariableNames);
    factors = intersect(["Preparation","Day","Analyst","Instrument","Lab"],supplied,'stable');
    for name = ["Result","Reference","Signal"]
        if ~ismember(name,supplied), data.(name) = nan(n,1); end
        x = data.(name);
        if ~isnumeric(x) || ~isreal(x) || ~iscolumn(x) || any(isinf(x))
            error('patworks:validation:Numeric','%s requires one finite number or NaN per row.',name);
        end
        data.(name) = double(x);
    end
    if ~ismember("ScanID",supplied), data.ScanID = (1:n)'; end
    if ~ismember("ReportID",supplied), data.ReportID = data.ScanID; end
    if ~ismember("Condition",supplied), data.Condition = repmat("all",n,1); end
    if ~ismember("Role",supplied), data.Role = repmat("validation",n,1); end
    unit = options.IndependentUnit;
    ids = ["ScanID","ReportID","Condition","Role",factors];
    if unit~=""
        if ~ismember(unit,string(data.Properties.VariableNames))
            error('patworks:validation:Unit','Unknown independent unit column %s.',unit);
        end
        if ismember(unit,["Result","Reference","Signal","Role","Level","Condition"])
            error('patworks:validation:Unit','Choose an independent specimen, preparation, batch or laboratory ID.');
        end
        ids(end+1) = unit;
    end
    for name = unique(ids,'stable')
        if ismember(name,factors)
            x = data.(name);
            present = ~ismissing(x);
            labels = strings(n,1); labels(:) = missing;
            labels(present) = identifiers(x(present),name,nnz(present));
            data.(name) = labels;
        else
            data.(name) = identifiers(data.(name),name,n);
        end
    end
    if numel(unique(data.ScanID))~=n
        error('patworks:validation:ScanID','Each physical observation requires a unique ScanID.');
    end
    if ~all(ismember(data.Role,["validation","low-level","blank","system-check"]))
        error('patworks:validation:Role','Use validation, low-level, blank or system-check.');
    end
    if ismember("Level",supplied)
        data.Level = identifiers(data.Level,"Level",n);
    else
        data.Level = compose("%.17g",data.Reference);
        data.Level(isnan(data.Reference)) = missing;
    end
    % Reused labels of nested factors merge distinct effects in the
    % precision estimate. Warn only, so existing scalar results stay as
    % they were; assessSpectralPrecision raises the same identifier. A
    % Preparation is numbered within its level, so it is checked there;
    % rows without a level take no part in the precision estimate.
    nested = patworks.validation.internal.nestedIdentity(data, ...
        ["Preparation","Day","Level";"Preparation","Lab","Level";"Day","Lab",""]);
    if nested~=""
        warning('patworks:validation:NestedIdentity','%s',nested);
    end
    if unit==""
        data.IndependentID = strings(n,1);
    else
        data.IndependentID = data.(unit);
    end
    group = findgroups(data.ReportID);
    % Preserve acquisition order for exported reports and routine checks.
    first = splitapply(@(x)x(1),(1:n)',group);
    constantNames = ["Role","Condition","IndependentID",factors];
    for name = constantNames
        current = data.(name); original = current(first(group));
        if any(current~=original & ~(ismissing(current) & ismissing(original)))
            error('patworks:validation:MixedReport','Each ReportID must share one %s.',name);
        end
    end
    countValues = @(v) numel(unique(v(isfinite(v))));
    if any(splitapply(countValues,data.Reference,group)>1) || ...
            any(splitapply(@(v)numel(unique(v(~ismissing(v)))),data.Level,group)>1)
        error('patworks:validation:MixedReport','A ReportID mixes references or levels.');
    end
    reports = data(first,["ReportID","Role","Condition","IndependentID",factors]);
    reports.Scans = splitapply(@numel,data.Result,group);
    reports.UsableScans = splitapply(@(x)nnz(isfinite(x)),data.Result,group);
    % Each report has at most one distinct finite reference. Taking that
    % value exactly keeps decimal targets aligned with the source scans.
    reports.Reference = splitapply(@(x)min(x,[],'omitnan'),data.Reference,group);
    % A missing acquisition makes the declared mean incomplete.
    reports.Result = splitapply(@mean,data.Result,group);
    reports.Signal = splitapply(@mean,data.Signal,group);
    reports.Error = reports.Result-reports.Reference;
    [~,order] = sort(first);
    reports = reports(order,:);
    design = struct('Rows',n,'Reports',height(reports),'MissingResults',nnz(isnan(data.Result)), ...
        'MissingReferences',nnz(isnan(data.Reference)),'Factors',factors,'Notes',strings(0,1));
end

function labels = identifiers(x,name,n)
    if ~iscolumn(x) || size(x,1)~=n || any(ismissing(x)) || ...
            isnumeric(x) && any(~isfinite(x))
        error('patworks:validation:Identity','%s requires a nonmissing ID per row.',name);
    end
    if isnumeric(x) && isfloat(x)
        labels = compose("%.17g",x);
    else
        labels = string(x);
    end
    if any(ismissing(labels) | strlength(strtrim(labels))==0)
        error('patworks:validation:Identity','%s contains an empty identifier.',name);
    end
end

function data = renameColumns(data,mapping)
    canonical = string(fieldnames(mapping));
    if isempty(canonical), return; end
    supported = ["Result","Reference","Signal","Role","Condition","ReportID","ScanID", ...
        "Level","Lab","Day","Analyst","Instrument","Preparation"];
    if ~all(ismember(canonical,supported))
        error('patworks:validation:Mapping','Use canonical study field names in ColumnMap.');
    end
    original = string(struct2cell(mapping));
    if numel(unique(original))~=numel(original) || ~all(ismember(original,string(data.Properties.VariableNames)))
        error('patworks:validation:Mapping','Each mapped source column must exist and be unique.');
    end
    data = renamevars(data,original,canonical);
end

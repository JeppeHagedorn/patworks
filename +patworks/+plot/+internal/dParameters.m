function columns = dParameters(parameters)
    %dParameters - Tuning parameters of a search as plottable columns
    %   C = dParameters(P) takes the cell array of candidate parameter
    %   structs of a search (Results.Parameters) and returns a struct array
    %   with one element per field:
    %       Name      - field name
    %       IsNumeric - true when every value is a real numeric scalar
    %       Values    - n-by-1 double (numeric) or string (display labels)
    %       Text      - n-by-1 display labels of every value
    %       Varying   - true when the values differ between candidates
    %   Fields missing from a candidate read as "<none>".
    count = numel(parameters);
    names = strings(0, 1);
    for k = 1:count
        if ~isstruct(parameters{k}) || ~isscalar(parameters{k})
            error('patworks:plot:Search', 'Every candidate''s Parameters must be a scalar struct.');
        end
        fresh = setdiff(string(fieldnames(parameters{k})), names, 'stable');
        names = [names; fresh(:)]; %#ok<AGROW>
    end
    columns = repmat(struct('Name', "", 'IsNumeric', false, 'Values', [], ...
        'Text', strings(0, 1), 'Varying', false), numel(names), 1);
    for j = 1:numel(names)
        numeric = NaN(count, 1);
        labels = strings(count, 1);
        isNumber = true;
        for k = 1:count
            present = isfield(parameters{k}, names(j));
            value = [];
            if present
                value = parameters{k}.(names(j));
            end
            if isnumeric(value) && isreal(value) && isscalar(value)
                numeric(k) = double(value);
            else
                isNumber = false;
            end
            if present
                labels(k) = patworks.plot.internal.dValueText(value);
            else
                labels(k) = "<none>";
            end
        end
        columns(j).Name = names(j);
        columns(j).IsNumeric = isNumber;
        columns(j).Text = labels;
        if isNumber
            columns(j).Values = numeric;
            columns(j).Varying = numel(unique(numeric)) > 1;
        else
            columns(j).Values = labels;
            columns(j).Varying = numel(unique(labels)) > 1;
        end
    end
end

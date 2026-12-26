function columns = dParameters(parameters)
    %dParameters - Tuning parameters of a search as plottable columns
    %   C = dParameters(P) takes the cell array of candidate parameter
    %   structs of a search (Results.Parameters) and returns a struct array
    %   with one element per field:
    %       Name      - field name
    %       IsNumeric - true when every value is a real numeric scalar
    %       Values    - n-by-1 double (numeric) or string (display labels)
    %       Text      - n-by-1 display labels of every value
    %       Key       - n-by-1 text that differs whenever two values differ
    %       Varying   - true when the values differ between candidates
    %       Raw       - n-by-1 cell of the values themselves
    %       Shared    - n-by-1, true where an unequal value has the same short
    %                   text: only Raw tells such values of two searches apart
    %   Fields missing from a candidate read as "<none>". Unequal values
    %   with the same label are numbered: "EMSC", "EMSC (2)". Numbers keep
    %   their %g text also when two of them print alike: tell those apart by
    %   Key. The number is the order within P, so another search can give it
    %   to another value.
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
        'Text', strings(0, 1), 'Key', strings(0, 1), 'Varying', false, 'Raw', {{}}, ...
        'Shared', false(0, 1)), numel(names), 1);
    for j = 1:numel(names)
        numeric = NaN(count, 1);
        labels = strings(count, 1);
        raw = cell(count, 1);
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
                raw{k} = value;
            else
                labels(k) = "<none>";
                raw{k} = "<none>";
            end
        end
        [numbered, shared] = numberUnequal(labels, raw);
        if isNumber
            keys = compose("%.17g", numeric);
        else
            labels = numbered;
            keys = labels;
        end
        columns(j).Name = names(j);
        columns(j).IsNumeric = isNumber;
        columns(j).Text = labels;
        columns(j).Key = keys;
        columns(j).Raw = raw;
        columns(j).Shared = shared;
        if isNumber
            columns(j).Values = numeric;
            columns(j).Varying = numel(unique(numeric)) > 1;
        else
            columns(j).Values = labels;
            columns(j).Varying = numel(unique(labels)) > 1;
        end
    end
end

function [labels, shared] = numberUnequal(labels, values)
    % One label per distinct value: the short name of an object leaves out
    % most of its settings, so equal text does not mean equal values. SHARED
    % marks the rows whose text stands for several values.
    shared = false(numel(labels), 1);
    [texts, ~, groupOf] = unique(labels, 'stable');
    for g = 1:numel(texts)
        members = reshape(find(groupOf == g), 1, []);
        distinct = members(1);      % first row of every distinct value
        names = texts(g);
        for r = members(2:end)
            slot = find(arrayfun(@(k) isequaln(values{k}, values{r}), distinct), 1);
            if isempty(slot)
                number = numel(distinct) + 1;
                while any(labels == texts(g) + " (" + number + ")")
                    number = number + 1;
                end
                distinct(end+1) = r; %#ok<AGROW>
                names(end+1) = texts(g) + " (" + number + ")"; %#ok<AGROW>
                slot = numel(distinct);
            end
            labels(r) = names(slot);
        end
        shared(members) = numel(distinct) > 1;
    end
end

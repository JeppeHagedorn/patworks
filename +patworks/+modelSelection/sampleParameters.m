function candidates = sampleParameters(distributions, options)
    %sampleParameters - Draw reproducible parameter settings from distributions
    %   CANDIDATES = sampleParameters(DISTRIBUTIONS, NumCandidates=N, Seed=S)
    %   draws N parameter structs from "uniform", "loguniform", "integer",
    %   or "categorical" descriptors without mutating global RNG state.
    %
    %   See also gridSearch, randomSearch, parameterGrid

    arguments
        distributions (1,1) {mustBeA(distributions, 'struct')}
        options.NumCandidates (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive, mustBeFinite} = 10
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
    end

    names = fieldnames(distributions);
    descriptions = cell(size(names));
    for index = 1:numel(names)
        descriptions{index} = parseDescriptor(distributions.(names{index}), names{index});
    end

    nCand = double(options.NumCandidates);
    stream = RandStream('mt19937ar', 'Seed', double(options.Seed));
    candidates = repmat(struct(), 1, nCand);
    for index = 1:numel(names)
        current = descriptions{index};
        draws = rand(stream, 1, nCand);
        switch current.Type
            case "categorical"
                positions = 1 + floor(draws * numel(current.Values));
                values = current.Values(positions);
            case "integer"
                numeric = current.Lower + floor(draws * (current.Upper - current.Lower + 1));
                values = num2cell(numeric);
            case "uniform"
                numeric = current.Lower * (1 - draws) + current.Upper * draws;
                values = num2cell(numeric);
            case "loguniform"
                numeric = exp(log(current.Lower) * (1 - draws) + log(current.Upper) * draws);
                numeric = min(max(numeric, current.Lower), current.Upper);
                values = num2cell(numeric);
        end
        for row = 1:nCand
            candidates(row).(names{index}) = values{row};
        end
    end
end

function result = parseDescriptor(value, name)
    invalid = 'patworks:modelSelection:InvalidDistribution';
    if ~isstruct(value) || ~isscalar(value) || ~isfield(value, 'Type') || ...
            ~(ischar(value.Type) && isrow(value.Type) || isstring(value.Type) && isscalar(value.Type))
        error(invalid, 'Parameter %s requires a scalar descriptor with Type.', name);
    end
    kind = string(value.Type);
    if ~ismember(kind, ["uniform", "loguniform", "integer", "categorical"])
        error(invalid, 'Parameter %s has an unsupported distribution Type.', name);
    end
    if kind == "categorical"
        if ~isequal(sort(fieldnames(value)), sort({'Type'; 'Values'})) || ...
                isempty(value.Values) || ~isvector(value.Values) || ...
                ~(isnumeric(value.Values) || islogical(value.Values) || ...
                isstring(value.Values) || iscell(value.Values))
            error(invalid, 'Categorical parameter %s needs a nonempty Values vector.', name);
        end
        values = value.Values;
        if ~iscell(values)
            values = num2cell(values);
        end
        result = struct('Type', kind, 'Values', {values});
        return
    end
    if ~isequal(sort(fieldnames(value)), sort({'Type'; 'Lower'; 'Upper'})) || ...
            ~validBound(value.Lower) || ~validBound(value.Upper) || value.Lower >= value.Upper
        error(invalid, 'Parameter %s needs finite scalar Lower < Upper.', name);
    end
    lower = double(value.Lower);
    upper = double(value.Upper);
    if kind == "loguniform" && lower <= 0
        error(invalid, 'Loguniform bounds must be positive.');
    end
    if kind == "integer" && (fix(lower) ~= lower || fix(upper) ~= upper || ...
            abs(lower) > flintmax / 2 || abs(upper) > flintmax / 2 || upper - lower + 1 > flintmax)
        error(invalid, 'Integer bounds must be exact integers within half flintmax.');
    end
    result = struct('Type', kind, 'Lower', lower, 'Upper', upper);
end

function tf = validBound(value)
    tf = isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value);
end

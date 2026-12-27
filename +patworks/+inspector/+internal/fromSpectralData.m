function [X, y, options] = fromSpectralData(data, y, options, kind)
    %fromSpectralData - Inspector inputs from a SpectralData set
    %   [X,Y,OPTIONS] = fromSpectralData(D,Y,OPTIONS,KIND) splits D by its
    %   Samples.Role column into the calibration ("train"), test and
    %   validation cohorts (all rows are calibration rows when D has no
    %   Role), takes the responses with their names and units, axis, axis
    %   units and sample table from D,
    %   and records each cohort's sample IDs, sample table and rows of D in
    %   OPTIONS.SampleInfo and the plot label of the axis in
    %   OPTIONS.AxisLabel. XTest and XValidation may also be SpectralData.
    %   KIND is "pca" or "pls"; PLS needs finite responses in every cohort.
    if ~isempty(y)
        error('patworks:inspector:ResponsesInData', ...
            'With a SpectralData input the responses come from it: leave YCAL out.');
    end
    info = struct();
    cohorts = struct('train', [], 'test', [], 'val', []);
    roles = roleOf(data);
    if isempty(roles)
        cohorts.train = 1:data.NumSamples;
    else
        cohorts.train = find(ismember(roles, ["calibration","train","training","cal"]));
        cohorts.test = find(ismember(roles, ["test","prediction","external"]));
        cohorts.val = find(ismember(roles, ["validation","val"]));
        if isempty(cohorts.train)
            error('patworks:inspector:NoCalibration', ...
                ['The data have a Role column but no calibration rows. Pass ' ...
                'd.role("calibration") or rows with Role "calibration".']);
        end
        others = setdiff(1:data.NumSamples, [cohorts.train(:); cohorts.test(:); cohorts.val(:)]);
        if ~isempty(others)
            warning('patworks:inspector:RolesLeftOut', ...
                '%d rows with Role %s are left out: the inspector shows calibration, test and validation rows.', ...
                numel(others), strjoin(unique(roles(others)), ", "));
        end
    end
    supplied = struct('test', 'XTest', 'val', 'XValidation');
    responses = struct('test', 'YTest', 'val', 'YValidation');
    for name = ["test" "val"]
        given = options.(supplied.(name));
        if isempty(cohorts.(name))
            if isa(given, 'patworks.SpectralData')
                [options, info.(name)] = separate(given, options, name, supplied, responses, kind);
            elseif ~isempty(given)
                error('patworks:inspector:MixedInputs', ...
                    'With a SpectralData input, pass %s as SpectralData too.', supplied.(name));
            end
        elseif ~isempty(given)
            error('patworks:inspector:CohortTwice', ...
                'The data already hold %s rows (Role); do not also pass %s.', name, supplied.(name));
        else
            part = data.rows(cohorts.(name));
            options.(supplied.(name)) = part.X;
            options.(responses.(name)) = responsesOf(part, kind, name);
            info.(name) = sampleInfo(part, cohorts.(name));
        end
    end
    calibration = data.rows(cohorts.train);
    X = calibration.X;
    y = responsesOf(calibration, kind, "train");
    info.train = sampleInfo(calibration, cohorts.train);
    % The label belongs to the coordinates that are drawn: an Axis given by
    % the caller has the caller's units, or none that are known.
    if isfield(options.Metadata, 'XAxisUnits')
        options.AxisLabel = patworks.inspector.internal.spectralAxisLabel(options.Metadata.XAxisUnits);
    elseif isempty(options.Axis)
        options.AxisLabel = data.axisLabel();
    else
        options.AxisLabel = "";
    end
    if isempty(options.Axis)
        options.Axis = data.Axis;
    end
    if ~isfield(options.Metadata, 'XAxis')
        options.Metadata.XAxis = data.Axis;
        if ~isfield(options.Metadata, 'XAxisUnits') && strlength(data.AxisUnits) > 0
            options.Metadata.XAxisUnits = data.AxisUnits;
        end
    end
    options.SampleInfo = info;
    options.ResponseNames = reshape(string(data.ResponseNames), 1, []);
    options.ResponseUnits = reshape(string(data.ResponseUnits), 1, []);
end

function [options, info] = separate(part, options, name, supplied, responses, kind)
    if ~isempty(options.(responses.(name)))
        error('patworks:inspector:ResponsesInData', ...
            'With a SpectralData %s the responses come from it: leave %s out.', ...
            supplied.(name), responses.(name));
    end
    options.(supplied.(name)) = part.X;
    options.(responses.(name)) = responsesOf(part, kind, name);
    info = sampleInfo(part, 1:part.NumSamples);
end

function roles = roleOf(data)
    roles = strings(0, 1);
    samples = data.Samples;
    if ~isempty(samples) && any(strcmp(samples.Properties.VariableNames, 'Role'))
        roles = lower(string(samples.Role));
        roles(ismissing(roles)) = "";
    end
end

function y = responsesOf(part, kind, name)
    y = part.Y;
    if kind ~= "pls"
        % PCA uses responses only for colour; incomplete ones are left out.
        if ~isempty(y) && ~all(isfinite(y), 'all')
            y = [];
        end
        return
    end
    if isempty(y)
        error('patworks:inspector:MissingResponses', ...
            'The %s rows have no responses; a PLS inspector needs reference values.', name);
    end
    missing = ~all(isfinite(y), 2);
    if any(missing)
        error('patworks:inspector:MissingReferences', ...
            ['%d %s rows have no reference value. Keep the rows with references: ' ...
            'd.withReferences().'], nnz(missing), name);
    end
end

function info = sampleInfo(part, rows)
    %sampleInfo - Sample IDs, the sample table and the rows of the source data
    samples = part.Samples;
    ids = string(part.SampleID);
    keep = ~strcmp(samples.Properties.VariableNames, 'SampleID');
    info = struct('SampleIDs', ids(:), 'Samples', samples(:, keep), 'DataRows', double(rows(:)));
end

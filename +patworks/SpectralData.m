classdef SpectralData
    %SpectralData - Spectra with their axis, responses and sample metadata
    %   D = patworks.SpectralData(X) wraps an n-by-p matrix of spectra (samples
    %   in rows). The matrix is stored unchanged; the axis, responses and
    %   sample table travel with it through subsetting, preprocessing, models
    %   and plots. Use it as the input to fit, transform, predict and
    %   patworks.plot so the axis and responses never have to be passed by
    %   hand; plain matrices still work everywhere.
    %
    %   D = patworks.SpectralData(X,Name=Value) also sets the options below.
    %   Preprocessing steps, pipelines and models accept D wherever they accept
    %   a matrix and take the responses and axis from it when not given.
    %
    %   Options:
    %       Axis          - 1-by-p axis values, e.g. wavelengths (default 1:p)
    %       AxisName      - axis name, e.g. "Wavelength" (default "Variable")
    %       AxisUnits     - axis units, e.g. "nm" (default "")
    %       Y             - n-by-q reference responses (default empty)
    %       ResponseNames - 1-by-q response names (default "y", or "y1".."yq")
    %       ResponseUnits - 1-by-q response units (default "")
    %       Samples       - n-row table of sample metadata (Role, Batch, ...)
    %       SampleID      - n sample identifiers (default 1..n); stored in Samples
    %       Name          - short dataset name, shown in plot subtitles
    %       Info          - struct of study notes (e.g. reference precision)
    %       Provenance    - struct of source, citation and terms
    %
    %   Properties:
    %       X, Axis, Y, Samples, ... - the values set above (read-only)
    %       NumSamples, NumVariables, NumResponses - sizes
    %       SampleID      - Samples.SampleID
    %
    %   Methods (each returns a new SpectralData):
    %       rows(D,I)          - keep rows I (logical mask or indices)
    %       role(D,NAMES)      - keep rows whose Samples.Role is in NAMES (any case)
    %       where(D,COL,VALUE) - keep rows whose Samples.(COL) equals VALUE
    %       window(D,LOW,HIGH) - keep columns with LOW <= axis value <= HIGH
    %       select(D,I,J)      - keep rows I and columns J (':' keeps all)
    %       withX(D,X2,AXIS)   - same samples and responses with new spectra
    %   double(D) returns X; metadata(D) returns the struct (XAxis, XAxisUnits,
    %   SampleIDs) that steps and models receive.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration").window(600, 1700);
    %       disp(cal)
    %       patworks.plot.spectra(cal, ColorBy="API");
    %
    %   See also patworks.datasets.load, patworks.Pipeline, patworks.plot.spectra

    properties (SetAccess = private)
        X double = zeros(0,0)
        Axis (1,:) double = zeros(1,0)
        AxisName (1,1) string = "Variable"
        AxisUnits (1,1) string = ""
        Y double = zeros(0,0)
        ResponseNames (1,:) string = strings(1,0)
        ResponseUnits (1,:) string = strings(1,0)
        Samples table = table()
        Name (1,1) string = ""
        Info (1,1) struct = struct()
        Provenance (1,1) struct = struct()
    end

    properties (Dependent)
        NumSamples
        NumVariables
        NumResponses
        SampleID
    end

    methods
        function obj = SpectralData(X, options)
            arguments
                X {mustBeNumeric, mustBeReal}
                options.Axis = []
                options.AxisName (1,1) string = "Variable"
                options.AxisUnits (1,1) string = ""
                options.Y = []
                options.ResponseNames = []
                options.ResponseUnits = []
                options.Samples = []
                options.SampleID = []
                options.Name (1,1) string = ""
                options.Info (1,1) struct = struct()
                options.Provenance (1,1) struct = struct()
            end
            if ~ismatrix(X)
                error('patworks:data:Shape','X must be a samples-by-variables matrix.');
            end
            X = double(X);
            [n, p] = size(X);
            obj.X = X;

            axis = options.Axis;
            if isempty(axis)
                axis = 1:p;
            end
            if ~isnumeric(axis) || numel(axis) ~= p || any(~isfinite(axis))
                error('patworks:data:Axis', ...
                    'Axis must hold one finite value per column (%d).', p);
            end
            obj.Axis = double(reshape(axis, 1, []));
            obj.AxisName = options.AxisName;
            obj.AxisUnits = options.AxisUnits;

            Y = options.Y;
            if isvector(Y) && numel(Y) == n && n > 1
                Y = reshape(Y, [], 1);
            end
            if ~isempty(Y) && (~isnumeric(Y) || size(Y,1) ~= n)
                error('patworks:data:Responses', ...
                    'Y must have one row per sample (%d).', n);
            end
            obj.Y = double(Y);
            q = size(obj.Y, 2);
            obj.ResponseNames = namesOrDefault(options.ResponseNames, q, 'ResponseNames');
            obj.ResponseUnits = unitsOrDefault(options.ResponseUnits, q);

            samples = options.Samples;
            if isempty(samples)
                samples = table((1:n).', 'VariableNames', {'SampleID'});
            end
            if ~istable(samples) || height(samples) ~= n
                error('patworks:data:Samples', ...
                    'Samples must be a table with one row per sample (%d).', n);
            end
            if ~isempty(options.SampleID)
                ids = options.SampleID;
                if numel(ids) ~= n
                    error('patworks:data:SampleID','Supply one SampleID per sample (%d).', n);
                end
                samples.SampleID = reshape(ids, [], 1);
            elseif ~ismember('SampleID', samples.Properties.VariableNames)
                samples.SampleID = (1:n).';
            end
            obj.Samples = movevars(samples, 'SampleID', 'Before', 1);
            obj.Name = options.Name;
            obj.Info = options.Info;
            obj.Provenance = options.Provenance;
        end

        function value = get.NumSamples(obj)
            value = size(obj.X, 1);
        end

        function value = get.NumVariables(obj)
            value = size(obj.X, 2);
        end

        function value = get.NumResponses(obj)
            value = size(obj.Y, 2);
        end

        function value = get.SampleID(obj)
            value = obj.Samples.SampleID;
        end

        function out = rows(obj, index)
            %rows - Keep the given rows (logical mask or numeric indices)
            arguments
                obj (1,1) patworks.SpectralData
                index {mustBeVector}
            end
            index = rowIndex(obj, index);
            out = obj;
            out.X = obj.X(index, :);
            if ~isempty(obj.Y)
                out.Y = obj.Y(index, :);
            end
            out.Samples = obj.Samples(index, :);
        end

        function out = role(obj, names)
            %role - Keep rows whose Samples.Role is one of NAMES (case-insensitive)
            arguments
                obj (1,1) patworks.SpectralData
                names {mustBeText}
            end
            if ~ismember('Role', obj.Samples.Properties.VariableNames)
                error('patworks:data:NoRole', ...
                    'This dataset has no Role column; use rows or where instead.');
            end
            values = lower(string(obj.Samples.Role));
            keep = ismember(values, lower(string(names)));
            if ~any(keep)
                error('patworks:data:UnknownRole', 'No rows have Role %s. Available roles: %s.', ...
                    strjoin(string(names), ", "), strjoin(unique(string(obj.Samples.Role)).', ", "));
            end
            out = obj.rows(keep);
        end

        function out = where(obj, column, value)
            %where - Keep rows whose Samples.(COLUMN) equals VALUE (or is in VALUE)
            arguments
                obj (1,1) patworks.SpectralData
                column (1,1) string
                value
            end
            if ~ismember(column, obj.Samples.Properties.VariableNames)
                error('patworks:data:NoColumn', 'Samples has no column "%s".', column);
            end
            values = obj.Samples.(column);
            if isstring(values) || iscellstr(values) || ischar(values) || iscategorical(values)
                keep = ismember(string(values), string(value));
            else
                keep = ismember(values, value);
            end
            out = obj.rows(keep);
        end

        function out = window(obj, low, high)
            %window - Keep columns whose axis value lies in [LOW, HIGH]
            arguments
                obj (1,1) patworks.SpectralData
                low (1,1) double
                high (1,1) double
            end
            keep = obj.Axis >= min(low, high) & obj.Axis <= max(low, high);
            if ~any(keep)
                error('patworks:data:EmptyWindow', ...
                    'No axis values lie between %g and %g.', low, high);
            end
            out = obj.select(':', keep);
        end

        function out = select(obj, rowIndexIn, columnIndex)
            %select - Keep given rows and columns (':' keeps all)
            arguments
                obj (1,1) patworks.SpectralData
                rowIndexIn = ':'
                columnIndex = ':'
            end
            if ~(ischar(rowIndexIn) && strcmp(rowIndexIn, ':'))
                obj = obj.rows(rowIndexIn);
            end
            out = obj;
            if ~(ischar(columnIndex) && strcmp(columnIndex, ':'))
                if islogical(columnIndex) && numel(columnIndex) ~= obj.NumVariables
                    error('patworks:data:Index','A logical column mask needs %d elements.', obj.NumVariables);
                end
                out.X = obj.X(:, columnIndex);
                out.Axis = obj.Axis(columnIndex);
            end
        end

        function out = withX(obj, X, axis)
            %withX - Same samples and responses with new spectra (and axis)
            %   OUT = withX(D,X) requires X to keep D's number of columns.
            %   OUT = withX(D,X,AXIS) sets a new axis for a different width.
            arguments
                obj (1,1) patworks.SpectralData
                X {mustBeNumeric, mustBeReal}
                axis = []
            end
            if size(X, 1) ~= obj.NumSamples
                error('patworks:data:Shape','X must keep %d rows.', obj.NumSamples);
            end
            if isempty(axis)
                if size(X, 2) ~= obj.NumVariables
                    error('patworks:data:Axis', ...
                        'Supply a new axis when the number of columns changes.');
                end
                axis = obj.Axis;
            end
            if numel(axis) ~= size(X, 2)
                error('patworks:data:Axis','The axis needs one value per column.');
            end
            out = obj;
            out.X = double(X);
            out.Axis = double(reshape(axis, 1, []));
        end

        function X = double(obj)
            %double - The numeric spectra matrix
            X = obj.X;
        end

        function m = metadata(obj)
            %metadata - Estimator metadata (XAxis, XAxisUnits, SampleIDs)
            %   XAxisUnits is left out when the axis has no units, because
            %   feature schemas accept only a nonempty unit name.
            m = struct('XAxis', obj.Axis, ...
                'SampleIDs', reshape(string(obj.Samples.SampleID), [], 1));
            if strlength(obj.AxisUnits) > 0
                m.XAxisUnits = obj.AxisUnits;
            end
        end

        function text = axisLabel(obj)
            %axisLabel - "Name (units)" for plot axes
            text = obj.AxisName;
            if strlength(obj.AxisUnits) > 0
                text = text + " (" + obj.AxisUnits + ")";
            end
        end

        function text = responseLabel(obj, index)
            %responseLabel - "Name (units)" of response INDEX (default 1)
            arguments
                obj (1,1) patworks.SpectralData
                index (1,1) double {mustBeInteger, mustBePositive} = 1
            end
            if index > obj.NumResponses
                error('patworks:data:Responses','This dataset has %d responses.', obj.NumResponses);
            end
            text = obj.ResponseNames(index);
            if strlength(obj.ResponseUnits(index)) > 0 && ...
                    ~contains(text, "(" + obj.ResponseUnits(index) + ")")
                text = text + " (" + obj.ResponseUnits(index) + ")";
            end
        end

        function disp(obj)
            %disp - One-paragraph summary
            if ~isscalar(obj)
                builtin('disp', obj);
                return
            end
            heading = "SpectralData";
            if strlength(obj.Name) > 0
                heading = heading + " """ + obj.Name + """";
            end
            fprintf('  %s: %d samples x %d variables', heading, obj.NumSamples, obj.NumVariables);
            if obj.NumVariables > 0
                fprintf(' (%s %g-%g%s)', obj.AxisName, min(obj.Axis), max(obj.Axis), ...
                    unitSuffix(obj.AxisUnits));
            end
            fprintf('\n');
            if obj.NumResponses > 0
                labels = strings(1, obj.NumResponses);
                for k = 1:obj.NumResponses
                    labels(k) = obj.responseLabel(k);
                end
                fprintf('    Responses: %s\n', strjoin(labels, ", "));
            end
            columns = setdiff(obj.Samples.Properties.VariableNames, {'SampleID'}, 'stable');
            if ~isempty(columns)
                fprintf('    Samples:   %s\n', strjoin(string(columns), ", "));
            end
            if ismember('Role', obj.Samples.Properties.VariableNames)
                [roles, ~, which] = unique(string(obj.Samples.Role), 'stable');
                counts = accumarray(which, 1);
                parts = roles + " (" + string(counts) + ")";
                fprintf('    Roles:     %s\n', strjoin(parts.', ", "));
            end
        end
    end
end

function index = rowIndex(obj, index)
    if islogical(index)
        if numel(index) ~= obj.NumSamples
            error('patworks:data:Index','A logical row mask needs %d elements.', obj.NumSamples);
        end
        index = find(index);
    else
        mustBeInteger(index);
        mustBePositive(index);
        if any(index > obj.NumSamples)
            error('patworks:data:Index','Row index exceeds %d samples.', obj.NumSamples);
        end
    end
    index = reshape(index, [], 1);
end

function names = namesOrDefault(names, q, label)
    if isempty(names)
        if q == 1
            names = "y";
        else
            names = "y" + string(1:q);
        end
    end
    names = reshape(string(names), 1, []);
    if numel(names) ~= q
        error('patworks:data:Responses','%s needs one entry per response (%d).', label, q);
    end
end

function units = unitsOrDefault(units, q)
    if isempty(units)
        units = repmat("", 1, q);
    end
    units = reshape(string(units), 1, []);
    if isscalar(units) && q > 1
        units = repmat(units, 1, q);
    end
    if numel(units) ~= q
        error('patworks:data:Responses','ResponseUnits needs one entry per response (%d).', q);
    end
end

function text = unitSuffix(units)
    text = "";
    if strlength(units) > 0
        text = " " + units;
    end
end

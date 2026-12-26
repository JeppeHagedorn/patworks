classdef SpectralData < matlab.mixin.indexing.RedefinesParen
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
    %   Classifiers (PLSDA, SIMCA, SVMDA) take their labels from the class
    %   column instead (see ClassColumn), never from the numeric responses.
    %
    %   Options:
    %       Axis          - 1-by-p axis values, e.g. wavelengths (default 1:p)
    %       AxisName      - axis name, e.g. "Wavelength" (default "Variable")
    %       AxisUnits     - axis units, e.g. "nm" (default "")
    %       Y             - n-by-q reference responses (default empty)
    %       ResponseNames - 1-by-q response names (default "y", or "y1".."yq")
    %       ResponseUnits - 1-by-q response units (default "")
    %       Samples       - n-row table of sample metadata (Role, Batch, ...)
    %       SampleIDs     - n sample identifiers (default 1..n); stored in
    %                       Samples.SampleID. SampleID= is accepted too.
    %       ClassColumn   - Samples column with the class labels (default "":
    %                       a categorical or string column named "Class")
    %       Name          - short dataset name, shown in plot subtitles
    %       Info          - struct of study notes (e.g. reference precision)
    %       Provenance    - struct of source, citation and terms
    %
    %   Properties:
    %       X, Axis, Y, Samples, ... - the values set above (read-only)
    %       NumSamples, NumVariables, NumResponses - sizes
    %       SampleID      - Samples.SampleID
    %
    %   Select (each returns a new SpectralData):
    %       D(I), D(I,J)       - rows I (and columns J), like rows and select;
    %                            D(I) = [] deletes rows
    %       rows(D,I)          - keep rows I (logical mask or indices)
    %       role(D,NAMES)      - keep rows whose Samples.Role is in NAMES (any case)
    %       where(D,COL,VALUE) - keep rows whose Samples.(COL) equals VALUE
    %       window(D,LOW,HIGH) - keep columns with LOW <= axis value <= HIGH
    %       select(D,I,J)      - keep rows I and columns J (':' keeps all)
    %       withReferences(D,R) - keep rows with finite responses R (default all)
    %       response(D,NAMES)  - keep the named responses (one of several)
    %   Combine and reshape:
    %       [D1; D2]           - stack samples on the same axis (vertcat);
    %                            responses are matched by name, gaps are NaN
    %       join(D,T,Key=K)    - add the columns of table T to Samples, matching
    %                            T.(K) to Samples.(K) (Key default "SampleID")
    %       average(D,By=COL,Statistic=S) - one row per value of Samples.(COL)
    %                            (By default "SampleID"; S "mean" or "median"),
    %                            with a NumReplicates column
    %       resample(D,AXIS,Method=M,Extrapolate=E) - interpolate onto a new
    %                            axis (or another SpectralData's axis); Method
    %                            "linear" (default), "pchip" or "spline"
    %       withX(D,X2,AXIS)   - same samples and responses with new spectra
    %       withClassColumn(D,COL) - set ClassColumn
    %   Read and export:
    %       hasReference(D,R)  - true for rows whose responses R are finite
    %       classLabels(D)     - the class labels (error if there are none)
    %       hasClassLabels(D)  - true when a class column is set or found
    %       toTable(D,WideSpectra=W) - Samples, responses and spectra in one
    %                            table (spectra as matrix X, or one column per
    %                            axis value when W is true)
    %       export(D,FILE)     - .csv (SampleID, metadata, responses, then one
    %                            column per axis value) or .mat (the object)
    %   double(D) returns X; metadata(D) returns the struct (XAxis, XAxisUnits,
    %   SampleIDs) that steps and models receive.
    %
    %   Notes:
    %       D is one object: numel(D) and size(D) are 1; use NumSamples and
    %       NumVariables for the data size.
    %       Guide: docs/DATA.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration").window(600, 1700);
    %       disp(cal)
    %       first = cal(1:10);           % the first ten samples, like cal.rows(1:10)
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
        ClassColumn (1,1) string = ""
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
                options.SampleIDs = []
                options.SampleID = []
                options.ClassColumn (1,1) string = ""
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
            ids = options.SampleIDs;
            if ~isempty(options.SampleID)
                if ~isempty(ids) && ~isequal(reshape(ids, [], 1), reshape(options.SampleID, [], 1))
                    error('patworks:arguments:AliasConflict', ...
                        'SpectralData: SampleIDs and SampleID were both given with different values; use SampleIDs only.');
                end
                ids = options.SampleID;
            end
            if ~isempty(ids)
                if numel(ids) ~= n
                    error('patworks:data:SampleID','Supply one SampleID per sample (%d).', n);
                end
                samples.SampleID = reshape(ids, [], 1);
            elseif ~ismember('SampleID', samples.Properties.VariableNames)
                samples.SampleID = (1:n).';
            end
            obj.Samples = movevars(samples, 'SampleID', 'Before', 1);
            obj.ClassColumn = checkedClassColumn(obj.Samples, options.ClassColumn);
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
                    ['This dataset has no Role column. Select rows with rows or where, or make a ' ...
                    'split with patworks.modelSelection.makeSplits (Method="holdout" for a test set).']);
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
            requireColumn(obj.Samples, column, "Samples");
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
            if ~isColon(rowIndexIn)
                obj = obj.rows(rowIndexIn);
            end
            out = obj;
            if ~isColon(columnIndex)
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

        function out = join(obj, tbl, options)
            %join - Add sample-metadata columns from a table, matched by a key
            %   OUT = join(D,T) adds every column of T except the key to
            %   D.Samples, matching T.SampleID to D.SampleID (a left join: rows
            %   of D keep their order; rows without a match get missing values).
            %   join(D,T,Key=K) matches on column K, present in both tables.
            arguments
                obj (1,1) patworks.SpectralData
                tbl table
                options.Key (1,1) string = "SampleID"
            end
            key = options.Key;
            requireColumn(obj.Samples, key, "Samples");
            requireColumn(tbl, key, "The table");
            [left, right] = comparableKeys(obj.Samples.(key), tbl.(key));
            if numel(unique(right)) < numel(right)
                error('patworks:data:DuplicateKey', ...
                    'The table has repeated values in its key column "%s"; each key must appear once.', key);
            end
            added = setdiff(string(tbl.Properties.VariableNames), key, 'stable');
            clash = added(ismember(added, string(obj.Samples.Properties.VariableNames)));
            if ~isempty(clash)
                error('patworks:data:ColumnExists', ...
                    'Samples already has column(s) %s; rename or remove them in the table first.', ...
                    strjoin(clash, ", "));
            end
            [found, location] = ismember(left, right);
            samples = obj.Samples;
            for column = added
                filled = missingColumn(tbl.(column), obj.NumSamples);
                filled(found, :) = tbl.(column)(location(found), :);
                samples.(column) = filled;
            end
            out = obj;
            out.Samples = samples;
        end

        function out = average(obj, options)
            %average - Average replicate spectra and responses per group
            %   OUT = average(D) returns one row per SampleID with the mean
            %   spectrum and the mean responses (NaN responses are ignored).
            %   average(D,By=COL) groups by Samples.(COL) instead, and
            %   Statistic="median" takes medians. Groups keep the order of their
            %   first row; Samples keeps that first row and gains NumReplicates
            %   (the number of rows averaged; an existing NumReplicates is summed).
            arguments
                obj (1,1) patworks.SpectralData
                options.By (1,1) string = "SampleID"
                options.Statistic (1,1) string {mustBeMember(options.Statistic, ["mean","median"])} = "mean"
            end
            requireColumn(obj.Samples, options.By, "Samples");
            groupKeys = obj.Samples.(options.By);
            if ~(isvector(groupKeys) || isempty(groupKeys)) || istable(groupKeys)
                error('patworks:data:Samples', 'Samples.%s must be one value per row.', options.By);
            end
            [~, first, group] = unique(groupKeys(:), 'stable');
            first = first(:);
            group = group(:);
            groups = numel(first);
            replicates = accumarray(group, 1, [groups 1]);
            hasY = ~isempty(obj.Y);
            Ym = obj.Y;
            if options.Statistic == "mean"
                S = sparse(group, (1:obj.NumSamples).', 1, groups, obj.NumSamples);
                Xm = full(S * obj.X) ./ replicates;
                if hasY
                    present = ~isnan(obj.Y);
                    Yz = obj.Y;
                    Yz(~present) = 0;
                    Ym = full(S * Yz) ./ full(S * double(present));
                end
            else
                [~, order] = sort(group);
                stops = cumsum(replicates);
                starts = stops - replicates + 1;
                Xm = zeros(groups, obj.NumVariables);
                if hasY
                    Ym = NaN(groups, obj.NumResponses);
                end
                for g = 1:groups
                    members = order(starts(g):stops(g));
                    Xm(g, :) = median(obj.X(members, :), 1);
                    if hasY
                        Ym(g, :) = median(obj.Y(members, :), 1, 'omitnan');
                    end
                end
            end
            samples = obj.Samples(first, :);
            if ismember('NumReplicates', samples.Properties.VariableNames)
                samples.NumReplicates = accumarray(group, double(obj.Samples.NumReplicates), [groups 1]);
            else
                samples.NumReplicates = replicates;
            end
            out = obj;
            out.X = Xm;
            out.Y = Ym;
            out.Samples = samples;
        end

        function out = resample(obj, newAxis, options)
            %resample - Interpolate the spectra onto a new axis
            %   OUT = resample(D,AXIS) interpolates every spectrum linearly
            %   onto AXIS (ascending or descending; D's axis may run either
            %   way). AXIS may be another SpectralData, whose axis is used, so
            %   [D1; resample(D2,D1)] stacks data from two instruments.
            %   Method="pchip" or "spline" changes the interpolation. New axis
            %   values outside D's axis are an error unless Extrapolate=true.
            %   The axis name and units are kept.
            arguments
                obj (1,1) patworks.SpectralData
                newAxis
                options.Method (1,1) string {mustBeMember(options.Method, ["linear","pchip","spline"])} = "linear"
                options.Extrapolate (1,1) logical = false
            end
            if isa(newAxis, 'patworks.SpectralData')
                if ~unitsAgree(obj.AxisUnits, newAxis.AxisUnits)
                    error('patworks:data:AxisMismatch', ...
                        'The axes have different units (%s and %s); convert one first.', ...
                        obj.AxisUnits, newAxis.AxisUnits);
                end
                newAxis = newAxis.Axis;
            end
            if ~isnumeric(newAxis) || ~isvector(newAxis) || any(~isfinite(newAxis))
                error('patworks:data:Axis', 'The new axis must be a nonempty vector of finite values.');
            end
            newAxis = double(reshape(newAxis, 1, []));
            if obj.NumVariables < 2
                error('patworks:data:Axis', 'Resampling needs at least two variables.');
            end
            [axisSorted, order] = sort(obj.Axis);
            if any(diff(axisSorted) == 0)
                error('patworks:data:Axis', 'The axis has repeated values; resampling needs distinct values.');
            end
            low = axisSorted(1);
            high = axisSorted(end);
            tolerance = 1e-9 * (high - low);
            outside = newAxis < low - tolerance | newAxis > high + tolerance;
            query = newAxis;
            if ~options.Extrapolate
                if any(outside)
                    error('patworks:data:Extrapolation', ['%d new axis values lie outside the ' ...
                        'data axis (%g to %g%s). Narrow the new axis (window) or pass Extrapolate=true.'], ...
                        nnz(outside), low, high, unitSuffix(obj.AxisUnits));
                end
                query = min(max(query, low), high);
            end
            if obj.NumSamples == 0
                Xn = zeros(0, numel(query));
            else
                Xn = interp1(axisSorted(:), obj.X(:, order).', query(:), ...
                    char(options.Method), 'extrap').';
                Xn = reshape(Xn, obj.NumSamples, numel(query));
            end
            out = obj.withX(Xn, newAxis);
        end

        function tf = hasReference(obj, response)
            %hasReference - True for rows whose reference responses are finite
            %   TF = hasReference(D) is an n-by-1 logical, true where every
            %   response is finite (false everywhere when D has no responses).
            %   hasReference(D,R) checks only responses R (names or indices).
            arguments
                obj (1,1) patworks.SpectralData
                response = []
            end
            if isempty(response) && obj.NumResponses == 0
                tf = false(obj.NumSamples, 1);
                return
            end
            columns = responseColumns(obj, response);
            tf = all(isfinite(obj.Y(:, columns)), 2);
        end

        function out = response(obj, names)
            %response - Keep the named responses (same samples and spectra)
            %   OUT = response(D,NAMES) keeps the responses NAMES (names or
            %   column numbers, in the order given) with their units, for
            %   example to model one constituent of several:
            %   corn.response("Moisture"). An unknown name is an error that
            %   lists the responses (patworks:data:UnknownResponse).
            arguments
                obj (1,1) patworks.SpectralData
                names {mustBeNonempty}
            end
            columns = responseColumns(obj, names);
            out = obj;
            out.Y = obj.Y(:, columns);
            out.ResponseNames = obj.ResponseNames(columns);
            out.ResponseUnits = obj.ResponseUnits(columns);
        end

        function out = withReferences(obj, response)
            %withReferences - Keep rows whose reference responses are finite
            %   OUT = withReferences(D) keeps the rows with every response
            %   finite; withReferences(D,R) checks only responses R.
            arguments
                obj (1,1) patworks.SpectralData
                response = []
            end
            out = obj.rows(obj.hasReference(response));
        end

        function labels = classLabels(obj)
            %classLabels - Class labels from the class column of Samples
            %   LABELS = classLabels(D) returns Samples.(ClassColumn), or a
            %   categorical or string Samples.Class column when ClassColumn is
            %   "". Raises patworks:data:NoClassLabels otherwise.
            arguments
                obj (1,1) patworks.SpectralData
            end
            column = classColumnName(obj);
            if column == ""
                error('patworks:data:NoClassLabels', ['No class labels: pass the labels, ' ...
                    'add a categorical or string Samples column named "Class", or set ClassColumn.']);
            end
            labels = obj.Samples.(column);
        end

        function tf = hasClassLabels(obj)
            %hasClassLabels - True when classLabels(D) would return labels
            arguments
                obj (1,1) patworks.SpectralData
            end
            tf = classColumnName(obj) ~= "";
        end

        function out = withClassColumn(obj, column)
            %withClassColumn - Set the Samples column that holds the class labels
            %   OUT = withClassColumn(D,COL); COL = "" restores automatic detection.
            arguments
                obj (1,1) patworks.SpectralData
                column (1,1) string
            end
            out = obj;
            out.ClassColumn = checkedClassColumn(obj.Samples, column);
        end

        function T = toTable(obj, options)
            %toTable - Samples, responses and spectra in one table
            %   T = toTable(D) returns D.Samples followed by one column per
            %   response (units in VariableUnits) and the spectra as one
            %   n-by-p matrix column "X". WideSpectra=true gives one column per
            %   axis value instead, named by the value (e.g. "1100"). Names
            %   that clash with Samples columns get a suffix ("Class_1").
            arguments
                obj (1,1) patworks.SpectralData
                options.WideSpectra (1,1) logical = false
            end
            T = obj.Samples;
            reserved = ["Properties" "Row" "Variables"];
            taken = [string(T.Properties.VariableNames) reserved];
            responseNames = matlab.lang.makeUniqueStrings(obj.ResponseNames, taken);
            for k = 1:obj.NumResponses
                T.(responseNames(k)) = obj.Y(:, k);
            end
            if obj.NumResponses > 0
                units = T.Properties.VariableUnits;
                if isempty(units)
                    units = repmat({''}, 1, width(T));
                end
                units(width(T) - obj.NumResponses + 1:width(T)) = cellstr(obj.ResponseUnits);
                T.Properties.VariableUnits = units;
            end
            taken = [taken responseNames];
            if options.WideSpectra
                names = matlab.lang.makeUniqueStrings(axisColumnNames(obj.Axis), taken);
                T = [T array2table(obj.X, 'VariableNames', cellstr(names))];
            else
                T.(matlab.lang.makeUniqueStrings("X", taken)) = obj.X;
            end
            T.Properties.Description = char(obj.Name);
        end

        function export(obj, file)
            %export - Write the data to a .csv or .mat file
            %   export(D,FILE) with a .csv FILE writes one row per sample:
            %   the Samples columns (SampleID first), one column per response,
            %   then one column per axis value with the value as its header.
            %   Units, the axis name and Info are not stored in the CSV. With a
            %   .mat FILE it saves D itself as the variable "data".
            arguments
                obj (1,1) patworks.SpectralData
                file (1,1) string
            end
            [~, ~, extension] = fileparts(file);
            switch lower(extension)
                case ".csv"
                    writetable(obj.toTable(WideSpectra=true), file);
                case ".mat"
                    data = obj;
                    save(file, 'data');
                otherwise
                    error('patworks:data:FileType', 'Export to a .csv or .mat file (got "%s").', extension);
            end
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
            %disp - Compact summary: axis, responses and Samples columns
            if ~isscalar(obj)
                builtin('disp', obj);
                return
            end
            heading = "SpectralData";
            if strlength(obj.Name) > 0
                heading = heading + " """ + obj.Name + """";
            end
            fprintf('  %s: %d samples x %d variables\n', heading, obj.NumSamples, obj.NumVariables);
            labels = strings(0, 1);
            texts = strings(0, 1);
            if obj.NumVariables > 0
                labels(end+1) = "Axis";
                texts(end+1) = sprintf('%s %s to %s%s', obj.AxisName, shortNumber(min(obj.Axis)), ...
                    shortNumber(max(obj.Axis)), unitSuffix(obj.AxisUnits));
            end
            q = obj.NumResponses;
            if q > 3
                names = strings(1, q);
                for k = 1:q
                    names(k) = obj.responseLabel(k);
                end
                labels(end+1) = "Responses";
                texts(end+1) = strjoin(names, ", ");
            else
                for k = 1:q
                    labels(end+1) = ""; %#ok<AGROW>
                    if k == 1
                        labels(end) = "Responses";
                    end
                    texts(end+1) = obj.responseLabel(k) + ": " + rangeText(obj.Y(:, k)); %#ok<AGROW>
                end
            end
            distinct = numel(unique(obj.Samples.SampleID));
            if distinct < obj.NumSamples
                labels(end+1) = "SampleID";
                texts(end+1) = sprintf('%d distinct, some repeated', distinct);
            end
            classColumn = classColumnName(obj);
            columns = string(setdiff(obj.Samples.Properties.VariableNames, {'SampleID'}, 'stable'));
            if classColumn ~= ""
                columns = [classColumn, columns(columns ~= classColumn)];
            end
            shown = min(numel(columns), 5);
            for k = 1:shown
                labels(end+1) = columns(k); %#ok<AGROW>
                texts(end+1) = columnSummary(obj.Samples.(columns(k))); %#ok<AGROW>
                if columns(k) == classColumn
                    texts(end) = texts(end) + "  [class labels]";
                end
            end
            if numel(columns) > shown
                labels(end+1) = "";
                texts(end+1) = sprintf('... and %d more Samples columns: %s', numel(columns) - shown, ...
                    strjoin(columns(shown+1:end), ", "));
            end
            if isempty(labels)
                return
            end
            withColon = labels + ":";
            withColon(labels == "") = "";
            widthText = max(strlength(withColon)) + 1;
            for k = 1:numel(labels)
                fprintf('    %s%s\n', pad(withColon(k), widthText), texts(k));
            end
        end

        function varargout = size(obj, varargin)
            %size - Size of the object array (1-by-1); use NumSamples for rows
            [varargout{1:max(nargout, 1)}] = builtin('size', obj, varargin{:});
        end

        function out = cat(dim, varargin)
            %cat - Stack SpectralData along the samples ([D1; D2])
            %   OUT = cat(1,D1,D2,...) and [D1; D2] stack samples measured on
            %   the same axis. Responses are matched by name (missing ones are
            %   NaN); Samples columns are matched by name (missing values are
            %   filled with missing: NaN, <missing>, <undefined>, NaT, '').
            %   Name is kept when equal; Info and Provenance come from the
            %   first input, ClassColumn from the first input that sets one.
            %   Different axes raise patworks:data:AxisMismatch.
            parts = varargin(~cellfun(@(part) isnumeric(part) && isempty(part), varargin));
            if isempty(parts)
                error('patworks:data:Concatenation', 'Nothing to concatenate.');
            end
            if ~all(cellfun(@(part) isa(part, 'patworks.SpectralData'), parts))
                error('patworks:data:Concatenation', 'Only SpectralData can be stacked with SpectralData.');
            end
            if isscalar(parts)
                out = parts{1};
            elseif dim == 1
                out = stackSamples(parts);
            else
                error('patworks:data:Concatenation', ...
                    'Stack samples vertically, [D1; D2]; side-by-side concatenation is not supported.');
            end
        end

        function index = end(obj, position, total)
            %end - Last row (or column) in D(end) and D(end,end)
            if position == 1
                index = obj.NumSamples;
            elseif position == 2 && total == 2
                index = obj.NumVariables;
            else
                index = 1;
            end
        end
    end

    methods (Static)
        function obj = empty(varargin)
            %empty - A SpectralData with no samples and no variables
            obj = patworks.SpectralData(zeros(0, 0));
        end
    end

    methods (Access = protected)
        function varargout = parenReference(obj, indexOp)
            indices = indexOp(1).Indices;
            switch numel(indices)
                case 0
                    out = obj;
                case 1
                    out = obj.select(indices{1}, ':');
                case 2
                    out = obj.select(indices{1}, indices{2});
                otherwise
                    error('patworks:data:Index', 'Index SpectralData as D(ROWS) or D(ROWS,COLUMNS).');
            end
            if isscalar(indexOp)
                varargout{1} = out;
            else
                [varargout{1:nargout}] = out.(indexOp(2:end));
            end
        end

        function obj = parenAssign(obj, indexOp, varargin) %#ok<INUSD>
            error('patworks:data:Assign', ['SpectralData does not support indexed assignment; ' ...
                'use withX, join or rows to build a new object.']);
        end

        function obj = parenDelete(obj, indexOp)
            indices = indexOp(1).Indices;
            if isscalar(indices) || (numel(indices) == 2 && isColon(indices{2}))
                drop = rowIndex(obj, indices{1});
                keep = true(obj.NumSamples, 1);
                keep(drop) = false;
                obj = obj.rows(keep);
            elseif numel(indices) == 2 && isColon(indices{1})
                keep = true(1, obj.NumVariables);
                keep(indices{2}) = false;
                obj = obj.select(':', keep);
            else
                error('patworks:data:Index', 'Delete rows with D(ROWS) = [] or columns with D(:,COLUMNS) = [].');
            end
        end

        function n = parenListLength(obj, indexOp, context)
            if isscalar(indexOp)
                n = 1;
                return
            end
            inner = obj.(indexOp(1));
            n = listLength(inner, indexOp(2:end), context);
        end
    end
end

function out = stackSamples(parts)
    first = parts{1};
    axisUnits = first.AxisUnits;
    for k = 2:numel(parts)
        other = parts{k};
        if ~isequal(other.Axis, first.Axis) || ~unitsAgree(axisUnits, other.AxisUnits)
            error('patworks:data:AxisMismatch', ['Input %d has a different axis (%s) from the first ' ...
                '(%s). Put them on one axis first, e.g. [d1; resample(d2, d1)].'], ...
                k, describeAxis(other), describeAxis(first));
        end
        if axisUnits == ""
            axisUnits = other.AxisUnits;
        end
    end

    names = strings(1, 0);
    units = strings(1, 0);
    for k = 1:numel(parts)
        own = parts{k}.ResponseNames;
        if numel(unique(own)) < numel(own)
            error('patworks:data:Responses', 'Input %d has repeated response names.', k);
        end
        for j = 1:numel(own)
            [known, at] = ismember(own(j), names);
            unit = parts{k}.ResponseUnits(j);
            if ~known
                names(end+1) = own(j); %#ok<AGROW>
                units(end+1) = unit; %#ok<AGROW>
            elseif units(at) == ""
                units(at) = unit;
            elseif ~unitsAgree(units(at), unit)
                error('patworks:data:UnitMismatch', 'Response "%s" has units %s and %s.', ...
                    own(j), units(at), unit);
            end
        end
    end
    heights = cellfun(@(part) part.NumSamples, parts);
    Y = zeros(0, 0);
    if ~isempty(names)
        Y = NaN(sum(heights), numel(names));
        offset = 0;
        for k = 1:numel(parts)
            [~, at] = ismember(parts{k}.ResponseNames, names);
            if ~isempty(at)
                Y(offset + (1:heights(k)), at) = parts{k}.Y;
            end
            offset = offset + heights(k);
        end
    end

    tables = cellfun(@(part) part.Samples, parts, 'UniformOutput', false);
    columns = strings(1, 0);
    for k = 1:numel(tables)
        own = string(tables{k}.Properties.VariableNames);
        columns = [columns, own(~ismember(own, columns))]; %#ok<AGROW>
    end
    samples = table();
    for column = columns
        has = cellfun(@(t) ismember(column, string(t.Properties.VariableNames)), tables);
        template = tables{find(has, 1)}.(column);
        pieces = cell(numel(tables), 1);
        for k = 1:numel(tables)
            if has(k)
                pieces{k} = tables{k}.(column);
            else
                pieces{k} = missingColumn(template, height(tables{k}));
            end
        end
        kinds = cellfun(@class, pieces, 'UniformOutput', false);
        if numel(unique(kinds)) > 1
            % Mixed types: numbers become double (NaN stays missing), text and
            % IDs become string; other mixes are left to vertcat.
            if all(cellfun(@(piece) isnumeric(piece) || islogical(piece), pieces))
                pieces = cellfun(@double, pieces, 'UniformOutput', false);
            elseif column == "SampleID" || all(cellfun(@(piece) isstring(piece) || ...
                    iscellstr(piece) || iscategorical(piece), pieces))
                pieces = cellfun(@string, pieces, 'UniformOutput', false);
            end
        end
        try
            samples.(column) = vertcat(pieces{:});
        catch cause
            error('patworks:data:Samples', 'Samples column "%s" cannot be stacked (%s): %s', ...
                column, strjoin(unique(kinds), ", "), cause.message);
        end
    end
    if width(samples) == 0
        samples = table(zeros(0, 1), 'VariableNames', {'SampleID'});
    end

    blocks = cellfun(@(part) part.X, parts, 'UniformOutput', false);
    out = first;
    out.X = vertcat(blocks{:});
    out.AxisUnits = axisUnits;
    out.Y = Y;
    out.ResponseNames = names;
    out.ResponseUnits = units;
    out.Samples = samples;
    datasetNames = cellfun(@(part) part.Name, parts, 'UniformOutput', false);
    if ~all([datasetNames{:}] == first.Name)
        out.Name = "";
    end
    classColumns = cellfun(@(part) part.ClassColumn, parts, 'UniformOutput', false);
    classColumns = [classColumns{:}];
    classColumns = classColumns(classColumns ~= "");
    if ~isempty(classColumns)
        out.ClassColumn = classColumns(1);
    end
end

function filled = missingColumn(template, rowCount)
    % ROWCOUNT rows of the type of TEMPLATE, all missing (NaN for numbers).
    columns = size(template, 2);
    if islogical(template) || (isnumeric(template) && ~isfloat(template))
        filled = NaN(rowCount, columns);
    elseif iscell(template)
        filled = repmat({''}, rowCount, columns);
    elseif size(template, 1) == 0
        filled = repmat(missing, rowCount, columns);
    else
        filled = template(ones(rowCount, 1), :);
        try
            filled(:) = missing;
        catch
            error('patworks:data:Samples', 'Cannot fill a %s column with missing values.', class(template));
        end
    end
end

function [left, right] = comparableKeys(left, right)
    if (isnumeric(left) || islogical(left)) && (isnumeric(right) || islogical(right))
        left = double(left(:));
        right = double(right(:));
    else
        left = string(left(:));
        right = string(right(:));
    end
end

function columns = responseColumns(obj, response)
    if isempty(response)
        columns = 1:obj.NumResponses;
        return
    end
    available = strjoin(obj.ResponseNames, ", ");
    if available == ""
        available = "none";
    end
    if isnumeric(response)
        columns = reshape(response, 1, []);
        if any(columns ~= fix(columns)) || any(columns < 1) || any(columns > obj.NumResponses)
            error('patworks:data:UnknownResponse', 'Response indices must lie in 1..%d.', obj.NumResponses);
        end
    elseif isstring(response) || ischar(response) || iscellstr(response)
        [found, columns] = ismember(reshape(string(response), 1, []), obj.ResponseNames);
        if ~all(found)
            error('patworks:data:UnknownResponse', 'No response named %s. Responses: %s.', ...
                strjoin(string(response(~found)), ", "), available);
        end
    else
        error('patworks:data:UnknownResponse', 'Name responses by text or index.');
    end
end

function column = checkedClassColumn(samples, column)
    if column ~= ""
        requireColumn(samples, column, "Samples");
    end
end

function column = classColumnName(obj)
    column = obj.ClassColumn;
    if column ~= "" || ~ismember('Class', obj.Samples.Properties.VariableNames)
        return
    end
    candidate = obj.Samples.Class;
    if iscategorical(candidate) || isstring(candidate) || iscellstr(candidate)
        column = "Class";
    end
end

function requireColumn(tbl, column, label)
    if ~ismember(column, string(tbl.Properties.VariableNames))
        error('patworks:data:NoColumn', '%s has no column "%s".', label, column);
    end
end

function tf = isColon(index)
    tf = ischar(index) && strcmp(index, ':');
end

function tf = unitsAgree(a, b)
    tf = a == "" || b == "" || a == b;
end

function phrase = describeAxis(d)
    if d.NumVariables == 0
        phrase = "no variables";
    else
        phrase = sprintf('%s to %s%s, %d points', shortNumber(d.Axis(1)), shortNumber(d.Axis(end)), ...
            unitSuffix(d.AxisUnits), d.NumVariables);
    end
end

function names = axisColumnNames(axis)
    names = compose("%.15g", axis);
    if numel(unique(names)) < numel(names)
        names = compose("%.17g", axis);
    end
end

function phrase = rangeText(column)
    column = double(column(:));
    finite = column(isfinite(column));
    if isempty(finite)
        phrase = "no values";
    else
        phrase = shortNumber(min(finite)) + " to " + shortNumber(max(finite));
    end
    absent = numel(column) - numel(finite);
    if absent > 0
        phrase = phrase + sprintf(", %d missing", absent);
    end
end

function phrase = columnSummary(column)
    if iscategorical(column) || isstring(column) || iscellstr(column) || islogical(column)
        column = string(column(:));
        absent = nnz(ismissing(column));
        [levels, ~, codes] = unique(column(~ismissing(column)), 'stable');
        phrase = levelText(levels, accumarray(codes, 1, [numel(levels) 1]), absent);
    elseif isnumeric(column) && isreal(column)
        column = double(column(:));
        finite = column(isfinite(column));
        [levels, ~, codes] = unique(finite, 'stable');
        if numel(levels) <= 4 && all(levels == round(levels))
            phrase = levelText(string(levels), accumarray(codes, 1, [numel(levels) 1]), ...
                numel(column) - numel(finite));
        else
            phrase = rangeText(column);
        end
    elseif (isdatetime(column) || isduration(column)) && any(~ismissing(column(:)))
        present = column(~ismissing(column));
        phrase = string(min(present)) + " to " + string(max(present));
    else
        phrase = string(class(column));
    end
end

function phrase = levelText(levels, counts, absent)
    if isempty(levels)
        phrase = "no values";
    elseif numel(levels) <= 4
        phrase = strjoin(levels(:).' + " (" + string(counts(:).') + ")", ", ");
    else
        phrase = string(sprintf('%d levels', numel(levels)));
    end
    if absent > 0
        phrase = phrase + sprintf(", %d missing", absent);
    end
end

function phrase = shortNumber(value)
    phrase = string(sprintf('%.4g', value));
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

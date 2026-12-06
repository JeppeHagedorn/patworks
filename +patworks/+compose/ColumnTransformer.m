classdef ColumnTransformer < patworks.Transformer
    %ColumnTransformer - Preprocess different blocks of columns differently
    %   OBJ = patworks.compose.ColumnTransformer(BRANCHES) takes an N-by-3
    %   cell array with one row {NAME, STEP, COLUMNS} per block. FITTED =
    %   fit(OBJ,X) fits each STEP on its own columns and transform returns
    %   the outputs side by side, in branch order (rows are never reordered).
    %   Use it as a Pipeline step when one matrix holds blocks that need
    %   different preprocessing (two spectral ranges, spectra plus process
    %   variables); use FeatureUnion to apply several steps to all columns,
    %   and regression.MultiBlockRegressor for blocks stored separately and
    %   matched by sample ID.
    %
    %   BRANCHES rows:
    %       NAME    - unique valid identifier (not "remainder")
    %       STEP    - unfitted preprocessing step or Pipeline, "passthrough"
    %                 (keep the columns unchanged) or "drop"
    %       COLUMNS - indices, a logical mask, feature names (needs
    %                 Metadata.FeatureNames) or "all"
    %
    %   Options:
    %       Remainder          - "drop" (default) or "passthrough": what
    %                            happens to columns no branch names
    %       PrefixFeatureNames - prefix output names with "NAME__" (true)
    %
    %   Properties (after fit):
    %       FittedBranches - fitted {NAME, STEP, COLUMNS} rows
    %       ColumnIndices  - columns used by each branch
    %       OutputSlices   - first and last output column of each branch
    %       FeatureNamesIn
    %
    %   Notes:
    %       Metadata (XAxis, FeatureNames, XSource, XExternal) is cut per
    %       branch; Metadata.Branches.NAME overrides fields for one branch.
    %       In a Pipeline each branch is refitted in every CV fold.
    %       Guide: docs/MODELS.md (combining blocks).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       test = d.role("test");
    %       visible = d.Axis < 1100;
    %       branches = patworks.compose.ColumnTransformer({"vis", patworks.preprocessing.SNV(), visible; "nir", patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1), ~visible});
    %       model = fit(patworks.Pipeline({branches, patworks.regression.PLS(NumComponents=4, Scale=false)}), cal.X, cal.Y);
    %       fprintf("RMSEP %.3f\n", patworks.metrics.rmse(test.Y, predict(model, test.X)));
    %
    %   See also patworks.compose.FeatureUnion, patworks.Pipeline,
    %   patworks.regression.MultiBlockRegressor

    properties (SetAccess = private)
        Branches cell
        Remainder = "drop"
        PrefixFeatureNames = true
        FittedBranches cell = cell(0, 3)
        ColumnIndices cell = cell(0, 1)
        OutputSlices = zeros(0, 2)
        FeatureNamesIn = strings(1, 0)
    end

    methods
        function obj = ColumnTransformer(branches, options)
            arguments
                branches {mustBeA(branches, 'cell')}
                options.Remainder {mustBeTextScalar} = "drop"
                options.PrefixFeatureNames (1,1) {mustBeA(options.PrefixFeatureNames, 'logical')} = true
            end
            if ~ismatrix(branches) || size(branches, 2) ~= 3 || isempty(branches)
                error('patworks:compose:InvalidBranches', ...
                    'Branches must be a nonempty N-by-3 cell array.');
            end
            nBranches = size(branches, 1);
            names = strings(nBranches, 1);
            for k = 1:nBranches
                [names(k), branches{k, 2}] = validateBranchRow(branches{k, 1}, branches{k, 2});
                branches{k, 1} = names(k);
            end
            if numel(unique(names)) ~= nBranches
                error('patworks:compose:InvalidName', 'Branch names must be unique.');
            end
            mode = string(options.Remainder);
            mustBeMember(mode, ["drop", "passthrough"]);
            obj.Branches = branches;
            obj.Remainder = mode;
            obj.PrefixFeatureNames = options.PrefixFeatureNames;
        end

        function names = getFeatureNamesOut(obj, inputNames)
            %getFeatureNamesOut - Name concatenated branch output variables
            %   NAMES = getFeatureNamesOut(OBJ, INPUT) names each branch block.
            %
            %   See also transformMetadata, fit
            arguments
                obj (1,1) patworks.compose.ColumnTransformer
                inputNames = []
            end
            obj.requireFitted();
            if isempty(inputNames)
                inputNames = obj.FeatureNamesIn;
            else
                inputNames = getFeatureNamesOut@patworks.Transformer(obj, inputNames);
            end
            nFitted = size(obj.FittedBranches, 1);
            parts = cell(1, nFitted);
            for k = 1:nFitted
                columns = obj.ColumnIndices{k};
                step = obj.FittedBranches{k, 2};
                branchNames = reshape(string(inputNames(columns)), 1, []);
                if isa(step, 'patworks.Transformer')
                    branchNames = step.getFeatureNamesOut(branchNames);
                end
                if numel(branchNames) ~= diff(obj.OutputSlices(k, :)) + 1
                    error('patworks:compose:InvalidFeatureNames', ...
                        'A branch must name each fitted output variable.');
                end
                if obj.PrefixFeatureNames
                    branchNames = string(obj.FittedBranches{k, 1}) + "__" + branchNames;
                end
                parts{k} = reshape(branchNames, 1, []);
            end
            names = [strings(1, 0), parts{:}];
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Describe concatenated output blocks and axes
            %   M = transformMetadata(OBJ, M) concatenates compatible branch
            %   axes and returns prefixed feature names and BranchSlices.
            %
            %   See also getFeatureNamesOut, patworks.Pipeline
            arguments
                obj (1,1) patworks.compose.ColumnTransformer
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            obj.requireFitted();
            original = metadata;
            names = obj.FeatureNamesIn;
            if isfield(metadata, 'FeatureNames')
                names = metadata.FeatureNames;
            end
            metadata.FeatureNames = obj.getFeatureNamesOut(names);

            nFitted = size(obj.FittedBranches, 1);
            axisParts = cell(nFitted, 1);
            allAxes = true;
            slices = struct();
            for k = 1:nFitted
                branch = obj.branchMetadata(original, k);
                step = obj.FittedBranches{k, 2};
                if isa(step, 'patworks.Transformer')
                    branch = step.transformMetadata(branch);
                end
                width = diff(obj.OutputSlices(k, :)) + 1;
                if isfield(branch, 'XAxis') && size(branch.XAxis, 2) == width
                    axisParts{k} = branch.XAxis;
                elseif isfield(branch, 'XAxis') && isvector(branch.XAxis) && numel(branch.XAxis) == width
                    axisParts{k} = reshape(branch.XAxis, 1, []);
                else
                    allAxes = false;
                end
                slices.(char(obj.FittedBranches{k, 1})) = obj.OutputSlices(k, 1):obj.OutputSlices(k, 2);
            end

            staleFields = intersect(fieldnames(metadata), {'XAxis', 'Branches', 'XSource', 'XExternal'});
            if ~isempty(staleFields)
                metadata = rmfield(metadata, staleFields);
            end
            if allAxes
                rows = cellfun(@(v) size(v, 1), axisParts);
                if all(rows == rows(1))
                    metadata.XAxis = cat(2, axisParts{:});
                end
            end
            metadata.BranchSlices = slices;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            [nSamples, p] = size(X);
            obj.FeatureNamesIn = resolveFeatureNamesIn(metadata, p);

            branches = obj.Branches;
            nSpec = size(branches, 1);
            selections = cell(nSpec, 1);
            used = false(1, p);
            for k = 1:nSpec
                selection = branches{k, 3};
                isNamed = ischar(selection) || isstring(selection) || iscellstr(selection);
                if isNamed && ~isequal(string(selection), "all") && ~isfield(metadata, 'FeatureNames')
                    error('patworks:compose:InvalidColumns', ...
                        'Named columns require Metadata.FeatureNames during fitting.');
                end
                selections{k} = resolveColumns(selection, obj.FeatureNamesIn, p);
                used(selections{k}) = true;
            end
            if obj.Remainder == "passthrough" && any(~used)
                unused = find(~used);
                branches(end + 1, :) = {"remainder", "passthrough", unused};
                selections{end + 1, 1} = unused;
            end

            isDropped = cellfun(@(s, cols) isempty(cols) || (isstring(s) && s == "drop"), ...
                branches(:, 2), selections);
            obj.FittedBranches = branches(~isDropped, :);
            obj.ColumnIndices = selections(~isDropped);
            nActive = size(obj.FittedBranches, 1);
            obj.OutputSlices = zeros(nActive, 2);

            width = 0;
            for pos = 1:nActive
                step = obj.FittedBranches{pos, 2};
                values = X(:, obj.ColumnIndices{pos});
                if isa(step, 'patworks.Transformer')
                    branchMeta = obj.branchMetadata(metadata, pos);
                    [values, step] = step.fitTransform(values, y, Metadata=branchMeta);
                    obj.FittedBranches{pos, 2} = step;
                else
                    % Validate branch metadata even for passthrough branches
                    obj.branchMetadata(metadata, pos);
                end
                checkOutput(values, nSamples);
                outWidth = size(values, 2);
                obj.OutputSlices(pos, :) = [width + 1, width + outWidth];
                width = width + outWidth;
            end
            if width == 0
                error('patworks:compose:EmptyOutput', 'At least one branch must produce variables.');
            end
            obj.NumFeaturesOut = width;
        end

        function Y = transformWithContextCore(obj, X, metadata)
            nSamples = size(X, 1);
            Y = zeros(nSamples, obj.NumFeaturesOut);
            for k = 1:size(obj.FittedBranches, 1)
                values = X(:, obj.ColumnIndices{k});
                step = obj.FittedBranches{k, 2};
                if isa(step, 'patworks.Transformer')
                    values = step.transform(values, Metadata=obj.branchMetadata(metadata, k));
                end
                checkOutput(values, nSamples);
                range = obj.OutputSlices(k, 1):obj.OutputSlices(k, 2);
                if size(values, 2) ~= numel(range)
                    error('patworks:estimator:FeatureMismatch', 'A branch changed its fitted output width.');
                end
                Y(:, range) = values;
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end
    end

    methods (Access = private)
        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the composite and retain the returned value.');
            end
        end

        function metadata = branchMetadata(obj, metadata, index)
            columns = obj.ColumnIndices{index};
            for field = {'XAxis', 'FeatureNames', 'XSource', 'XExternal'}
                key = field{1};
                if isfield(metadata, key)
                    metadata.(key) = sliceFeatureField(metadata.(key), columns, obj.NumFeaturesIn, key);
                end
            end
            if isfield(metadata, 'Branches')
                metadata = applyBranchOverrides(metadata, char(obj.FittedBranches{index, 1}));
            end
        end
    end
end

function [branchName, step] = validateBranchRow(name, step)
    if ~(ischar(name) || isstring(name)) || ~isscalar(string(name)) || ...
            ~isvarname(char(name)) || string(name) == "remainder"
        error('patworks:compose:InvalidName', ...
            'Branch names must be unique identifiers other than remainder.');
    end
    branchName = string(name);
    if ischar(step) || isstring(step)
        step = string(step);
        if ~isscalar(step) || ~ismember(step, ["drop", "passthrough"])
            error('patworks:compose:InvalidTransformer', ...
                'A branch must use a Transformer, passthrough or drop.');
        end
    elseif ~isa(step, 'patworks.Transformer') || ~isscalar(step) || isa(step, 'handle')
        error('patworks:compose:InvalidTransformer', ...
            'Branches require scalar Transformer values.');
    end
end

function names = resolveFeatureNamesIn(metadata, width)
    if ~isfield(metadata, 'FeatureNames')
        names = "x" + string(0:width - 1);
        return
    end
    names = reshape(string(metadata.FeatureNames), 1, []);
    if numel(names) ~= width
        error('patworks:estimator:FeatureMismatch', 'FeatureNames must match the input width.');
    end
end

function sliced = sliceFeatureField(values, columns, expectedWidth, key)
    if isvector(values) && numel(values) == expectedWidth && ismember(key, {'XAxis', 'FeatureNames'})
        sliced = reshape(values(columns), 1, []);
    elseif ismatrix(values) && size(values, 2) == expectedWidth
        sliced = values(:, columns);
    else
        error('patworks:estimator:FeatureMismatch', '%s metadata must match the composite input width.', key);
    end
end

function metadata = applyBranchOverrides(metadata, name)
    overrides = metadata.Branches;
    if ~isstruct(overrides) || ~isscalar(overrides)
        error('patworks:compose:InvalidMetadata', 'Branches metadata must be a scalar structure.');
    end
    metadata = rmfield(metadata, 'Branches');
    if isfield(overrides, name)
        branch = overrides.(name);
        if ~isstruct(branch) || ~isscalar(branch)
            error('patworks:compose:InvalidMetadata', 'Branch overrides must be scalar structures.');
        end
        keys = fieldnames(branch);
        for k = 1:numel(keys)
            metadata.(keys{k}) = branch.(keys{k});
        end
    end
end

function columns = resolveColumns(selection, names, width)
    if ischar(selection) || isstring(selection) || iscellstr(selection)
        selection = reshape(string(selection), 1, []);
        if isscalar(selection) && selection == "all"
            columns = 1:width;
        else
            [found, columns] = ismember(selection, names);
            if ~all(found) || numel(unique(names)) ~= numel(names)
                error('patworks:compose:InvalidColumns', 'Named columns must resolve uniquely.');
            end
        end
    elseif islogical(selection) && isvector(selection) && numel(selection) == width
        columns = find(selection);
    elseif isnumeric(selection) && isreal(selection) && ...
            (isempty(selection) || isvector(selection)) && all(isfinite(selection)) && ...
            all(selection >= 1 & selection <= width & selection == fix(selection))
        columns = double(selection(:).');
    else
        error('patworks:compose:InvalidColumns', 'Columns must be valid indices, a mask or names.');
    end
    if numel(unique(columns)) ~= numel(columns)
        error('patworks:compose:InvalidColumns', 'Do not repeat a column within the same branch.');
    end
end

function checkOutput(values, rows)
    if ~isnumeric(values) || ~isreal(values) || ~ismatrix(values) || ...
            issparse(values) || size(values, 1) ~= rows || ~all(isfinite(values), 'all')
        error('patworks:compose:InvalidOutput', ...
            'Branches must return finite numeric matrices with unchanged sample rows.');
    end
end

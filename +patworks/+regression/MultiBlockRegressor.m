classdef MultiBlockRegressor
    %MultiBlockRegressor - One regression model on several blocks measured on the same samples
    %   OBJ = patworks.regression.MultiBlockRegressor(Estimator=MODEL) creates
    %   an unfitted model. FITTED = fit(OBJ,BLOCKS,Y) takes BLOCKS, a struct
    %   with one field per block (e.g. BLOCKS.nir, BLOCKS.raman), each a
    %   struct with Data (rows = samples) and SampleIDs; rows are matched by
    %   SampleIDs, each block is preprocessed on its own, the blocks are
    %   joined side by side and MODEL is fitted to the result.
    %   predict(FITTED,BLOCKS) returns predictions (second output: the
    %   matched sample IDs). Use it when two instruments or sensors measured
    %   the same samples; use SPORT for several preprocessings of one
    %   spectrum, and compose.ColumnTransformer for blocks that are already
    %   columns of one matrix.
    %
    %   Options:
    %       Estimator     - unfitted regressor for the joined blocks (PLS())
    %       Preprocessing - struct of unfitted steps by block name; blocks not
    %                       named are mean-centred (StandardScaler(WithStd=false))
    %       Join          - "strict" (default; every block must hold the same
    %                       samples) or "inner" (use the samples in all blocks)
    %       BlockScaling  - "none" (default) or "unit-variance": divide each
    %                       block by its total standard deviation so that
    %                       large blocks do not dominate
    %   Each block may also carry Metadata (axis) and SampleMetadata fields.
    %   fit, diagnostics and score take SampleIDs=IDS, the IDs of the rows of
    %   Y (default: the first block's SampleIDs).
    %
    %   Properties (after fit):
    %       Model               - the fitted Estimator on the joined blocks
    %       FittedPreprocessing - struct of fitted steps by block name
    %       BlockNames, BlockWidths, BlockScale - layout of the joined matrix
    %       TrainingSampleIDs   - samples used in the fit
    %
    %   Methods: transform (the joined, preprocessed matrix), predict,
    %   diagnostics(BLOCKS,Y) (predictions, IDs, residuals, metrics),
    %   score(BLOCKS,Y) (R²).
    %
    %   Notes:
    %       The default Estimator PLS() centres only (Scale=false), so
    %       BlockScaling takes effect; an Estimator with Scale=true autoscales
    %       every column and undoes it.
    %       Guide: docs/MODELS.md (combining blocks).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       d = patworks.datasets.load("corn");
    %       a = d.where("Instrument", "m5");
    %       b = d.where("Instrument", "mp6");
    %       blocks = @(r) struct('m5', struct('Data', a.X(r, :), 'SampleIDs', a.SampleID(r)), 'mp6', struct('Data', b.X(r, :), 'SampleIDs', b.SampleID(r)));
    %       pls = patworks.regression.PLS(NumComponents=6);
    %       model = patworks.regression.MultiBlockRegressor(Estimator=pls, BlockScaling="unit-variance");
    %       model = fit(model, blocks(1:60), a.Y(1:60, 1));
    %       fprintf("RMSEP %.3f\n", patworks.metrics.rmse(a.Y(61:80, 1), predict(model, blocks(61:80))));
    %
    %   See also patworks.regression.SPORT, patworks.compose.ColumnTransformer,
    %   patworks.compose.FeatureUnion, patworks.regression.PLS

    properties (SetAccess = private)
        Estimator
        Preprocessing
        Join = "strict"
        BlockScaling = "none"
        IsFitted = false
        Model = []
        FittedPreprocessing = struct()
        BlockNames = strings(1, 0)
        BlockWidths = []
        BlockScale = []
        TrainingSampleIDs = strings(0, 1)
        NumFeaturesIn = 0
        NumResponses = 0
    end

    methods
        function obj = MultiBlockRegressor(options)
            arguments
                options.Estimator = patworks.regression.PLS()
                options.Preprocessing (1,1) {mustBeA(options.Preprocessing,'struct')} = struct()
                options.Join {mustBeTextScalar,mustBeMember(options.Join,["strict","inner"])} = "strict"
                options.BlockScaling {mustBeTextScalar,mustBeMember( ...
                    options.BlockScaling,["none","unit-variance"])} = "none"
            end
            requireTemplate(options.Estimator);
            names = fieldnames(options.Preprocessing);
            for index = 1:numel(names)
                prefix = options.Preprocessing.(names{index});
                requireTemplate(prefix);
                if ~ismethod(prefix, 'fitTransform') || ~ismethod(prefix, 'transform')
                    error('patworks:regression:InvalidTemplate', ...
                        'Block prefixes need fitTransform and transform.');
                end
            end
            obj.Estimator = options.Estimator;
            obj.Preprocessing = options.Preprocessing;
            obj.Join = string(options.Join);
            obj.BlockScaling = string(options.BlockScaling);
        end

        function obj = fit(obj, blocks, y, options)
            %FIT - Learn aligned block prefixes and a regression model
            arguments
                obj
                blocks
                y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.SampleIDs = []
            end
            [names, blockIDs] = validateBlocks(blocks);
            ids = resolveSourceIDs(options.SampleIDs, blockIDs{1});
            y = patworks.regression.internal.responseMatrix(y, numel(ids), []);

            [parts, retained, rowMaps] = alignedBlocks(blocks, names, blockIDs, ids, obj.Join);
            [~, responseRows] = ismember(retained, ids);
            y = y(responseRows, :);
            if numel(retained) < 2
                error('patworks:regression:TooFewSamples', ...
                    'At least two aligned calibration samples are required.');
            end
            if ~isempty(setdiff(string(fieldnames(obj.Preprocessing)), names))
                error('patworks:regression:BlockNamesMismatch', ...
                    'Preprocessing names must refer to actual blocks.');
            end

            numBlocks = numel(names);
            joined = cell(1, numBlocks);
            obj.BlockNames = reshape(names, 1, []);
            obj.BlockWidths = zeros(1, numBlocks);
            obj.BlockScale = ones(1, numBlocks);
            obj.FittedPreprocessing = struct();
            obj.IsFitted = false;

            for index = 1:numBlocks
                name = names(index);
                prefix = patworks.preprocessing.StandardScaler(WithStd=false);
                if isfield(obj.Preprocessing, name)
                    prefix = obj.Preprocessing.(name);
                end
                metadata = blockMetadata(blocks.(name), rowMaps{index});
                [processed, fitted] = prefix.fitTransform(parts{index}, y, Metadata=metadata);
                processed = patworks.internal.matrix(processed);
                if size(processed, 1) ~= numel(retained)
                    error('patworks:regression:SampleCountChanged', ...
                        'Block prefixes must preserve aligned sample rows.');
                end
                obj.BlockWidths(index) = size(parts{index}, 2);
                if obj.BlockScaling == "unit-variance"
                    scale = sqrt(sum(var(processed, 0, 1)));
                    if scale > 0
                        obj.BlockScale(index) = scale;
                    end
                end
                obj.FittedPreprocessing.(name) = fitted;
                joined{index} = processed / obj.BlockScale(index);
            end

            matrix = cat(2, joined{:});
            obj.Model = obj.Estimator.fit(matrix, y);
            obj.NumFeaturesIn = size(matrix, 2);
            obj.NumResponses = size(y, 2);
            obj.TrainingSampleIDs = retained;
            obj.IsFitted = true;
        end

        function [matrix, ids] = transform(obj, blocks)
            %TRANSFORM - Align and concatenate fitted block transformations
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the multiblock regressor first.');
            end
            [inputNames, ~] = validateBlocks(blocks);
            if ~isempty(setxor(inputNames, obj.BlockNames))
                error('patworks:regression:BlockNamesMismatch', ...
                    'Prediction needs the same named blocks.');
            end
            requested = sampleIDs(blocks.(inputNames(1)).SampleIDs);
            names = obj.BlockNames;
            orderedIDs = arrayfun(@(nm) sampleIDs(blocks.(nm).SampleIDs), names, UniformOutput=false);
            [parts, ids, rowMaps] = alignedBlocks(blocks, names, orderedIDs, requested, obj.Join);

            numBlocks = numel(names);
            joined = cell(1, numBlocks);
            for index = 1:numBlocks
                name = names(index);
                if size(parts{index}, 2) ~= obj.BlockWidths(index)
                    error('patworks:regression:BlockFeatureMismatch', ...
                        'Each block must preserve its calibration feature count.');
                end
                transformed = obj.FittedPreprocessing.(name).transform( ...
                    parts{index}, Metadata=blockMetadata(blocks.(name), rowMaps{index}));
                if size(transformed, 1) ~= numel(ids)
                    error('patworks:regression:SampleCountChanged', ...
                        'Block prefixes must preserve aligned rows.');
                end
                joined{index} = transformed / obj.BlockScale(index);
            end
            matrix = cat(2, joined{:});
        end

        function [prediction, ids] = predict(obj, blocks)
            %PREDICT - Apply the fitted terminal estimator to aligned spectral blocks
            [matrix, ids] = obj.transform(blocks);
            prediction = obj.Model.predict(matrix);
        end

        function data = diagnostics(obj, blocks, y, options)
            %DIAGNOSTICS - Return aligned predictions, residuals, and regression metrics
            arguments
                obj
                blocks
                y = []
                options.SampleIDs = []
            end
            [prediction, ids] = obj.predict(blocks);
            data = struct('Predictions', prediction, 'SampleIDs', ids, ...
                'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                names = fieldnames(blocks);
                sourceIDs = resolveSourceIDs(options.SampleIDs, sampleIDs(blocks.(names{1}).SampleIDs));
                y = patworks.regression.internal.responseMatrix(y, numel(sourceIDs), obj.NumResponses);
                [found, rows] = ismember(ids, sourceIDs);
                if ~all(found)
                    error('patworks:regression:SampleIDsMismatch', ...
                        'Every aligned sample ID must appear in the response SampleIDs.');
                end
                yAligned = y(rows, :);
                data.Residuals = yAligned - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(yAligned, prediction);
            end
        end

        function value = score(obj, blocks, y, options)
            %SCORE - Evaluate response R2 after explicit sample alignment
            arguments
                obj
                blocks
                y
                options.SampleIDs = []
            end
            [prediction, ids] = obj.predict(blocks);
            names = fieldnames(blocks);
            sourceIDs = resolveSourceIDs(options.SampleIDs, sampleIDs(blocks.(names{1}).SampleIDs));
            y = patworks.regression.internal.responseMatrix(y, numel(sourceIDs), obj.NumResponses);
            [found, rows] = ismember(ids, sourceIDs);
            if ~all(found)
                error('patworks:regression:SampleIDsMismatch', ...
                    'Observed responses must identify every predicted sample.');
            end
            value = patworks.metrics.r2(y(rows, :), prediction, VectorAsSamples=false);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end
end

function ids = resolveSourceIDs(explicitIDs, fallbackIDs)
    if isempty(explicitIDs)
        ids = fallbackIDs;
    else
        ids = sampleIDs(explicitIDs);
    end
end

function requireTemplate(value)
    if ~isobject(value) || isa(value, 'handle') || ~isprop(value, 'IsFitted') || value.IsFitted
        error('patworks:regression:InvalidTemplate', 'Supply an unfitted value estimator or prefix.');
    end
end

function [names, parsedIDs] = validateBlocks(blocks)
    if ~isstruct(blocks) || ~isscalar(blocks) || isempty(fieldnames(blocks))
        error('patworks:regression:InvalidBlocks', 'Supply a scalar structure of named spectral blocks.');
    end
    names = string(fieldnames(blocks));
    parsedIDs = cell(1, numel(names));
    for index = 1:numel(names)
        block = blocks.(names(index));
        if ~isstruct(block) || ~isscalar(block) || ~all(isfield(block, {'Data', 'SampleIDs'}))
            error('patworks:regression:InvalidBlocks', 'Each block requires Data and SampleIDs.');
        end
        matrix = patworks.internal.matrix(block.Data);
        ids = sampleIDs(block.SampleIDs);
        if size(matrix, 1) ~= numel(ids)
            error('patworks:regression:SampleIDsMismatch', 'Block identifiers must label every data row.');
        end
        parsedIDs{index} = ids;
    end
end

function ids = sampleIDs(ids)
    if ~(isnumeric(ids) || isstring(ids) || iscellstr(ids) || iscategorical(ids)) || ...
            ~isvector(ids) || isempty(ids)
        error('patworks:regression:InvalidSampleIDs', 'Use a nonempty numeric or text identifier vector.');
    end
    if isnumeric(ids) && (~isreal(ids) || any(~isfinite(ids)))
        error('patworks:regression:InvalidSampleIDs', 'Numeric sample identifiers must be finite and real.');
    end
    if isfloat(ids)
        ids = compose('%.17g', double(ids(:)));
    else
        ids = string(ids(:));
    end
    if any(ismissing(ids) | strlength(ids) == 0)
        error('patworks:regression:InvalidSampleIDs', 'Sample identifiers must be present.');
    end
    if numel(unique(ids)) ~= numel(ids)
        error('patworks:regression:DuplicateSampleIDs', 'Sample identifiers must be unique within each block.');
    end
end

function [parts, retained, rowMaps] = alignedBlocks(blocks, names, blockIDs, requested, join)
    retained = requested;
    for index = 1:numel(names)
        ids = blockIDs{index};
        if join == "strict" && (numel(ids) ~= numel(requested) || ~all(ismember(requested, ids)))
            error('patworks:regression:SampleIDsMismatch', ...
                'Strict block alignment requires matching sample sets.');
        end
        retained = retained(ismember(retained, ids));
    end
    if isempty(retained)
        error('patworks:regression:SampleIDsMismatch', 'The blocks have no common samples.');
    end
    parts = cell(1, numel(names));
    rowMaps = cell(1, numel(names));
    for index = 1:numel(names)
        [~, rows] = ismember(retained, blockIDs{index});
        parts{index} = double(blocks.(names(index)).Data(rows, :));
        rowMaps{index} = rows;
    end
end

function metadata = blockMetadata(block, rows)
    metadata = struct();
    if isfield(block, 'Metadata')
        if ~isstruct(block.Metadata) || ~isscalar(block.Metadata)
            error('patworks:regression:InvalidMetadata', 'Each block Metadata must be a scalar structure.');
        end
        metadata = block.Metadata;
    end
    if isfield(block, 'SampleMetadata')
        aligned = block.SampleMetadata;
        if ~isstruct(aligned) || ~isscalar(aligned)
            error('patworks:regression:InvalidMetadata', 'Block SampleMetadata must be a scalar structure.');
        end
        fields = fieldnames(aligned);
        for index = 1:numel(fields)
            field = fields{index};
            value = aligned.(field);
            if isfield(metadata, field) || size(value, 1) ~= size(block.Data, 1)
                error('patworks:regression:InvalidMetadata', ...
                    'SampleMetadata needs distinct names and one row per original block sample.');
            end
            selectors = repmat({':'}, 1, ndims(value));
            selectors{1} = rows;
            metadata.(field) = value(selectors{:});
        end
    end
end

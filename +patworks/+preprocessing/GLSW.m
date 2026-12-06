classdef GLSW < patworks.Transformer
    %GLSW - Attenuate measured nuisance variation by generalized least squares
    %   OBJ = GLSW(Alpha=0.02, Mode="single") builds a compact thin-basis
    %   GLSW filter from X or Metadata.XExternal. Mode="paired" learns from
    %   nuisance-minus-XReference differences (optional ApplyMean=true), and
    %   Mode="grouped" uses within-group variation defined by Metadata.SampleIDs.
    %
    %   See also EPO, patworks.Pipeline

    properties (SetAccess = private)
        Alpha = 0.02
        Mode = "single"
        Normalization = "relative"
        Center = true
        NumComponents = Inf
        ApplyMean = false
        Basis = []
        Eigenvalues = []
        Attenuations = []
        Offset = []
        NumNuisanceRows = 0
    end

    methods
        function obj = GLSW(options)
            arguments
                options.Alpha (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 0.02
                options.Mode {mustBeTextScalar, mustBeMember(options.Mode, ["single", "paired", "grouped"])} = "single"
                options.Normalization {mustBeTextScalar, mustBeMember(options.Normalization, ["relative", "covariance"])} = "relative"
                options.Center (1,1) {mustBeA(options.Center, 'logical')} = true
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBePositive} = Inf
                options.ApplyMean (1,1) {mustBeA(options.ApplyMean, 'logical')} = false
            end
            count = options.NumComponents;
            if isnan(count) || count ~= fix(count)
                error('patworks:projection:InvalidComponents', ...
                    'NumComponents must be a positive integer or Inf.');
            end
            if options.ApplyMean && string(options.Mode) ~= "paired"
                error('patworks:projection:MeanCorrectionMode', ...
                    'ApplyMean is available only for explicitly paired target/reference standards.');
            end
            obj.Alpha = double(options.Alpha);
            obj.Mode = string(options.Mode);
            obj.Normalization = string(options.Normalization);
            obj.Center = options.Center;
            obj.NumComponents = double(count);
            obj.ApplyMean = options.ApplyMean;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            nuisance = X;
            if isfield(metadata, 'XExternal')
                nuisance = patworks.internal.matrix(metadata.XExternal);
            end
            if size(nuisance, 2) ~= size(X, 2)
                error('patworks:projection:ExternalWidth', ...
                    'The nuisance block must have the input spectral width.');
            end
            obj.NumNuisanceRows = size(nuisance, 1);
            obj.Offset = zeros(1, size(X, 2));
            divisor = max(size(nuisance, 1) - double(obj.Center), 1);

            if obj.Mode == "paired"
                if ~isfield(metadata, 'XReference')
                    error('patworks:projection:PairedReferenceRequired', ...
                        'Paired mode requires Metadata.XReference.');
                end
                reference = patworks.internal.matrix(metadata.XReference);
                if ~isequal(size(reference), size(nuisance))
                    error('patworks:projection:PairedReferenceSize', ...
                        'XReference must match every paired nuisance row and variable.');
                end
                nuisance = nuisance - reference;
                obj.Offset = mean(nuisance, 1);
                if obj.Center
                    nuisance = nuisance - obj.Offset;
                end
            elseif obj.Mode == "grouped"
                nuisance = groupedVariation(nuisance, metadata, obj.Center, size(X, 1), ...
                    isfield(metadata, 'XExternal'));
                divisor = 1;
            elseif obj.Center
                nuisance = nuisance - mean(nuisance, 1);
            end

            obj.Basis = zeros(size(X, 2), 0);
            obj.Eigenvalues = zeros(0, 1);
            obj.Attenuations = zeros(0, 1);
            if isempty(nuisance) || ~any(nuisance, 'all')
                return
            end

            [~, singular, right] = svd(nuisance, 'econ');
            values = diag(singular);
            tolerance = max(size(nuisance)) * eps(max(values));
            count = min(nnz(values > tolerance), obj.NumComponents);
            if count == 0
                return
            end
            obj.Basis = right(:, 1:count);
            obj.Eigenvalues = values(1:count).^2 / divisor;
            spectralValues = obj.Eigenvalues;
            if obj.Normalization == "relative"
                spectralValues = spectralValues / max(spectralValues);
            end
            obj.Attenuations = 1 ./ sqrt(1 + spectralValues / obj.Alpha^2);
        end

        function Y = transformCore(obj, X)
            if obj.ApplyMean
                X = X - obj.Offset;
            end
            Y = X + ((X * obj.Basis) .* (obj.Attenuations.' - 1)) * obj.Basis.';
        end
    end
end

function variation = groupedVariation(X, metadata, center, numFitted, external)
    % X is the nuisance block: Metadata.XExternal, or the fitted spectra.
    if external
        ids = patworks.preprocessing.internal.externalGroupIDs(metadata, size(X, 1), numFitted);
    elseif isfield(metadata, 'SampleIDs')
        ids = metadata.SampleIDs;
    else
        ids = [];
    end
    if isempty(ids)
        error('patworks:projection:GroupIDsRequired', ...
            'Grouped mode requires one identifier per nuisance row (ExternalSampleIDs or SampleIDs).');
    end
    if ~isvector(ids) || numel(ids) ~= size(X, 1) || any(ismissing(ids), 'all')
        error('patworks:projection:SampleIDsSize', ...
            'SampleIDs must contain one nonmissing identifier per nuisance row.');
    end
    [~, ~, groups] = unique(ids(:));
    count = max(groups);
    blocks = cell(count, 1);
    used = 0;
    for index = 1:count
        block = X(groups == index, :);
        if center
            if size(block, 1) < 2
                continue
            end
            block = (block - mean(block, 1)) / sqrt(size(block, 1) - 1);
        else
            block = block / sqrt(size(block, 1));
        end
        used = used + 1;
        blocks{used} = block;
    end
    if used == 0
        variation = zeros(0, size(X, 2));
    else
        variation = vertcat(blocks{1:used}) / sqrt(used);
    end
end

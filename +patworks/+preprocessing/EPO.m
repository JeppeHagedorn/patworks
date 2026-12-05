classdef EPO < patworks.Transformer
    %EPO - External Parameter Orthogonalization against a nuisance subspace
    %   OBJ = EPO(NumComponents=K) learns up to K nuisance SVD directions
    %   from Metadata.XExternal (using within-group replicate deviations
    %   when Metadata.SampleIDs is supplied). Without external calibration
    %   data, transform acts as identity.
    %
    %   See also GLSW, DirectOrthogonalization, OSC

    properties (SetAccess = private)
        NumComponents = 2
        MeanX = []
        VExternal = []
    end

    methods
        function obj = EPO(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
            end
            obj.NumComponents = double(options.NumComponents);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            obj.MeanX = mean(X, 1);
            if ~isfield(metadata, 'XExternal') || isempty(metadata.XExternal)
                obj.VExternal = zeros(size(X, 2), 0);
                return
            end
            external = patworks.internal.matrix(metadata.XExternal);
            if size(external, 2) ~= size(X, 2)
                error('patworks:projection:ExternalWidth', ...
                    'XExternal must have the same spectral width as X.');
            end
            if isfield(metadata, 'SampleIDs') && ~isempty(metadata.SampleIDs)
                ids = metadata.SampleIDs;
                if ~isvector(ids) || numel(ids) ~= size(external, 1)
                    error('patworks:projection:SampleIDsSize', ...
                        'SampleIDs must contain one identifier per external row.');
                end
                groups = groupIdentifiers(ids(:));
                count = max(groups);
                membership = sparse(groups, (1:numel(groups)).', 1, ...
                    count, numel(groups));
                counts = full(sum(membership, 2));
                groupMeans = (membership*external) ./ counts;
                variation = external - groupMeans(groups, :);
                variation = variation(counts(groups) >= 2, :);
            else
                variation = external - mean(external, 1);
            end
            if isempty(variation)
                obj.VExternal = zeros(size(X, 2), 0);
                return
            end
            [~, ~, directions] = patworks.decomposition.internal.svdParts(variation);
            count = min(obj.NumComponents, size(directions, 2));
            obj.VExternal = directions(:, 1:count);
        end

        function Y = transformCore(obj, X)
            Xc = X - obj.MeanX;
            Y = Xc - (Xc*obj.VExternal)*obj.VExternal.' + obj.MeanX;
        end
    end
end

function groups = groupIdentifiers(ids)
    if isnumeric(ids) && any(isnan(ids))
        % NumPy unique coalesces NaN labels; MATLAB unique separates them.
        known = ~isnan(ids);
        [~, ~, knownGroups] = unique(ids(known));
        groups = zeros(numel(ids), 1);
        groups(known) = knownGroups;
        groups(~known) = max([0; knownGroups]) + 1;
    else
        [~, ~, groups] = unique(ids);
    end
end

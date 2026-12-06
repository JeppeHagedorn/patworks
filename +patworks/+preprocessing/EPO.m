classdef EPO < patworks.Transformer
    %EPO - Project out spectral variation measured for an external factor
    %   OBJ = patworks.preprocessing.EPO(NumComponents=K) learns the K main
    %   directions of nuisance variation from extra spectra you supply, for
    %   example the same samples at several temperatures or on two instruments,
    %   and projects them out of every spectrum (external parameter
    %   orthogonalization, Roger et al. 2003). Use it when the nuisance effect
    %   can be measured directly; GLSW shrinks the same directions instead of
    %   removing them, and OSC or DirectOrthogonalization learn them from the
    %   responses.
    %
    %   Fit with FITTED = fit(OBJ, X, Y, Metadata=M), where
    %       M.XExternal         - spectra that show the nuisance effect (same
    %                             variables as X)
    %       M.ExternalSampleIDs - optional, one label per row of XExternal. Rows
    %                             with the same label are the same sample, and
    %                             only their differences from that sample's mean
    %                             are used; without labels XExternal is centered.
    %                             M.SampleIDs is used instead only when it has one
    %                             label per XExternal row.
    %
    %   Options:
    %       NumComponents - number of directions removed (default 2; fewer if
    %                       XExternal supports fewer)
    %
    %   Properties:
    %       VExternal - p-by-K removed directions
    %       MeanX     - calibration mean; the projection is made about it
    %
    %   Notes:
    %       Without M.XExternal, EPO learns nothing and returns spectra unchanged.
    %       Give the labels as ExternalSampleIDs. M.SampleIDs is used as
    %       external labels only when it has one entry per XExternal row and
    %       XExternal has a different row count from X (IDs of the fitted
    %       spectra, e.g. from a SpectralData, are never used). When every
    %       group is a single row, fit warns SingletonGroups (nothing removed).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       tr = d.role("transfer");   % 40 tablets measured on both instruments
    %       meta = struct("XExternal", tr.X, "ExternalSampleIDs", tr.SampleID);
    %       fitted = fit(patworks.preprocessing.EPO(NumComponents=2), cal, [], Metadata=meta);
    %       patworks.plot.spectra(transform(fitted, d.role("test")), ColorBy="Instrument");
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
                error('patworks:preprocessing:ExternalWidth', ...
                    'XExternal must have the same spectral width as X.');
            end
            ids = patworks.preprocessing.internal.externalGroupIDs(metadata, ...
                size(external, 1), size(X, 1));
            if ~isempty(ids)
                patworks.preprocessing.internal.warnSingletonGroups(ids, "EPO");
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
            % Keep only directions the external spectra support: beyond their
            % rank the SVD returns arbitrary null-space vectors, and removing
            % those would delete real signal from every spectrum.
            [~, singular, directions] = patworks.decomposition.internal.svdParts(variation);
            singular = singular(:);
            tolerance = max(size(variation)) * eps(max([singular; 0]));
            count = min(obj.NumComponents, nnz(singular > tolerance));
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

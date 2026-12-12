classdef GLSW < patworks.Transformer
    %GLSW - Shrink measured nuisance variation by generalized least squares weighting
    %   OBJ = patworks.preprocessing.GLSW(Alpha=A, Mode=M) learns the main
    %   directions of a nuisance covariance (differences between instruments,
    %   replicates or batches) and shrinks every spectrum along them: the part
    %   along direction k is multiplied by 1/sqrt(1 + d_k/A^2), d_k being that
    %   direction's variance (relative to the largest by default). Use it for
    %   calibration transfer and to suppress replicate or batch variation; EPO
    %   removes the directions completely instead of shrinking them.
    %
    %   Fit with FITTED = fit(OBJ, X, Y, Metadata=M). The nuisance spectra are
    %       Mode="single"  - M.XExternal, or X itself when XExternal is absent
    %       Mode="paired"  - M.XExternal - M.XReference, row by row (for example
    %                        the same standards on the second and first instrument)
    %       Mode="grouped" - deviations of M.XExternal from their group means,
    %                        groups given by M.ExternalSampleIDs (or M.SampleIDs
    %                        with one label per XExternal row); without
    %                        XExternal, deviations of X grouped by M.SampleIDs
    %
    %   Options:
    %       Alpha         - shrinkage scale (default 0.02); smaller = stronger
    %       Mode          - "single" (default), "paired" or "grouped", see above
    %       Normalization - "relative" (default; variances divided by the
    %                       largest) or "covariance" (absolute variances)
    %       Center        - center the nuisance spectra first (default true)
    %       NumComponents - most directions used (default Inf = all)
    %       ApplyMean     - Mode="paired" only: also subtract the mean paired
    %                       difference in transform (default false)
    %
    %   Properties:
    %       Basis        - p-by-k nuisance directions
    %       Eigenvalues  - their variances
    %       Attenuations - factor applied along each direction
    %       Offset       - mean paired difference (Mode="paired")
    %
    %   Notes:
    %       Without M.XExternal in Mode="single", GLSW shrinks the main
    %       directions of the calibration spectra themselves, which may carry
    %       the response. A SpectralData X puts its own SampleIDs in M; in
    %       Mode="grouped" give external labels as ExternalSampleIDs.
    %       Eigenvalues are variances with divisor n - 1 (n with
    %       Center=false), n the number of nuisance rows. In Mode="grouped"
    %       they are the eigenvalues of the plain average of the group
    %       covariances (each group divided by its own n_g - 1, or n_g
    %       with Center=false), so every group counts equally whatever its
    %       size; it is not a covariance pooled by group size. With
    %       Center=true groups of one row are left out.
    %       The attenuation 1/sqrt(1 + d/Alpha^2) is the form documented for
    %       PLS_Toolbox glsw (Martens et al. 2003, J. Chemometrics 17,
    %       153-165); formulations written D = sqrt(S^2/alpha + 1) use
    %       alpha = Alpha^2.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       tr = d.role("transfer");   % the same 40 tablets on both instruments
    %       primary = tr.where("Instrument", 1);
    %       secondary = tr.where("Instrument", 2);
    %       meta = struct("XExternal", secondary.X, "XReference", primary.X);
    %       fitted = fit(patworks.preprocessing.GLSW(Mode="paired"), cal.X, cal.Y, Metadata=meta);
    %       patworks.plot.spectra(transform(fitted, d.role("test")), ColorBy="Instrument");
    %
    %   See also EPO, patworks.adaptation.DirectStandardization, patworks.Pipeline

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
                error('patworks:preprocessing:InvalidComponents', ...
                    'NumComponents must be a positive integer or Inf.');
            end
            if options.ApplyMean && string(options.Mode) ~= "paired"
                error('patworks:preprocessing:MeanCorrectionMode', ...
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
                error('patworks:preprocessing:ExternalWidth', ...
                    'The nuisance block must have the input spectral width.');
            end
            obj.NumNuisanceRows = size(nuisance, 1);
            obj.Offset = zeros(1, size(X, 2));
            divisor = max(size(nuisance, 1) - double(obj.Center), 1);

            if obj.Mode == "paired"
                if ~isfield(metadata, 'XReference')
                    error('patworks:preprocessing:PairedReferenceRequired', ...
                        'Paired mode requires Metadata.XReference.');
                end
                reference = patworks.internal.matrix(metadata.XReference);
                if ~isequal(size(reference), size(nuisance))
                    error('patworks:preprocessing:PairedReferenceSize', ...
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
        error('patworks:preprocessing:GroupIDsRequired', ...
            'Grouped mode requires one identifier per nuisance row (ExternalSampleIDs or SampleIDs).');
    end
    if ~isvector(ids) || numel(ids) ~= size(X, 1) || any(ismissing(ids), 'all')
        error('patworks:preprocessing:SampleIDsSize', ...
            'SampleIDs must contain one nonmissing identifier per nuisance row.');
    end
    if center
        patworks.preprocessing.internal.warnSingletonGroups(ids, "GLSW");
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

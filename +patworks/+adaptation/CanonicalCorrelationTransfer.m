classdef CanonicalCorrelationTransfer < patworks.Transformer
    %CanonicalCorrelationTransfer - Map secondary spectra through canonical correlation (CCA transfer)
    %   OBJ = CanonicalCorrelationTransfer() reduces each instrument's
    %   transfer standards to three principal components and keeps every
    %   canonical pair.
    %
    %   OBJ = CanonicalCorrelationTransfer(NumComponents=A,NumCanonical=C)
    %   uses A principal components per instrument (A <= n-1 for n
    %   standards) and at most C canonical pairs (default Inf, all pairs).
    %
    %   Fit with FITTED = FIT(OBJ,XSECONDARY,Metadata=struct('XSource',XPRIMARY))
    %   using paired transfer standards of equal size, exactly as for
    %   DirectStandardization. TRANSFORM maps secondary-instrument spectra
    %   into the primary space, so a primary calibration model can be used
    %   unchanged. An absent source gives a warning and identity.
    %
    %   Method. Spectra are far wider than the number of standards, so CCA
    %   is computed in a reduced principal-component space, as the paper
    %   requires. With column means mS, mP and thin SVDs of the centered
    %   standards
    %       XS - mS = US*SS*VS',   XP - mP = UP*SP*VP'
    %   truncated to A components, the columns of US and UP are the whitened
    %   PCA scores. The SVD  US'*UP = L*R*M'  gives the canonical
    %   correlations r = diag(R), secondary canonical variates US*L and
    %   primary canonical variates UP*M. The primary variates are predicted
    %   from the secondary ones by their least-squares relation (scaling by
    %   r, because the variates are orthonormal and US*L and UP*M have
    %   cross-products R), and the primary spectra are reconstructed from
    %   the primary variates by least squares, Q = M'*SP*VP'. For a new
    %   secondary spectrum x,
    %       xP = mP + (x - mS)*VS*inv(SS)*L*diag(r)*Q
    %   using the C leading canonical pairs. Mapped spectra therefore lie
    %   in the primary standards' A-component PCA subspace (plus mP). With
    %   all pairs kept this equals least-squares regression of the primary
    %   PCA scores on the secondary PCA scores.
    %
    %   Conditioning: no Gram matrix is inverted. Whitening uses the SVD,
    %   and principal components whose singular value does not exceed the
    %   larger of the rank tolerance and 1e-12 times the largest are
    %   dropped (warning patworks:adaptation:RankDeficientStandards).
    %
    %   Reference:
    %       Fan, W., Liang, Y., Yuan, D. and Wang, J. (2008). Calibration
    %       model transfer for near-infrared spectra based on canonical
    %       correlation analysis. Analytica Chimica Acta, 623(1), 22-29.
    %
    %   Example:
    %       cca = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=5);
    %       cca = cca.fit(XsecondaryStd, Metadata=struct('XSource', XprimaryStd));
    %       yHat = primaryModel.predict(cca.transform(Xsecondary));
    %
    %   CanonicalCorrelationTransfer functions:
    %       fit          - Learn the canonical secondary-to-primary map
    %       transform    - Map secondary spectra into the primary space
    %       fitTransform - Fit and transfer the fitted standards
    %
    %   CanonicalCorrelationTransfer properties:
    %       NumComponents          - Principal components per instrument
    %       NumCanonical           - Maximum number of canonical pairs
    %       TargetMean             - Secondary-standard column means
    %       SourceMean             - Primary-standard column means
    %       CanonicalCorrelations  - Retained canonical correlations
    %       Weights                - p-by-C map to predicted primary variates
    %       Loadings               - C-by-p primary reconstruction loadings
    %       SourceProvided         - Whether paired source standards were fitted
    %       IsFitted               - Whether calibration has completed
    %       NumFeaturesIn          - Number of input spectral variables
    %       NumFeaturesOut         - Number of output spectral variables
    %
    %   See also DirectStandardization, SpectralSpaceTransform,
    %   PiecewiseDirectStandardization

    properties (SetAccess = private)
        NumComponents = 3 % Principal components per instrument
        NumCanonical = Inf % Maximum number of canonical pairs
        TargetMean = [] % Secondary-standard column means
        SourceMean = [] % Primary-standard column means
        CanonicalCorrelations = [] % Retained canonical correlations
        Weights = [] % p-by-C map to predicted primary variates
        Loadings = [] % C-by-p primary reconstruction loadings
        SourceProvided = false % Whether paired source standards were fitted
    end

    methods
        function obj = CanonicalCorrelationTransfer(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 3
                options.NumCanonical (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBePositive} = Inf
            end
            count = double(options.NumCanonical);
            if isnan(count) || (isfinite(count) && count ~= fix(count))
                error('patworks:adaptation:InvalidComponents', ...
                    'NumCanonical must be a positive integer or Inf.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.NumCanonical = count;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata);
            obj.SourceProvided = ~isempty(source);
            count = size(X, 2);
            obj.TargetMean = zeros(1, count);
            obj.SourceMean = zeros(1, count);
            obj.CanonicalCorrelations = zeros(0, 1);
            obj.Weights = zeros(count, 0);
            obj.Loadings = zeros(0, count);
            if ~obj.SourceProvided
                return
            end
            if obj.NumComponents > size(X, 1) - 1
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed the number of transfer samples minus one.');
            end
            obj.TargetMean = mean(X, 1);
            obj.SourceMean = mean(source, 1);
            [targetScores, targetSingular, targetDirections] = ...
                leadingComponents(X - obj.TargetMean, obj.NumComponents);
            [sourceScores, sourceSingular, sourceDirections] = ...
                leadingComponents(source - obj.SourceMean, obj.NumComponents);
            if numel(targetSingular) < obj.NumComponents || ...
                    numel(sourceSingular) < obj.NumComponents
                warning('patworks:adaptation:RankDeficientStandards', ...
                    ['The centered transfer standards have fewer than ' ...
                    'NumComponents numerically nonzero components; ' ...
                    'the numerically null components were dropped.']);
            end
            if isempty(targetSingular) || isempty(sourceSingular)
                return
            end
            [left, correlation, right] = svd(targetScores.'*sourceScores);
            correlations = diag(correlation);
            pairs = min(obj.NumCanonical, numel(correlations));
            correlations = correlations(1:pairs);
            obj.CanonicalCorrelations = correlations;
            obj.Weights = ((targetDirections ./ targetSingular.') * ...
                left(:, 1:pairs)) .* correlations.';
            obj.Loadings = right(:, 1:pairs).' * ...
                (sourceSingular .* sourceDirections.');
        end

        function Y = transformCore(obj, X)
            if obj.SourceProvided
                Y = ((X - obj.TargetMean)*obj.Weights)*obj.Loadings + obj.SourceMean;
            else
                Y = X;
            end
        end
    end
end

function [scores, singular, directions] = leadingComponents(X, count)
    [scores, singular, directions] = patworks.adaptation.internal.thinSvd(X);
    if isempty(singular) || singular(1) == 0
        keep = 0;
    else
        tolerance = max(max(size(X))*eps(singular(1)), 1e-12*singular(1));
        keep = min(count, nnz(singular > tolerance));
    end
    scores = scores(:, 1:keep);
    singular = singular(1:keep);
    directions = directions(:, 1:keep);
end

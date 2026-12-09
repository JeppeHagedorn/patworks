classdef CanonicalCorrelationTransfer < patworks.Transformer
    %CanonicalCorrelationTransfer - Map secondary spectra onto the primary by canonical correlation
    %   OBJ = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=A)
    %   creates a CCA transfer step. FITTED = fit(OBJ,STD2,Metadata=struct('XSource',STD1))
    %   reduces the centred transfer standards of each instrument to A principal
    %   components, correlates the two score sets and learns a map from them;
    %   STD2 holds the standards on the secondary instrument and STD1 the same
    %   samples, row for row, on the primary. transform(FITTED,X2) maps new
    %   secondary spectra into the primary space, so the primary model predicts
    %   them unchanged. Use it, like SpectralSpaceTransform, when you have few
    %   standards; use PiecewiseDirectStandardization for local differences.
    %
    %   Options:
    %       NumComponents - principal components per instrument (default 3; at most
    %                       the number of standards minus one)
    %       NumCanonical  - canonical pairs kept (default Inf: all of them)
    %
    %   Properties:
    %       CanonicalCorrelations - retained canonical correlations
    %       Weights        - p-by-C map from centred secondary spectra to the
    %                        predicted primary canonical variates
    %       Loadings       - C-by-p reconstruction of primary spectra; a secondary
    %                        spectrum x maps to SourceMean + (x - TargetMean)*Weights*Loadings
    %       SourceMean, TargetMean - primary and secondary standard means
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       Mapped spectra lie in the A-component PCA subspace of the primary
    %       standards (plus their mean): choose A large enough to describe the
    %       calibration variation. With all pairs kept this equals least-squares
    %       regression of the primary PCA scores on the secondary ones.
    %       Numerically null components are dropped with the warning
    %       patworks:adaptation:RankDeficientStandards.
    %       Without Metadata.XSource, fit warns and the step returns spectra unchanged.
    %       Paired standards passed as the third input instead of Metadata.XSource
    %       are an error (patworks:adaptation:SourceAsResponse), not an identity.
    %       Fan, Liang, Yuan and Wang (2008), Anal. Chim. Acta 623, 22-29.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       std1 = tr.where("Instrument", 1);
    %       std2 = tr.where("Instrument", 2);
    %       cca = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=5);
    %       cca = fit(cca, std2, Metadata=struct('XSource', std1.X));
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       test2 = d.role("test").where("Instrument", 2);
    %       patworks.plot.predicted(model, test2, transform(cca, test2), Names=["instrument 2" "instrument 2 + CCA"]);
    %
    %   See also SpectralSpaceTransform, PiecewiseDirectStandardization,
    %   DirectStandardization, patworks.plot.transfer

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
        function obj = fitWithContextCore(obj, X, y, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata, y);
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
            % "vector": diag of a 1-by-k singular-value matrix (the two
            % instruments kept different numbers of components) would
            % build a matrix instead of reading the diagonal.
            [left, correlations, right] = svd(targetScores.'*sourceScores, ...
                "econ", "vector");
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

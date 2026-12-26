classdef SpectralSpaceTransform < patworks.Transformer
    %SpectralSpaceTransform - Map secondary spectra onto the primary through joint components (SST)
    %   OBJ = patworks.adaptation.SpectralSpaceTransform(NumComponents=K)
    %   creates a spectral space transformation (SST) step. FITTED =
    %   fit(OBJ,STD2,Metadata=struct('XSource',STD1)) joins the centred transfer
    %   standards of both instruments side by side ([STD1, STD2]), keeps their
    %   first K singular components, and learns from them how the secondary
    %   instrument differs from the primary; STD1 holds the primary spectra of
    %   the same samples, row for row. transform(FITTED,X2) maps new secondary
    %   spectra into the primary space, so the primary model predicts them
    %   unchanged. Use it when you have few standards and the difference lives
    %   in a few joint components; use PiecewiseDirectStandardization for local
    %   differences with more standards.
    %
    %   Options:
    %       NumComponents - joint singular components kept (default 2; at most the
    %                       number of standards, one fewer with WithMean=true,
    %                       and at most the rank of the paired standards)
    %       WithMean      - centre each instrument on its own mean (default true)
    %       WithStd       - also divide each instrument by its population SD per
    %                       variable (default false; a zero SD becomes 1, with a warning)
    %
    %   Properties:
    %       P1, P2         - K-by-p loadings of the primary and secondary blocks
    %       A              - p-by-K pseudoinverse of P2
    %       T              - p-by-p map I + A*(P1 - P2), computed when requested
    %       SourceMean, TargetMean - primary and secondary standard means
    %       SourceStd, TargetStd   - their SDs (ones when WithStd=false)
    %       Scale, Bias    - combined scaling and offset applied by transform
    %       SourceProvided - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       "Source" is the primary instrument (XSource) and "target" the
    %       secondary (the fitted X).
    %       Without Metadata.XSource, fit warns (patworks:adaptation:MissingSource)
    %       and the step returns spectra unchanged; XSource must have the size of X.
    %       Paired standards passed as the third input instead of Metadata.XSource
    %       are an error (patworks:adaptation:SourceAsResponse), not an identity.
    %       More components than the paired standards support are an error
    %       (patworks:adaptation:TooManyComponents): centring n standards leaves
    %       n-1 independent directions, and replicate standards add none.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   References:
    %       Du, W., Chen, Z.-P., Zhong, L.-J., Wang, S.-X., Yu, R.-Q., Nordon,
    %         A., Littlejohn, D. and Holden, M. (2011). Maintaining the predictive
    %         abilities of multivariate calibration models by spectral space
    %         transformation. Anal. Chim. Acta 690, 64-70.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       tr = d.role("transfer");               % 40 tablets on both instruments
    %       std1 = tr.where("Instrument", 1);
    %       std2 = tr.where("Instrument", 2);
    %       sst = patworks.adaptation.SpectralSpaceTransform(NumComponents=4);
    %       sst = fit(sst, std2, Metadata=struct('XSource', std1.X));
    %       patworks.plot.transfer(std1, std2, transform(sst, std2), Names=["instrument 1" "instrument 2"]);
    %
    %   See also PiecewiseDirectStandardization, DirectStandardization,
    %   CanonicalCorrelationTransfer, patworks.plot.transfer

    properties (SetAccess = private)
        NumComponents = 2 % Joint latent-space component count
        WithMean = true % Whether to center each domain independently
        WithStd = false % Whether to scale each domain independently
        TargetMean = [] % Target-domain calibration means
        SourceMean = [] % Source-domain calibration means
        TargetStd = [] % Target-domain population deviations or ones
        SourceStd = [] % Source-domain population deviations or ones
        P1 = [] % Source spectral loadings
        P2 = [] % Target spectral loadings
        A = [] % Pseudoinverse of the target loadings
        Scale = [] % Combined source-to-target scaling
        Bias = [] % Combined centering and scaling bias
        SourceProvided = false % Whether paired source standards were fitted
    end

    properties (Dependent, SetAccess = private)
        T % Unscaled spectral-space map computed on demand
    end

    properties (Access = private)
        EffectiveA = []
        EffectiveDifference = []
    end

    methods
        function obj = SpectralSpaceTransform(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.WithMean (1,1) {mustBeA(options.WithMean, 'logical')} = true
                options.WithStd (1,1) {mustBeA(options.WithStd, 'logical')} = false
            end
            obj.NumComponents = double(options.NumComponents);
            obj.WithMean = options.WithMean;
            obj.WithStd = options.WithStd;
        end

        function map = get.T(obj)
            if obj.SourceProvided
                map = eye(obj.NumFeaturesIn) + obj.A*(obj.P1 - obj.P2);
            else
                map = [];
            end
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata, y);
            obj.SourceProvided = ~isempty(source);
            count = size(X, 2);
            obj.TargetMean = zeros(1, count);
            obj.SourceMean = zeros(1, count);
            obj.TargetStd = ones(1, count);
            obj.SourceStd = ones(1, count);
            obj.P1 = [];
            obj.P2 = [];
            obj.A = [];
            obj.EffectiveA = [];
            obj.EffectiveDifference = [];
            obj.Scale = [];
            obj.Bias = [];
            if ~obj.SourceProvided
                return
            end
            if obj.WithMean
                obj.TargetMean = mean(X, 1);
                obj.SourceMean = mean(source, 1);
            end
            if obj.WithStd
                obj.TargetStd = std(X, 1, 1);
                obj.SourceStd = std(source, 1, 1);
                % The computed SD of repeated decimals is about eps, not 0.
                targetZero = obj.TargetStd == 0 | all(X == X(1, :), 1);
                sourceZero = obj.SourceStd == 0 | all(source == source(1, :), 1);
                if any(targetZero)
                    warning('patworks:adaptation:ConstantTarget', ...
                        'Constant target-variable standard deviations are set to one.');
                end
                if any(sourceZero)
                    warning('patworks:adaptation:ConstantSource', ...
                        'Constant source-variable standard deviations are set to one.');
                end
                obj.TargetStd(targetZero) = 1;
                obj.SourceStd(sourceZero) = 1;
            end
            targetScaled = (X - obj.TargetMean) ./ obj.TargetStd;
            sourceScaled = (source - obj.SourceMean) ./ obj.SourceStd;
            combined = [sourceScaled, targetScaled];
            if obj.NumComponents > min(size(combined))
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed min(samples, twice spectral width).');
            end
            [~, values, directions] = patworks.adaptation.internal.thinSvd(combined);
            % A direction beyond the rank is rounding noise and would change
            % with the order of the standards.
            tolerance = max(max(size(combined))*eps(values(1)), 1e-12*values(1));
            samples = size(combined, 1);
            if obj.WithMean
                % A computed mean of n values is wrong by up to n*eps(largest
                % value), the same in every row: a false direction that scales
                % with the raw offset, not with the centred data.
                meanError = samples*[eps(max(abs(source), [], 1))./obj.SourceStd, ...
                    eps(max(abs(X), [], 1))./obj.TargetStd];
                tolerance = max(tolerance, sqrt(samples)*norm(meanError));
            end
            available = nnz(values > tolerance);
            if obj.WithMean
                available = min(available, samples - 1); % closed form after centring
            end
            if obj.NumComponents > available
                error('patworks:adaptation:TooManyComponents', ...
                    ['NumComponents (%d) exceeds the numerical rank (%d) of the paired ' ...
                    'standards (with WithMean=true at most the number of standards minus one).'], ...
                    obj.NumComponents, available);
            end
            obj.P1 = directions(1:count, 1:obj.NumComponents).';
            obj.P2 = directions(count+1:end, 1:obj.NumComponents).';
            obj.A = patworks.adaptation.internal.numpyPinv(obj.P2);
            obj.EffectiveA = obj.A ./ obj.TargetStd.';
            obj.EffectiveDifference = (obj.P1 - obj.P2) .* obj.SourceStd;
            obj.Scale = obj.SourceStd ./ obj.TargetStd;
            obj.Bias = obj.SourceMean - obj.TargetMean.*obj.Scale - ...
                (obj.TargetMean*obj.EffectiveA)*obj.EffectiveDifference;
        end

        function Y = transformCore(obj, X)
            if ~obj.SourceProvided
                Y = X;
                return
            end
            correction = (X*obj.EffectiveA)*obj.EffectiveDifference + obj.Bias;
            if obj.WithStd
                Y = X.*obj.Scale + correction;
            else
                Y = X + correction;
            end
        end
    end
end

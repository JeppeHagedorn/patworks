classdef SpectralSpaceTransform < patworks.Transformer
    %SpectralSpaceTransform - Align paired source and target spectral spaces
    %   OBJ = SpectralSpaceTransform() uses two joint singular components,
    %   domain-specific centering, and no standard-deviation scaling.
    %
    %   OBJ = SpectralSpaceTransform(NumComponents=K,WithMean=M,WithStd=S)
    %   specifies the shared latent dimension and preprocessing settings.
    %   Fit with Metadata.XSource containing paired source standards.
    %   Population deviations are used; zero deviations become one.
    %   An absent source gives a warning and an identity transformation.
    %
    %   SpectralSpaceTransform functions:
    %       fit          - Learn joint source/target singular projections
    %       transform    - Apply the factored transfer and domain statistics
    %       fitTransform - Fit and transfer calibration spectra
    %
    %   SpectralSpaceTransform properties:
    %       NumComponents  - Joint latent-space component count
    %       WithMean       - Whether to center each domain independently
    %       WithStd        - Whether to scale each domain independently
    %       TargetMean     - Target-domain calibration means
    %       SourceMean     - Source-domain calibration means
    %       TargetStd      - Target-domain population deviations or ones
    %       SourceStd      - Source-domain population deviations or ones
    %       P1             - Source spectral loadings
    %       P2             - Target spectral loadings
    %       A              - Pseudoinverse of the target loadings
    %       Scale          - Combined source-to-target scaling
    %       Bias           - Combined centering and scaling bias
    %       T              - Unscaled spectral-space map computed on demand
    %       SourceProvided - Whether paired source standards were fitted
    %       IsFitted       - Whether calibration has completed
    %       NumFeaturesIn  - Number of input spectral variables
    %       NumFeaturesOut - Number of output spectral variables
    %
    %   See also DirectStandardization, PiecewiseDirectStandardization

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
        function obj = fitWithContextCore(obj, X, ~, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata);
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
                targetZero = obj.TargetStd == 0;
                sourceZero = obj.SourceStd == 0;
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
            [~, ~, directions] = patworks.adaptation.internal.thinSvd(combined);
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

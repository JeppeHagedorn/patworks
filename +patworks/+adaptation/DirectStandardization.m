classdef DirectStandardization < patworks.Transformer
    %DirectStandardization - Learn a global target-to-source transfer map
    %   OBJ = DirectStandardization() creates a direct standardization step.
    %   Fit with FITTED = FIT(OBJ,X,Metadata=struct('XSource',SOURCE)) using
    %   paired target X and source SOURCE transfer standards of equal size.
    %   An absent source produces a warning and an identity transformation.
    %
    %   DirectStandardization functions:
    %       fit          - Learn a factored minimum-norm linear map
    %       transform    - Apply the map to target-instrument spectra
    %       fitTransform - Fit and transfer calibration spectra
    %
    %   DirectStandardization properties:
    %       V              - Right singular vectors of target standards
    %       B              - Source coefficients in the singular basis
    %       SourceProvided - Whether paired source standards were fitted
    %       IsFitted       - Whether calibration has completed
    %       NumFeaturesIn  - Number of input spectral variables
    %       NumFeaturesOut - Number of output spectral variables
    %
    %   See also PiecewiseDirectStandardization, SpectralSpaceTransform

    properties (SetAccess = private)
        V = [] % Right singular vectors of target standards
        B = [] % Source coefficients in the singular basis
        SourceProvided = false % Whether paired source standards were fitted
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            source = patworks.adaptation.internal.pairedSource(X, metadata);
            obj.SourceProvided = ~isempty(source);
            if ~obj.SourceProvided
                obj.V = zeros(size(X, 2), 0);
                obj.B = zeros(0, size(X, 2));
                return
            end
            [left, singular, obj.V] = ...
                patworks.adaptation.internal.thinSvd(X);
            tolerance = max(size(X))*max(singular)*eps;
            inverse = zeros(size(singular));
            keep = singular > tolerance;
            inverse(keep) = 1 ./ singular(keep);
            obj.B = inverse .* (left.'*source);
        end

        function Y = transformCore(obj, X)
            if obj.SourceProvided
                Y = (X*obj.V)*obj.B;
            else
                Y = X;
            end
        end
    end
end

classdef EISC < patworks.Transformer
    %EISC - Correct scatter by extended inverted signal correction
    %   OBJ = patworks.preprocessing.EISC(Order=K) corrects scatter the
    %   inverted way: instead of modelling each spectrum from the reference
    %   (MSC, EMSC), it models the reference spectrum m from each spectrum x,
    %       m + K*h = b*x + polynomial + residual,
    %   and returns the corrected spectrum z = b*x + polynomial (Pedersen,
    %   Martens, Nielsen and Engelsen 2002). The constituent spectra K are
    %   estimated at fit from the responses (or given), so the chemical
    %   differences between x and m are not mistaken for scatter. Use it when
    %   strong scatter varies with wavelength (single kernels, powders, NIR
    %   transmittance) and EMSC leaves curvature; it needs the responses at
    %   fit unless ConstituentSpectra is given.
    %
    %   Options:
    %       Order              - degree of the polynomial in the inverted model
    %                            (default 2)
    %       Method             - reference from calibration: "mean" (default) or
    %                            "median"
    %       Reference          - your own 1-by-p reference (overrides Method)
    %       ConstituentSpectra - r-by-p constituent (analyte) spectra, one per
    %                            row; default: estimated at fit by regressing
    %                            the inverted-MSC-corrected calibration spectra
    %                            on the centered responses
    %
    %   Properties:
    %       ReferenceSpectrum  - reference m
    %       FittedConstituents - p-by-r constituent spectra used
    %   [Z, DETAILS] = decompose(FITTED,X) also returns, per spectrum,
    %   DETAILS.Multiplicative (b), DETAILS.Polynomial (coefficients) and
    %   DETAILS.Constituent (h).
    %
    %   Notes:
    %       Supervised unless ConstituentSpectra is given: fit it inside the
    %       cross-validation folds (Pipeline). The polynomial runs over
    %       variable position scaled to [-1, 1]. Every row is solved in one
    %       vectorized least-squares step (no loop over spectra). Helland IS,
    %       Naes T, Isaksson T (1995), Chemom. Intell. Lab. Syst. 29:233-241
    %       (inverse MSC); Pedersen DK et al. (2002), Appl. Spectrosc.
    %       56:1206-1214.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.EISC(Order=2), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also EMSC, MSC, OPLEC, SNV

    properties (SetAccess = private)
        Order = 2
        Method = "mean"
        Reference = []
        ConstituentSpectra = []
        ReferenceSpectrum = []
        FittedConstituents = []
    end

    properties (Access = private)
        Fixed_ = []
        FixedPinv_ = []
        FixedOrth_ = []
    end

    methods
        function obj = EISC(options)
            arguments
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Order, 10)} = 2
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["mean", "median"])} = "mean"
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.ConstituentSpectra {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~ismatrix(options.ConstituentSpectra)
                error('patworks:preprocessing:InterferenceSize', ...
                    'ConstituentSpectra must be a matrix with one spectrum per row.');
            end
            obj.Order = double(options.Order);
            obj.Method = string(options.Method);
            obj.Reference = patworks.preprocessing.internal.optionalRowVector(options.Reference, 'Reference');
            obj.ConstituentSpectra = double(options.ConstituentSpectra);
        end

        function [Z, details] = decompose(obj, X)
            %decompose - Corrected spectra with the fitted inverted-model parameters
            X = obj.validateTransformInput(X);
            [Z, details] = obj.correct(X);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, Y, ~)
            nFeatures = size(X, 2);
            if ~isempty(obj.Reference)
                if numel(obj.Reference) ~= nFeatures
                    error('patworks:preprocessing:ReferenceSize', ...
                        'Reference must contain one value per spectral variable.');
                end
                reference = obj.Reference;
            elseif obj.Method == "median"
                reference = median(X, 1);
            else
                reference = mean(X, 1);
            end
            obj.ReferenceSpectrum = reference;
            position = linspace(-1, 1, nFeatures).';
            if nFeatures == 1
                position = 0;
            end
            polynomial = position .^ (0:obj.Order);

            if ~isempty(obj.ConstituentSpectra)
                if size(obj.ConstituentSpectra, 2) ~= nFeatures
                    error('patworks:preprocessing:InterferenceSize', ...
                        'ConstituentSpectra must match the spectral width.');
                end
                constituents = obj.ConstituentSpectra.';
            else
                % Step 1: inverted MSC without constituents; step 2: regress
                % the corrected spectra on the centered responses.
                Y = patworks.decomposition.internal.response(X, Y);
                obj = obj.setFixed(reference, polynomial);
                corrected = obj.correct(X);
                Yc = Y - mean(Y, 1);
                Zc = corrected - mean(corrected, 1);
                constituents = (pinv(Yc) * Zc).';
            end
            obj.FittedConstituents = constituents;
            obj = obj.setFixed(reference, [polynomial, -constituents]);
        end

        function Y = transformCore(obj, X)
            Y = obj.correct(X);
        end
    end

    methods (Hidden)
        function [sizes,map] = fittedCorrectionMap(obj)
            q = obj.FixedOrth_;
            n = obj.Order+1;
            ref = obj.ReferenceSpectrum(:);
            sizes = [size(q,2) n];
            map = [ref,ref-q*(q.'*ref),q,obj.FixedPinv_(1:n,:).',obj.Fixed_(:,1:n)];
        end
    end

    methods (Access = private)
        function obj = setFixed(obj, reference, fixed)
            obj.ReferenceSpectrum = reference;
            obj.Fixed_ = fixed;
            obj.FixedPinv_ = pinv(fixed);
            obj.FixedOrth_ = orth(fixed);
        end

        function [Z, details] = correct(obj, X)
            % Inverted model per row: m = b*x + F*c, F = [polynomial, -K].
            % Eliminate F by projection, then b = <x~, m~> / <x~, x~>.
            Q = obj.FixedOrth_;
            m = obj.ReferenceSpectrum(:);
            mResidual = m - Q * (Q.' * m);
            XResidual = X.' - Q * (Q.' * X.');
            energy = sum(XResidual.^2, 1);
            if any(energy <= eps(max(energy)) * numel(m))
                error('patworks:preprocessing:SingularSystem', ...
                    'A spectrum lies in the span of the polynomial and constituent terms.');
            end
            b = (mResidual.' * XResidual) ./ energy;
            coefficients = obj.FixedPinv_ * (m - X.' .* b);
            nPolynomial = obj.Order + 1;
            Z = (X.' .* b + obj.Fixed_(:, 1:nPolynomial) * coefficients(1:nPolynomial, :)).';
            if nargout > 1
                details = struct('Multiplicative', b.', ...
                    'Polynomial', coefficients(1:nPolynomial, :).', ...
                    'Constituent', coefficients(nPolynomial+1:end, :).');
            end
        end
    end
end

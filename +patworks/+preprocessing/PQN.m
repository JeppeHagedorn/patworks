classdef PQN < patworks.Transformer
    %PQN - Correct dilution by probabilistic quotient normalization
    %   OBJ = patworks.preprocessing.PQN() learns a median reference spectrum
    %   from the calibration spectra (each first divided by its sum, by
    %   default) and divides every spectrum by the median of its ratios to
    %   that reference (Dieterle et al. 2006, Anal. Chem.). Use it for
    %   positive spectra whose total intensity changes with dilution or
    %   sample amount (NMR, MS, Raman); it is less affected by large changes
    %   in a few bands than VectorNormalizer.
    %
    %   Options:
    %       InitialNormalization - "l1" (default; divide each reference spectrum
    %                              by its sum of absolute values over Variables) or "none"
    %       Variables            - indices or logical mask of the variables used
    %                              (default all); every variable is scaled
    %       Reference            - your own 1-by-p reference instead of the
    %                              calibration median (still L1-scaled with "l1")
    %       RelativeTolerance    - ignore variables whose reference is at most this
    %                              fraction of the largest (default sqrt(eps))
    %
    %   Properties:
    %       Reference       - the fitted reference spectrum
    %       UsableVariables - variables used for the quotients
    %   dilutionFactors(FITTED,X) returns each spectrum's divisor and
    %   inverseTransform(FITTED,Z,FACTORS) undoes the correction.
    %
    %   Notes:
    %       Every spectrum needs a positive median quotient, else transform errors.
    %       With "l1" the output is on the scale of the L1-normalized reference.
    %       ReferenceSpectrum= is a deprecated alias of Reference=; the supplied
    %       spectrum is stored in the ReferenceSpectrum property as before.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.PQN(), cal);
    %       disp(dilutionFactors(fitted, cal.X).')
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also VectorNormalizer, SNV, normalizationReport

    properties (SetAccess = private)
        InitialNormalization
        Variables
        ReferenceSpectrum
        RelativeTolerance
        Reference = []
        UsableVariables = []
    end

    methods
        function obj = PQN(options)
            arguments
                options.InitialNormalization (1,1) string {mustBeMember(options.InitialNormalization, ["l1", "none"])} = "l1"
                options.Variables = []
                options.Reference = []
                options.ReferenceSpectrum   % deprecated alias of Reference
                options.RelativeTolerance (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative, mustBeLessThan(options.RelativeTolerance, 1)} = sqrt(eps)
            end
            options = patworks.internal.deprecatedOption(options, "ReferenceSpectrum", "Reference", "patworks.preprocessing.PQN", []);
            obj.InitialNormalization = options.InitialNormalization;
            obj.Variables = options.Variables;
            obj.ReferenceSpectrum = options.Reference;
            obj.RelativeTolerance = options.RelativeTolerance;
        end

        function factors = dilutionFactors(obj, X)
            %dilutionFactors - Estimate multiplicative dilution per input row
            X = obj.validateTransformInput(X);
            factors = obj.quotients(X, true);
        end

        function X = inverseTransform(obj, Y, factors)
            %inverseTransform - Undo dilution correction with saved factors
            Y = obj.validateTransformInput(Y);
            validateattributes(factors, {'numeric'}, ...
                {'column', 'numel', size(Y, 1), 'real', 'finite', 'positive'});
            X = Y .* double(factors);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            p = size(X, 2);
            indices = patworks.preprocessing.internal.normalizationVariables(obj.Variables, p);
            if ~isempty(obj.ReferenceSpectrum)
                validateattributes(obj.ReferenceSpectrum, {'numeric'}, ...
                    {'real', 'finite', 'vector', 'numel', p, 'nonsparse'});
                calibration = double(obj.ReferenceSpectrum(:).');
            else
                calibration = X;
            end
            if obj.InitialNormalization == "l1"
                norms = sum(abs(calibration(:, indices)), 2);
                if any(~isfinite(norms) | norms <= 0)
                    error('patworks:preprocessing:InvalidPQNCalibration', ...
                        'Reference construction requires finite, positive L1 sums on the selected bands.');
                end
                calibration = calibration ./ norms;
            end
            obj.Reference = median(calibration, 1);
            magnitude = abs(obj.Reference(indices));
            obj.UsableVariables = indices(magnitude > obj.RelativeTolerance * max(magnitude));
            if isempty(obj.UsableVariables)
                error('patworks:preprocessing:EmptyPQNReference', ...
                    'No selected reference band exceeds the relative threshold.');
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            factors = obj.quotients(X, nargout < 2);
            Y = X ./ factors;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(factors, factors, obj.UsableVariables);
                bad = ~isfinite(factors) | factors <= 0;
                d.Action(bad) = "reject";
                d.Reason(bad) = "nonpositive or nonfinite median quotient";
                d.Divisor(bad) = NaN;
                Y(bad, :) = NaN;
            end
        end
    end

    methods (Access = private)
        function factors = quotients(obj, X, strict)
            k = obj.UsableVariables;
            factors = median(X(:, k) ./ obj.Reference(k), 2);
            if strict && any(~isfinite(factors) | factors <= 0)
                error('patworks:preprocessing:InvalidDilution', ...
                    'Each spectrum needs a finite, positive median quotient on the selected reference bands.');
            end
        end
    end
end

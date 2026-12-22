classdef MSC < patworks.Transformer
    %MSC - Correct offset and scale scatter against a reference spectrum
    %   OBJ = patworks.preprocessing.MSC() fits each spectrum x as a + b*r by
    %   least squares, r being a reference spectrum (the calibration mean by
    %   default), and returns (x - a)/b (multiplicative scatter correction).
    %   Use it for diffuse reflectance or transmission spectra of powders,
    %   grains and tablets whose differences are mainly offset and path
    %   length. SNV gives similar results without a reference; EMSC adds a
    %   polynomial baseline and known interferents.
    %
    %   Options:
    %       Method    - reference from calibration: "mean" (default) or "median"
    %       Reference - your own 1-by-p reference spectrum (overrides Method)
    %       Weights   - 1-by-p weight w of each variable in the fit (default all
    %                   1); 0 leaves out a variable, e.g. a band that follows
    %                   the analyte. The design and the spectrum are both
    %                   multiplied by w, so each squared residual is weighted
    %                   by w^2
    %
    %   Properties:
    %       ReferenceSpectrum - reference used
    %       FittedWeights     - weights used
    %
    %   Notes:
    %       The reference is learned from the calibration spectra, so fit MSC
    %       inside the training folds (Pipeline) so test spectra do not shape it.
    %       A flat spectrum has no slope against the reference and gives NaN,
    %       with the warning patworks:preprocessing:FlatSpectrum, as in SNV.
    %
    %   References:
    %       Geladi, P., MacDougall, D. and Martens, H. (1985). Linearization and
    %         scatter-correction for near-infrared reflectance spectra of meat.
    %         Appl. Spectrosc. 39, 491-500.
    %       Weights is a PATworks addition; with all weights 1 it is the
    %       published MSC.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.MSC(), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also SNV, EMSC, normalizationReport

    properties (SetAccess = private)
        Method = "mean"
        Reference = []
        Weights = []
        ReferenceSpectrum = []
        FittedWeights = []
    end

    properties (Access = private)
        RegressionOperator = []
    end

    methods
        function obj = MSC(options)
            arguments
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["mean", "median"])} = "mean"
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            obj.Method = string(options.Method);
            obj.Reference = patworks.preprocessing.internal.optionalRowVector(options.Reference, 'Reference');
            obj.Weights = patworks.preprocessing.internal.optionalRowVector(options.Weights, 'Weights');
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [obj.ReferenceSpectrum, obj.FittedWeights] = ...
                patworks.preprocessing.internal.resolveReferenceAndWeights( ...
                    X, obj.Method, obj.Reference, obj.Weights);
            design = [obj.ReferenceSpectrum(:), ones(nFeatures, 1)];
            weightedDesign = design .* obj.FittedWeights(:);
            if rank(weightedDesign) < 2
                error('patworks:preprocessing:SingularReference', ...
                    'Weighted MSC reference must be nonconstant and have rank two.');
            end
            % Thin QR avoids squaring the condition number of a nearly constant reference.
            [Q, R] = qr(weightedDesign, 'econ');
            obj.RegressionOperator = R \ Q.';
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function op = fittedRegressionOperator(obj)
            % Return a copy of the exact fitted least-squares map for export.
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted','Fit the scatter correction before export.');
            end
            op = obj.RegressionOperator;
        end

        function [Y, d] = normalizeRows(obj, X)
            coefficients = obj.RegressionOperator * (X .* obj.FittedWeights).';
            slope = coefficients(1, :).';
            undefined = patworks.preprocessing.internal.undefinedSlope( ...
                X, obj.FittedWeights, slope, obj.RegressionOperator(1, :));
            slope(undefined) = 0;
            if nargout < 2 && any(undefined)
                warning('patworks:preprocessing:FlatSpectrum', ...
                    'Flat spectra have no slope against the MSC reference; they yield NaNs.');
            end
            Y = (X - coefficients(2, :).') ./ slope;
            Y(undefined, :) = NaN;
            if nargout > 1
                indices = find(obj.FittedWeights ~= 0);
                d = patworks.preprocessing.internal.normalizationDetails(slope, slope, indices);
                d.Weights = obj.FittedWeights;
            end
        end
    end
end

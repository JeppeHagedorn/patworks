classdef SubsetSNV < patworks.Transformer
    %SubsetSNV - SNV with the mean and standard deviation of selected variables
    %   OBJ = patworks.preprocessing.SubsetSNV(Variables=I) subtracts each
    %   spectrum's mean over the variables I and divides by its standard
    %   deviation over I; all variables are transformed. Use it when only some
    %   regions carry pure scatter information, so bands that follow the
    %   analyte do not affect the scaling; plain SNV uses all variables.
    %
    %   Options:
    %       Variables - indices or logical mask (default all); at least two
    %       ZeroScale - flat spectrum over I: "error" (default) or "zero" (zeros)
    %
    %   Properties:
    %       Indices - the variables used
    %
    %   Notes:
    %       Uses the sample standard deviation (divide by |I| - 1); SNV divides
    %       by p.
    %
    %   References:
    %       Barnes, R.J., Dhanoa, M.S. and Lister, S.J. (1989). Standard normal
    %         variate transformation and de-trending of near-infrared diffuse
    %         reflectance spectra. Appl. Spectrosc. 43, 772-777.
    %       Taking the mean and SD over a subset of variables is a variant; the
    %       paper uses all variables.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.SubsetSNV(Variables=1:400), cal);
    %       patworks.plot.spectra(transform(fitted, cal));
    %
    %   See also SNV, RNV, VSN

    properties (SetAccess = private)
        Variables = []
        ZeroScale = "error"
        Indices = []
    end

    methods
        function obj = SubsetSNV(options)
            arguments
                options.Variables = []
                options.ZeroScale {mustBeTextScalar, mustBeMember(options.ZeroScale, ["error", "zero"])} = "error"
            end
            obj.Variables = options.Variables;
            obj.ZeroScale = string(options.ZeroScale);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            obj.Indices = patworks.preprocessing.internal.normalizationVariables( ...
                obj.Variables, size(X, 2));
            if numel(obj.Indices) < 2
                error('patworks:preprocessing:NormalizationVariables', ...
                    'Sample deviation requires at least two selected variables.');
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            [spread, location] = std(X(:, obj.Indices), 0, 2);
            flat = patworks.preprocessing.internal.flatRows(X(:, obj.Indices));
            spread(flat) = 0;
            if nargout < 2 && any(flat) && obj.ZeroScale == "error"
                error('patworks:preprocessing:ZeroNormalizationScale', ...
                    'Selected spectral variables have zero spread.');
            end
            divisor = spread;
            divisor(flat) = 1;
            Y = (X - location) ./ divisor;
            Y(flat, :) = 0;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails(spread, divisor, obj.Indices);
                [Y, d] = patworks.preprocessing.internal.flatNormalization(Y, d, flat, obj.ZeroScale);
            end
        end
    end
end

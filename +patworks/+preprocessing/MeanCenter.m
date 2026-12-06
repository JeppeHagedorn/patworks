classdef MeanCenter < patworks.preprocessing.internal.ColumnAffine
    %MeanCenter - Subtract the calibration mean spectrum from every spectrum
    %   OBJ = patworks.preprocessing.MeanCenter() learns the mean of each
    %   variable over the calibration spectra and subtracts it from new
    %   spectra. Use it when a later step expects centered data; use
    %   StandardScaler to also scale every variable to unit variance (rarely
    %   wanted for spectra) and GroupCenter to center per batch or instrument.
    %
    %   Properties:
    %       Mean       - 1-by-p calibration mean (also in CenterValues)
    %       NumSamples - number of calibration spectra
    %   inverseTransform(FITTED,Z) adds the mean back.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.MeanCenter(), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also StandardScaler, GroupCenter, ParetoScaler

    properties (SetAccess = private)
        Mean double = []
        NumSamples (1,1) double = 0
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [nSamples, nFeatures] = size(X);
            mu = mean(X, 1);
            scale = ones(1, nFeatures);
            obj.Mean = mu;
            obj.NumSamples = nSamples;
            obj = obj.setAffine(mu, scale, false(1, nFeatures));
        end

        function Y = transformCore(obj, X)
            Y = X - obj.CenterValues;
        end
    end
end

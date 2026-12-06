classdef SNV < patworks.Transformer
    %SNV - Center and scale each spectrum to zero mean and unit standard deviation
    %   OBJ = patworks.preprocessing.SNV() subtracts each spectrum's own mean
    %   and divides by its own standard deviation (standard normal variate,
    %   Barnes et al. 1989). Each spectrum is corrected on its own; nothing is
    %   learned from the calibration set. Use it as the default scatter
    %   correction for diffuse reflectance and transmission NIR. Use MSC when
    %   you prefer a reference spectrum, EMSC for curved baselines or known
    %   interferents, and RNV or SubsetSNV when strong bands dominate the
    %   standard deviation.
    %
    %   Notes:
    %       Uses the population standard deviation (divide by p, not p - 1);
    %       SubsetSNV uses p - 1. A flat spectrum gives NaN, with a warning;
    %       fit needs at least two variables (patworks:preprocessing:TooFewFeatures).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.SNV(), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also MSC, EMSC, RNV, SubsetSNV, normalizationReport

    methods (Access = protected)
        function obj = fitCore(obj, X)
            if size(X, 2) < 2
                error('patworks:preprocessing:TooFewFeatures', ...
                    'SNV needs at least two variables; one variable has no spread.');
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(~, X)
            [rowSpread, rowMean] = std(X, 1, 2);
            if nargout < 2 && any(rowSpread == 0)
                warning('patworks:preprocessing:FlatSpectrum', ...
                    'Standard deviation is zero in SNV; flat spectra yield NaNs.');
            end
            Y = (X - rowMean) ./ rowSpread;
            if nargout > 1
                d = patworks.preprocessing.internal.normalizationDetails( ...
                    rowSpread, rowSpread, 1:size(X, 2));
            end
        end
    end
end

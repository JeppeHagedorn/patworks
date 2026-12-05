classdef SNV < patworks.Transformer
    %SNV - Normalize each spectrum by its population spread
    %   OBJ = SNV() centers each row by its mean and divides by its
    %   population standard deviation (1/N normalization).
    %
    %   See also MSC, SubsetSNV, RNV

    methods (Access = protected)
        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(~, X)
            [rowSpread, rowMean] = std(X, 1, 2);
            if nargout < 2 && any(rowSpread == 0)
                warning('patworks:scatter:FlatSpectrum', ...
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

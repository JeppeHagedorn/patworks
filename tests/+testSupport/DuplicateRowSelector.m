classdef DuplicateRowSelector < patworks.featureSelection.internal.Selector
    %DuplicateRowSelector - Test selector whose choice depends on the data it is fitted on
    %   Keeps the first half of the columns when every training row is
    %   distinct and the second half otherwise, so a bootstrap replicate
    %   (which repeats rows) always selects other variables than the full
    %   fit. Used by NativeBootstrapTest.

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, ~)
            p = size(X, 2);
            mask = false(1, p);
            half = floor(p / 2);
            if size(unique(X, 'rows'), 1) == size(X, 1)
                mask(1:half) = true;
            else
                mask(half + 1:end) = true;
            end
            obj = obj.setMask(mask);
        end
    end
end

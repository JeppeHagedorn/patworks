classdef BlockScaler < patworks.preprocessing.internal.ColumnAffine
    %BlockScaler - Give each spectral block unit total sample variance
    %   OBJ = BlockScaler(Groups=G, WithMean=TF) divides each column block G
    %   (default single block) by the root-sum-of-squares of its sample
    %   column standard deviations, centering first when WithMean=true.
    %
    %   See also patworks.regression.MultiBlockRegressor, VastScaler

    properties (SetAccess = private)
        Groups
        WithMean
    end

    methods
        function obj = BlockScaler(options)
            arguments
                options.Groups = []
                options.WithMean (1,1) logical = true
            end
            obj.Groups = options.Groups;
            obj.WithMean = options.WithMean;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            if n < 2
                error('patworks:scale:InsufficientRows', ...
                    'Block scaling needs at least two calibration rows.');
            end
            codes = ones(p, 1);
            if ~isempty(obj.Groups)
                [~, codes] = patworks.classification.internal.nativeClassLabels(obj.Groups, p);
            end
            spread = std(X, 0, 1);
            scale = zeros(1, p);
            for group = 1:max(codes)
                columns = (codes == group);
                scale(columns) = norm(spread(columns));
            end
            center = zeros(1, p);
            if obj.WithMean
                center = mean(X, 1);
            end
            obj = obj.setAffine(center, scale);
        end
    end
end

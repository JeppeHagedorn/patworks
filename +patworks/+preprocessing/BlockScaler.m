classdef BlockScaler < patworks.preprocessing.internal.ColumnAffine
    %BlockScaler - Scale blocks of variables so each block has equal total variance
    %   OBJ = patworks.preprocessing.BlockScaler(VariableGroups=G) divides every
    %   variable of a block by the square root of the summed variances of the
    %   block's variables, so each block has total variance 1 and blocks of
    %   different width weigh equally in a model. Use it before multiblock
    %   models (two spectrometers, or spectra plus process variables); for one
    %   spectrum use MeanCenter, or StandardScaler for variables in mixed units.
    %
    %   Options:
    %       VariableGroups - block label of each variable (1-by-p numbers or text);
    %                  default [] = one block
    %       WithMean - first subtract the calibration mean of each variable
    %                  (default true)
    %
    %   Properties:
    %       CenterValues - calibration means subtracted (zeros if WithMean=false)
    %       Scale        - divisor of each variable (equal within a block)
    %   inverseTransform(FITTED,Z) restores the original units.
    %
    %   Notes:
    %       Uses the sample standard deviation (N - 1); needs at least two
    %       calibration rows.
    %       Groups (option and property) is a deprecated alias of VariableGroups.
    %
    %   Example:
    %       X = [randn(20, 50), 10*randn(20, 5)];
    %       groups = [ones(1, 50), 2*ones(1, 5)];
    %       fitted = fit(patworks.preprocessing.BlockScaler(VariableGroups=groups), X);
    %       Z = transform(fitted, X);
    %       disp([sum(var(Z(:, 1:50))), sum(var(Z(:, 51:55)))])
    %
    %   See also patworks.regression.MultiBlockRegressor, StandardScaler, VastScaler

    properties (SetAccess = private)
        VariableGroups
        WithMean
    end

    methods
        function obj = BlockScaler(options)
            arguments
                options.VariableGroups = []
                options.Groups   % deprecated alias of VariableGroups
                options.WithMean (1,1) logical = true
            end
            options = patworks.internal.deprecatedOption(options, "Groups", "VariableGroups", "patworks.preprocessing.BlockScaler", []);
            obj.VariableGroups = options.VariableGroups;
            obj.WithMean = options.WithMean;
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            [n, p] = size(X);
            if n < 2
                error('patworks:preprocessing:InsufficientRows', ...
                    'Block scaling needs at least two calibration rows.');
            end
            codes = ones(p, 1);
            if ~isempty(obj.VariableGroups)
                [~, codes] = patworks.classification.internal.nativeClassLabels(obj.VariableGroups, p);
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

    properties (Dependent, Hidden, SetAccess = private)
        Groups % deprecated: use VariableGroups
    end

    methods
        function value = get.Groups(obj)
            value = obj.VariableGroups;
        end

        function obj = set.Groups(obj, value)
            % Lets objects saved before the rename load their value.
            obj.VariableGroups = value;
        end
    end
end

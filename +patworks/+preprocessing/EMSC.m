classdef EMSC < patworks.Transformer
    %EMSC - Correct scatter with a reference spectrum and a polynomial baseline
    %   OBJ = patworks.preprocessing.EMSC(Name=Value) models each spectrum as
    %   b * reference + polynomial baseline (+ known interferent spectra) by
    %   least squares, subtracts the baseline and interferent terms and divides
    %   by b (extended multiplicative scatter correction, Martens and Stark
    %   1991). The reference is the calibration mean spectrum unless you give
    %   one. Use it when scatter adds curved baselines as well as offset and
    %   scale; MSC is the Order=0 case without interferents, and SNV needs no
    %   reference at all.
    %
    %   Options:
    %       Order         - degree of the polynomial baseline (default 2)
    %       Method        - reference from calibration: "mean" (default) or "median"
    %       Reference     - your own 1-by-p reference spectrum (overrides Method)
    %       Interferences - k-by-p spectra of known interferents (e.g. water),
    %                       one per row, removed as well (default none)
    %       Weights       - 1-by-p weight of each variable in the fit (default all
    %                       1; 0 leaves a variable out of the fit)
    %
    %   Properties:
    %       ReferenceSpectrum - reference used
    %       DesignMatrix      - p-by-terms model: polynomial, reference, interferents
    %       FittedWeights     - weights used
    %
    %   Notes:
    %       The polynomial runs over variable position scaled to [-1, 1], not
    %       over axis units. The reference is learned from the calibration
    %       spectra, so fit EMSC inside the training folds (Pipeline).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.EMSC(Order=2), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %
    %   See also MSC, SNV, normalizationReport

    properties (SetAccess = private)
        Method = "mean"
        Order = 2
        Reference = []
        Interferences = []
        Weights = []
        ReferenceSpectrum = []
        FittedWeights = []
        DesignMatrix = []
    end

    properties (Access = private)
        RegressionOperator = []
    end

    methods
        function obj = EMSC(options)
            arguments
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["mean", "median"])} = "mean"
                options.Order (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 2
                options.Reference {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Interferences {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Weights {mustBeNumeric, mustBeReal, mustBeFinite} = []
            end
            if ~ismatrix(options.Interferences)
                error('patworks:preprocessing:InterferenceSize', ...
                    'Interferences must be a two-dimensional matrix.');
            end
            obj.Method = string(options.Method);
            obj.Order = double(options.Order);
            obj.Reference = patworks.preprocessing.internal.optionalRowVector(options.Reference, 'Reference');
            obj.Interferences = double(options.Interferences);
            obj.Weights = patworks.preprocessing.internal.optionalRowVector(options.Weights, 'Weights');
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            [obj.ReferenceSpectrum, obj.FittedWeights] = ...
                patworks.preprocessing.internal.resolveReferenceAndWeights( ...
                    X, obj.Method, obj.Reference, obj.Weights);
            axisIndices = linspace(-1, 1, nFeatures).';
            if nFeatures == 1
                axisIndices = -1;
            end
            obj.DesignMatrix = [axisIndices .^ (0:obj.Order), obj.ReferenceSpectrum(:)];
            if ~isempty(obj.Interferences)
                if size(obj.Interferences, 2) ~= nFeatures
                    error('patworks:preprocessing:InterferenceSize', ...
                        'Interference spectra must match the spectral width.');
                end
                obj.DesignMatrix = [obj.DesignMatrix, obj.Interferences.'];
            end
            weightedDesign = obj.DesignMatrix .* obj.FittedWeights(:);
            [leftVectors, singularValues, rightVectors] = svd(weightedDesign, 'econ');
            singularValues = diag(singularValues);
            rightVectors = rightVectors(:, 1:numel(singularValues));
            % Match NumPy lstsq(rcond=None) rank cutoff.
            tolerance = eps * max(size(weightedDesign)) * max(singularValues);
            keep = singularValues > tolerance;
            obj.RegressionOperator = ...
                (rightVectors(:, keep) ./ singularValues(keep).') * leftVectors(:, keep).';
        end

        function Y = transformCore(obj, X)
            Y = obj.normalizeRows(X);
        end
    end

    methods (Hidden)
        function [Y, d] = normalizeRows(obj, X)
            if all(obj.FittedWeights == 1)
                coefficients = obj.RegressionOperator * X.';
            else
                coefficients = obj.RegressionOperator * (X .* obj.FittedWeights).';
            end
            referenceTerm = obj.Order + 2;
            slopes = coefficients(referenceTerm, :).';
            coefficients(referenceTerm, :) = 0;
            baseline = coefficients.' * obj.DesignMatrix.';
            Y = (X - baseline) ./ slopes;
            if nargout > 1
                indices = find(obj.FittedWeights ~= 0);
                d = patworks.preprocessing.internal.normalizationDetails(slopes, slopes, indices);
                d.Weights = obj.FittedWeights;
            end
        end
    end
end

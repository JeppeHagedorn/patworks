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
    %       InterferentSamples - m-by-p "bad" spectra that show only the
    %                       unwanted variation (blanks, differences between
    %                       replicate spectra, the same sample at several
    %                       temperatures); their first NumInterferentComponents
    %                       principal components are removed as interferents
    %                       (default none)
    %       NumInterferentComponents - components taken from
    %                       InterferentSamples (default 1; at most their rank)
    %       Weights       - 1-by-p weight w of each variable in the fit (default
    %                       all 1; 0 leaves a variable out of the fit). The
    %                       design and the spectrum are both multiplied by w,
    %                       so each squared residual is weighted by w^2
    %
    %   Properties:
    %       ReferenceSpectrum - reference used
    %       DesignMatrix      - p-by-terms model: polynomial, reference,
    %                           interferents, interferent components
    %       InterferentLoadings - p-by-K components from InterferentSamples
    %       FittedWeights     - weights used
    %
    %   Notes:
    %       The polynomial runs over variable position scaled to [-1, 1], not
    %       over axis units. The reference is learned from the calibration
    %       spectra, so fit EMSC inside the training folds (Pipeline).
    %       A flat spectrum, or one that the polynomial fits exactly, has no
    %       slope against the reference and gives NaN, with the warning
    %       patworks:preprocessing:FlatSpectrum, as in SNV.
    %       InterferentSamples are not centered (the SVD spans the spectra
    %       themselves); pass differences from a mean to leave it out. They
    %       must not contain the analyte's variation, or it is removed too.
    %       Without InterferentSamples the results are those of earlier
    %       versions. Martens H, Stark E (1991), J. Pharm. Biomed. Anal.
    %       9:625-635; Martens H, Nielsen JP, Engelsen SB (2003), Anal. Chem.
    %       75:394-404; Kohler A et al. (2009), Appl. Spectrosc. 63:296-305.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.EMSC(Order=2), cal);
    %       patworks.plot.spectra(transform(fitted, d.role("test")));
    %       bad = cal.X(2:5, :) - cal.X(1, :);            % stand-in for replicate differences
    %       fitted = fit(patworks.preprocessing.EMSC(InterferentSamples=bad, NumInterferentComponents=2), cal);
    %       disp(size(fitted.InterferentLoadings))
    %
    %   See also MSC, SNV, BackgroundFit, normalizationReport

    properties (SetAccess = private)
        Method = "mean"
        Order = 2
        Reference = []
        Interferences = []
        InterferentSamples = []
        NumInterferentComponents = 1
        InterferentLoadings = []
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
                options.InterferentSamples {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.NumInterferentComponents (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBePositive} = 1
            end
            if ~ismatrix(options.Interferences) || ~ismatrix(options.InterferentSamples)
                error('patworks:preprocessing:InterferenceSize', ...
                    'Interferences must be a two-dimensional matrix.');
            end
            obj.InterferentSamples = double(options.InterferentSamples);
            obj.NumInterferentComponents = double(options.NumInterferentComponents);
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
            obj.InterferentLoadings = [];
            if ~isempty(obj.InterferentSamples)
                if size(obj.InterferentSamples, 2) ~= nFeatures
                    error('patworks:preprocessing:InterferenceSize', ...
                        'InterferentSamples must match the spectral width.');
                end
                % Interferent subspace: leading right singular vectors of the
                % "bad" spectra (Martens et al. 2003; Kohler et al. 2009).
                [~, singularValues, rightVectors] = svd(obj.InterferentSamples, 'econ');
                singularValues = diag(singularValues);
                rankTolerance = max(size(obj.InterferentSamples)) * eps(max([singularValues; 0]));
                nComponents = min(obj.NumInterferentComponents, nnz(singularValues > rankTolerance));
                obj.InterferentLoadings = rightVectors(:, 1:nComponents);
                obj.DesignMatrix = [obj.DesignMatrix, obj.InterferentLoadings];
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
        function op = fittedRegressionOperator(obj)
            % Return a copy of the exact fitted least-squares map for export.
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted','Fit the scatter correction before export.');
            end
            op = obj.RegressionOperator;
        end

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
            undefined = patworks.preprocessing.internal.undefinedSlope( ...
                X, obj.FittedWeights, slopes, obj.RegressionOperator(referenceTerm, :));
            slopes(undefined) = 0;
            if nargout < 2 && any(undefined)
                warning('patworks:preprocessing:FlatSpectrum', ...
                    'Flat spectra have no slope against the EMSC reference; they yield NaNs.');
            end
            Y = (X - baseline) ./ slopes;
            Y(undefined, :) = NaN;
            if nargout > 1
                indices = find(obj.FittedWeights ~= 0);
                d = patworks.preprocessing.internal.normalizationDetails(slopes, slopes, indices);
                d.Weights = obj.FittedWeights;
            end
        end
    end
end

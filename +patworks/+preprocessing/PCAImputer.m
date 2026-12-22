classdef PCAImputer < patworks.Transformer
    %PCAImputer - Fill missing values from a PCA model of the calibration data
    %   OBJ = patworks.preprocessing.PCAImputer(NumComponents=A) estimates
    %   the NaN entries of the calibration spectra by iterative PCA (EM-PCA)
    %   and those of new spectra from the fitted PCA model. Observed values
    %   and the variables are kept, so any step or model can follow. Use it
    %   as the first Pipeline step when channels vary together and
    %   FittedImputer is not enough: gaps too wide to interpolate, or
    %   variables without an axis order. For scattered single channels try
    %   FittedImputer(Strategy="interpolate") first; it predicted as well in
    %   the comparison in docs/MISSING_DATA.md and cannot fail to converge.
    %
    %   Options:
    %       NumComponents - components of the PCA model (2); with gaps in the
    %                       calibration data fewer than min(n-1,p). Tune it
    %                       with the number of LVs.
    %       MaxIterations - iterations of the imputation (500)
    %       Tolerance     - stop when the imputed values change by less than
    %                       this, relative (1e-8)
    %
    %   Properties:
    %       Converged - false when unfitted or when the imputation stopped
    %                   at MaxIterations, else true. Check it before use.
    %       PCAModel  - the fitted patworks.decomposition.PCA(MissingX="em"),
    %                   [] before fit: TerminationReason, NumIterations,
    %                   LastRelativeChange, MissingIndices, ImputedValues,
    %                   MaxAbsImputed and MaxAbsObserved describe the fit
    %
    %   Notes:
    %       fitTransform, and so fit of a Pipeline, uses the imputed values
    %       of the iteration. transform estimates the scores of a row with
    %       gaps by trimmed score regression and fills the gaps from its
    %       reconstruction. Transforming the calibration rows again
    %       therefore gives slightly different fills. The responses are not
    %       used.
    %       A fit that does not converge warns patworks:missing:NotConverged
    %       and keeps the last imputed values. crossValidate lists every
    %       fold in EMConvergence, and gridSearch and randomSearch reject
    %       such a candidate, as for PLS(MissingX="em").
    %       A sample without any observed variable, or a variable without
    %       any observed calibration value, is an error. The step is not
    %       available in Python or Java export. fit, transform and
    %       fitTransform accept Metadata=M like other steps and ignore it.
    %       Guide: docs/MISSING_DATA.md.
    %
    %   References:
    %       Walczak, B. and Massart, D. L. (2001). Dealing with missing data:
    %       Part I. Chemometrics and Intelligent Laboratory Systems 58, 15-27.
    %       Arteaga, F. and Ferrer, A. (2002). Dealing with missing data in
    %       MSPC. Journal of Chemometrics 16, 408-418.
    %
    %   Example:
    %       d = patworks.datasets.load("corn").where("Instrument", "m5");
    %       X = d.X(:, 1:10:end);
    %       X(3:7:end, 20:29) = NaN;                 % ten adjacent channels
    %       model = fit(patworks.Pipeline({ ...
    %           patworks.preprocessing.PCAImputer(NumComponents=3), ...
    %           patworks.regression.PLS(NumComponents=5)}), X, d.Y(:, 1));
    %       disp(model.Steps{1}.Converged)
    %       disp(predict(model, X(1:3, :)))
    %
    %   See also patworks.preprocessing.FittedImputer, patworks.decomposition.PCA,
    %       patworks.modelSelection.crossValidate, patworks.Pipeline

    properties (SetAccess = private)
        NumComponents % Components of the PCA model
        MaxIterations % Largest number of imputation iterations
        Tolerance % Relative change of the imputed values that ends the iteration
        PCAModel = [] % Fitted PCA model, empty before fit
    end

    properties (Dependent, SetAccess = private)
        Converged % False when unfitted or the imputation stopped at MaxIterations
    end

    methods
        function obj = PCAImputer(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 500
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
            end
            obj.NumComponents = options.NumComponents;
            obj.MaxIterations = options.MaxIterations;
            obj.Tolerance = options.Tolerance;
        end

        function value = get.Converged(obj)
            value = ~isempty(obj.PCAModel) && obj.PCAModel.Converged;
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Impute the calibration data and keep the fitted model
            %   [Y,FITTED] = fitTransform(OBJ,X) returns X with its gaps
            %   replaced by the imputed values of the fit (not by transform).
            arguments
                obj (1,1) patworks.preprocessing.PCAImputer
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            [Y, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            Y = double(Y);
            Y(obj.PCAModel.MissingIndices) = obj.PCAModel.ImputedValues;
            Y = patworks.internal.wrapOutput(Y, source, metadata);
        end
    end

    methods (Hidden)
        function tf = acceptsMissingX(~)
            %acceptsMissingX - An imputer always fits on data with NaN
            tf = true;
        end

        function model = imputationModel(obj)
            %imputationModel - The fitted PCA, or its unfitted template
            model = obj.PCAModel;
            if isempty(model)
                model = patworks.decomposition.PCA(NumComponents=obj.NumComponents, ...
                    MissingX="em", MaxIterations=obj.MaxIterations, Tolerance=obj.Tolerance);
            end
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            obj.PCAModel = [];
            obj.PCAModel = fit(imputationModel(obj), X);
        end

        function X = validateTransformInput(obj, X)
            % As the base class, but NaN passes.
            X = patworks.preprocessing.internal.missingMatrix(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the imputer first.');
            end
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Input width must match the calibrated imputer.');
            end
        end

        function X = transformCore(obj, X)
            rows = any(isnan(X), 2);
            if ~any(rows)
                return
            end
            block = X(rows, :);
            rebuilt = inverseTransform(obj.PCAModel, ...
                transform(obj.PCAModel, block, MissingX="tsr"));
            gaps = isnan(block);
            block(gaps) = rebuilt(gaps);
            X(rows, :) = block;
        end
    end
end

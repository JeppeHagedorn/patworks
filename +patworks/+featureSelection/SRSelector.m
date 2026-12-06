classdef SRSelector < patworks.featureSelection.internal.Selector
    %SRSelector - Keep the variables with a high selectivity ratio in a fitted PLS model
    %   OBJ = patworks.featureSelection.SRSelector(MODEL,Threshold=T) uses the
    %   regression vector of the fitted PLS or PLSDA MODEL (or a Pipeline ending
    %   in one), without refitting it. FITTED = fit(OBJ,X) projects X on that
    %   vector (target projection) and computes, per variable, the selectivity
    %   ratio: variance explained by the projection divided by the residual
    %   variance. Variables with a ratio above T are kept. Use it to see which
    %   variables carry the response signal in a final model; use
    %   FoldPLSSelector(Method="sr") inside a cross-validated Pipeline.
    %
    %   Options:
    %       Threshold - keep variables with a ratio strictly above it (default 1)
    %
    %   Properties:
    %       FeatureScores - 1-by-p selectivity ratio of each variable
    %       Model         - MODEL as given; Estimator - its final PLS step
    %       SupportMask   - kept variables; getSupport(FITTED) returns it
    %
    %   Notes:
    %       Pass as X the data the final PLS saw (after the pipeline's
    %       preprocessing), normally the calibration data. X is used as given,
    %       without centring: on raw spectra the mean spectrum dominates and
    %       almost every variable passes, so pass mean-centred X as below.
    %       MODEL was fitted on all its data, so CV of a pipeline containing
    %       this selector leaks; searches reject it.
    %       Rajalahti et al. (2009), Chemom. Intell. Lab. Syst. 95, 35-48.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       centred = cal.withX(cal.X - mean(cal.X, 1));
    %       sr = fit(patworks.featureSelection.SRSelector(model, Threshold=2), centred);
    %       patworks.plot.regions(sr, cal);
    %
    %   See also VIPSelector, FoldPLSSelector, patworks.plot.importance

    properties (SetAccess = private)
        Model
        Estimator
        Threshold = 1
        FeatureScores = []
    end

    methods
        function obj = SRSelector(model,options)
            arguments
                model
                options.Threshold (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative} = 1
            end
            if isnan(options.Threshold)
                error('patworks:selection:InvalidThreshold','Threshold must be nonnegative.');
            end
            obj.Estimator = patworks.featureSelection.internal.fittedPLS(model);
            obj.Model = model;
            obj.Threshold = double(options.Threshold);
        end
    end

    methods (Access=protected)
        function obj = fitCore(obj,X)
            if size(X,2)~=obj.Estimator.NumFeaturesIn
                error('patworks:FeatureMismatch','X must have the final PLS model predictor width.');
            end
            coefficients = double(obj.Estimator.Coef);
            directions = coefficients.'/norm(coefficients,'fro');
            scores = X*directions;
            loadings = X.'*patworks.featureSelection.internal.numpyPinv(scores).';
            reconstructed = scores*loadings.';
            totalSS = vecnorm(X,2,1).^2;
            explainedSS = vecnorm(reconstructed,2,1).^2;
            obj.FeatureScores = explainedSS./(totalSS-explainedSS+1e-12);
            obj = obj.setMask(obj.FeatureScores>obj.Threshold);
        end
    end
end

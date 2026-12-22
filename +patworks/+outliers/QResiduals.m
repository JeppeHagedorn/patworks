classdef QResiduals < patworks.outliers.internal.ModelResiduals
    %QResiduals - Flag samples the PCA or PLS model does not describe (Q residuals)
    %   OBJ = patworks.outliers.QResiduals(MODEL) wraps a fitted model;
    %   FITTED = fit(OBJ,XCAL) sets the Q limit from the calibration residuals
    %   and predict(FITTED,X) returns 1 (inside) or -1 (above the limit). Q is
    %   the sum of squared differences between a spectrum and its
    %   reconstruction from the model scores: a large Q means the sample holds
    %   variation the model lacks (a new interferent, a fault). Use it to decide
    %   whether to trust a prediction; use HotellingT2 for extreme samples
    %   inside the model and DModX for the same residual as a normalised SD.
    %
    %   Inputs:
    %       MODEL - fitted PCA, RotatedPCA, SparsePCA, PLS, RotatedPredictor,
    %               or a fitted Pipeline ending in one; it is not refitted
    %       XCAL  - calibration spectra (matrix or SpectralData) in raw units;
    %               a pipeline prefix is applied before the residual
    %
    %   Options:
    %       Confidence - confidence level of the limit, in (0,1) (0.95)
    %       Method     - how the limit is set: "jackson-mudholkar" (default),
    %                    "chi-square" (Box scaled chi-square) or "percentile"
    %                    (empirical percentile of the calibration Q values)
    %
    %   Properties (after fit):
    %       CriticalValue - the Q limit, in squared model-input units
    %       Method, NumComponents, NumSamples, Estimator, Preprocessing
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (Q values), fitPredict, fitPredictResiduals. All take SpectralData or
    %   a matrix; Metadata=M passes pipeline metadata.
    %
    %   Notes:
    %       Q is in the units left by the pipeline prefix (after SNV or a
    %       derivative, not absorbance). The parametric limits use the
    %       eigenvalues of the residuals of the XCAL passed to fit.
    %       When the calibration residuals are zero (the model reproduces
    %       XCAL exactly) the parametric limits are NaN; predict then warns
    %       (patworks:outliers:UndefinedDecision) and its labels mean nothing.
    %       A sample inside the 95 % limits of both Q and T² passes two
    %       checks, so only about 90 % of new in-control samples do.
    %       Guide: docs/DIAGNOSTICS.md.
    %       Limit is the same as CriticalValue.
    %
    %   References:
    %       Jackson, J.E. and Mudholkar, G.S. (1979). Control procedures for
    %         residuals associated with principal component analysis.
    %         Technometrics 21, 341-349.
    %       Box, G.E.P. (1954). Some theorems on quadratic forms applied in the
    %         study of analysis of variance problems, I. Ann. Math. Stat. 25,
    %         290-302 (scaled chi-square).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.QResiduals(model), cal);
    %       q = predictResiduals(detector, d.role("test"));
    %       fprintf("%d test samples above the Q limit %.3g\n", sum(q > detector.CriticalValue), detector.CriticalValue);
    %
    %   See also patworks.outliers.HotellingT2, patworks.outliers.DModX,
    %   patworks.plot.outlierMap, patworks.plot.contributions

    properties (SetAccess = private)
        Method = "jackson-mudholkar"
    end

    methods
        function obj = QResiduals(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.Method {mustBeTextScalar,mustBeMember(options.Method, ...
                    ["jackson-mudholkar","chi-square","percentile"])} = "jackson-mudholkar"
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
            obj.Method = string(options.Method);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            if obj.Method == "percentile"
                obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                    sum(residual.^2,2),obj.Confidence);
                return
            end
            % The nonzero covariance eigenvalues of the residuals (the same
            % operations as before they moved to residualEigenvalues).
            eigenvalues = patworks.outliers.internal.residualEigenvalues(residual,X);
            if obj.Method == "chi-square"
                [eigenvalues,unit] = patworks.outliers.internal.scaleResidualSpectrum(eigenvalues);
                theta1 = sum(eigenvalues);
                theta2 = sum(eigenvalues.^2);
                gain = theta2/theta1;
                degrees = theta1^2/theta2;
                obj.CriticalValue = unit*(gain* ...
                    patworks.outliers.internal.chiSquareQuantile(obj.Confidence,degrees));
            else
                obj.CriticalValue = patworks.outliers.internal.jacksonMudholkar(eigenvalues,obj.Confidence);
            end
        end

        function values = computeResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            values = sum(residual.^2,2);
        end
    end
end

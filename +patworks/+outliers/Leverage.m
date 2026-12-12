classdef Leverage < patworks.outliers.internal.ModelResiduals
    %Leverage - Score-space leverage of each sample within the batch you pass
    %   OBJ = patworks.outliers.Leverage(MODEL) wraps a fitted PCA or PLS
    %   model; FITTED = fit(OBJ,XCAL) sets the limit at a percentile of the
    %   calibration leverages and predict(FITTED,X) returns 1 or -1. The
    %   leverage of sample i is t_i*inv(T'*T)*t_i', where T holds the scores of
    %   the batch X itself (not of the calibration set). Use it to find the
    %   samples that dominate a batch; use HotellingT2 to compare new samples
    %   with the calibration set.
    %
    %   Inputs:
    %       MODEL - fitted PCA, PLS (or another supported latent model), or a
    %               fitted Pipeline ending in one; it is not refitted
    %       XCAL  - calibration spectra (matrix or SpectralData) in raw units
    %
    %   Options:
    %       Confidence - percentile of the calibration leverages used as the
    %                    limit, in (0,1) (0.95)
    %
    %   Properties (after fit):
    %       CriticalValue - the empirical limit
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (leverages), fitPredict, fitPredictResiduals.
    %
    %   Notes:
    %       The leverages of a batch sum to the number of components, so they
    %       shrink as the batch grows; a batch with fewer samples than
    %       components gives a singular score matrix and an error.
    %       Limit is the same as CriticalValue.
    %
    %   References:
    %       Hoaglin, D.C. and Welsch, R.E. (1978). The hat matrix in regression
    %         and ANOVA. Am. Stat. 32, 17-22.
    %       Here the hat matrix is that of the batch's own scores, with no 1/n
    %       term for the mean.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.Leverage(model), cal);
    %       h = predictResiduals(detector, cal);
    %       disp([sum(h) detector.CriticalValue])
    %
    %   See also patworks.outliers.HotellingT2, patworks.outliers.StudentizedResiduals,
    %   patworks.outliers.CooksDistance

    methods
        function obj = Leverage(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            values = patworks.outliers.internal.leverage(X,obj.Estimator);
            obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                values,obj.Confidence);
        end

        function values = computeResidualsCore(obj, X, ~)
            values = patworks.outliers.internal.leverage(X,obj.Estimator);
        end
    end
end

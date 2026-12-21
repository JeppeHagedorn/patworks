function [value,details] = rpd(yTrue,yPred,options)
    %rpd - Ratio of performance to deviation (reference SD over RMSE or SEP)
    %   VALUE = patworks.metrics.rpd(Y, YP) divides the sample SD of each
    %   column of the references Y by the RMSE of the predictions YP on the
    %   same rows (SD/RMSE) and averages the per-response ratios. Higher is
    %   better. Denominator="sep" divides by SEP instead (SD/SEP), which
    %   removes the bias from the denominator; say which one you report.
    %
    %   [VALUE, DETAILS] = patworks.metrics.rpd(...) also returns DETAILS as
    %   evaluate does, with Denominator ("rmse" or "sep"), ReferenceSD and
    %   PredictionError (the two terms of each ratio, per response).
    %
    %   Definition (w: weights normalised to sum 1, equal weights 1/n):
    %       s_y  = sqrt(sum(w.*(y - ybar).^2) / (1 - sum(w.^2)))   (n - 1 divisor)
    %       RMSE = sqrt(sum(w.*(yp - y).^2))
    %       SEP  = SD of yp - y with the same divisor as s_y
    %       RPD  = s_y / RMSE  (default)   or   s_y / SEP  (Denominator="sep")
    %   With equal weights RPD = std(y)/rmse(y, yp). The moments come from
    %   the shared metrics kernel (exact power-of-two rescale, local origin),
    %   so RPD does not depend on the response units or a common offset.
    %
    %   Options:
    %       Denominator     - "rmse" (default, SD/RMSE, includes bias) or
    %                         "sep" (SD/SEP, bias removed)
    %       SampleWeights   - nonnegative row weights (default equal). Zero
    %                         weights exclude rows; the SD then uses the
    %                         effective sample size, as SEP.
    %       VectorAsSamples - true (default) treats a vector as one response.
    %                         Set false for a row of several responses.
    %
    %   Notes:
    %       RPDC (calibration), RPDCV (cross-validation) and RPDP (prediction,
    %       test set) are the same ratio on different pairs: RPDCV of a
    %       crossValidate result uses its pooled out-of-fold pairs
    %       (PooledTruth, PooledPredictions), and the SD always comes from the
    %       same rows as the error. RPD depends on the range of the
    %       references, so compare models on one evaluation set and report N,
    %       the reference SD and the RMSE with it. Fewer than two rows give
    %       NaN; a zero denominator gives Inf (NaN if the references are
    %       constant too).
    %
    %   Example:
    %       y = [1;2;4;8];
    %       p = y + [1;0;-1;2];
    %       [value, detail] = patworks.metrics.rpd(y, p);
    %       fprintf("RPD (SD/%s) = %.3f\n", upper(detail.Denominator), value);
    %
    %   References:
    %       Williams PC (1987). Variables affecting near-infrared reflectance
    %       spectroscopic analysis. In Near-Infrared Technology in the
    %       Agricultural and Food Industries, AACC, 143-167.
    %       Bellon-Maurel V, Fernandez-Ahumada E, Palagos B, Roger J-M,
    %       McBratney A (2010). Critical review of chemometric indicators
    %       commonly used for assessing the quality of the prediction of soil
    %       attributes by NIR spectroscopy. TrAC Trends Anal. Chem. 29,
    %       1073-1081.
    %
    %   See also evaluate, rmse, sep, regressionStatistics
    arguments
        yTrue
        yPred
        options.Denominator (1,1) string {mustBeMember(options.Denominator,["rmse","sep"])} = "rmse"
        options.SampleWeights = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    metric = "rpd";
    if options.Denominator=="sep"
        metric = "rpdsep";
    end
    [value,details] = patworks.metrics.evaluate(yTrue,yPred,Metric=metric, ...
        SampleWeights=options.SampleWeights,VectorAsSamples=options.VectorAsSamples);
end

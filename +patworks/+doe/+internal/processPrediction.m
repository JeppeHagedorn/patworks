function [average, deviation] = processPrediction(fits, unit, labels, numNewRuns)
    %processPrediction - Prediction of several responses, averaged over the sets
    %   [AVERAGE, DEVIATION] = processPrediction(FITS, UNIT, LABELS, NUMNEWRUNS)
    %   returns one row per setting and one column per element of the struct
    %   array FITS (see fitProcess), in response units. DEVIATION is the
    %   standard deviation of
    %       the true response                    for NUMNEWRUNS = 0
    %       the average of NUMNEWRUNS new runs   otherwise. They share one new
    %                                            block when the fit has blocks
    %   It is NaN for a response that was the same in all runs.
    %
    %   The variance is the average of the variances of the parameter sets plus
    %   the variance of their means.
    %
    %   See also processMoments, predictResponses, patworks.doe.GaussianProcessModel
    average = zeros(size(unit, 1), numel(fits));
    deviation = NaN(size(average));
    for k = 1:numel(fits)
        fit = fits(k);
        if nargout < 2
            average(:, k) = patworks.doe.internal.processMoments(fit, unit, labels)*fit.Weight;
            continue
        end
        [each, variance] = patworks.doe.internal.processMoments(fit, unit, labels);
        average(:, k) = each*fit.Weight;
        if fit.IsConstant, continue; end
        total = (variance + (each - average(:, k)).^2)*fit.Weight;
        if numNewRuns > 0
            total = total + ...
                fit.Scale^2*(fit.Weight.'*(fit.BlockVariance + fit.Noise/numNewRuns));
        end
        deviation(:, k) = sqrt(total);
    end
end

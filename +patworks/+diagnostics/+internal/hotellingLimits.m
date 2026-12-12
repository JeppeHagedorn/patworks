function [calibration, prediction] = hotellingLimits(n, A, confidence)
    %hotellingLimits - Hotelling T² limits for calibration and new rows
    %   [CAL, PRED] = hotellingLimits(N, A, C) returns the C-quantile limits
    %   of T² = sum_a t_a^2/lambda_a, with lambda_a the score variances of
    %   the N calibration rows on an N-1 divisor and A components:
    %       CAL  = (N-1)^2/N * Beta^-1(C; A/2, (N-A-1)/2), for a row that is
    %              one of the N calibration rows (Tracy, Young & Mason 1992);
    %       PRED = A(N^2-1)/(N(N-A)) * F^-1(C; A, N-A), for a new row
    %              (Tracy, Young & Mason 1992; Jackson 1991).
    %   They are HotellingT2's CalibrationLimit and PredictionLimit with an
    %   N-1 divisor. NaN where the degrees of freedom run out. Both are
    %   exact under multivariate normality for T² of A fixed variables
    %   (Tracy, Young & Mason 1992); for latent scores fitted on the same
    %   rows (PCA or PLS with A < P) they are the standard approximation.
    %   Pass A = the informative components T² sums over.
    %
    %   See also patworks.outliers.HotellingT2
    calibration = NaN;
    if n - A - 1 > 0
        calibration = (n - 1)^2 / n * betaincinv(confidence, A / 2, (n - A - 1) / 2);
    end
    prediction = NaN;
    if n - A > 0
        prediction = patworks.outliers.internal.fQuantile(confidence, A, n - A) * ...
            A * (n^2 - 1) / (n * (n - A));
    end
end

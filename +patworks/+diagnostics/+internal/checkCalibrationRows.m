function checkCalibrationRows(actual, expected, precision, n, message)
    %checkCalibrationRows - Error unless ACTUAL reproduces the fitted EXPECTED
    %   checkCalibrationRows(ACTUAL, EXPECTED, PRECISION, N, MESSAGE) raises
    %   patworks:diagnostics:InfluenceCalibrationOnly with MESSAGE when the
    %   sizes differ or any entry differs by more than a rounding tolerance
    %   (the tolerance of regressionInfluence). It checks that the training
    %   rows are the samples the model was fitted on, in their order.
    %
    %   See also patworks.diagnostics.regressionInfluence
    if ~isequal(size(actual), size(expected))
        error('patworks:diagnostics:InfluenceCalibrationOnly', '%s', message);
    end
    magnitude = max(abs(double(expected)), [], 1);
    magnitude = max(magnitude, realmin);
    tolerance = 128 * precision * max(n, 1) .* magnitude + 16 * eps(magnitude);
    if any(abs(double(actual) - double(expected)) > tolerance, 'all')
        error('patworks:diagnostics:InfluenceCalibrationOnly', '%s', message);
    end
end

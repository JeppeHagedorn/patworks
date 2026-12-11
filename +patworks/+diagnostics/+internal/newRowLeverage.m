function h = newRowLeverage(calibrationScores, scores)
    %newRowLeverage - Leverage of new rows against the calibration Gram matrix
    %   H = newRowLeverage(TCAL, T) returns 1/N + (t-tbar)*inv(Tc'*Tc)*(t-tbar)'
    %   for each row t of T, with Tc the N calibration scores TCAL centred on
    %   their mean tbar: the hat value of a new row in the centred regression
    %   on the scores, as patworks.outliers.StudentizedResiduals uses it. It
    %   is not bounded by 1.
    %
    %   See also patworks.outliers.StudentizedResiduals
    n = size(calibrationScores, 1);
    centre = mean(calibrationScores, 1);
    centred = calibrationScores - centre;
    gram = centred.' * centred;
    deviation = scores - centre;
    if rcond(gram) > 1e-12
        h = 1/n + sum((deviation / gram) .* deviation, 2);
    else
        h = 1/n + sum((deviation * pinv(gram)) .* deviation, 2);
    end
end

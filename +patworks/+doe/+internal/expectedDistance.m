function distance = expectedDistance(average, deviation, target)
    %expectedDistance - Expected distance of a normal variable to a target
    %   DISTANCE = expectedDistance(AVERAGE, DEVIATION, TARGET) returns the mean
    %   of |f - TARGET| for f normal with mean AVERAGE and standard deviation
    %   DEVIATION (0 or more). AVERAGE and DEVIATION are arrays of the same
    %   size, for example the mean and the root of the variance of
    %   processMoments: then DISTANCE*FIT.Weight is the expected distance of the
    %   true response.
    %
    %   A setting whose mean is on target can still be far from it. Among such
    %   settings this measure prefers the one that is known best.
    %
    %   See also processMoments, patworks.doe.findBestSetting
    difference = average - target;
    z = difference./max(deviation, realmin);
    distance = deviation*sqrt(2/pi).*exp(-z.^2/2) + difference.*erf(z/sqrt(2));
end

function values = regressionLine(points,positions)
    %regressionLine - Evaluate an endpoint regression with zero-based positions
    count = numel(points);
    if count < 2
        error('patworks:augmentation:TooFewFeatures', ...
            'Endpoint regression requires at least two spectral variables.');
    end
    coordinates = 0:count-1;
    coordinateMean = mean(coordinates);
    intensityMean = mean(points);
    centered = coordinates-coordinateMean;
    slope = sum(centered.*(points-intensityMean))/sum(centered.^2);
    intercept = intensityMean-slope*coordinateMean;
    values = slope*positions+intercept;
end

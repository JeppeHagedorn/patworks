function values = scoreRegressionPath(metricName, truth, predictions, components, weights)
    %scoreRegressionPath - Vectorized regression metric over 2-D or 3-D path predictions
    %   VALUES = scoreRegressionPath(METRIC, TRUTH, PATH, COMPONENTS, WEIGHTS)
    %   evaluates "rmse", "mse", "mae", or "r2" for every requested component
    %   index in PATH (maxComp-by-nSamples-by-nTargets) against TRUTH
    %   (nSamples-by-nTargets), matching patworks.metrics.evaluate exactly.
    %   Pass COMPONENTS = [] when PREDICTIONS is a 2-D (nSamples-by-nTargets) matrix.

    [sampleCount, targetCount] = size(truth);
    isPath = ~isempty(components);
    if isPath
        compCount = numel(components);
        pred3 = permute(predictions(components,:,:), [2 3 1]);
    else
        compCount = 1;
        pred3 = double(predictions);
    end
    truth = double(truth);
    pred3 = double(pred3);

    if isempty(weights)
        posCount = sampleCount;
        invN = 1 / sampleCount;
        residuals = pred3 - truth;
        switch metricName
            case "rmse"
                perOut = vecnorm(residuals, 2, 1) * sqrt(invN);
            case "mse"
                perOut = sum(residuals.^2, 1) * invN;
            case "mae"
                perOut = sum(abs(residuals), 1) * invN;
                case "r2"
                if posCount > 1
                    num = sum(residuals.^2, 1);
                    ctr = sum(truth, 1) * invN;
                    den = sum((truth - ctr).^2, 1);
                    perOut = 1 - num ./ den;
                    constant = all(truth == truth(1,:), 1);
                    if any(constant)
                        constMask = repmat(constant, [1 1 compCount]);
                        zeroNum = num == 0;
                        perOut(constMask & zeroNum) = 1;
                        perOut(constMask & ~zeroNum) = 0;
                    end
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "sep"
                if posCount >= 2
                    perOut = std(residuals, 0, 1);
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "slope"
                if posCount >= 2
                    muY = sum(truth, 1) * invN;
                    muP = sum(pred3, 1) * invN;
                    dy = truth - muY;
                    perOut = sum(dy .* (pred3 - muP), 1) ./ sum(dy.^2, 1);
                    constant = all(truth == truth(1,:), 1);
                    if any(constant)
                        perOut(repmat(constant, [1 1 compCount])) = NaN;
                    end
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "syx"
                if posCount >= 3
                    muY = sum(truth, 1) * invN;
                    muP = sum(pred3, 1) * invN;
                    dy = truth - muY;
                    dp = pred3 - muP;
                    slopeVals = sum(dy .* dp, 1) ./ sum(dy.^2, 1);
                    constant = all(truth == truth(1,:), 1);
                    if any(constant)
                        slopeVals(repmat(constant, [1 1 compCount])) = NaN;
                    end
                    perOut = vecnorm(dp - slopeVals .* dy, 2, 1) / sqrt(posCount - 2);
                    perOut(~isfinite(slopeVals)) = NaN;
                else
                    perOut = NaN(1, targetCount, compCount);
                end
        end
    else
        w = double(weights(:));
        active = w > 0;
        posCount = nnz(active);
        totalW = sum(w(active));
        normW = w(active) / totalW;
        truthA = truth(active, :);
        predA = pred3(active, :, :);
        residuals = predA - truthA;
        switch metricName
            case "rmse"
                perOut = vecnorm(sqrt(normW) .* residuals, 2, 1);
            case "mse"
                perOut = sum(normW .* (residuals.^2), 1);
            case "mae"
                perOut = sum(normW .* abs(residuals), 1);
            case "r2"
                if posCount > 1
                    num = sum(normW .* (residuals.^2), 1);
                    ctr = sum(normW .* truthA, 1);
                    den = sum(normW .* ((truthA - ctr).^2), 1);
                    perOut = 1 - num ./ den;
                    constant = all(truthA == truthA(1,:), 1);
                    if any(constant)
                        constMask = repmat(constant, [1 1 compCount]);
                        zeroNum = num == 0;
                        perOut(constMask & zeroNum) = 1;
                        perOut(constMask & ~zeroNum) = 0;
                    end
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "sep"
                nEff = 1 / sum(normW.^2);
                if posCount >= 2 && nEff > 1
                    bias = sum(normW .* residuals, 1);
                    perOut = sqrt((nEff / (nEff - 1)) * sum(normW .* ((residuals - bias).^2), 1));
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "slope"
                if posCount >= 2
                    muY = sum(normW .* truthA, 1);
                    muP = sum(normW .* predA, 1);
                    dy = truthA - muY;
                    perOut = sum(normW .* dy .* (predA - muP), 1) ./ sum(normW .* (dy.^2), 1);
                    constant = all(truthA == truthA(1,:), 1);
                    if any(constant)
                        perOut(repmat(constant, [1 1 compCount])) = NaN;
                    end
                else
                    perOut = NaN(1, targetCount, compCount);
                end
            case "syx"
                nEff = 1 / sum(normW.^2);
                if posCount >= 3 && nEff > 2
                    muY = sum(normW .* truthA, 1);
                    muP = sum(normW .* predA, 1);
                    dy = truthA - muY;
                    dp = predA - muP;
                    slopeVals = sum(normW .* dy .* dp, 1) ./ sum(normW .* (dy.^2), 1);
                    constant = all(truthA == truthA(1,:), 1);
                    if any(constant)
                        slopeVals(repmat(constant, [1 1 compCount])) = NaN;
                    end
                    fitResid = dp - slopeVals .* dy;
                    perOut = sqrt((nEff / (nEff - 2)) * sum(normW .* (fitResid.^2), 1));
                    perOut(~isfinite(slopeVals)) = NaN;
                else
                    perOut = NaN(1, targetCount, compCount);
                end
        end
    end
    values = reshape(mean(perOut, 2), compCount, 1);
end

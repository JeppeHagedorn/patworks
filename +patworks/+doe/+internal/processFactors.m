function fit = processFactors(fit, theta, weight)
    %processFactors - Give a fitted process its parameter sets
    %   FIT = processFactors(FIT, THETA, WEIGHT) puts the parameter sets THETA
    %   (one row each) with their weights WEIGHT (column, adds up to one) into
    %   FIT and computes for every set what predictions need: the fields Theta,
    %   Weight, Noise, BlockVariance, InverseRoot, White, Q, Mean and
    %   Coefficients, described in fitProcess. FIT holds the runs and Layout.
    %
    %   A set whose covariance has no Cholesky factor must have the weight 0; it
    %   then predicts the mean of the runs.
    %
    %   See also fitProcess, processMoments
    layout = fit.Layout;
    numRuns = numel(fit.Y);
    numSets = numel(weight);
    y = (fit.Y - fit.Center)/fit.Scale;
    fit.Theta = theta;
    fit.Weight = weight;
    fit.Noise = exp(theta(:, layout.Noise));
    fit.BlockVariance = zeros(numSets, 1);
    if fit.HasBlocks, fit.BlockVariance = exp(theta(:, layout.Block)); end
    fit.InverseRoot = zeros(numRuns, numRuns, numSets);
    fit.White = zeros(numRuns, numSets);
    fit.Q = ones(numSets, 1);
    fit.Mean = zeros(numSets, 1);
    fit.Coefficients = zeros(numRuns, numSets);
    pairs = patworks.doe.internal.processPairs(fit.Unit, fit.Labels, fit.Unit, fit.Labels);
    kernel = reshape(patworks.doe.internal.processKernel(theta, pairs, layout), ...
        numRuns, numRuns, numSets);
    sameBlock = double(fit.Block == fit.Block.');
    for k = 1:numSets
        total = kernel(:, :, k) + fit.BlockVariance(k)*sameBlock + ...
            (fit.Noise(k) + 1e-9)*eye(numRuns);
        [R, failed] = chol(total);
        if failed, continue; end
        inverseRoot = R\eye(numRuns);
        white = inverseRoot.'*[ones(numRuns, 1), y];
        fit.InverseRoot(:, :, k) = inverseRoot;
        fit.White(:, k) = white(:, 1);
        fit.Q(k) = sum(white(:, 1).^2);
        fit.Mean(k) = (white(:, 1).'*white(:, 2))/fit.Q(k);
        fit.Coefficients(:, k) = inverseRoot*(white(:, 2) - fit.Mean(k)*white(:, 1));
    end
end

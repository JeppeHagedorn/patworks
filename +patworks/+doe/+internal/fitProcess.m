function fit = fitProcess(unit, labels, block, y, freeDimension)
    %fitProcess - Fit the process model to one response
    %   FIT = fitProcess(UNIT, LABELS, BLOCK, Y, FREEDIMENSION) fits a Gaussian
    %   process to the results Y (column, finite) of runs at the coordinates
    %   UNIT and LABELS (see processCoordinates). BLOCK holds the number of the
    %   block of every run; with two or more different numbers the blocks get a
    %   random shift.
    %
    %   FIT is a scalar struct. The last dimension of its arrays, or the rows of
    %   Theta and the columns after it, are the S parameter sets:
    %       IsConstant   - true when all results are the same. The model is then
    %                      that value, without uncertainty, with one set
    %       Center, Scale - mean and standard deviation of Y. All variances
    %                      below are in units of Scale^2
    %       Layout       - parameter order, see processPrior
    %       Best, Objective - parameters with the smallest objective, and it
    %       Theta        - S-by-parameters
    %       Weight       - S-by-1, adds up to one
    %       Noise, BlockVariance - S-by-1; BlockVariance is 0 without blocks
    %       HasBlocks    - do the runs with a result lie in several blocks?
    %       Order        - the runs are kept sorted: row i of the fields below
    %                      is run Order(i) of the input
    %       Unit, Labels, Block, Y - the sorted runs
    %       InverseRoot  - runs-by-runs-by-S: inv(R) of the Cholesky factor of
    %                      the covariance A = R'*R of the runs
    %       White        - runs-by-S: R'\1
    %       Q            - S-by-1: sum(White.^2), the precision of the mean
    %       Mean         - S-by-1: estimated constant mean, scaled
    %       Coefficients - runs-by-S: inv(A)*(y - mean), scaled
    %
    %   Method: the smallest value of processObjective from three fixed starts,
    %   then 16 weighted parameter sets around it (processSets). The runs are
    %   sorted first, so the result does not depend on their order.
    %
    %   See also processFactors, processMoments, patworks.doe.GaussianProcessModel
    block = reshape(block, [], 1);
    [~, order] = sortrows([unit, labels, y, block]);
    unit = unit(order, :);
    labels = labels(order, :);
    block = block(order);
    y = y(order);
    isConstant = max(y) - min(y) <= 1e-12*max(abs(y));
    fit = struct('IsConstant', isConstant, 'Center', mean(y), 'Scale', std(y), ...
        'Layout', [], 'Best', [], 'Objective', NaN, 'Theta', [], 'Weight', 1, ...
        'Noise', 0, 'BlockVariance', 0, 'HasBlocks', any(block ~= block(1)), 'Order', order, ...
        'Unit', unit, 'Labels', labels, 'Block', block, 'Y', y, ...
        'InverseRoot', [], 'White', [], 'Q', [], 'Mean', 0, 'Coefficients', []);
    if isConstant
        fit.Center = y(1);
        fit.Scale = 0;
        return
    end

    numRuns = numel(y);
    layout = patworks.doe.internal.processPrior(size(unit, 2), size(labels, 2), ...
        fit.HasBlocks, freeDimension);
    data = struct('Y', (y - fit.Center)/fit.Scale, ...
        'Pairs', patworks.doe.internal.processPairs(unit, labels, unit, labels), ...
        'SameBlock', double(block == block.'), 'Layout', layout);
    normals = patworks.doe.internal.fixedNormals(16, numel(layout.Center));
    settings = struct('MaxIterations', 200, 'Tolerance', 1e-6, 'Memory', 10);
    fit.Objective = Inf;
    for start = 1:3
        theta = zeros(numel(layout.Center), 1);
        theta(layout.Correlation) = 0.5;
        theta(layout.Length) = layout.Center(layout.Length);
        switch start
            case 1
                theta(layout.Noise) = log(0.05);
            case 2
                theta(layout.Length) = theta(layout.Length) + 1;
                theta(layout.Noise) = log(0.4);
            otherwise
                theta(layout.Length) = theta(layout.Length) + ...
                    0.8*reshape(normals(1, layout.Length), [], 1);
                theta(layout.Noise) = log(0.01);
        end
        theta(layout.Block) = log(0.05);
        if start == 3, theta(layout.Block) = log(0.2); end
        [theta, value] = patworks.regression.internal.lbfgsMinimize( ...
            @(t) patworks.doe.internal.processObjective(t, data), theta, ...
            layout.Low, layout.High, settings);
        if value < fit.Objective - 1e-9          % equal minima: the earlier start
            fit.Best = theta;
            fit.Objective = value;
        end
    end

    [theta, weight] = patworks.doe.internal.processSets(fit.Best, data, normals);
    fit.Layout = layout;
    fit = patworks.doe.internal.processFactors(fit, theta, weight);
end

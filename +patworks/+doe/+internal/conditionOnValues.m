function drawn = conditionOnValues(fit, unit, labels, values, sets, extra)
    %conditionOnValues - Prepare predictions from known true values at the runs
    %   DRAWN = conditionOnValues(FIT, UNIT, LABELS, VALUES, SETS, EXTRA) takes
    %   the rows of VALUES, one after the other, as the true response at the
    %   settings with the coordinates UNIT and LABELS (see processCoordinates),
    %   in response units. Every setting with a result in FIT (see fitProcess)
    %   must be among them, and none may be listed twice. SETS holds the
    %   parameter set of every row and EXTRA per parameter set the small variance
    %   that is mixed into the values, as in processDraws. givenDraws then gives
    %   the response elsewhere.
    %
    %   DRAWN is a scalar struct (T rows of VALUES, n settings, U parameter sets
    %   in use):
    %       Values     - as given
    %       Weight     - T-by-1, all equal
    %       Column     - T-by-1: number of the parameter set among the U sets
    %       IsConstant, Center, Scale, Layout - from FIT
    %       Unit, Labels - as given
    %       Theta, Prior - parameters of the U sets, and their output variance
    %       InverseRoot, White, Q, Mean, Coefficients - as in fitProcess, but
    %                    with VALUES in the place of the results and without
    %                    scatter; Mean has one element and Coefficients one
    %                    column per row of VALUES. Scaled
    %   For a constant response the last seven fields are [].
    %
    %   Method: once the true values at all runs are known, the results say
    %   nothing more about the response elsewhere, and neither do the shifts of
    %   the blocks. So the response follows from VALUES alone, by the same
    %   equations as from results. This needs one covariance matrix per parameter
    %   set, shared by all its rows, and none with the results.
    %
    %   Reference:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press, eqs. 2.25, 2.26 and 2.42.
    %
    %   See also conditionOnDraws, givenDraws, processDraws
    numDraws = size(values, 1);
    [used, ~, column] = unique(sets);
    drawn = struct('Values', values, 'Weight', repmat(1/numDraws, numDraws, 1), ...
        'Column', column, 'IsConstant', fit.IsConstant, 'Center', fit.Center, ...
        'Scale', fit.Scale, 'Unit', unit, 'Labels', labels, 'Layout', fit.Layout, ...
        'Theta', [], 'Prior', [], 'InverseRoot', [], 'White', [], 'Q', [], ...
        'Mean', [], 'Coefficients', []);
    if fit.IsConstant, return; end

    number = size(unit, 1);
    numUsed = numel(used);
    drawn.Theta = fit.Theta(used, :);
    drawn.Prior = exp(drawn.Theta(:, fit.Layout.Output)).';
    drawn.InverseRoot = zeros(number, number, numUsed);
    drawn.White = zeros(number, 1, numUsed);
    drawn.Q = zeros(1, numUsed);
    drawn.Mean = zeros(1, numDraws);
    drawn.Coefficients = zeros(number, numDraws);
    pairs = patworks.doe.internal.processPairs(unit, labels, unit, labels);
    kernel = reshape(patworks.doe.internal.processKernel(drawn.Theta, pairs, fit.Layout), ...
        number, number, numUsed);
    scaled = (values.' - fit.Center)/fit.Scale;
    for j = 1:numUsed
        small = extra(used(j))/fit.Scale^2;
        [R, failed] = chol(kernel(:, :, j) + small*eye(number));
        while failed                             % rounding with many close settings
            small = 10*small;
            [R, failed] = chol(kernel(:, :, j) + small*eye(number));
        end
        inverseRoot = R\eye(number);
        white = sum(inverseRoot, 1).';           % R'\1
        rows = column == j;
        whiteValues = inverseRoot.'*scaled(:, rows);
        precision = sum(white.^2);
        average = (white.'*whiteValues)/precision;
        drawn.InverseRoot(:, :, j) = inverseRoot;
        drawn.White(:, 1, j) = white;
        drawn.Q(j) = precision;
        drawn.Mean(rows) = average;
        drawn.Coefficients(:, rows) = inverseRoot*(whiteValues - white*average);
    end
end

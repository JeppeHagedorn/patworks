function cases = speedupCases()
    %speedupCases - Fixed inputs of the reference values of version 1.2.0
    %   CASES = testSupport.speedupCases() returns the inputs of the four
    %   blocks of tests/fixtures/speedup_reference.json: RobustPLS, VSN,
    %   StepwiseCLS and DesignSpace. They are closed-form expressions
    %   (sinusoids, Gaussian bands, a factorial design) without random
    %   numbers, so the generator (tools/makeSpeedupFixture.m), which runs on
    %   the 1.2.0 checkout, and the tests, which run on the current one,
    %   build the same numbers.
    %
    %   CASES.BaselineCommit is the commit of version 1.2.0, the only code
    %   the stored values may come from. CASES.Blocks lists the block names.
    %   Each block has an InputCheck, three numbers that change when its
    %   inputs or settings change; the fixture stores them, so an edit here
    %   is reported as such and not as a numerical difference.
    %
    %   See also testSupport.speedupResults, testSupport.speedupReference
    cases = struct( ...
        'BaselineCommit', "004e1f45ea3ed8004a0a8410982dfc1739e4fd75", ...
        'Blocks', ["RobustPLS" "VSN" "StepwiseCLS" "DesignSpace"]);
    cases.RobustPLS = robustCase();
    cases.VSN = vsnCase();
    cases.StepwiseCLS = stepwiseCase();
    cases.DesignSpace = designSpaceCase();
end

function input = robustCase()
    % 40 spectra of five strong factors; rows 7, 19 and 33 are outliers in
    % X (a band outside the model) and in Y.
    n = 40;
    p = 60;
    rows = (1:n).';
    amounts = [5 4 3 2.5 2] .* sin(rows .* [0.83 1.37 2.11 2.71 1.73] + [0.3 1.1 2 0.7 1.6]);
    X = 1 + 0.01 * (1:p) + amounts * bands(1:p, [8; 20; 32; 44; 54], 5) + ...
        0.02 * ripple(n, p, [1.37 0.71 2.13]);
    Y = 2 + amounts * [0.4; -0.3; 0.5; 0.2; 0.1] + 0.05 * sin(5.3 * rows.^2);
    outliers = [7 19 33];
    X(outliers, :) = X(outliers, :) + [6; -7; 8] * bands(1:p, 26, 4);
    Y(outliers) = Y(outliers) + [3; -2; 4];
    input = struct('X', X, 'Y', Y, 'NumComponents', 3, 'RobustComponents', 5, 'Seed', 7);
    input.InputCheck = inputCheck(X, Y, 3, 5, 7);
end

function input = vsnCase()
    % 12 spectra with a multiplicative factor, an offset and a slope on a
    % common shape, and one band (centre 0.45) that varies on its own.
    n = 12;
    p = 50;
    rows = (1:n).';
    position = linspace(0, 1, p);
    common = 0.4 + bands(position, 0.25, 0.1) + 0.8 * bands(position, 0.7, 0.15);
    X = (1 + 0.3 * sin(1.3 * rows)) .* common + ...
        (0.5 + 0.4 * cos(2.1 * rows)) .* bands(position, 0.45, 0.06) + ...
        0.1 * sin(0.7 * rows) + 0.08 * cos(1.9 * rows) .* position + ...
        0.004 * ripple(n, p, [0.9 1.7 0.37]);
    input = struct('X', X, 'NumCouples', 30, 'NumIterations', 40, 'Seed', 11);
    input.InputCheck = inputCheck(X, 30, 40, 11);
end

function input = stepwiseCase()
    % 12 mixtures of six overlapping bands. Some components are absent; in
    % SignedX some amounts are negative as well.
    n = 12;
    p = 120;
    k = 6;
    rows = (1:n).';
    component = 1:k;
    library = 0.05 + bands(linspace(0, 1, p), [0.12; 0.27; 0.42; 0.58; 0.73; 0.88], 0.07);
    amounts = 0.5 + 0.45 * sin(1.1 * rows + 0.9 * rows .* component + 0.4 * component.^2);
    amounts(mod(rows + 2 * component, 5) == 0) = 0;
    noise = 0.01 * ripple(n, p, [2.3 0.67 1.19]);
    X = amounts * library + noise;
    negative = mod(3 * rows + component, 11) == 0;
    amounts(negative) = -amounts(negative);
    signedX = amounts * library + noise;
    mask = logical([1; 1; 0; 1; 0; 1]);
    input = struct('Library', library, 'X', X, 'SignedX', signedX, 'NonnegativeComponents', mask);
    input.InputCheck = inputCheck(library, X, signedX, mask);
end

function input = designSpaceCase()
    % A 3-by-3 factorial with three more centre runs and two responses with
    % correlated residuals (quadratic model, 6 residual degrees of freedom).
    [second, first] = ndgrid(-1:1, -1:1);
    coded = [first(:), second(:); zeros(3, 2)];
    a = coded(:, 1);
    b = coded(:, 2);
    run = (1:size(coded, 1)).';
    Y = [80 + 4 * a + 3 * b - 1.5 * a .* b - 5 * a.^2 - 2 * b.^2 + 1.2 * sin(2.3 * run), ...
        3 - 0.8 * a + 0.5 * b + 0.6 * b.^2 + 0.25 * sin(2.3 * run + 0.8)];
    bounds = [20 80; 4 8];
    settings = [50 + 30 * a, 6 + 2 * b];
    specs = [78 Inf; -Inf 3.2];
    input = struct('Names', ["Temperature" "pH"], 'Bounds', bounds, 'Settings', settings, ...
        'Y', Y, 'Specs', specs, 'GridSize', 41, 'NumSimulations', 5000, 'Seed', 23);
    input.InputCheck = inputCheck(bounds, settings, Y, specs(isfinite(specs)), 41, 5000, 23);
end

function values = bands(position, centres, width)
    % One Gaussian band per row (CENTRES is a column).
    values = exp(-((position - centres) / width).^2);
end

function values = ripple(n, p, phase)
    % A deterministic stand-in for noise: sinusoids with a quadratic phase,
    % between -1 and 1 and of full rank.
    row = (1:n).';
    column = 1:p;
    values = sin(phase(1) * row.^2 + phase(2) * row .* column + phase(3) * column.^2);
end

function check = inputCheck(varargin)
    % Count, sum and position-weighted sum of all numbers, shifted to be
    % nonnegative so that nothing cancels.
    columns = cellfun(@(value) double(value(:)), varargin, UniformOutput=false);
    values = vertcat(columns{:});
    shifted = values + max(abs(values));
    position = (1:numel(values)).' / numel(values);
    check = [numel(values), sum(shifted), sum(position .* shifted)];
end

function structure = errorStructure(numRuns, options)
    %errorStructure - Covariance of the runs of a split-plot or blocked experiment
    %   S = errorStructure(N, WholePlots=W, Blocks=B, BlockEffects=E) describes
    %   the errors of N runs in units of the run-to-run variance. Runs of one
    %   whole plot, and of one random block, share an error, so that
    %       V = I + ew*Zw*Zw' + eb*Zb*Zb'
    %   with the indicator matrices Zw of the whole plots and Zb of the blocks.
    %   Fixed blocks add block contrasts to the model instead.
    %
    %   Options:
    %       WholePlots, Blocks     - one number per run, as from runLabels
    %                                (default none)
    %       BlockEffects           - "none" (default; blocks are ignored),
    %                                "fixed" or "random"
    %       WholePlotVarianceRatio - ew, whole-plot variance over run-to-run
    %                                variance (default 1)
    %       BlockVarianceRatio     - eb, the same for random blocks (default 1)
    %
    %   Result:
    %       Precision      - N-by-N matrix P; X'*P*X is the information matrix
    %                        of the terms X. P is inv(V), and for fixed blocks
    %                        what is left of it after the block contrasts
    %       Factor         - F with F'*F = P. Take the QR factor of F*X, never
    %                        the Cholesky factor of X'*P*X
    %       BlockColumns   - contrasts of the fixed blocks, N-by-(b-1): column k
    %                        is 1 in block k and -1 in the last block. The
    %                        intercept is then the average over the blocks.
    %                        No columns unless the blocks are fixed
    %       PlotIndicator  - Zw, [] without whole plots
    %       BlockIndicator - Zb, [] unless the blocks are random
    %
    %   References:
    %       Goos, P. and Vandebroek, M. (2003). D-optimal split-plot designs
    %         with given numbers and sizes of whole plots. Technometrics 45,
    %         235-245.
    %
    %   See also runLabels, errorDegreesOfFreedom, fitVarianceComponents
    arguments
        numRuns (1,1) double {mustBeInteger, mustBePositive}
        options.WholePlots double = []
        options.Blocks double = []
        options.BlockEffects (1,1) string {mustBeMember(options.BlockEffects, ...
            ["none", "fixed", "random"])} = "none"
        options.WholePlotVarianceRatio (1,1) double {mustBeFinite, mustBeNonnegative} = 1
        options.BlockVarianceRatio (1,1) double {mustBeFinite, mustBeNonnegative} = 1
    end
    structure = struct('Precision', [], 'Factor', [], ...
        'BlockColumns', zeros(numRuns, 0), 'PlotIndicator', [], 'BlockIndicator', []);
    V = eye(numRuns);
    if ~isempty(options.WholePlots)
        structure.PlotIndicator = indicator(options.WholePlots);
        V = V + options.WholePlotVarianceRatio* ...
            (structure.PlotIndicator*structure.PlotIndicator.');
    end
    if ~isempty(options.Blocks) && options.BlockEffects == "random"
        structure.BlockIndicator = indicator(options.Blocks);
        V = V + options.BlockVarianceRatio* ...
            (structure.BlockIndicator*structure.BlockIndicator.');
    elseif ~isempty(options.Blocks) && options.BlockEffects == "fixed"
        blocks = indicator(options.Blocks);
        structure.BlockColumns = blocks(:, 1:end-1) - blocks(:, end);
    end
    F = chol(V, 'lower') \ eye(numRuns);
    if ~isempty(structure.BlockColumns)
        [Q, ~] = qr(F*structure.BlockColumns, 0);
        F = F - Q*(Q.'*F);
    end
    structure.Factor = F;
    structure.Precision = F.'*F;
end

function Z = indicator(labels)
    % One column per label, in order of first appearance.
    [~, ~, number] = unique(reshape(labels, [], 1), 'stable');
    Z = double(number == (1:max(number)));
end

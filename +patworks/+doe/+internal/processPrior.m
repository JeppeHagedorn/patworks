function layout = processPrior(numLengths, numCategories, hasBlocks, freeDimension)
    %processPrior - Order, prior and bounds of the parameters of the process model
    %   LAYOUT = processPrior(NUMLENGTHS, NUMCATEGORIES, HASBLOCKS,
    %   FREEDIMENSION) describes the parameter vector THETA of the model of one
    %   response. All variances are on the scale of the response divided by its
    %   standard deviation. LAYOUT is a scalar struct with the positions in
    %   THETA (columns):
    %       Length      - log of the length per numeric factor, as a share of
    %                     the range of the factor
    %       Noise       - log of the variance of a single run
    %       Output      - log of the variance of the true response
    %       Correlation - log(rho/(1 - rho)), one per category; rho is the
    %                     correlation between two different labels
    %       Block       - log of the variance of the shift between blocks; empty
    %                     without blocks
    %   and with one element per parameter (columns):
    %       Center, Deviation - mean and standard deviation of the normal prior
    %                     of THETA; NaN for a correlation, which has a Beta(2.5,
    %                     1.5) prior on rho
    %       Low, High   - bounds of the search
    %
    %   The prior lets lengths grow with the number of factors, because typical
    %   distances grow with its square root (Hvarfner et al., 2024).
    %
    %   References:
    %       Hvarfner, C., Hellsten, E.O. and Nardi, L. (2024). Vanilla Bayesian
    %         optimization performs great in high dimensions. Proc. 41st Int.
    %         Conf. Machine Learning, PMLR 235, 20793-20817.
    %
    %   See also processObjective, fitProcess
    layout = struct('Length', (1:numLengths).', 'Noise', numLengths + 1, ...
        'Output', numLengths + 2, 'Correlation', numLengths + 2 + (1:numCategories).', ...
        'Block', zeros(0, 1), 'Center', [], 'Deviation', [], 'Low', [], 'High', []);
    lengths = ones(numLengths, 1);
    correlations = ones(numCategories, 1);
    layout.Center = [(log(0.7) + log(freeDimension)/2)*lengths; log(0.05); 0; NaN*correlations];
    layout.Deviation = [0.8*lengths; 1.5; 0.7; NaN*correlations];
    layout.Low = [log(0.025)*lengths; log(1e-6); log(1e-3); -6*correlations];
    layout.High = [log(50)*lengths; log(4); log(50); 6*correlations];
    if hasBlocks
        layout.Block = numLengths + numCategories + 3;
        layout.Center(end+1, 1) = log(0.05);
        layout.Deviation(end+1, 1) = 1.5;
        layout.Low(end+1, 1) = log(1e-6);
        layout.High(end+1, 1) = log(4);
    end
end

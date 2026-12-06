function [tf, cost] = foldGramWorthwhile(trainCounts, p, widths, maxComponents, gramRows, matrices)
    %foldGramWorthwhile - Cost model: fold Gram matrices (engine B) against per-fold PLS1 fits
    %   TF = foldGramWorthwhile(TRAINCOUNTS, P, WIDTHS, MAXCOMPONENTS, GRAMROWS, MATRICES)
    %   is true when cross-validating the candidates of a search from fold
    %   Gram matrices (patworks.regression.internal.FoldGram) is modelled to
    %   be clearly cheaper than fitting every (candidate, fold) on its rows.
    %   TRAINCOUNTS holds the training rows of every fold, P the number of
    %   columns of the Gram matrices, WIDTHS the number of variables of
    %   every candidate, MAXCOMPONENTS the deepest model, GRAMROWS the rows
    %   accumulated into P-by-P matrices during set-up (n plus the held-out
    %   rows for downdated folds; the training rows of every fold
    %   otherwise) and MATRICES the number of P-by-P matrices kept.
    %
    %   Model, in flops and flop equivalents (F folds, n_t training rows,
    %   candidate c with k_c variables and A_c = min(MAXCOMPONENTS, k_c,
    %   n_t - 1) components):
    %       rows route = sum_c F * (H + 8 * A_c * n_t * k_c)
    %       Gram route = (GRAMROWS + 8 * MATRICES) * P^2 + sum_c F * A_c * k_c^2
    %   H = fastPLS1Tuning("FoldFitOverhead") is the fixed cost of one fold
    %   fit; 8 flops per row, variable and component cover the IKPLS
    %   products and the copies of the fold's rows; 8 passes over every
    %   P-by-P matrix cover the downdating temporaries. TF is true when
    %       rows route > fastPLS1Tuning("FoldGramAdvantage") * Gram route
    %   (default 2: a clear win), always for an advantage of 0 and never for
    %   Inf.
    %
    %   With H and the two factors 8 as shipped, the model reproduces six
    %   timings of intervalPLSSearch and CARSSelector on the bundled
    %   studies (December 2026; speed of the Gram route over the per-fold
    %   fits: 0.4 to 1.3 modelled, 0.55 to 2.0 measured), and with the
    %   default advantage of 2 no bundled study takes the Gram route. How
    %   the constants were set is stated in fastPLS1Tuning; the timings and
    %   the fit are in docs/design/FAST_PLS1_RESAMPLING.md, section 10
    %   ("First MATLAB timings", "Engine B gate");
    %   tests/FastPLS1TimingProbeTest.m prints the modelled and the
    %   measured ratio side by side.
    %
    %   [TF, COST] = ... also returns COST.Rows and COST.Gram (the two sums)
    %   and COST.BatchRows: true when the mean fold fit costs at least its
    %   fixed overhead (2 * A * n_t * k >= H), the size from which batching
    %   the folds of one candidate with engine A (resamplePLS1) is taken to
    %   pay. That rule rests on one timing (glucose study, windows of 68
    %   variables: 1.85 times faster); narrower windows are untimed on
    %   that route and stay on the per-fold fits.

    advantage = patworks.regression.internal.fastPLS1Tuning("FoldGramAdvantage");
    overhead = patworks.regression.internal.fastPLS1Tuning("FoldFitOverhead");
    rowFactor = 8;
    memoryFactor = 8;
    F = numel(trainCounts);
    rowsPerFold = mean(double(trainCounts(:)));
    k = double(widths(:));
    A = min(min(double(maxComponents), k), max(min(double(trainCounts(:))) - 1, 1));
    cost = struct( ...
        'Rows', F * sum(overhead + rowFactor * A .* rowsPerFold .* k), ...
        'Gram', (double(gramRows) + memoryFactor * double(matrices)) * double(p)^2 + ...
        F * sum(A .* k.^2), ...
        'BatchRows', ~isempty(k) && mean(2 * A .* rowsPerFold .* k) >= overhead);
    tf = advantage == 0 || cost.Rows > advantage * cost.Gram;
end

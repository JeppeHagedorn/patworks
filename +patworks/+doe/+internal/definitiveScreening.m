function [values, order] = definitiveScreening(numFactors, fakeFactors, isCategorical)
    %definitiveScreening - Coded runs of a definitive screening design
    %   [VALUES, ORDER] = definitiveScreening(K, FAKE, ISCATEGORICAL) returns
    %   the runs for K factors as a matrix of -1, 0 and +1 with one column per
    %   factor. ORDER is the smallest order m >= K+FAKE of the conference
    %   matrix C (see conferenceMatrix); its first K columns are used, so
    %   ORDER-K columns stay spare and give degrees of freedom for error. Rows
    %   2i-1 and 2i are row i of C and its mirror image. ISCATEGORICAL is a
    %   logical vector that marks the two-level factors.
    %
    %   Continuous factors only: one center run ends the design, 2m+1 runs.
    %   The factor columns are orthogonal to each other and to all squares and
    %   two-factor products.
    %
    %   With categorical factors: such a factor has no 0. Row i = j of factor
    %   j becomes +1 or -1, its mirror image the opposite, and the center run
    %   becomes two runs that are mirror images of each other, with the
    %   continuous factors at 0: 2m+2 runs. The mirror images keep every
    %   factor column orthogonal to all squares and products, but the factor
    %   columns are no longer exactly orthogonal to each other. The two signs
    %   of each factor are chosen in factor order to minimize the sum of its
    %   squared inner products with the categorical factors before it, in
    %   integer arithmetic; the first of equally good choices is used. This
    %   sign rule belongs to PATworks, not to the paper.
    %
    %   The caller checks the factor types, that at least one factor is
    %   continuous, that K >= 3 and that K+FAKE <= 50.
    %
    %   References:
    %       Jones, B. and Nachtsheim, C.J. (2011). A class of three-level
    %         designs for definitive screening in the presence of second-order
    %         effects. Journal of Quality Technology 43, 1-15.
    %       Xiao, L., Lin, D.K.J. and Bai, F. (2012). Constructing definitive
    %         screening designs using conference matrices. Journal of Quality
    %         Technology 44, 2-8.
    %       Jones, B. and Nachtsheim, C.J. (2013). Definitive screening designs
    %         with added two-level categorical factors. Journal of Quality
    %         Technology 45, 121-129.
    %       Jones, B. and Nachtsheim, C.J. (2017). Effective design-based model
    %         selection for definitive screening designs. Technometrics 59,
    %         319-329 (fake factors).
    %
    %   See also conferenceMatrix, patworks.doe.design
    orders = [6 8 10 12 14 16 18 20 24 26 28 30 32 38 40 42 44 48 50];
    order = orders(find(orders >= numFactors + fakeFactors, 1));
    core = patworks.doe.internal.conferenceMatrix(order);
    core = core(:, 1:numFactors);
    last = zeros(1, numFactors);
    categorical = reshape(find(isCategorical), 1, []);
    signs = [1 1; 1 -1; -1 1; -1 -1];        % in row j of C, in the last pair of runs
    for k = 1:numel(categorical)
        j = categorical(k); earlier = categorical(1:k-1);
        column = core(:, j); loss = zeros(4, 1);
        for choice = 1:4
            column(j) = signs(choice, 1);
            products = 2*(column.'*core(:, earlier)) + 2*signs(choice, 2)*last(earlier);
            loss(choice) = sum(products.^2, 2);
        end
        [~, best] = min(loss);
        core(j, j) = signs(best, 1); last(j) = signs(best, 2);
    end
    values = zeros(2*order, numFactors);
    values(1:2:end, :) = core;
    values(2:2:end, :) = 0 - core;           % not -core, which would store zeros as -0
    if isempty(categorical)
        values = [values; last];
    else
        values = [values; last; 0 - last];
    end
end

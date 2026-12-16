function target = pairMoments(design,Y)
    %pairMoments - Right-hand sides of the pair-contrast moment equations for many columns
    %   T = pairMoments(DESIGN,Y) evaluates, for every column of the n-by-q
    %   matrix Y (wavelengths, predictions, bootstrap draws), the weighted
    %   targets of the contrastDesign DESIGN: T is (patterns)-by-q, and
    %   T(:,c) equals sqrt(pairs) times the mean half squared difference of
    %   Y(:,c) over the pairs of each exact sharing pattern. With
    %   DESIGN.WeightedA it forms the pair-weighted least-squares problem
    %   that fitComponents solves.
    %
    %   For one grouping, sum_g n_g * SS_g, with SS_g the sum of squares of
    %   group g about its mean, equals the sum over within-group pairs of
    %   (y_i - y_j)^2. Each subset mask of DESIGN is one grouping; its group
    %   sums come from one sparse n-by-q product, so every column is handled
    %   in a single pass per mask and no scan-by-scan matrix is formed.
    %   precisionStudy computes the same quantity for one column with
    %   accumarray; the two agree to rounding.
    %
    %   See also contrastDesign, fitComponents, precisionStudy
    [n,q] = size(Y);
    distance = zeros(numel(design.Groups),q);
    for k = 1:numel(design.Groups)
        g = design.Groups{k};
        if isempty(g), continue; end
        counts = design.Sizes{k};
        indicator = sparse(g,(1:n)',1,numel(counts),n);
        center = full(indicator*Y)./counts;
        residual = Y-center(g,:);
        distance(k,:) = sum(counts(g).*residual.^2,1);
    end
    target = design.Transform*distance;
end

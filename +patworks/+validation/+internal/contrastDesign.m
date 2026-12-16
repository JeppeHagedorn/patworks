function design = contrastDesign(id,level)
    %contrastDesign - Moment equations of the pair contrasts of one layout
    %   DESIGN = contrastDesign(ID,LEVEL) takes an n-by-f matrix of factor
    %   group numbers ID (one column per precision factor) and an n-by-1
    %   vector LEVEL of common-material group numbers, and returns the
    %   pair-contrast design shared by precisionStudy (scalar results) and
    %   assessSpectralPrecision (every wavelength): A (one row per sharing
    %   pattern that has pairs, columns [scan, factors], 1 where the factor
    %   differs), WeightedA (A times sqrt(pairs)), Groups and Sizes (row
    %   groups per subset mask) and Transform (maps the summed squared
    %   differences of each mask to sqrt(pairs) times the mean half squared
    %   difference of each exact pattern; see pairMoments).
    %
    %   Mask k (bit j set = factor j shared) defines groups of rows with
    %   the same level and the same IDs on the factors of k; pairs(k)
    %   counts the within-group pairs, that is the pairs that agree on AT
    %   LEAST the factors of k (they may agree on others too). Grouping by
    %   subsets counts all pairs in O(2^f * n) storage/time apart from
    %   grouping sorts. No scan-by-scan distance matrix is built.
    [n,f] = size(id);
    masks = (0:2^f-1)';
    same = false(numel(masks),f);
    for j = 1:f, same(:,j) = bitget(masks,j)>0; end
    groups = cell(numel(masks),1);
    sizes = cell(numel(masks),1);
    pairs = zeros(numel(masks),1);
    for k = 1:numel(masks)
        if n==0, continue; end
        [~,~,g] = unique([level,id(:,same(k,:))],'rows');
        counts = accumarray(g,1);
        pairs(k) = sum(counts.*(counts-1)/2);
        groups{k} = g;
        sizes{k} = counts;
    end
    % Subset (Moebius) inversion turns "agree on at least the factors of
    % k" into "agree on exactly the factors of k": for each factor j, the
    % rows of masks without j subtract the rows of the same masks with j,
    % so exact(S) = sum over T containing S of (-1)^|T\S| * pairs(T).
    % It is linear, so the same matrix turns the summed squared
    % differences of fitVariances into exact-pattern sums.
    inversion = eye(numel(masks));
    for j = 1:f
        rows = find(~same(:,j));
        inversion(rows,:) = inversion(rows,:)-inversion(rows+2^(j-1),:);
    end
    exact = inversion*pairs;
    used = exact>0;
    % Row of A for a pattern: the expected half squared difference of its
    % pairs, 1*s2_scan + 1*s2_f for every factor f NOT shared.
    A = [ones(nnz(used),1),double(~same(used,:))];
    % Weighting by sqrt(pairs) makes the least squares count each pair.
    weight = sqrt(exact(used));
    design = struct('A',A,'WeightedA',A.*weight,'Groups',{groups}, ...
        'Sizes',{sizes},'Transform',inversion(used,:)./(2*weight));
end

function [codes, cuts] = binPredictors(X, numBins)
    %binPredictors - Map each variable to at most NUMBINS ordered bins
    %   [CODES,CUTS] = binPredictors(X,B) returns the n-by-p bin number of
    %   every entry of X (1 = lowest) and the candidate split points CUTS,
    %   a (B-1)-by-p matrix padded with Inf. A variable with u distinct
    %   values gets the u-1 midpoints between consecutive distinct values
    %   when u <= B (every split CART could make, so trees are exact), else
    %   B-1 midpoints at the ranks b*u/B of its distinct values, so every
    %   bin holds about u/B of them (quantile binning as in histogram
    %   gradient boosting). An entry falls
    %   in bin b when CUTS(b-1,j) < x <= CUTS(b,j), so "code <= b" is the
    %   same as "x <= CUTS(b,j)" and fitted thresholds apply to raw X.
    %   B = Inf uses all distinct values. CODES is uint16 when it fits.
    %
    %   See also patworks.internal.trees.growTree
    [n, p] = size(X);
    distinct = zeros(1, p);
    values = cell(1, p);
    for j = 1:p
        values{j} = unique(X(:, j));
        distinct(j) = numel(values{j});
    end
    if isinf(numBins)
        numBins = max(max(distinct), 2);
    end
    numBins = max(2, min(numBins, max(max(distinct), 2)));
    cuts = inf(numBins - 1, p);
    if numBins <= intmax('uint16')
        codes = zeros(n, p, 'uint16');
    else
        codes = zeros(n, p);
    end
    for j = 1:p
        u = values{j};
        count = numel(u);
        if count < 2
            codes(:, j) = 1;
            continue
        end
        if count <= numBins
            positions = (1:count - 1).';
        else
            % Quantile cuts: bin b ends near rank b*count/numBins. (Spreading
            % the cuts over ranks 1..count-1 leaves one value in the first
            % and last bin, and puts the only cut of two bins at the top.)
            positions = unique(round((1:numBins - 1) * count / numBins)).';
        end
        edges = (u(positions) + u(positions + 1)) / 2;
        % A midpoint can round onto the upper value for adjacent doubles;
        % the lower value then separates the two equally well.
        rounded = edges >= u(positions + 1);
        edges(rounded) = u(positions(rounded));
        cuts(1:numel(edges), j) = edges;
        codes(:, j) = discretize(X(:, j), [-Inf; edges; Inf], 'IncludedEdge', 'right');
    end
end

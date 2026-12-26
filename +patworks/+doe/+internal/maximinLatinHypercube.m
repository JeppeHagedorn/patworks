function [values, info] = maximinLatinHypercube(numRuns, numFactors, stream, numStarts, starts)
    %maximinLatinHypercube - Latin hypercube with a large smallest distance
    %   VALUES = maximinLatinHypercube(N,K,STREAM,NUMSTARTS) returns N runs of
    %   K factors on the coded scale [-1,1]. Every factor takes the N interval
    %   midpoints (2*r-1)/N-1, r = 1..N, once each, and the ranks r are paired
    %   so that the two closest runs are far apart. The search improves up to
    %   NUMSTARTS random hypercubes (default 10, at most floor(400/N) but
    %   always one) and keeps the best. N is at most 300.
    %
    %   VALUES = maximinLatinHypercube(N,K,STREAM,NUMSTARTS,STARTS) improves the
    %   N-by-K rank matrices in the cell STARTS instead; STREAM and NUMSTARTS
    %   are then not used.
    %
    %   [VALUES,INFO] = maximinLatinHypercube(...) also returns the scalar
    %   structure INFO with fields Ranks (N-by-K, the ranks behind VALUES),
    %   MinDistance (smallest Euclidean distance between two runs on the coded
    %   scale, NaN for one run), MinDistance2 (its square in rank units, an
    %   integer), Swaps (row: exchanges made from each start) and BestStart
    %   (index of the start that gave the result).
    %
    %   Algorithm: steepest swap descent on the criterion of Morris and
    %   Mitchell (1995) with p = 16, phi = sum of (dmin/d)^16 over the pairs of
    %   runs, where dmin is the current smallest distance. The runs are visited
    %   from the largest to the smallest share of phi; the first one that can
    %   lower phi by exchanging its rank with another run in one factor makes
    %   its best exchange, and the visit starts again. A start ends when no
    %   exchange lowers phi, or after 10*N exchanges. The result has the
    %   largest smallest distance; among equals the fewest pairs at that
    %   distance, then the earliest start. It is not a certified optimum.
    %   With one run or one factor every hypercube is equally good and the
    %   start is returned: one run lies at the center.
    %
    %   Reproducibility: the starts use only RAND on STREAM, and squared
    %   distances of ranks are exact integers. Gains within 1e-9 of phi count
    %   as tied and go to the lowest run and factor, so rounding does not
    %   decide.
    %
    %   Errors: patworks:doe:CandidateBudget for more than 300 runs, because
    %   the work of one exchange grows with K*N^2.
    %
    %   References:
    %       Johnson, M.E., Moore, L.M. and Ylvisaker, D. (1990). Minimax and
    %         maximin distance designs. Journal of Statistical Planning and
    %         Inference 26, 131-148.
    %       Morris, M.D. and Mitchell, T.J. (1995). Exploratory designs for
    %         computational experiments. Journal of Statistical Planning and
    %         Inference 43, 381-402.
    %
    %   See also patworks.doe.design
    arguments
        numRuns (1,1) double {mustBeInteger, mustBePositive}
        numFactors (1,1) double {mustBeInteger, mustBePositive}
        stream (1,1) RandStream
        numStarts (1,1) double {mustBeInteger, mustBePositive} = 10
        starts (1,:) cell = cell(1, 0)
    end
    if numRuns > 300
        error('patworks:doe:CandidateBudget', ...
            'A maximin hypercube is available for up to 300 runs.');
    end
    if isempty(starts)
        starts = cell(1, min(numStarts, max(1, floor(400/numRuns))));
        for s = 1:numel(starts)
            % The dimension matters: one run is a row.
            [~, starts{s}] = sort(rand(stream, numRuns, numFactors), 1);
        end
    end

    swaps = zeros(1, numel(starts));
    ranks = starts{1};
    bestStart = 1;
    closest = -Inf;
    numClosest = Inf;
    for s = 1:numel(starts)
        candidate = starts{s};
        if numRuns > 1 && numFactors > 1
            [candidate, swaps(s)] = descend(candidate);
        end
        distances = squaredDistances(candidate);
        smallest = min(distances, [], 'all');
        numSmallest = sum(distances == smallest, 'all')/2;
        if smallest > closest || (smallest == closest && numSmallest < numClosest)
            ranks = candidate;
            bestStart = s;
            closest = smallest;
            numClosest = numSmallest;
        end
    end
    if numRuns == 1, closest = NaN; end

    values = (2*ranks - 1)/numRuns - 1;
    info = struct('Ranks', ranks, 'MinDistance', 2*sqrt(closest)/numRuns, ...
        'MinDistance2', closest, 'Swaps', swaps, 'BestStart', bestStart);
end

function [ranks, swaps] = descend(ranks)
    % Exchange ranks within columns until phi has no better neighbor.
    limit = 10*size(ranks, 1);
    distances = squaredDistances(ranks);
    swaps = 0;
    while swaps < limit
        [first, second, column] = findSwap(ranks, distances);
        if second == 0, return, end
        % Only this column changes; integers keep the update exact.
        distances = distances - squaredDifferences(ranks(:, column));
        ranks([first second], column) = ranks([second first], column);
        distances = distances + squaredDifferences(ranks(:, column));
        swaps = swaps + 1;
    end
end

function [first, second, column] = findSwap(ranks, distances)
    % The best exchange of the first run, worst runs first, that lowers phi.
    % SECOND is 0 when there is none.
    [numRuns, numFactors] = size(ranks);
    diagonal = 1:numRuns+1:numRuns^2;
    closest = min(distances, [], 'all');
    share = shares(distances, closest);
    total = sum(share, 1);                  % share of each run, a row
    tolerance = 1e-9*sum(total)/2;
    second = 0;
    column = 0;
    [~, order] = sort(-round(total/max(total)/1e-9));     % ties keep their order
    for first = order
        bestGain = -Inf;
        before = total + total(first) - 2*share(first, :);
        for c = 1:numFactors
            % Column b of these matrices belongs to the exchange of FIRST with
            % run b, row j to the distance to run j.
            change = squaredDifferences(ranks(:, c));
            others = distances - change;
            ofFirst = others(:, first) + change;
            ofSecond = others + change(:, first);
            % The distance between the two runs themselves does not change.
            ofFirst(first, :) = Inf;
            ofFirst(diagonal) = Inf;
            ofSecond(first, :) = Inf;
            gain = before - sum(shares(ofFirst, closest) + shares(ofSecond, closest), 1);
            gain(first) = -Inf;
            b = find(gain >= max(gain) - tolerance, 1);
            if gain(b) > bestGain + tolerance    % a later factor must be clearly better
                bestGain = gain(b);
                second = b;
                column = c;
            end
        end
        if bestGain > tolerance, return, end
    end
    second = 0;
end

function distances = squaredDistances(ranks)
    % Squared distances between the rows, Inf on the diagonal.
    numRuns = size(ranks, 1);
    distances = zeros(numRuns);
    for c = 1:size(ranks, 2)
        distances = distances + squaredDifferences(ranks(:, c));
    end
    distances(1:numRuns+1:end) = Inf;
end

function differences = squaredDifferences(x)
    differences = (x - x.').^2;
end

function y = shares(distances, closest)
    % (closest/d)^8 for squared distances, by multiplication only.
    y = closest./distances;
    y = y.*y;
    y = y.*y;
    y = y.*y;
end

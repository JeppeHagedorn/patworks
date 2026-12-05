function [weights, rho, sigma, converged] = umapMembership(distances, localConnectivity)
    %umapMembership - Find local offsets and smooth-kNN membership widths
    [n, k] = size(distances);
    target = log2(k);
    weights = zeros(n, k);
    rho = zeros(n, 1);
    sigma = zeros(n, 1);
    converged = false(n, 1);
    for row = 1:n
        positive = distances(row, distances(row, :) > 0);
        if ~isempty(positive) && localConnectivity > 0
            location = min(localConnectivity, numel(positive));
            index = floor(location);
            fraction = location - index;
            if index > 0
                rho(row) = positive(index);
            end
            if fraction > 0
                rho(row) = rho(row) + fraction * (positive(index + 1) - rho(row));
            end
        end
        shifted = max(distances(row, :) - rho(row), 0);
        current = 1;
        lower = 0;
        upper = Inf;
        for iteration = 1:64
            values = exp(-shifted / current);
            delta = sum(values) - target;
            if abs(delta) < 1e-6
                break
            end
            if delta > 0
                upper = current;
                current = (current + lower) / 2;
            else
                lower = current;
                if isinf(upper)
                    current = 2 * current;
                else
                    current = (current + upper) / 2;
                end
            end
        end
        floorScale = 1e-3 * mean(distances(row, :));
        sigma(row) = max([current, floorScale, realmin]);
        weights(row, :) = exp(-shifted / sigma(row));
        converged(row) = abs(sum(weights(row, :)) - target) < 1e-4;
    end
end

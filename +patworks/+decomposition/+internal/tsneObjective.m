function [cost, gradient] = tsneObjective(P, Y, exaggeration)
    %tsneObjective - Evaluate exact Student-t KL and its embedding gradient
    if nargin < 3
        exaggeration = 1;
    end
    n = size(Y, 1);
    squared = patworks.decomposition.internal.embeddingSquaredDistances(Y, Y);
    numerator = 1 ./ (1 + squared);
    numerator(1:n + 1:end) = 0;
    Q = numerator / sum(numerator, 'all');
    positive = P > 0;
    cost = sum(P(positive) .* (log(P(positive)) - log(max(Q(positive), realmin))));
    if nargout > 1
        weights = (exaggeration * P - Q) .* numerator;
        gradient = zeros(size(Y));
        for coordinate = 1:size(Y, 2)
            % Direct low-dimensional differences preserve local forces even
            % when far-apart groups make Laplacian products cancel.
            differences = Y(:, coordinate) - Y(:, coordinate).';
            gradient(:, coordinate) = 4 * sum(weights .* differences, 2);
        end
    end
end

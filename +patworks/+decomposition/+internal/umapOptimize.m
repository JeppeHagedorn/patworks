function [Y, diagnostics] = umapOptimize(Y, reference, head, tail, weight, a, b, ...
        epochs, rate, negativeRate, repulsion, stream, moveReference)
    %umapOptimize - Optimize a fuzzy graph with scheduled negative samples
    maximum = max(weight);
    keep = weight >= maximum / max(1, epochs);
    head = head(keep);
    tail = tail(keep);
    weight = weight(keep);
    intervals = maximum ./ weight;
    nextPositive = intervals;
    negativeIntervals = intervals / negativeRate;
    nextNegative = negativeIntervals;
    positiveUpdates = 0;
    negativeUpdates = 0;
    referenceCount = size(reference, 1);

    % Batch only this local stream; integer draw order remains unchanged.
    randomBuffer = [];
    randomIndex = 4097;
    for epoch = 1:epochs
        alpha = rate * (1 - (epoch - 1) / epochs);
        for edge = 1:numel(head)
            if nextPositive(edge) > epoch
                continue
            end
            first = head(edge);
            second = tail(edge);
            if moveReference
                other = Y(second, :);
            else
                other = reference(second, :);
            end
            delta = Y(first, :) - other;
            squared = sum(delta.^2);
            coefficient = 0;
            if squared > 0
                coefficient = -2 * a * b * squared^(b - 1) / (1 + a * squared^b);
            end
            step = max(min(coefficient * delta, 4), -4) * alpha;
            Y(first, :) = Y(first, :) + step;
            if moveReference
                Y(second, :) = Y(second, :) - step;
            end
            nextPositive(edge) = nextPositive(edge) + intervals(edge);
            positiveUpdates = positiveUpdates + 1;

            count = max(0, floor((epoch - nextNegative(edge)) / negativeIntervals(edge)));
            for draw = 1:count
                if randomIndex > 4096
                    randomBuffer = randi(stream, referenceCount, 4096, 1);
                    randomIndex = 1;
                end
                sampled = randomBuffer(randomIndex);
                randomIndex = randomIndex + 1;
                if moveReference
                    if sampled == first
                        continue
                    end
                    other = Y(sampled, :);
                else
                    other = reference(sampled, :);
                end
                delta = Y(first, :) - other;
                squared = sum(delta.^2);
                if squared > 0
                    coefficient = 2 * repulsion * b / ((0.001 + squared) * (1 + a * squared^b));
                    step = max(min(coefficient * delta, 4), -4) * alpha;
                else
                    step = zeros(1, size(Y, 2));
                end
                Y(first, :) = Y(first, :) + step;
                negativeUpdates = negativeUpdates + 1;
            end
            nextNegative(edge) = nextNegative(edge) + count * negativeIntervals(edge);
        end
    end
    diagnostics = struct('Epochs', epochs, 'PositiveUpdates', positiveUpdates, ...
        'NegativeUpdates', negativeUpdates, 'RetainedDirectedEdges', numel(head), ...
        'ReferenceCoordinatesFixed', ~moveReference, 'Optimizer', "scheduled negative-sampling SGD");
end

function K = svmKernel(A, B, kind, scale)
    %svmKernel - Evaluate native linear or Gaussian kernel blocks
    if kind == "linear"
        K = A * B.';
    elseif isempty(B)
        K = zeros(size(A, 1), 0);
    else
        originalA = A;
        originalB = B;
        reference = B(1, :);
        A = (A - reference) / scale;
        B = (B - reference) / scale;
        sums = sum(A.^2, 2) + sum(B.^2, 2).';
        distance = sums - 2 * (A * B.');
        uncertain = distance <= 16 * size(A, 2) * eps(sums) | ~isfinite(distance);
        [rows, columns] = find(uncertain);
        batch = max(1, floor(65536 / max(1, size(A, 2))));
        for first = 1:batch:numel(rows)
            selected = first:min(numel(rows), first + batch - 1);
            rIdx = rows(selected);
            cIdx = columns(selected);
            delta = (originalA(rIdx, :) - originalB(cIdx, :)) / scale;
            if any(~isfinite(delta), 'all')
                alternative = originalA(rIdx, :) / scale - originalB(cIdx, :) / scale;
                repaired = isinf(delta) & isfinite(alternative);
                delta(repaired) = alternative(repaired);
            end
            entries = sub2ind(size(distance), rIdx, cIdx);
            distance(entries) = sum(delta.^2, 2);
        end
        K = exp(-max(distance, 0) / 2);
    end
    if any(~isfinite(K), 'all')
        error('patworks:classification:KernelRange', ...
            'Kernel arithmetic exceeded numeric range; rescale predictors.');
    end
end

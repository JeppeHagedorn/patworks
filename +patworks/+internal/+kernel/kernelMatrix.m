function K = kernelMatrix(A, B, kind, scale, degree, coef0)
    %kernelMatrix - Evaluate a linear, Gaussian, polynomial or sigmoid kernel block
    %   K = kernelMatrix(A, B, KIND, S, DEGREE, COEF0) returns the
    %   size(A,1)-by-size(B,1) kernel between the rows of A and B:
    %       "linear"     - A*B'
    %       "rbf"        - exp(-|a-b|^2 / (2*S^2))
    %       "polynomial" - (A*B'/S^2 + COEF0).^DEGREE
    %       "sigmoid"    - tanh(A*B'/S^2 + COEF0)
    %   S is ignored for "linear"; DEGREE and COEF0 only matter for
    %   "polynomial" and "sigmoid". The Gaussian distances are computed in
    %   a translated frame and entries at risk of cancellation are
    %   recomputed from row differences, so the kernel does not depend on a
    %   large common offset. No error is raised: callers check finiteness
    %   and raise the error of their own area.
    %
    %   See also patworks.internal.kernel.kernelDiagonal,
    %   patworks.internal.kernel.medianScale
    if nargin < 5 || isempty(degree)
        degree = 3;
    end
    if nargin < 6 || isempty(coef0)
        coef0 = 1;
    end
    kind = string(kind);
    if kind == "linear"
        K = A * B.';
    elseif isempty(B)
        K = zeros(size(A, 1), 0);
    elseif kind == "rbf"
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
    elseif kind == "polynomial"
        K = ((A * B.') / scale^2 + coef0).^degree;
    elseif kind == "sigmoid"
        K = tanh((A * B.') / scale^2 + coef0);
    else
        K = NaN(size(A, 1), size(B, 1));
    end
end

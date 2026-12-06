function scale = kernelScale(Z, kind)
    %kernelScale - Data-based default width of a kernel ("auto")
    %   S = kernelScale(Z,"rbf") returns median(d)/sqrt(2), d the Euclidean
    %   distances between all pairs of rows of Z (rows
    %   round(linspace(1,n,500)) when n > 500; zero distances are ignored
    %   when the median is zero; 1 when all rows are equal) - the median
    %   heuristic SVMDA uses. S = kernelScale(Z,"polynomial") returns the
    %   root mean squared row norm of Z, so that Z*Z'/S^2 is of order one.
    %   For "linear" S is 1 (unused).
    %
    %   See also patworks.internal.kernelMatrix
    n = size(Z, 1);
    switch kind
        case "rbf"
            maxRows = 500;
            if n > maxRows
                Z = Z(round(linspace(1, n, maxRows)), :);
                n = maxRows;
            end
            Z = Z - mean(Z, 1);
            squares = sum(Z.^2, 2);
            sums = squares + squares.';
            distance = sums - 2 * (Z * Z.');
            distance(distance <= 16 * size(Z, 2) * eps(sums)) = 0;
            distance = sqrt(distance(triu(true(n), 1)));
            middle = median(distance);
            if ~(middle > 0)
                middle = median(distance(distance > 0));
            end
            if isempty(middle) || ~(middle > 0) || ~isfinite(middle)
                middle = sqrt(2);
            end
            scale = middle / sqrt(2);
        case "polynomial"
            scale = sqrt(mean(sum(Z.^2, 2)));
            if ~(scale > 0) || ~isfinite(scale)
                scale = 1;
            end
        otherwise
            scale = 1;
    end
end

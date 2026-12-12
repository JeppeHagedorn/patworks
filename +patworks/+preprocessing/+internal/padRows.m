function padded = padRows(X, leftWidth, rightWidth, mode)
    %padRows - Extend row boundaries using the upstream filter conventions
    nFeatures = size(X, 2);
    positions = (1 - leftWidth):(nFeatures + rightWidth);
    switch string(mode)
        case "nearest"
            padded = X(:, min(max(positions, 1), nFeatures));
        case {"constant", "grid-constant"}
            padded = zeros(size(X, 1), numel(positions));
            valid = positions >= 1 & positions <= nFeatures;
            padded(:, valid) = X(:, positions(valid));
        case {"wrap", "grid-wrap"}
            padded = X(:, mod(positions - 1, nFeatures) + 1);
        case {"reflect", "grid-mirror"}
            folded = mod(positions - 1, 2 * nFeatures);
            indices = min(folded, 2 * nFeatures - 1 - folded) + 1;
            padded = X(:, indices);
        case "mirror"
            if nFeatures == 1
                padded = X(:, ones(size(positions)));
            else
                period = 2 * (nFeatures - 1);
                folded = mod(positions - 1, period);
                indices = min(folded, period - folded) + 1;
                padded = X(:, indices);
            end
        case "interp"
            if nFeatures == 1
                padded = X(:, ones(size(positions)));
            else
                leftSlope = X(:, 2) - X(:, 1);
                rightSlope = X(:, end) - X(:, end - 1);
                left = X(:, 1) - leftSlope .* (leftWidth:-1:1);
                right = X(:, end) + rightSlope .* (1:rightWidth);
                padded = [left, X, right];
            end
        otherwise
            error('patworks:preprocessing:PaddingMode', ...
                'Unsupported padding mode "%s".', string(mode));
    end
end

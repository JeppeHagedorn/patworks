function [a, b] = umapCurve(minDist, spread)
    %umapCurve - Fit the positive low-dimensional UMAP distance curve
    x = linspace(0, 3, 300);
    target = ones(size(x));
    above = x >= minDist / spread;
    target(above) = exp(-(x(above) - minDist / spread));
    settings = optimset('Display', 'off', 'MaxIter', 300, 'MaxFunEvals', 600, ...
        'TolX', 1e-8, 'TolFun', 1e-10);
    parameters = fminsearch(@loss, log([1, 1]), settings);
    b = exp(parameters(2));
    a = exp(parameters(1) - 2 * b * log(spread));
    if ~isfinite(a) || ~isfinite(b) || a <= 0 || b <= 0
        error('patworks:decomposition:EmbeddingScale', ...
            'Spread yields an unrepresentable UMAP distance curve; use moderate layout units.');
    end

    function value = loss(z)
        curve = 1 ./ (1 + exp(z(1)) * x.^(2 * exp(z(2))));
        value = sum((curve - target).^2);
        if ~isfinite(value)
            value = realmax;
        end
    end
end

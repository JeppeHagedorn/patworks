function [weak, strong] = syntheticScorePairs(x, v, count, epochs, seed)
    % Train a small tanh generator and logistic discriminator on measured
    % weak-view PCA scores, then attach an observed view difference.
    stream = RandStream('mt19937ar', 'Seed', seed);
    center = mean(x, 1);
    [u, s, basis] = svd(x - center, 'econ');
    sigma = diag(s);
    r = min(8, nnz(sigma > max(size(x)) * eps(max(sigma))));
    if r == 0
        error('patworks:regression:Rank', 'A generator needs varying measured spectra.');
    end

    n = size(x, 1);
    realScores = u(:, 1:r) * sqrt(n - 1);
    decode = (sigma(1:r) / sqrt(n - 1)) .* basis(:, 1:r)';
    hidden = 2 * r + 4;
    g1 = randn(stream, r, hidden) / sqrt(r);
    g2 = randn(stream, hidden, r) / sqrt(hidden);
    d1 = randn(stream, r, hidden) / sqrt(r);
    d2 = randn(stream, hidden, 1) / sqrt(hidden);
    lr = 0.025;
    batch = min(n, 64);
    sigmoid = @(z) 1 ./ (1 + exp(-max(-40, min(40, z))));

    for k = 1:epochs
        realBatch = realScores(randi(stream, n, batch, 1), :);
        noise = randn(stream, batch, r);
        encoded = tanh(noise * g1);
        fake = encoded * g2;

        h = tanh([realBatch; fake] * d1);
        errorD = (sigmoid(h * d2) - [ones(batch, 1); zeros(batch, 1)]) / batch;
        gradD1 = [realBatch; fake]' * ((errorD * d2') .* (1 - h.^2));
        d2 = d2 - lr * h' * errorD;
        d1 = d1 - lr * gradD1;

        h = tanh(fake * d1);
        errorG = (sigmoid(h * d2) - 1) / batch;
        gradFake = ((errorG * d2') .* (1 - h.^2)) * d1';
        gradG1 = noise' * ((gradFake * g2') .* (1 - encoded.^2));
        g2 = g2 - lr * encoded' * gradFake;
        g1 = g1 - lr * gradG1;
    end

    weak = center + (tanh(randn(stream, count, r) * g1) * g2) * decode;
    pair = randi(stream, n, count, 1);
    strong = weak + (v(pair, :) - x(pair, :));
end

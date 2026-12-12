function [weak, strong] = syntheticScorePairs(x, v, count, epochs, seed)
    %syntheticScorePairs - Synthetic paired spectra from a small GAN on PCA scores
    %   [WEAK, STRONG] = syntheticScorePairs(X, V, COUNT, EPOCHS, SEED)
    %   trains a small tanh generator and logistic discriminator on the
    %   measured first-view (weak) spectra X, then attaches an observed view
    %   difference. X and V are n-by-p, rows paired (first and second view
    %   of the same specimens); WEAK and STRONG are COUNT-by-p synthetic
    %   pairs for ConsistencyRegressor(Method="teacher").
    %
    %   The network is a generative adversarial network (Goodfellow et al.
    %   2014) on the standardised scores of the first r <= 8 principal
    %   components of X (unit variance per score; DECODE maps scores back
    %   to spectra). Generator: z ~ N(0,I_r), g = tanh(z*G1)*G2. Discriminator:
    %   D(s) = sigmoid(tanh(s*D1)*D2). Each epoch takes one gradient step
    %   (plain SGD, learning rate LR) on the discriminator's binary
    %   cross-entropy (real = 1, fake = 0) and one on the generator's
    %   non-saturating loss -log D(g) (Goodfellow et al. 2014); the
    %   gradients below are the hand-written backpropagation of those two
    %   losses (errorD and errorG are dLoss/dlogit, divided by the batch).
    %   The sizes are fixed small choices for a cheap augmentation, not
    %   tuned values: at most 8 PCA scores, 2r+4 hidden units, learning rate
    %   0.025, batches of at most 64 rows; the sigmoid clips its argument to
    %   +-40 only to avoid overflow in exp.
    %
    %   The second view is not generated: STRONG = WEAK + (V(i,:) - X(i,:))
    %   for a randomly drawn measured pair i, so every synthetic pair carries
    %   a view difference that was actually observed.
    %
    %   Reference:
    %       Goodfellow, I., Pouget-Abadie, J., Mirza, M., Xu, B.,
    %       Warde-Farley, D., Ozair, S., Courville, A., Bengio, Y. (2014).
    %       Generative adversarial nets. Advances in Neural Information
    %       Processing Systems 27.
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

"""Independent reference for patworks.decomposition.ConvAutoencoder.

Prints the numbers quoted as "numpy port" in tests/ConvAutoencoderTest.m.
MATLAB's random streams differ from numpy's, so the test cannot pin trained
weights; it asserts inequalities, and this script shows how wide their
margins are over many seeds:

    trainingReducesTheReconstructionError (30 seeds)
        calibration error / error of the mean spectrum   0.012 (median) to 0.017
        last / first epoch training loss                 0.013 (median) to 0.018
        error of spectra with an extra band / ordinary   more than 60 times
    denoising (200 seeds), first-epoch loss at the initial weights
        the loss with a noisy target differs from the right one (noisy
        input, clean target) by 4.7 % or more
    verifyGradients (six architectures, central differences, h = 1e-5)
        analytic minus numeric derivative below 6e-9

The port has the layer order of patworks.internal.nn.convAutoencoderSpecs
without batch normalisation and dropout:

    encoder: [conv(F_i, K_i, same) -> activation -> pool(P_i) if P_i > 1] for
             every block, flatten, [dense(h) -> activation] for h in
             DenseSizes, dense(LatentDimension)
    decoder: [dense(h) -> activation] for h in reversed DenseSizes,
             dense(L_B * F_B), unflatten, activation, then for i = B..1:
             resize to the length of encoder block i (if P_i > 1) and a
             stride-1 convolution (with activation except for the last),
             flatten

Arrays are L-by-C-by-N on the axis and N-by-F after flattening, as in the
MATLAB core. Convolutions use explicit loops and einsum (not im2col), so the
port is an independent check of the kernels in +patworks/+internal/+nn.

Run from anywhere (numpy only, no files written, about 15 s):

    python3 -B tools/reference_conv_autoencoder.py
"""

from __future__ import annotations

import copy

import numpy as np


# ------------------------------------------------------------------- layers
def upsample_geometry(L, M, method):
    """Source indices (0-based) and weights of a resize from L to M
    positions. Output j (1-based) sits at s = (j - 0.5) L / M + 0.5 on the
    1-based input axis, clamped to [1, L]."""
    j = np.arange(1, M + 1)
    if method == "nearest":
        first = (2 * j - 1) * L // (2 * M) + 1
        return np.stack([first, first], 1) - 1, np.stack([np.ones(M), np.zeros(M)], 1)
    s = np.minimum(np.maximum(((2 * j - 1) * L) / (2 * M) + 0.5, 1), L)
    first = np.floor(s).astype(int)
    second = np.minimum(first + 1, L)
    fraction = s - first
    return np.stack([first, second], 1) - 1, np.stack([1 - fraction, fraction], 1)


def upsample_forward(X, index, weight):
    return weight[:, 0][:, None, None] * X[index[:, 0]] + weight[:, 1][:, None, None] * X[index[:, 1]]


def upsample_backward(dY, index, weight, L):
    M = index.shape[0]
    U = np.zeros((M, L))
    for t in range(M):
        U[t, index[t, 0]] += weight[t, 0]
        U[t, index[t, 1]] += weight[t, 1]
    return np.einsum("tl,tcn->lcn", U, dY)


def unflatten_forward(X, L, C):
    # a row holds the L positions of channel 1, then channel 2, ... (column-major)
    return X.T.reshape((L, C, X.shape[0]), order="F")


def unflatten_backward(dY):
    L, C, N = dY.shape
    return dY.reshape((L * C, N), order="F").T


def flatten_forward(X):
    L, C, N = X.shape
    return X.reshape((L * C, N), order="F").T


def flatten_backward(dY, L, C):
    return dY.T.reshape((L, C, dY.shape[0]), order="F")


def same_padding(K):
    total = max(K - 1, 0)
    return total // 2, total - total // 2


def conv_forward(X, W, b):
    L, C, N = X.shape
    K, _, F = W.shape
    left, right = same_padding(K)
    padded = np.concatenate([np.zeros((left, C, N)), X, np.zeros((right, C, N))], 0)
    Y = np.zeros((L, F, N))
    for t in range(L):
        Y[t] = np.einsum("kcf,kcn->fn", W, padded[t:t + K]) + b[:, None]
    return Y, padded


def conv_backward(dY, W, padded, L):
    K = W.shape[0]
    left, _ = same_padding(K)
    dW = np.zeros_like(W)
    dPadded = np.zeros_like(padded)
    for t in range(L):
        dW += np.einsum("fn,kcn->kcf", dY[t], padded[t:t + K])
        dPadded[t:t + K] += np.einsum("kcf,fn->kcn", W, dY[t])
    return dPadded[left:left + L], dW, dY.sum((0, 2))


def pool_forward(X, P, is_max):
    L, C, N = X.shape
    windows = X[:(L // P) * P].reshape((P, L // P, C, N), order="F")
    if is_max:
        return windows.max(0), windows.argmax(0)
    return windows.mean(0), None


def pool_backward(dY, position, P, L, is_max):
    Lo, C, N = dY.shape
    dX = np.zeros((L, C, N))
    for t in range(Lo):
        for k in range(P):
            dX[t * P + k] += dY[t] * (position[t] == k) if is_max else dY[t] / P
    return dX


def act_forward(name, X):
    if name == "relu":
        return np.maximum(X, 0)
    if name == "elu":
        return np.maximum(X, 0) + (np.exp(np.minimum(X, 0)) - 1)
    if name == "tanh":
        return np.tanh(X)
    return X


def act_backward(name, dY, X, Y):
    if name == "relu":
        return dY * (X > 0)
    if name == "elu":
        return dY * ((X > 0) + (X <= 0) * (Y + 1))
    if name == "tanh":
        return dY * (1 - Y ** 2)
    return dY


# ------------------------------------------------------------------ network
def lengths(p, pools):
    out = [p]
    for P in pools:
        out.append(out[-1] // P if P > 1 else out[-1])
    return out


def specs(p, filters, kernels, pools, pooling, dense, latent, activation, upsampling):
    """Layer list and the number of encoder layers."""
    B = len(filters)
    Ls = lengths(p, pools)
    s = []

    def dense_blocks(sizes):
        for h in sizes:
            s.append(dict(type="dense", units=h, act=activation))
            s.append(dict(type="act", name=activation))

    for i in range(B):
        s.append(dict(type="conv", F=filters[i], K=kernels[i], act=activation))
        s.append(dict(type="act", name=activation))
        if pools[i] > 1:
            s.append(dict(type="pool", P=pools[i], max=pooling == "max"))
    s.append(dict(type="flatten"))
    dense_blocks(dense)
    s.append(dict(type="dense", units=latent, act="linear"))
    num_encoder = len(s)
    dense_blocks(dense[::-1])
    s.append(dict(type="dense", units=Ls[B] * filters[B - 1], act=activation))
    s.append(dict(type="unflatten", shape=(Ls[B], filters[B - 1])))
    s.append(dict(type="act", name=activation))
    for i in range(B, 0, -1):
        if pools[i - 1] > 1:
            s.append(dict(type="upsample", M=Ls[i - 1], method=upsampling))
        if i > 1:
            s.append(dict(type="conv", F=filters[i - 2], K=kernels[i - 1], act=activation))
            s.append(dict(type="act", name=activation))
        else:
            s.append(dict(type="conv", F=1, K=kernels[0], act="linear"))
    s.append(dict(type="flatten"))
    return s, num_encoder


def draw(rng, activation, size, fan_in, fan_out):
    """He for relu and elu, Glorot uniform otherwise."""
    if activation in ("relu", "elu"):
        return rng.standard_normal(size) * np.sqrt(2 / fan_in)
    limit = np.sqrt(6 / (fan_in + fan_out))
    return (2 * rng.random(size) - 1) * limit


def build(spec, shape, rng):
    net = []
    for layer in spec:
        layer = dict(layer)
        kind = layer["type"]
        if kind == "dense":
            layer["W"] = draw(rng, layer["act"], (shape, layer["units"]), shape, layer["units"])
            layer["b"] = np.zeros(layer["units"])
            shape = layer["units"]
        elif kind == "conv":
            L, C = shape
            layer["W"] = draw(rng, layer["act"], (layer["K"], C, layer["F"]),
                              layer["K"] * C, layer["K"] * layer["F"])
            layer["b"] = np.zeros(layer["F"])
            shape = (L, layer["F"])
        elif kind == "pool":
            assert shape[0] >= layer["P"], "too short for pooling"
            shape = (shape[0] // layer["P"], shape[1])
        elif kind == "flatten":
            shape = shape[0] * shape[1]
        elif kind == "unflatten":
            assert shape == layer["shape"][0] * layer["shape"][1]
            shape = layer["shape"]
        elif kind == "upsample":
            layer["index"], layer["weight"] = upsample_geometry(shape[0], layer["M"], layer["method"])
            shape = (layer["M"], shape[1])
        net.append(layer)
    return net


def forward(net, X, input_shape, keep=False):
    X = unflatten_forward(X, *input_shape)
    caches = []
    for layer in net:
        kind = layer["type"]
        cache = None
        if kind == "dense":
            cache = X
            X = X @ layer["W"] + layer["b"]
        elif kind == "conv":
            L = X.shape[0]
            X, padded = conv_forward(X, layer["W"], layer["b"])
            cache = (padded, L)
        elif kind == "pool":
            L = X.shape[0]
            X, position = pool_forward(X, layer["P"], layer["max"])
            cache = (position, L)
        elif kind == "flatten":
            cache = X.shape
            X = flatten_forward(X)
        elif kind == "unflatten":
            X = unflatten_forward(X, *layer["shape"])
        elif kind == "upsample":
            cache = X.shape[0]
            X = upsample_forward(X, layer["index"], layer["weight"])
        elif kind == "act":
            before = X
            X = act_forward(layer["name"], X)
            cache = (before, X)
        caches.append(cache)
    return (X, caches) if keep else X


def backward(net, caches, dY):
    grads = [None] * len(net)
    for k in range(len(net) - 1, -1, -1):
        layer = net[k]
        kind = layer["type"]
        cache = caches[k]
        if kind == "dense":
            grads[k] = dict(W=cache.T @ dY, b=dY.sum(0))
            dY = dY @ layer["W"].T
        elif kind == "conv":
            dY, gW, gb = conv_backward(dY, layer["W"], cache[0], cache[1])
            grads[k] = dict(W=gW, b=gb)
        elif kind == "pool":
            dY = pool_backward(dY, cache[0], layer["P"], cache[1], layer["max"])
        elif kind == "flatten":
            dY = flatten_backward(dY, cache[0], cache[1])
        elif kind == "unflatten":
            dY = unflatten_backward(dY)
        elif kind == "upsample":
            dY = upsample_backward(dY, layer["index"], layer["weight"], cache)
        elif kind == "act":
            dY = act_backward(layer["name"], dY, cache[0], cache[1])
    return grads


def mse(Y, T):
    R = Y - T
    return (R ** 2).sum() / R.size, 2 * R / R.size


def adam_train(net, Z, input_shape, epochs, batch, rate, rng, weight_decay=1e-4):
    """Adam with L2 weight decay on the weights; a last mini-batch of one row
    joins the batch before it. Returns the mean training loss per epoch."""
    params = [(k, name) for k, layer in enumerate(net) for name in ("W", "b") if name in layer]
    first = {key: 0.0 for key in params}
    second = {key: 0.0 for key in params}
    step = 0
    n = Z.shape[0]
    history = []
    for _ in range(epochs):
        order = rng.permutation(n)
        starts = list(range(0, n, batch))
        stops = starts[1:] + [n]
        if len(starts) > 1 and stops[-1] - starts[-1] == 1:
            starts.pop()
            stops.pop(-2)
        total = 0.0
        for a, b in zip(starts, stops):
            rows = order[a:b]
            Y, caches = forward(net, Z[rows], input_shape, keep=True)
            loss, dY = mse(Y, Z[rows])
            grads = backward(net, caches, dY)
            step += 1
            for key in params:
                k, name = key
                g = grads[k][name]
                if name == "W":
                    g = g + weight_decay * net[k][name]
                first[key] = 0.9 * first[key] + 0.1 * g
                second[key] = 0.999 * second[key] + 0.001 * g ** 2
                net[k][name] = net[k][name] - rate * (first[key] / (1 - 0.9 ** step)) / (
                    np.sqrt(second[key] / (1 - 0.999 ** step)) + 1e-8)
            total += loss * len(rows)
        history.append(total / n)
    return net, history


# ------------------------------------------------------------------ studies
def band_spectra(rng, n, p):
    """Two bands of random height plus noise (bandSpectra of the test)."""
    position = np.linspace(0, 1, p)

    def band(c):
        return np.exp(-0.5 * ((position - c) / 0.05) ** 2)

    return ((0.5 + rng.random((n, 1))) * band(0.3) + (0.5 + rng.random((n, 1))) * band(0.7)
            + 0.01 * rng.standard_normal((n, p)))


def training_margins(seeds=30):
    """trainingReducesTheReconstructionError and the novelty assertion: n = 60,
    p = 50, ConvFilters=[4 4], KernelSizes=5, PoolSizes=2, average pooling,
    linear resizing, tanh, LearningRate=0.01, MiniBatchSize=16, 40 epochs."""
    n, p = 60, 50
    final, loss, novelty = [], [], []
    for seed in range(seeds):
        rng = np.random.default_rng(1000 + seed)
        X = band_spectra(rng, n, p)
        mean = X.mean(0)
        pooled = np.sqrt((X.std(0, ddof=1) ** 2).mean())
        Z = (X - mean) / pooled
        assert abs((Z ** 2).mean() - (n - 1) / n) < 1e-12
        layers, _ = specs(p, (4, 4), (5, 5), (2, 2), "average", (), 2, "tanh", "linear")
        net = build(layers, (p, 1), rng)
        net, history = adam_train(net, Z, (p, 1), 40, 16, 0.01, rng)
        error = ((forward(net, Z, (p, 1)) - Z) ** 2).mean(1)
        final.append(error.mean() / ((n - 1) / n))
        loss.append(history[-1] / history[0])
        ordinary = (band_spectra(rng, 40, p) - mean) / pooled
        position = np.linspace(0, 1, p)
        extra = (band_spectra(rng, 40, p) + 0.5 * np.exp(-0.5 * ((position - 0.5) / 0.05) ** 2)
                 - mean) / pooled
        error_ordinary = ((forward(net, ordinary, (p, 1)) - ordinary) ** 2).mean(1)
        error_extra = ((forward(net, extra, (p, 1)) - extra) ** 2).mean(1)
        novelty.append(error_extra.mean() / error_ordinary.mean())
    return dict(final=np.array(final), loss=np.array(loss), novelty=np.array(novelty))


def denoising_margins(seeds=200):
    """Denoising=0.5: relative distance of the first-epoch loss from the two
    wrong variants (clean input; noisy target) at the initial weights."""
    clean, target = [], []
    for seed in range(seeds):
        rng = np.random.default_rng(5000 + seed)
        n, p = 12, 20
        X = band_spectra(rng, n, p)
        Z = (X - X.mean(0)) / np.sqrt((X.std(0, ddof=1) ** 2).mean())
        layers, _ = specs(p, (2,), (3,), (2,), "average", (), 2, "tanh", "linear")
        net = build(layers, (p, 1), rng)
        noisy = Z + 0.5 * rng.standard_normal(Z.shape)
        right = ((forward(net, noisy, (p, 1)) - Z) ** 2).mean()
        clean.append(abs(((forward(net, Z, (p, 1)) - Z) ** 2).mean() - right) / right)
        target.append(abs(((forward(net, noisy, (p, 1)) - noisy) ** 2).mean() - right) / right)
    return dict(clean=np.array(clean), target=np.array(target))


GRADIENT_CASES = [
    (13, (3, 2), (5, 3), (2, 2), "average", (4,), 2, "tanh", "linear"),
    (13, (3, 2), (5, 3), (2, 2), "average", (4,), 2, "tanh", "nearest"),
    (11, (2, 3), (3, 4), (2, 3), "max", (), 2, "elu", "linear"),
    (11, (2, 3), (3, 4), (2, 3), "max", (5,), 3, "relu", "nearest"),
    (9, (2,), (3,), (1,), "max", (4,), 2, "tanh", "linear"),
    (17, (2, 2, 2), (3, 3, 3), (2, 1, 2), "average", (), 1, "tanh", "linear"),
]


def shape_contract(rng):
    """Every width from prod(PoolSizes) on is reconstructed with its own
    number of variables; one variable fewer cannot be built."""
    for pools in [(2, 2), (2, 3), (4,), (1, 2), (3, 1, 2)]:
        filters = (3, 4, 2)[:len(pools)]
        kernels = (5, 3, 4)[:len(pools)]
        minimum = int(np.prod(pools))
        for p in list(range(minimum, minimum + 14)) + [50, 61, 97]:
            for method in ("nearest", "linear"):
                layers, num_encoder = specs(p, filters, kernels, pools, "max", (6,), 2, "relu", method)
                net = build(layers, (p, 1), rng)
                X = rng.standard_normal((5, p))
                assert forward(net, X, (p, 1)).shape == (5, p)
                assert forward(net[:num_encoder], X, (p, 1)).shape == (5, 2)
        try:
            layers, _ = specs(minimum - 1, filters, kernels, pools, "max", (6,), 2, "relu", "linear")
            build(layers, (minimum - 1, 1), rng)
        except AssertionError:
            continue
        raise SystemExit("a width below prod(PoolSizes) was accepted")


def gradient_check(rng, case, h, num_rows=4, entries=6):
    """Largest |numeric - analytic| derivative of mean((f(X) - X)^2) over up
    to six entries of every parameter, and the loss."""
    p = case[0]
    layers, _ = specs(*case)
    net = build(layers, (p, 1), rng)
    for layer in net:
        for name in ("W", "b"):
            if name in layer:
                layer[name] = layer[name] + 0.3 * rng.standard_normal(layer[name].shape)
    X = rng.standard_normal((num_rows, p))
    Y, caches = forward(net, X, (p, 1), keep=True)
    loss, dY = mse(Y, X)
    grads = backward(net, caches, dY)
    worst = 0.0
    for k, layer in enumerate(net):
        for name in ("W", "b"):
            if name not in layer:
                continue
            size = layer[name].size
            for i in rng.choice(size, size=min(entries, size), replace=False):
                index = np.unravel_index(i, layer[name].shape)
                above = copy.deepcopy(net)
                above[k][name][index] += h
                below = copy.deepcopy(net)
                below[k][name][index] -= h
                numeric = (mse(forward(above, X, (p, 1)), X)[0]
                           - mse(forward(below, X, (p, 1)), X)[0]) / (2 * h)
                worst = max(worst, abs(numeric - grads[k][name][index]))
    return worst, loss


def gradient_margins():
    """The draws follow one stream (seed 3): the shape contract first, then
    every architecture with h = 1e-5 and with h = 1e-6."""
    rng = np.random.default_rng(3)
    shape_contract(rng)
    worst = {1e-5: 0.0, 1e-6: 0.0}
    losses = []
    for case in GRADIENT_CASES:
        for h in (1e-5, 1e-6):
            difference, loss = gradient_check(rng, case, h)
            worst[h] = max(worst[h], difference)
        losses.append(loss)
    return dict(worst=worst, losses=losses)


def main():
    print("Reference numbers for tests/ConvAutoencoderTest.m (margins of its inequalities)")
    training = training_margins()
    print("\ntrainingReducesTheReconstructionError, 30 seeds")
    print("  calibration error / mean-spectrum error: median %.4f, max %.4f   (test: < 0.25)"
          % (np.median(training["final"]), training["final"].max()))
    print("  last / first epoch training loss:        median %.4f, max %.4f   (test: < 0.25)"
          % (np.median(training["loss"]), training["loss"].max()))
    print("  extra-band error / ordinary error:       median %.1f, min %.1f   (test: > 3)"
          % (np.median(training["novelty"]), training["novelty"].min()))
    denoising = denoising_margins()
    print("\ndenoising, 200 seeds, first-epoch loss at the initial weights")
    print("  |clean-input loss - right| / right:  min %.4f, median %.4f   (test: > 1e-8)"
          % (denoising["clean"].min(), np.median(denoising["clean"])))
    print("  |noisy-target loss - right| / right: min %.4f, median %.4f   (test: > 1e-3)"
          % (denoising["target"].min(), np.median(denoising["target"])))
    gradients = gradient_margins()
    print("\nverifyGradients, six architectures, output widths checked first")
    print("  largest |analytic - numeric|: %.2e (h = 1e-5), %.2e (h = 1e-6); losses %s"
          % (gradients["worst"][1e-5], gradients["worst"][1e-6],
             ", ".join("%.2f" % value for value in gradients["losses"])))


if __name__ == "__main__":
    main()

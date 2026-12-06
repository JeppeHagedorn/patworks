"""Independent reference for patworks.classification.GradientBoosting.

Prints the numbers pinned in tests/GradientBoostingClassifierTest.m
(pinnedThreeClassCaseMatchesIndependentPort and
pinnedTwoClassCaseUsesOneTreePerStage; tolerance 1e-10 there) and checks the
two closed forms of that test class.

The port follows Friedman (2001), "Greedy function approximation: a gradient
boosting machine", Ann. Stat. 29, 1189-1232, Algorithm 6 (K-class TreeBoost
on the multinomial deviance), with the scores started at the centred log
priors and, for two classes, one tree per stage on the log-odds of the second
class. Only the deterministic case is covered (every row and every variable
in every stage). The tree builder is a recursive exhaustive search on sums of
squared errors: it shares no code and no formula with the histogram kernel
under +patworks/+internal/+trees. The predictors of both cases are integers,
so every split is exact, and no split is within 0.8 % of the runner-up.

Run from anywhere (numpy only, no files written):

    python3 -B tools/reference_gradient_boosting_classifier.py
"""

from __future__ import annotations

import numpy as np

EPS = np.finfo(float).eps


def softmax(scores):
    shifted = np.exp(scores - scores.max(axis=1, keepdims=True))
    return shifted / shifted.sum(axis=1, keepdims=True)


def sse(values):
    return float(np.sum((values - values.mean()) ** 2)) if values.size else 0.0


def grow(X, residual, rows, depth, max_depth, min_leaf, distinct, margins):
    """Least-squares tree as nested dicts. A split is x <= t with t the
    midpoint of an occupied value and the next larger distinct value of the
    fitting set. Ties go to the first variable, then the lowest threshold."""
    target = residual[rows]
    node = {"rows": rows, "leaf": True, "gain": 0.0}
    if np.all(target == target[0]) or depth >= max_depth or rows.size < 2 * min_leaf:
        return node
    total = sse(target)
    candidates = []
    for j in range(X.shape[1]):
        levels = distinct[j]
        x = X[rows, j]
        for b in range(levels.size - 1):
            if not np.any(x == levels[b]):
                continue
            threshold = (levels[b] + levels[b + 1]) / 2
            left = x <= threshold
            if left.sum() < min_leaf or (~left).sum() < min_leaf:
                continue
            candidates.append((total - sse(target[left]) - sse(target[~left]), j, threshold))
    if not candidates:
        return node
    gains = np.array([c[0] for c in candidates])
    best = int(np.argmax(gains))
    if not gains[best] > 1e-12 * total:
        return node
    others = np.delete(gains, best)
    if others.size:
        margins.append((gains[best] - others.max()) / gains[best])
    gain, j, threshold = candidates[best]
    left = X[rows, j] <= threshold
    node.update(
        leaf=False, var=j, thr=threshold, gain=gain,
        left=grow(X, residual, rows[left], depth + 1, max_depth, min_leaf, distinct, margins),
        right=grow(X, residual, rows[~left], depth + 1, max_depth, min_leaf, distinct, margins))
    return node


def leaves(node):
    return [node] if node["leaf"] else leaves(node["left"]) + leaves(node["right"])


def splits(node):
    return [] if node["leaf"] else [node] + splits(node["left"]) + splits(node["right"])


def tree_predict(node, X):
    out = np.zeros(X.shape[0])
    for i in range(X.shape[0]):
        current = node
        while not current["leaf"]:
            current = current["left"] if X[i, current["var"]] <= current["thr"] else current["right"]
        out[i] = current["value"]
    return out


def expand(F, binary):
    """Class scores: -F/2 and F/2 for the one log-odds column of two classes."""
    return np.hstack([-F / 2, F / 2]) if binary else F


def mean_loss(P, codes):
    picked = P[np.arange(P.shape[0]), codes]
    return -np.mean(np.log(np.maximum(picked, EPS)))


def fit(X, codes, num_classes, num_trees, rate, max_depth, min_leaf=1, force_multinomial=False):
    """CODES are 0-based class numbers. Returns the trees, the initial
    scores, the training loss per stage, the importance and the smallest
    relative margin between the best and the second-best split."""
    n, p = X.shape
    K = num_classes
    Y = np.zeros((n, K))
    Y[np.arange(n), codes] = 1
    prior = Y.mean(axis=0)
    init = np.log(prior) - np.log(prior).mean()
    binary = K == 2 and not force_multinomial
    distinct = [np.unique(X[:, j]) for j in range(p)]
    F = np.full((n, 1), init[1] - init[0]) if binary else np.tile(init, (n, 1))
    trees, losses, margins = [], [], []
    importance = np.zeros(p)
    rows = np.arange(n)
    for _ in range(num_trees):
        P = softmax(expand(F, binary))
        stage = []
        for c in range(F.shape[1]):
            k = 1 if binary else c
            residual = Y[:, k] - P[:, k]
            factor = 1.0 if binary else (K - 1) / K
            tree = grow(X, residual, rows, 0, max_depth, min_leaf, distinct, margins)
            for leaf in leaves(tree):
                r = residual[leaf["rows"]]
                denominator = np.sum(np.abs(r) * (1 - np.abs(r)))
                leaf["value"] = rate * factor * r.sum() / denominator if denominator > 1e-150 else 0.0
            for split in splits(tree):
                importance[split["var"]] += split["gain"]
            stage.append(tree)
        for c, tree in enumerate(stage):
            F[:, c] += tree_predict(tree, X)
        trees.append(stage)
        losses.append(mean_loss(softmax(expand(F, binary)), codes))
    return dict(trees=trees, init=init, losses=np.array(losses), importance=importance,
                binary=binary, margin=min(margins) if margins else np.inf)


def scores(model, X):
    init = model["init"]
    n = X.shape[0]
    F = np.full((n, 1), init[1] - init[0]) if model["binary"] else np.tile(init, (n, 1))
    for stage in model["trees"]:
        for c, tree in enumerate(stage):
            F[:, c] += tree_predict(tree, X)
    return expand(F, model["binary"])


def proba(model, X):
    return softmax(scores(model, X))


# Data of the two pinned cases (threeClassCase and twoClassCase in the test).
X3 = np.array([[6, 1], [3, 1], [7, 6], [4, 5], [1, 2], [5, 6], [5, 6], [3, 3],
               [4, 3], [2, 1], [6, 4], [3, 1]], float)
CODES3 = np.array([2, 2, 1, 3, 2, 3, 3, 3, 2, 1, 2, 1]) - 1
XNEW3 = np.array([[0, 0], [2.4, 3.6], [3.7, 5.2], [8, 1], [4.6, 2.2], [6.3, 7]])
X2 = np.array([[4, 5], [4, 5], [4, 5], [7, 2], [4, 4], [3, 2], [1, 3], [6, 1], [3, 7], [7, 2]], float)
CODES2 = np.array([1, 2, 1, 1, 2, 1, 1, 1, 1, 2]) - 1
XNEW2 = np.array([[0, 0], [3.2, 2.7], [4.4, 4.6], [8, 6], [6.6, 1.7], [3.8, 9]])


def pinned():
    """The pinned numbers, keyed by the test method and the variable there."""
    three = fit(X3, CODES3, 3, num_trees=3, rate=0.5, max_depth=2)
    two = fit(X2, CODES2, 2, num_trees=3, rate=0.6, max_depth=2)
    mirrored = fit(X2, CODES2, 2, num_trees=3, rate=0.6, max_depth=2, force_multinomial=True)
    return {
        "pinnedThreeClassCaseMatchesIndependentPort": {
            "expectedInitial": three["init"],
            "expected": proba(three, X3),
            "expectedNew": proba(three, XNEW3),
            "expectedScores": scores(three, XNEW3),
            "expectedLoss": three["losses"],
            "expectedImportance": three["importance"],
        },
        "pinnedTwoClassCaseUsesOneTreePerStage": {
            "InitialScores": two["init"],
            "expected": proba(two, X2),
            "expectedNew": proba(two, XNEW2),
            "expectedLoss": two["losses"],
            "expectedImportance": two["importance"],
        },
        "smallestSplitMargin": min(three["margin"], two["margin"]),
        "oneTreeAgainstTwoMirroredTrees": float(np.abs(proba(mirrored, XNEW2) - proba(two, XNEW2)).max()),
    }


def closed_forms():
    """Largest deviation of the port from the two closed forms of the test."""
    a, b, nu = 4, 2, 0.5
    n = a + b
    X = np.arange(1, n + 1, dtype=float).reshape(-1, 1)
    stump = fit(X, np.array([0] * a + [1] * b), 2, num_trees=1, rate=nu, max_depth=1)
    left = np.log(b / a) - nu * n / a
    right = np.log(b / a) + nu * n / b
    logistic = lambda z: 1 / (1 + np.exp(-z))  # noqa: E731
    expected = np.array([[1 - logistic(left), logistic(left)]] * a
                        + [[1 - logistic(right), logistic(right)]] * b)
    binary = float(np.abs(proba(stump, X) - expected).max())

    sizes = np.array([3, 4, 5])
    X = np.arange(1, 13, dtype=float).reshape(-1, 1)
    codes = np.repeat([0, 1, 2], sizes)
    model = fit(X, codes, 3, num_trees=1, rate=nu, max_depth=2)
    prior = sizes / sizes.sum()
    init = np.log(prior) - np.log(prior).mean()
    S = np.zeros((3, 3))
    for own in range(3):
        for k in range(3):
            step = (2 / 3) / prior[k] if own == k else -(2 / 3) / (1 - prior[k])
            S[own, k] = init[k] + nu * step
    P = np.exp(S) / np.exp(S).sum(axis=1, keepdims=True)
    return binary, float(np.abs(proba(model, X) - P[codes]).max())


def matlab(name, values):
    values = np.atleast_2d(np.asarray(values, float))
    body = "; ...\n    ".join(", ".join(repr(float(v)) for v in row) for row in values)
    return f"{name} = [{body}];"


def main():
    numbers = pinned()
    print("Reference numbers for tests/GradientBoostingClassifierTest.m (AbsTol 1e-10 there)")
    for method in ("pinnedThreeClassCaseMatchesIndependentPort",
                   "pinnedTwoClassCaseUsesOneTreePerStage"):
        print(f"\n% {method}")
        for name, values in numbers[method].items():
            print(matlab(name, values))
    print("\nsmallest relative margin between the best and the second-best split: "
          f"{numbers['smallestSplitMargin']:.4f}")
    print("two classes, one tree per stage against two mirrored trees: max |dP| = "
          f"{numbers['oneTreeAgainstTwoMirroredTrees']:.1e}")
    binary, three = closed_forms()
    print(f"closed forms (binaryStumpMatchesClosedForm, threeSeparableClassesMatchClosedForm): "
          f"max |dP| = {binary:.1e}, {three:.1e}")


if __name__ == "__main__":
    main()

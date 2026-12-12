"""Reference numbers for MCC and McNemar's test (ClassificationMetricsTest).

MCC: sklearn.metrics.matthews_corrcoef (Gorodkin's R_K for several
classes) on deterministic label vectors, with and without sample weights.
Only defined cases are pinned: for a zero denominator scikit-learn returns 0
where PATworks returns NaN on purpose.

McNemar: for discordant counts (b, c) the exact two-sided p-value is
scipy.stats.binomtest(min(b, c), b + c, 0.5).pvalue; the mid-p value
(Fagerland, Lydersen & Laake 2013) is 2*cdf(min) - pmf(min) from
scipy.stats.binom; the continuity-corrected statistic
max(|b - c| - 1, 0)^2 / (b + c) has the chi-square (1 df) p-value
scipy.stats.chi2.sf.

Run from the repository root: python3 tests/fixtures/make_classification_metrics_fixture.py
"""
import json
from pathlib import Path

import numpy as np
from scipy import stats
from sklearn.metrics import matthews_corrcoef


def labels(seed, n, k, accuracy):
    rng = np.random.default_rng(seed)
    truth = rng.integers(1, k + 1, size=n)
    wrong = rng.random(n) > accuracy
    shift = rng.integers(1, k, size=n)
    predicted = np.where(wrong, (truth - 1 + shift) % k + 1, truth)
    return truth, predicted


def main():
    mcc = []
    for seed, n, k, acc, weighted in [
        (1, 40, 2, 0.8, False), (2, 25, 2, 0.4, False), (3, 60, 3, 0.7, False),
        (4, 90, 4, 0.55, False), (5, 33, 5, 0.3, False), (6, 50, 3, 0.75, True),
        (7, 30, 2, 0.65, True),
    ]:
        truth, predicted = labels(seed, n, k, acc)
        weights = None
        if weighted:
            weights = np.random.default_rng(100 + seed).uniform(0.2, 3.0, size=n)
        value = matthews_corrcoef(truth, predicted, sample_weight=weights)
        mcc.append({
            "Truth": truth.tolist(), "Predicted": predicted.tolist(),
            "Weights": [] if weights is None else weights.tolist(),
            "MCC": float(value),
        })
    mcnemar = []
    for b, c in [(0, 0), (1, 0), (3, 7), (10, 10), (25, 12), (0, 15), (120, 95), (400, 350), (2, 9)]:
        n, m = b + c, min(b, c)
        exact = stats.binomtest(m, n, 0.5).pvalue if n > 0 else 1.0
        midp = 2 * stats.binom.cdf(m, n, 0.5) - stats.binom.pmf(m, n, 0.5) if n > 0 else 1.0
        if n > 0:
            chi = max(abs(b - c) - 1, 0) ** 2 / n
            chip = stats.chi2.sf(chi, 1)
        else:
            chi, chip = None, None
        mcnemar.append({"b": b, "c": c, "PValueExact": float(exact), "PValueMidP": float(midp),
                        "ChiSquareCC": chi, "PValueChiSquareCC": None if chip is None else float(chip)})
    out = {"_source": "tests/fixtures/make_classification_metrics_fixture.py",
           "MCC": mcc, "McNemar": mcnemar}
    path = Path(__file__).with_name("classification_metrics_reference.json")
    path.write_text(json.dumps(out, indent=1) + "\n")


if __name__ == "__main__":
    main()

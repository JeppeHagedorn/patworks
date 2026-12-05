---
paths:
  - "+patworks/{+regression,+classification,+decomposition,+preprocessing,+adaptation,+augmentation,+compose,+featureSelection,+modelSelection,+metrics,+multiway,+monitoring,+doe,+outliers,+detection,+internal}/**/*.m"
---

# PATworks Numerical & Chemometric Engine Guardrails

- **Value-Class & Indexing Contract:** Estimators, transformers, selectors, and `Pipeline` are MATLAB value classes (`fitted = obj.fit(X, y)`, `[Xt, fitted] = obj.fitTransform(X)`). All channel, component, and sample indices are **1-based**. Validate public inputs with `arguments` blocks and terminate all functions with `end`.
- **Performance in Inner Loops:**
  - Never call `isprop`, `ismethod`, `isa`, or full option parsers inside per-fold, per-interval, per-LV, or per-bootstrap loops; resolve capability flags once outside the loop.
  - Vectorize component-path metric evaluation across `[nSamples × maxLV]` matrices rather than looping over components.
  - Never deflate `n × p` matrices and call `var(X,1,1)` per LV solely to compute explained variance when scores/loadings give exact `O(A)` norms.
  - Precompute loop-invariant matrices (e.g., Whittaker penalty `lambda * (D.' * D)`, tensor unfoldings in `PARAFAC`, Gram matrices in kernel tests) once outside iterative loops.
- **Numerical Accuracy & Conditioning:**
  - Every performance optimization must match reference outputs within `<= 1e-13` relative error (or exact index equality for discrete selectors) and be verified with `timeit` + accuracy assertions.
  - Always guard normal-equation / Gram solves (`A'*A`, Hadamard Gram matrices, batched `pagemldivide`) with `chol` flag or `rcond > 1e-12`, falling back to QR / SVD / `pinv` when ill-conditioned.
- **Leakage & Reproducibility:**
  - Keep all data-dependent scaling, scatter correction, orthogonalization, and feature selection strictly inside training folds; never hoist row-wise normalizers (`SNV`, `MSC`, `L2`) across post-sliced wavelength intervals when they belong inside the interval.
  - For parallel resampling/MC (`NJobs="auto"` uses up to `pool.NumWorkers` on warm `Processes`/`Threads` pools or cold-starts up to 6 `Threads` workers; `poolConstant` shares read-only data on `ProcessPool`), use `RandStream("mrg32k3a", "Seed", seed)` with deterministic `Substream` indexing per task and never leave global `RandStream` mutated.

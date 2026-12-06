# Performance optimisation procedure

Optimise only with a measurement, and never trade accuracy for speed silently.

## Procedure

1. **Baseline:** `timeit` on a representative workload. Record the size,
   MATLAB release and pool state.
2. **Profile:** `profile on` / `profile off` / `profile viewer`, and look at
   self-time, not total time.
3. **Change** one thing.
4. **Re-time** with the same workload.
5. **Accuracy:** assert agreement with the old output. Use relative error
   ≤ `1e-13` for deterministic algorithms, and exact equality for discrete
   outputs (selected indices, splits).
6. **Record** the result in `docs/history/PERFORMANCE_BENCHMARKS.md`, including
   slower or noisy cases; `docs/PERFORMANCE.md` is the user guide and carries
   only the summary a user needs.

In a cloud session without MATLAB, steps 1, 2 and 4 cannot run. Make the
change only if it is clearly algorithmic (e.g. removing O(np) work per LV),
add an accuracy test, and leave timing to the owner.

## Known wins

- **No reflection in hot loops.** Resolve `isprop`/`ismethod`/`isa` and
  option parsing once, outside per-fold, per-interval, per-LV and per-bootstrap
  loops. Pass plain arrays to inner kernels.
- **Explained variance from scores.** With orthogonal scores `T` and
  `P = X'*T ./ sum(T.^2,1)`, the X sum of squares for LV `a` is
  `(T(:,a)'*T(:,a)) * (P(:,a)'*P(:,a))`. Never deflate and `var` per LV.
- **Reorthogonalise in Krylov PLS.** For more than about 12 LVs or `single`
  precision (`fitIKPLS`), check `norm(T(:,1:a-1)'*t_a)`. If it drifts beyond
  `100*eps(class)*norm(t_a)`, apply one Gram–Schmidt step.
- **Guard Gram shortcuts.** Forming `A'*A` squares the condition number. Use
  `[R,flag] = chol(G)` or `rcond(G) > 1e-12`, and fall back to QR, SVD or
  `pinv`.
- **Vectorise component paths.** Compute `[nTest × maxLV]` predictions and
  take `sqrt(mean((Yhat - y).^2, 1))` in one call.
- **Hoist only leakage-safe work.** Column-local transforms are invariant to
  interval slicing within a fold. Row-wise normalisers (`SNV`, `MSC`, `L2`)
  depend on the interval's columns and must be recomputed per interval.
- **Precompute loop invariants:** Whittaker `lambda*(D'*D)`, tensor
  unfoldings and kernel Gram matrices.

## Parallel reproducibility

Use `RandStream("mrg32k3a", "Seed", seed)` with `stream.Substream = taskIdx`
inside `parfor`, so results are identical for `NJobs=1` and `NJobs=6`.
Restore the caller's global stream on exit. `NJobs="auto"` reuses a warm pool
or cold-starts up to 6 `Threads` workers.

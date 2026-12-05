# Native model timing evidence

Measured locally on 15 November 2026 with Windows MATLAB R2024b Update 6,
using two computational threads and serial PATworks scheduling. These are
generated-data workloads, not an across-the-board performance guarantee.

## Paired optimization measurements

The initial native implementations were preserved in an isolated renamed
namespace. Both versions ran in one MATLAB session. Three alternating
`timeit` estimates per version were collected after correctness checks;
the table reports their medians. Data generation is outside the timings.

| Operation | Initial native | Optimized native | Ratio |
| --- | ---: | ---: | ---: |
| CLS, unconstrained prediction | 1.295 ms | 0.676 ms | 1.91x |
| CLS, NNLS, feasible unconstrained row solutions | 85.970 ms | 1.520 ms | 56.56x |
| CLS, NNLS, mixed signed row solutions | 38.994 ms | 35.113 ms | 1.11x |
| MCR, prediction from reference spectra | 84.558 ms | 1.862 ms | 45.41x |
| UMAP fitting | 2,994.209 ms | 197.721 ms | 15.14x |
| Exact t-SNE fitting | 613.978 ms | 366.360 ms | 1.68x |

The mixture rows time prediction on 512-by-128 matrices with four
components. Embedding rows time fitting 90-by-4 matrices: UMAP uses ten
neighbors and 100 epochs; t-SNE uses perplexity eight and 300 iterations,
including 75 exaggerated iterations. Embedding dimensions are two.

Mixture predictions agreed to better than `1e-8`. The buffered UMAP layout
and out-of-sample transforms agreed to `1e-12`, as did t-SNE coordinates
and cost histories. These comparisons accompany independent mathematical
and held-out tests; matching an earlier implementation alone is not the
correctness oracle.

The mixed NNLS case shows the limitation of the fast path: rows with a
feasible unconstrained optimum can share one solve; constrained rows still
need active-set work. There was little gain for the mixed batch. Neither
that optimization nor requesting `parfor` promises a speedup for every
dataset.

Profiling identified repeated small active-set solves, scalar random draws
and redundant objective evaluations. The resulting changes reuse a fitted
CLS projector, batch feasible NNLS columns, buffer private-stream UMAP
draws and reuse the next t-SNE gradient. Constraint handling, random draw
order and validation boundaries are retained.

## Reproducing measurements

The source checkout includes the developer helper
`tools/benchmarkNativeModels.m`. Add `tools` to the MATLAB path and choose
a new report name:

```matlab
benchmarkNativeModels(Name="local_hardware");
```

It profiles and measures native fits and prediction separately,
and includes callable optional adapters as references. Inputs are generated
locally; licensed measurements are not required. The old/native reference
conventions are recorded rather than assuming numerical identity.
SVM scores are not probabilities. Retrieving a stored t-SNE embedding is
labelled as retrieval, not prediction on unseen samples.

Detailed local records are under `artifacts/native_models/benchmarks/`,
including `optimization_paired.json`, preserved source snapshots, profile
MAT files and named benchmark reports. These generated developer artifacts
are excluded from the installer. Benchmark inputs and tolerances are in the
source helper; the paired driver and preserved pre-optimization sources
remain in the local artifacts for this measurement.

UMAP uses exact neighbor search and t-SNE uses an exact quadratic objective.
Their timings do not establish scalability parity with approximate-neighbor,
Barnes-Hut, FFT or compiled implementations. See the implementation and
memory boundaries in [Native models](NATIVE_MODELS.md).

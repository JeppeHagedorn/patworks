# Native PCA and PLS Bootstrap Uncertainty (`v0.18.0`)

PATworks provides native bootstrap and delete-unit jackknife inference for
`PCA` and `PLS` (`IKPLS`, `SIMPLS`, and `DSPLS` solvers) without
external vendor toolboxes, DataSet classes, Statistics and Machine Learning
Toolbox, Python, or network access. Optional Parallel Computing Toolbox (`PCT`)
accelerates independent replicate and jackknife fits automatically while
preserving bit-identical `mrg32k3a` substream results across worker counts.

The implementation retains original University of Copenhagen (KU) Chemometrics
and Rasmus Bro group lineage, BCa subspace-alignment conventions, and cited
chemometric and statistical bootstrap literature; see
[the KU provenance notice](../third_party/KU_PROVENANCE_NOTICE.md).

---

## Fit Fresh Unfitted Templates

`bootstrapPCA` and `bootstrapPLS` accept an **unfitted** native model, an
unfitted feature-identity `patworks.Pipeline` ending in `PCA` or
`PLS`, or a positive integer component count:

```matlab
pcaTemplate = patworks.Pipeline({ ...
    patworks.preprocessing.StandardScaler(), ...
    patworks.decomposition.PCA(NumComponents=3)});
[pcaCI,pcaModel] = patworks.modelSelection.bootstrapPCA(pcaTemplate,X, ...
    NumBootstraps=500,Method="bca",RandomState=19,NJobs="auto");

plsTemplate = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Derivative=1), ...
    patworks.regression.PLS(NumComponents=3,Scale=false)});
[plsCI,plsModel] = patworks.modelSelection.bootstrapPLS(plsTemplate,X,Y, ...
    NumBootstraps=500,Quantities=["loadings","weights","reg","vip","scores"], ...
    QueryX=Xtest,RandomState=19,NJobs="auto");
```

- **Second output (`pcaModel` / `plsModel`):** Freshly fitted full-data
  reference model (`value` object). Already-fitted input templates are rejected
  so every reference, bootstrap, and jackknife draw recalibrates preprocessing
  from scratch without leakage.
- **Integer shorthand:** `bootstrapPCA(3, X, ...)` builds centered 3-PC `PCA`;
  `bootstrapPLS(3, X, Y, ...)` builds centered 3-LV `PLS(Scale=false)`.
- **Feature-identity preprocessing:** Native spectral baselines, scatter
  corrections, derivatives, smoothers, scalers, and nuisance orthogonalizers
  (`DirectOrthogonalization`, `EPO`, `OPLSFilter`, `OSC`, `GLSW`) inside a `Pipeline` are recalibrated per
  draw. Nested pipelines and latent-coordinate preprocessors (`PCA`, `UMAP`,
  `TSNE`) are rejected; replicates that alter feature identities or ordering
  fail explicitly rather than averaging mismatched channels.

---

## Resampling Regimes (`Resample`)

Choose the resampling unit that matches the physical dependence and error
structure of the calibration campaign:

| `Resample` | Supported In | Options | Statistical & Physical Role |
| :--- | :--- | :--- | :--- |
| `"samples"` *(default)* | `bootstrapPCA`, `bootstrapPLS` | — | Draws $n$ calibration rows with replacement; pairs with delete-1 jackknife for `BCa`. Assumes independently exchangeable rows. |
| `"groups"` | `bootstrapPCA`, `bootstrapPLS` | `Groups=G` | Draws whole specimens, vials, or batches with replacement (concatenating all member scans per draw); pairs with delete-group jackknife. |
| `"moving-block"` | `bootstrapPCA`, `bootstrapPLS` | `BlockLength=L` *(default $\max(2,\lfloor n^{1/3}\rfloor)$)* | Circular moving-block bootstrap of contiguous length-$L$ scan windows plus non-overlapping block-deletion jackknife for serially autocorrelated inline PAT streams. |
| `"wild-rademacher"` | `bootstrapPLS` | Optional `Groups=G` | Fixed-design wild residual bootstrap ($y^{*(b)} = \hat{y} + v^{(b)} \odot e$, $v_g \in \{-1,+1\}$ w.p. $1/2$) for heteroscedastic symmetric reference noise; `Groups` applies cluster-wild multipliers per batch/specimen. |
| `"wild-mammen"` | `bootstrapPLS` | Optional `Groups=G` | Two-point asymmetric Mammen multipliers ($v_g \in \{-\frac{\sqrt{5}-1}{2}, \frac{\sqrt{5}+1}{2}\}$ matching $\mathbb{E}[v]=0$, $\mathbb{E}[v^2]=1$, $\mathbb{E}[v^3]=1$) for heteroscedastic and skewed reference assay errors. |

```matlab
% Autocorrelated inline PAT stream (moving-block bootstrap + block jackknife)
blockCI = patworks.modelSelection.bootstrapPLS(plsTemplate,X,Y, ...
    Resample="moving-block",BlockLength=6,NumBootstraps=500, ...
    Method="bca",RandomState=31,NJobs="auto");

% Heteroscedastic / cluster-correlated reference noise (cluster-wild Mammen)
wildCI = patworks.modelSelection.bootstrapPLS(plsTemplate,X,Y, ...
    Resample="wild-mammen",Groups=batchIDs,NumBootstraps=500, ...
    Method="percentile",RandomState=32,NJobs="auto");
```

### Reproducible Parallel Substreams & Metadata

- Draw $b$ uses `RandStream('mrg32k3a', 'Seed', RandomState)` with deterministic
  `Substream` indexing (`RandomState` defaults to `0`). Replicate fits and
  results are identical regardless of `NJobs` (`1` vs. parallel workers), and
  the caller's global `RandStream` handle and state are restored via `onCleanup`.
- `Metadata` (e.g., `XAxis`, `XAxisUnits`, `FeatureNames`) remains static across
  fits. `SampleMetadata` fields must have one row per training observation and
  are sliced alongside bootstrap, jackknife, and OOB indices.

---

## Pointwise Intervals & Simultaneous `sup-t` Confidence Bands

### Pointwise Methods (`Method`)

| `Method` | Definition |
| :--- | :--- |
| `"bca"` *(default)* | Bias-corrected and accelerated quantiles using delete-unit/group/block jackknife skewness |
| `"bc"` | Bias-corrected bootstrap quantiles without jackknife acceleration |
| `"percentile"` | Empirical Type-7 lower/upper bootstrap quantiles |
| `"basic"` | Pivotal reflected quantiles, $2\hat{\theta} - q_{1-\alpha/2}^*, \; 2\hat{\theta} - q_{\alpha/2}^*$ |

- `Confidence` defaults to `0.95`; `NumBootstraps` defaults to `500` (minimum `50`).
- `Jackknife="auto"` runs delete-unit/group/block fits when at most `2,000`
  resampling units exist; `"on"` forces jackknife execution and `"off"`
  disables it (reporting explicit fallback from `"bca"` to `"bc"` in
  `RequestedMethod`, `Method`, and `MethodFallback`).
- Pointwise intervals (`Lower`, `Upper`) are conditional on the fixed component
  count and template specification; they do not rerun outer hyperparameter or
  LV selection.

### Simultaneous Studentized `sup-t` Bands (`BandType="simultaneous"`)

Screening $p = 500\text{--}2000$ spectral channels with pointwise 95% intervals
inflates family-wise false discoveries across wavelengths. Every 2-D quantity
block (`Loadings`, `Weights`, `RegressionCoefficients`, `VIP`, `Scores`)
therefore also computes **zero-extra-fit simultaneous studentized `sup-t`
bands** directly from the bootstrap tensor:

$$t_{\max}^{(b)} = \max_{j \in \mathcal{A}} \frac{|\hat{\theta}_j^{*(b)} - \hat{\theta}_j|}{\hat{\sigma}_j^*}, \qquad c_{1-\alpha} = Q_{1-\alpha}\!\left(\{t_{\max}^{(b)}\}_{b=1}^{B_{\text{valid}}}\right)$$

$$\text{SimultaneousBand}_j = \hat{\theta}_j \pm c_{1-\alpha}\,\hat{\sigma}_j^*$$

- Stored in `SimultaneousLower`, `SimultaneousUpper`, and per-component
  `SimultaneousCriticalValue` on each quantity struct.
- Encloses the entire spectral curve simultaneously at nominal level
  `Confidence` across all active channels $\mathcal{A}$, without extra model refits.

### Failure Accounting & Memory Budget

Failed replicate draws (e.g., rank deficiency under small group counts) are
recorded in `NumValid`, `NumFailed`, and `Diagnostics` without hidden retry
replacement; `>5%` failed replicates emits `patworks:bootstrap:FailedReplicates`.
`MaxMemoryMB` (default `512`) bounds estimated draw, replicate, and jackknife
array allocations before execution.

---

## Out-of-Bag (`OOBPrediction`) & `QueryX` Jackknife+-after-Bootstrap (`JaB+`)

For non-wild `bootstrapPLS` runs (`"samples"`, `"groups"`, `"moving-block"`),
each replicate draw leaves roughly $e^{-1} \approx 36.8\%$ of resampling units
out-of-bag:

1. **`result.OOBPrediction` (always populated for non-wild PLS):**
   Aggregates out-of-bag predictions across draws excluding training row $i$,
   reporting `Mean`, `Median`, empirical `Lower`/`Upper` quantiles,
   `OOBResiduals` ($y_i - \tilde{\mu}_{-i}(x_i)$), `OOBCounts`, and `RMSE`.
2. **`result.QueryPrediction` (`QueryX` + optional `QueryMetadata`):**
   Computes finite-sample **Jackknife+-after-Bootstrap (`JaB+`)** prediction
   intervals (Kim, Xu & Barber 2020) for new spectra `QueryX` without holding
   out a separate calibration split:
   - For each training observation $i$, aggregates median query predictions
     $\tilde{\mu}_{-i}(x_{\text{new}})$ over all bootstrap draws in which row $i$
     was out-of-bag, then combines $\tilde{\mu}_{-i}(x_{\text{new}}) \pm |y_i - \tilde{\mu}_{-i}(x_i)|$
     at finite-sample order statistics $\lfloor \alpha(n_{\text{act}}+1)\rfloor$
     and $\lceil (1-\alpha)(n_{\text{act}}+1)\rceil$.
   - Retains **all $n$ calibration samples** for model fitting (valuable in
     small-sample PAT campaigns such as $n=40$ where split-conformal holdout
     sacrifices calibration degrees of freedom and yields coarse quantile ranks).
   - Reports `Nominal` (full-model point prediction), `BootstrapMean`, `Lower`,
     `Upper`, `Confidence`, and `Method="jackknife-plus-after-bootstrap"`.
   - Like split-conformal intervals (`SplitConformalRegressor`), formal marginal
     coverage relies on exchangeable resampling units between training and query
     cohorts; use `Resample="groups"` when replicate scans belong to specimens.

---

## Quantities, Subspace Alignment & Score Limits

- **PCA defaults:** `Quantities=["loadings","scores"]` (`ExtraComponents=1`
  fits one extra axis per draw when rank allows before matching).
- **PLS defaults:** `Quantities=["loadings","weights","reg","vip"]` (include
  `"scores"` when sample score intervals are needed).
- **Rotation invariance of `RegressionCoefficients` and `VIP`:** Both are
  extracted from each unaligned fit before sign/permutation or Procrustes
  subspace alignment, so axis reflections or rotations never alter regression
  coefficients or response-specific VIP.
- **Alignment (`Alignment`):** `"correlation"` (greedy absolute Pearson matching
  + sign reflection), `"procrustes"` (orthogonal or proper rotation when
  `AllowReflection=false`, controlled by `ProcrustesMode="scores"|"loadings"|"both"`),
  or `"none"`.
- **In-bag `Scores`:** Preserves original row indices (`SampleIndices`),
  counting repeated in-bag appearances (`ValidCounts`) separately from distinct
  containing replicates (`InclusionReplicateCounts`). `ScoreGlobalLimits`
  (`"pooled-percentile"`) and `ScoreAsymptoticLimits` (`t`-scaled) remain
  descriptive reference limits rather than simultaneous score confidence bands.

---

## Interactive R2026b Visualization (`plotBootstrapCI`)

```matlab
% Simultaneous sup-t band for PLS regression coefficients
hReg = patworks.plotting.plotBootstrapCI(plsCI,"reg",1, ...
    BandType="simultaneous");

% Pointwise BCa VIP interval with Threshold=1 classification markers
hVIP = patworks.plotting.plotBootstrapCI(plsCI,"vip",1, ...
    BandType="pointwise",Style="band");
```

- `BandType="pointwise"` *(default)* plots `Lower`/`Upper`;
  `BandType="simultaneous"` plots `SimultaneousLower`/`SimultaneousUpper` and
  annotates the title with `"Simultaneous sup-t"`.
- `Style="band"` preserves `NaN` interval gaps; `Style="errorbar"` centers bars
  on the actual interval even when asymmetric or bias-corrected.
- For `VIP` (`Threshold=1` by default), filled `tab10` red markers highlight
  channels whose lower bound exceeds the threshold (especially informative with
  `BandType="simultaneous"`), while open markers indicate point estimates above
  threshold whose confidence band crosses it.
- Uses PATworks R2026b light theme, `tab10` + `Viridis` palettes, `Helvetica`
  typography, tight spectral limits, and hover `DataTip` bounds without mutating
  `groot`.

---

## References

- Efron, B. (1987). [Better Bootstrap Confidence Intervals](https://doi.org/10.1080/01621459.1987.10478410). *Journal of the American Statistical Association*, 82(397), 171–185.
- Künsch, H. R. (1989). [The Jackknife and the Bootstrap for General Stationary Observations](https://doi.org/10.1214/aos/1176347265). *The Annals of Statistics*, 17(3), 1217–1241.
- Mammen, E. (1993). [Bootstrap and Wild Bootstrap for High Dimensional Linear Models](https://doi.org/10.1214/aos/1176349025). *The Annals of Statistics*, 21(1), 255–285.
- Babamoradi, H., van den Berg, F., & Rinnan, Å. (2013). [Bootstrap based confidence limits in principal component analysis — A case study](https://doi.org/10.1016/j.chemolab.2012.10.007). *Chemometrics and Intelligent Laboratory Systems*, 120, 97–105.
- Kim, B., Xu, C., & Barber, R. F. (2020). Predictive Inference Is Free with the Jackknife+-after-Bootstrap. *Advances in Neural Information Processing Systems (NeurIPS)*, 33, 4138–4149.

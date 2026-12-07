# Maps keep neighbours, not distances

**The idea.** UMAP and t-SNE draw a two-dimensional map in which every
sample sits next to its nearest neighbours in the spectra. They do not try
to keep anything else: how far apart two groups are, how large a group is,
or how dense it looks. PCA scores are the opposite trade: distances are
honest (a linear projection), but samples that differ in many small ways
pile up on top of each other. So use PCA to ask *how different*, and a
neighbour map to ask *who belongs with whom*. Score a map with
trustworthiness, which needs no labels, rather than by how clean it looks.

## See it

Two groups of 100 samples in five variables: one tight, one ten times as
spread out, and far apart.

```matlab
stream = RandStream("mt19937ar", "Seed", 4);
tight = randn(stream, 100, 5);
loose = 10 * randn(stream, 100, 5) + 60;
X = [tight; loose];
group = [repmat("tight", 100, 1); repmat("loose", 100, 1)];

pcaModel = fit(patworks.decomposition.PCA(NumComponents=2), X);
tsne = fit(patworks.decomposition.TSNE(Perplexity=30, Seed=1, NJobs=1), X);

spread = @(Z, g) mean(std(Z(group == g, :), 0, 1));
dataRatio = spread(X, "loose") / spread(X, "tight");
pcaRatio = spread(pcaModel.XScores, "loose") / spread(pcaModel.XScores, "tight");
mapRatio = spread(tsne.Embedding, "loose") / spread(tsne.Embedding, "tight");
fprintf("Spread of loose / tight: data %.1f, PCA %.1f, t-SNE %.1f\n", dataRatio, pcaRatio, mapRatio);

[t, details] = patworks.metrics.trustworthiness(X, tsne, NumNeighbors=10);
fprintf("t-SNE trustworthiness %.2f, continuity %.2f (a random map: about 0.5)\n", ...
    t, details.Continuity);
```

The PCA scores keep the tenfold difference in spread. The t-SNE map draws
the two groups at about the same size, because it gives every sample about
the same number of close neighbours whatever the density. Yet the map is
trustworthy, well above the 0.5 of a random map: a sample's neighbours in
the map really are its neighbours in the data. The map is right about
membership and wrong about size, by design.

## When to use one

1. **Start with PCA.** Scores, loadings, T² and Q tell you how large the main
   sources of variation are and which wavelengths carry them. If the scores
   plot already shows the groups, stop there.
2. **Reach for UMAP or t-SNE when the PCA scores are crowded:** many samples
   overlap in the first components, you suspect groups or a curved
   trajectory that no single pair of components shows, or the differences
   that matter are spread over many small components.
3. **Read only membership from the map.** Which samples gather together,
   which sit on their own, whether a colour (a reference value, a batch, an
   instrument) changes smoothly across a region. Go back to PCA or the
   spectra for how different groups are.
4. **Not for prediction.** t-SNE cannot place a new sample at all. UMAP can,
   and can be a `Pipeline` step fitted inside each fold, but a neighbour map
   in front of a model rarely beats PLS scores and has no loadings to
   explain it.
5. **Not with very few samples.** With a few dozen samples there are too few
   neighbours for the map to show anything a PCA scores plot does not.

## Choosing the settings

| Setting | What it controls | Where to start | How to choose |
| --- | --- | --- | --- |
| Preprocessing | What "similar" means: both maps use Euclidean distance on the centred spectra | The preprocessing of your PLS model (derivative, SNV) | Raw NIR neighbours are decided by baseline and scatter. Fit the map on preprocessed spectra (a `Pipeline`) and colour it by what you want to see |
| Compression | Noise in the distances | Optional: PCA to 10–50 components first | Removes noisy directions and speeds up large sets; keep enough components to hold the structure you care about |
| UMAP `NumNeighbors` | Local detail (small) or global shape (large) | 15 | Try 5, 15 and 50. Fewer than the size of the smallest group you hope to see |
| UMAP `MinDist` | How tightly points pack in the drawing | 0.1 | Cosmetic: it changes the look, not who is next to whom. Raise it if points pile up |
| t-SNE `Perplexity` | Roughly the number of neighbours each point keeps | 30 | Try 5 to 50 (always below the number of samples). Small values break groups into islands |
| t-SNE `LearningRate` | Step size | 200 | Enough for hundreds of samples; for many thousands raise it (published advice is about n/12) |
| `Seed` | The random start | Any fixed value | Refit with two or three seeds: structure that survives is real, the rest is layout |
| `Initialization` | Where the layout starts | `"pca"` (t-SNE), `"spectral"` (UMAP) | Keep the default: a structured start keeps more of the global arrangement than a random one |

## How to check a map

- **Trustworthiness and continuity** (`patworks.metrics.trustworthiness`)
  for each setting you try. Trustworthiness falls when the map puts
  unrelated samples together; continuity falls when it tears true
  neighbours apart, which is how spurious islands show up. Prefer the
  setting where both are high, and compare at the neighbourhood size you
  care about (`NumNeighbors=[5 10 20]` gives one score each).
- **Stability.** A cluster that appears at every setting and seed is more
  believable than one that appears at a single setting.
- **Purity, when you have labels.** `patworks.plot.embedding` with
  `ColorBy` reports the share of each sample's neighbours in the map that
  share its label, and what chance would give.
- **Back to the spectra.** Average the spectra of a cluster and compare them:
  a cluster that has no visible spectral difference is a layout artefact
  until shown otherwise.

## What goes wrong otherwise

- **Reading distances.** Two clusters far apart in a t-SNE map need not be
  more different than two that touch; the gap depends on the perplexity and
  the seed.
- **Reading sizes and densities.** A large, diffuse cluster may be a tight
  group in the data, as in the example above.
- **Tuning until it looks good.** The cleanest-looking map is the one with
  the most islands, which is the classic t-SNE artefact at small
  perplexity. Choose the setting by trustworthiness and stability, not by
  eye.
- **Fitting on all samples, then validating with the map.** Like any step
  that learns from data, a UMAP that feeds a model must be fitted inside
  each training fold ([Leakage](LEAKAGE.md)).

<details>
<summary>How trustworthiness is computed</summary>

For each sample i, rank all other samples by their distance to i in the
data: r(i, j) is the position of j (1 = nearest). Let U(i) be the samples
among the k nearest of i in the map that are *not* among its k nearest in
the data. Then (Venna and Kaski 2001)

T(k) = 1 − 2 / (n k (2n − 3k − 1)) · Σᵢ Σ_{j ∈ U(i)} (r(i, j) − k)

so a false neighbour costs how far down the true list it was. The
normalisation puts a perfect map at 1 and a random one at about
(n − k)/(2n − 3k − 1), close to 0.5. Continuity swaps the roles of the data
and the map: true neighbours that the map moved away (Venna and Kaski 2006).

</details>

## In PATworks

- `patworks.decomposition.UMAP` (`transform` places new samples on the
  training map) and `patworks.decomposition.TSNE` (training samples only).
- `patworks.metrics.trustworthiness` scores a map, from its coordinates or
  the fitted object.
- `patworks.plot.embedding` draws a map, with purity when coloured by
  groups and `ShowReference=true` to show new samples on a UMAP map.
- The [exploring with embeddings](../../examples/learn/exploringWithEmbeddings.m)
  Learn lesson compares PCA, UMAP and t-SNE on corn and iris and sweeps the
  settings.

## Further reading

- [Models](../MODELS.md#explore-pca-umap-and-t-sne) guide.
- McInnes L., Healy J., Melville J. (2018). UMAP: Uniform Manifold
  Approximation and Projection for Dimension Reduction. arXiv:1802.03426.
- van der Maaten L., Hinton G. (2008). Visualizing data using t-SNE.
  *Journal of Machine Learning Research* 9, 2579–2605.
- Wattenberg M., Viégas F., Johnson I. (2016). How to use t-SNE effectively.
  *Distill*. doi:10.23915/distill.00002.
- Kobak D., Berens P. (2019). The art of using t-SNE for single-cell
  transcriptomics. *Nature Communications* 10, 5416.
- Belkina A. C. et al. (2019). Automated optimized parameters for
  t-distributed stochastic neighbor embedding improve visualization and
  analysis of large datasets. *Nature Communications* 10, 5415.
- Venna J., Kaski S. (2001). Neighborhood preservation in nonlinear
  projection methods: an experimental study. *ICANN 2001*, Lecture Notes in
  Computer Science 2130, 485–491.
- Venna J., Kaski S. (2006). Local multidimensional scaling. *Neural
  Networks* 19, 889–899.

# Decomposition

`patworks.decomposition`: Summarise and explore spectra: PCA and its robust, sparse and rotated forms, MCR, maps and autoencoders.

Guides: [Choosing a model](../MODELS.md).

Each name links to its source, whose help text has the full description, the options and an example; in MATLAB, `help patworks.decomposition.<name>` shows the same.

| Name | Kind | What it does | Options |
| --- | --- | --- | --- |
| [`Autoencoder`](../../+patworks/+decomposition/Autoencoder.m) | class | Nonlinear compression of spectra with a neural network | `LatentDimension`, `EncoderSizes`, `DecoderSizes`, `Denoising`, `Activation`, `Dropout`, `BatchNorm`, `Optimizer`, and 13 more |
| [`ConvAutoencoder`](../../+patworks/+decomposition/ConvAutoencoder.m) | class | Compress spectra with a 1-D convolutional autoencoder | `LatentDimension`, `ConvFilters`, `KernelSizes`, `PoolSizes`, `Pooling`, `Upsampling`, `DenseSizes`, `Denoising`, and 17 more |
| [`KernelPCA`](../../+patworks/+decomposition/KernelPCA.m) | class | Nonlinear principal components from a kernel matrix | `NumComponents`, `Kernel`, `KernelScale`, `Degree`, `Offset`, `Scale` |
| [`MCR`](../../+patworks/+decomposition/MCR.m) | class | Resolve pure spectra and concentrations from mixture spectra (MCR-ALS) | `NumComponents`, `ConcentrationNonnegative`, `SpectrumNonnegative`, `Closure`, `ClosureTotal`, `KnownSpectra`, `InitialSpectra`, `NumStarts`, and 4 more |
| [`orthomax`](../../+patworks/+decomposition/orthomax.m) | function | Rotate loadings (varimax and related) so components are easier to read | `Method`, `Gamma`, `Normalize`, `Tolerance`, `MaxIterations` |
| [`PCA`](../../+patworks/+decomposition/PCA.m) | class | Principal component analysis: summarise spectra by a few scores | `NumComponents`, `Whiten`, `Solver`, `Seed`, `Oversamples`, `PowerIterations`, `StoreCovariance`, `MissingX`, and 2 more |
| [`RobustPCA`](../../+patworks/+decomposition/RobustPCA.m) | class | PCA that is not pulled by outlying samples (ROBPCA) | `NumComponents`, `Alpha`, `Confidence`, `NumTrials`, `Seed`, `UseMCD` |
| [`RotatedPCA`](../../+patworks/+decomposition/RotatedPCA.m) | class | PCA with components rotated (varimax) to be easier to read | `NumComponents`, `Method`, `Gamma`, `Normalize`, `Tolerance`, `MaxIterations`, `NJobs` |
| [`RotatedPredictor`](../../+patworks/+decomposition/RotatedPredictor.m) | class | Rotate the latent variables of a fitted PLS, PCR or PLS-DA model | `RotationInfo` |
| [`SparsePCA`](../../+patworks/+decomposition/SparsePCA.m) | class | PCA whose loadings are zero outside a few variables | `NumComponents`, `L1Bound`, `Algorithm`, `Nonnegative`, `OrthogonalScores`, `Center`, `Scale`, `InitialLoadings`, and 3 more |
| [`TSNE`](../../+patworks/+decomposition/TSNE.m) | class | Two-dimensional map of the samples that keeps neighbours together (t-SNE) | `Perplexity`, `NumComponents`, `Standardize`, `Initialization`, `Seed`, `MaxIterations`, `LearningRate`, `EarlyExaggeration`, and 5 more |
| [`UMAP`](../../+patworks/+decomposition/UMAP.m) | class | Two-dimensional map of the samples that can also place new samples | `NumNeighbors`, `MinDist`, `Spread`, `NumComponents`, `Standardize`, `Initialization`, `Seed`, `MaxIterations`, and 8 more |

---

Generated from the help text by `tools/methodCatalogue.py`; edit the help text or `tools/methodCatalogue.json`, not this page.

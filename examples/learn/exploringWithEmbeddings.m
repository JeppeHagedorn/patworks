%[text] # Exploring with embeddings: when to use UMAP and t-SNE, and how to set them
%[text] PCA draws the directions of largest variance, so its scores plot keeps distances honest: far apart means spectrally different. UMAP and t-SNE do something else: they place every sample next to its nearest spectral neighbours and let the rest of the map fall where it may. That makes groups easy to see, but it also makes it easy to read things into the map that are not there. This sheet shows when a map is worth making, how preprocessing and the two main settings (UMAP's number of neighbours, t-SNE's perplexity) change it, how to score a map without labels, and what must *not* be read from it. The background is in the concept page [Maps keep neighbours, not distances](../../docs/concepts/EMBEDDINGS.md).
%[text] Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research), 80 corn samples measured on three NIR instruments (m5, mp5, mp6), 700 wavelengths from 1100 to 2498 nm; and Fisher's iris measurements (Anderson 1935, Fisher 1936), 150 flowers of three species with four size features.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. PCA first: the largest differences
%[text] Start every exploration with PCA. Reach for a neighbour map only when the scores plot is crowded: many samples overlap, you suspect groups or a curved trajectory that no pair of components shows, or the differences that matter are spread over many small components.
%[text] The three instruments measured the same 80 samples, so any grouping by instrument in a scores plot is an instrument effect, not chemistry. PCA on the raw, centred spectra shows how large that effect is compared with the sample-to-sample variation; the axis labels give the share of variance on each component.
corn = patworks.datasets.load("corn");
pcaModel = fit(patworks.decomposition.PCA(NumComponents=2), corn);
pcaPlot = patworks.plot.scores(pcaModel, corn, ColorBy="Instrument");
%[text] Two numbers score a map. **Neighbourhood purity** needs labels: for each sample, the share of its 5 nearest neighbours *in the map* that belong to the same group, averaged over samples (with three equal groups, chance is about 0.33). **Trustworthiness** needs none: are a sample's 10 nearest neighbours in the map also among its nearest in the spectra? A perfect map scores 1, a random one about 0.5.
pcaPurity = mapPurity(pcaModel.XScores, corn.Samples.Instrument);
pcaTrust = patworks.metrics.trustworthiness(corn, pcaModel.XScores, NumNeighbors=10);
fprintf("PCA scores: instrument purity %.2f, trustworthiness %.3f\n", pcaPurity, pcaTrust);
%%
%[text] ## 2. UMAP: who are each sample's neighbours?
%[text] UMAP builds a graph of each spectrum's 15 nearest neighbours (Euclidean distance in all 700 channels) and lays the graph out in two dimensions. `Seed` fixes the random parts of the layout so the map is reproducible; `NJobs=1` keeps the run serial.
umap = fit(patworks.decomposition.UMAP(NumNeighbors=15, Seed=7, NJobs=1), corn);
umapPlot = patworks.plot.embedding(umap, corn, ColorBy="Instrument");
umapTrust = patworks.metrics.trustworthiness(corn, umap, NumNeighbors=10);
fprintf("UMAP: instrument purity %.2f, trustworthiness %.3f\n", umapPlot.Info.Purity, umapTrust);
%[text] Compare both numbers with PCA. A higher purity says the instruments form separate *neighbourhoods*: a spectrum's closest relatives were measured on the same instrument. It does not say the instruments are further apart than in PCA; UMAP has no notion of "further". Trustworthiness answers a different question, whether the map's neighbours are real ones, and a two-component PCA can score well on it when two components hold nearly all the variance. A map can separate groups and still be less faithful than PCA, or the other way round.
%%
%[text] ## 3. Preprocessing decides what "neighbour" means
%[text] Both maps measure Euclidean distance on the centred spectra, so whatever dominates the spectra dominates the neighbourhoods. In raw NIR spectra that is usually baseline offset and scatter. Fit the map on the spectra your model would see: here SNV, which removes each spectrum's offset and scale. Trustworthiness is then measured against the SNV spectra, the data the map was made from.
cornSNV = patworks.preprocessing.SNV().fitTransform(corn);
umapSNV = fit(patworks.decomposition.UMAP(NumNeighbors=15, Seed=7, NJobs=1), cornSNV);
snvPlot = patworks.plot.embedding(umapSNV, cornSNV, ColorBy="moisture", ...
    Title="UMAP map of SNV corn spectra");
snvPurity = mapPurity(umapSNV.Embedding, corn.Samples.Instrument);
fprintf("UMAP after SNV: instrument purity %.2f (raw %.2f)\n", snvPurity, umapPlot.Info.Purity);
moisturePlot = patworks.plot.embedding(umap, corn, ColorBy="moisture");
%[text] Compare the two moisture maps. A smooth colour gradient across a region means moisture is part of what makes spectra similar; a speckled region means the neighbourhoods are dominated by something else (baseline, scatter, other constituents).
%[text] The instrument purity *rises* after SNV. That is not a contradiction: SNV removes each spectrum's offset and scale, which vary from sample to sample on every instrument, so what is left to decide the neighbourhoods is mostly the instruments' differences in band shape. Preprocessing changes which differences the map shows; choose it for the question you are asking, here moisture, not for the cleanest separation.
%%
%[text] ## 4. UMAP's settings: number of neighbours and minimum distance
%[text] `NumNeighbors` is the main setting: few neighbours show local detail and can split a group into islands, many show the global arrangement and can merge groups. Fit three values and score each map. `MinDist` only changes how tightly points pack in the drawing, so it should hardly move the scores; the last line checks that.
neighbourCounts = [5; 15; 50];
trust = zeros(3, 1);
continuity = zeros(3, 1);
instrumentPurity = zeros(3, 1);
for k = 1:3
    sweepMap = fit(patworks.decomposition.UMAP(NumNeighbors=neighbourCounts(k), Seed=7, NJobs=1), cornSNV);
    [trust(k), sweepDetails] = patworks.metrics.trustworthiness(cornSNV, sweepMap, NumNeighbors=10);
    continuity(k) = sweepDetails.Continuity;
    instrumentPurity(k) = mapPurity(sweepMap.Embedding, corn.Samples.Instrument);
end
umapSweep = table(neighbourCounts, trust, continuity, instrumentPurity, ...
    'VariableNames', ["NumNeighbors", "Trustworthiness", "Continuity", "InstrumentPurity"])
packed = fit(patworks.decomposition.UMAP(NumNeighbors=15, MinDist=0.5, Seed=7, NJobs=1), cornSNV);
packedTrust = patworks.metrics.trustworthiness(cornSNV, packed, NumNeighbors=10);
fprintf("MinDist 0.5: trustworthiness %.3f (MinDist 0.1: %.3f)\n", packedTrust, trust(2));
%[text] Read the table row by row. Trustworthiness falls when the map puts unrelated spectra together; continuity falls when it tears true neighbours apart, which is how spurious islands show up. Prefer the setting where both are high, and use purity only to describe the result, not to choose it: choosing the setting that separates the instruments best would build the answer into the map.
%%
%[text] ## 5. t-SNE and its perplexity
%[text] t-SNE matches neighbour probabilities instead of a neighbour graph. Its *perplexity* is roughly the number of neighbours each point tries to keep: small values favour tight local clumps, large values a more global picture, and it must stay below the number of samples. The iris data make the effect easy to see, because one species (setosa) is clearly different and the other two overlap. Two perplexities are drawn; both maps start from the PCA layout, so they are reproducible.
iris = patworks.datasets.load("iris");
species = iris.Samples.Class;
tsneSmall = fit(patworks.decomposition.TSNE(Perplexity=5, Seed=1, NJobs=1), iris);
smallPlot = patworks.plot.embedding(tsneSmall, iris, ColorBy=species, ...
    Title="t-SNE map of iris, perplexity 5");
tsneLarge = fit(patworks.decomposition.TSNE(Perplexity=40, Seed=1, NJobs=1), iris);
largePlot = patworks.plot.embedding(tsneLarge, iris, ColorBy=species, ...
    Title="t-SNE map of iris, perplexity 40");
%[text] Look at versicolor and virginica: does the small perplexity break them into several islands that are not there in the data? Islands at low perplexity are the classic t-SNE artefact. The scores of a sweep show it without looking: compare the continuity at perplexity 5 with the larger values.
perplexities = [5; 15; 30; 40; 50];
tsneTrust = zeros(5, 1);
tsneContinuity = zeros(5, 1);
speciesPurity = zeros(5, 1);
for k = 1:5
    sweepMap = fit(patworks.decomposition.TSNE(Perplexity=perplexities(k), Seed=1, NJobs=1), iris);
    [tsneTrust(k), sweepDetails] = patworks.metrics.trustworthiness(iris, sweepMap, NumNeighbors=10);
    tsneContinuity(k) = sweepDetails.Continuity;
    speciesPurity(k) = mapPurity(sweepMap.Embedding, species);
end
tsneSweep = table(perplexities, tsneTrust, tsneContinuity, speciesPurity, ...
    'VariableNames', ["Perplexity", "Trustworthiness", "Continuity", "SpeciesPurity"])
%[text] Values between 5 and 50 are the usual range; 30 is a sound start for a few hundred samples. With many thousands of samples, raise `LearningRate` as well (published advice is about n/12): the default of 200 is too small for large maps to settle.
%%
%[text] ## 6. What must not be read from the map
%[text] Neighbour embeddings preserve *who is next to whom*. They do not preserve how far apart groups are, how big a group is or how dense it looks. The table makes this concrete. For each map it gives the purity, and the ratio of two between-species distances: setosa to versicolor, divided by versicolor to virginica (centroid to centroid). In PCA the ratio approximately follows the distances in the four measured features. The last two rows are t-SNE runs at perplexity 40 started from a *random* layout with two different seeds.
pcaIris = fit(patworks.decomposition.PCA(NumComponents=2), iris);
seedA = fit(patworks.decomposition.TSNE(Perplexity=40, Initialization="random", Seed=1, NJobs=1), iris);
seedB = fit(patworks.decomposition.TSNE(Perplexity=40, Initialization="random", Seed=2, NJobs=1), iris);
maps = {pcaIris.XScores, tsneSmall.Embedding, tsneLarge.Embedding, seedA.Embedding, seedB.Embedding};
mapNames = ["PCA"; "t-SNE, perplexity 5"; "t-SNE, perplexity 40"; ...
    "t-SNE, random start, seed 1"; "t-SNE, random start, seed 2"];
purity = zeros(numel(maps), 1);
ratio = zeros(numel(maps), 1);
for k = 1:numel(maps)
    coordinates = maps{k};
    purity(k) = mapPurity(coordinates, species);
    centroids = [mean(coordinates(species == "setosa", :), 1); ...
        mean(coordinates(species == "versicolor", :), 1); ...
        mean(coordinates(species == "virginica", :), 1)];
    ratio(k) = norm(centroids(1, :) - centroids(2, :)) / norm(centroids(2, :) - centroids(3, :));
end
table(mapNames, purity, ratio, 'VariableNames', ["Map", "Purity", "DistanceRatio"])
%[text] Purity, a neighbourhood property, stays similar across the t-SNE rows. The distance ratio does not: it moves with the perplexity and lands far from the PCA value, and seeds can move it as well (here the two random starts happen to agree), because t-SNE never tried to preserve it. Read cluster *membership* from an embedding, and go back to PCA (or the spectra) for *how different* groups are.
%[text] Two more practical limits:
%[text] - **t-SNE is transductive.** It optimises positions for the training samples only and has no way to place a new spectrum: a new sample means a new map. UMAP keeps its neighbour graph and can place new rows (`patworks.plot.embedding(umap, newRows, ShowReference=true)`).
%[text] - **Maps are not models.** An embedding has no residuals, no confidence limits and no loadings to say which wavelengths made two samples neighbours. Use it to look, then confirm with PCA, PLS-DA or the spectra themselves.
try
    patworks.plot.embedding(tsneLarge, iris.rows(1:10));
catch problem
    disp(problem.message)
end
learnResult = struct('Name', "exploringWithEmbeddings", 'Status', "passed", ...
    'Metrics', struct('CornSamples', corn.NumSamples, 'CornVariables', corn.NumVariables, ...
        'IrisSamples', iris.NumSamples, 'UMAPNeighbors', 15, ...
        'PCAInstrumentPurity', pcaPurity, 'UMAPInstrumentPurity', umapPlot.Info.Purity, ...
        'UMAPInstrumentChance', umapPlot.Info.ChancePurity, 'SNVInstrumentPurity', snvPurity, ...
        'PCATrustworthiness', pcaTrust, 'UMAPTrustworthiness', umapTrust, ...
        'UMAP15Trustworthiness', trust(2), 'TSNEPerplexity5Continuity', tsneContinuity(1), ...
        'TSNEPerplexity30Continuity', tsneContinuity(3), ...
        'TSNEPerplexity5Purity', smallPlot.Info.Purity, 'TSNEPerplexity40Purity', largePlot.Info.Purity, ...
        'PCASpeciesPurity', purity(1), 'PCADistanceRatio', ratio(1), ...
        'TSNEDistanceRatioSeed1', ratio(4), 'TSNEDistanceRatioSeed2', ratio(5)), ...
    'Figures', [pcaPlot.Figure, umapPlot.Figure, snvPlot.Figure, moisturePlot.Figure, ...
        smallPlot.Figure, largePlot.Figure]);
%%
%[text] ## Recap
%[text] - Start with PCA; make a neighbour map when the scores plot is crowded, and read only membership from it: UMAP and t-SNE do not preserve distances between groups, group sizes or densities.
%[text] - Preprocess before mapping: Euclidean distance on raw NIR spectra is dominated by baseline and scatter, so the map shows those unless SNV or a derivative removes them.
%[text] - Choose `NumNeighbors` and `Perplexity` by trustworthiness and continuity (`patworks.metrics.trustworthiness`), not by how clean the map looks; `MinDist` only changes the drawing, and a small perplexity can break a group into islands.
%[text] - t-SNE cannot place new samples, while UMAP can; neither map has residuals, limits or loadings, so confirm what it suggests with PCA, a model or the spectra.
%%
%[text] ## Try this
%[text] - Compress first: fit `patworks.Pipeline({patworks.preprocessing.SNV(), patworks.decomposition.PCA(NumComponents=20)})` to corn, map its scores with UMAP, and compare trustworthiness (against the scores) and the moisture colouring with section 3.
%[text] - Score the maps of section 4 at several neighbourhood sizes (`NumNeighbors=[5 10 30]` in `trustworthiness`). Does the best `NumNeighbors` setting depend on the size you score at?
%[text] - Fit UMAP on m5 and mp5 only and place the mp6 spectra on that map with `ShowReference=true`. Where do the mp6 samples land?

function value = mapPurity(coordinates, groups)
    % 5-nearest-neighbour group purity of the first two map coordinates,
    % computed by patworks.plot.embedding without showing its figure.
    h = patworks.plot.embedding(coordinates(:, 1:2), ColorBy=groups, Visible="off");
    value = h.Info.Purity;
    delete(h.Figure)
end

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---

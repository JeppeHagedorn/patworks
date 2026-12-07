%[text] # Exploring with embeddings: what UMAP and t-SNE show that PCA does not
%[text] PCA draws the directions of largest variance, so its scores plot keeps distances honest: far apart means spectrally different. UMAP and t-SNE do something else: they place every sample next to its nearest spectral neighbours and let the rest of the map fall where it may. That makes groups easy to see, but it also makes it easy to read things into the map that are not there. This sheet compares the three on two studies and ends with what must *not* be read from a neighbour embedding.
%[text] Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research), 80 corn samples measured on three NIR instruments (m5, mp5, mp6), 700 wavelengths from 1100 to 2498 nm; and Fisher's iris measurements (Anderson 1935, Fisher 1936), 150 flowers of three species with four size features.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. PCA: the largest differences first
%[text] The three instruments measured the same 80 samples, so any grouping by instrument in a scores plot is an instrument effect, not chemistry. PCA on the raw, centred spectra shows how large that effect is compared with the sample-to-sample variation; the axis labels give the share of variance on each component.
corn = patworks.datasets.load("corn");
pcaModel = fit(patworks.decomposition.PCA(NumComponents=2), corn);
pcaPlot = patworks.plot.scores(pcaModel, corn, ColorBy="Instrument");
%[text] Neighbourhood purity puts a number on "are the groups separated?": for each sample, the share of its 5 nearest neighbours *in the map* that belong to the same group, averaged over samples. With three equal groups, chance is about 0.33. The same measure is used for every map in this sheet.
pcaPurity = mapPurity(pcaModel.XScores, corn.Samples.Instrument);
fprintf("PCA scores: instrument purity %.2f\n", pcaPurity);
%%
%[text] ## 2. UMAP: who are each sample's neighbours?
%[text] UMAP builds a graph of each spectrum's 15 nearest neighbours (Euclidean distance in all 700 channels) and lays the graph out in two dimensions. `Seed` fixes the random parts of the layout so the map is reproducible; `NJobs=1` keeps the run serial.
umap = fit(patworks.decomposition.UMAP(NumNeighbors=15, Seed=7, NJobs=1), corn);
umapPlot = patworks.plot.embedding(umap, corn, ColorBy="Instrument");
%[text] Compare the purity on the card with the PCA value. A higher purity says the instruments form separate *neighbourhoods*: a spectrum's closest relatives were measured on the same instrument. It does not say the instruments are further apart than in PCA; UMAP has no notion of "further".
%[text] The same map coloured by the moisture reference asks a different question: inside each instrument's region, do neighbours have similar moisture? A smooth colour gradient across a region means moisture is part of what makes spectra similar; a speckled region means the neighbourhoods are dominated by something else (baseline, scatter, other constituents).
moisturePlot = patworks.plot.embedding(umap, corn, ColorBy="moisture");
%%
%[text] ## 3. t-SNE and its one important setting
%[text] t-SNE matches neighbour probabilities instead of a neighbour graph. Its *perplexity* is roughly the number of neighbours each point tries to keep: small values favour tight local clumps, large values a more global picture. The iris data make the effect easy to see, because one species (setosa) is clearly different and the other two overlap. Two perplexities are drawn; both maps start from the PCA layout, so they are reproducible.
iris = patworks.datasets.load("iris");
species = iris.Samples.Class;
tsneSmall = fit(patworks.decomposition.TSNE(Perplexity=5, Seed=1, NJobs=1), iris);
smallPlot = patworks.plot.embedding(tsneSmall, iris, ColorBy=species, ...
    Title="t-SNE map of iris, perplexity 5");
tsneLarge = fit(patworks.decomposition.TSNE(Perplexity=40, Seed=1, NJobs=1), iris);
largePlot = patworks.plot.embedding(tsneLarge, iris, ColorBy=species, ...
    Title="t-SNE map of iris, perplexity 40");
%[text] Look at versicolor and virginica: does the small perplexity break them into several islands that are not there in the data? Islands at low perplexity are the classic t-SNE artefact; a cluster that survives across perplexities is more believable than one that appears at a single setting.
%%
%[text] ## 4. What must not be read from the map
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
%[text] Purity, a neighbourhood property, should stay similar across the t-SNE rows; the distance ratio is free to change with the perplexity and the seed, because t-SNE never tried to preserve it. Read cluster *membership* from an embedding, and go back to PCA (or the spectra) for *how different* groups are.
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
        'UMAPInstrumentChance', umapPlot.Info.ChancePurity, ...
        'TSNEPerplexity5Purity', smallPlot.Info.Purity, 'TSNEPerplexity40Purity', largePlot.Info.Purity, ...
        'PCASpeciesPurity', purity(1), 'PCADistanceRatio', ratio(1), ...
        'TSNEDistanceRatioSeed1', ratio(4), 'TSNEDistanceRatioSeed2', ratio(5)), ...
    'Figures', [pcaPlot.Figure, umapPlot.Figure, moisturePlot.Figure, smallPlot.Figure, largePlot.Figure]);
%%
%[text] ## Recap
%[text] - PCA scores keep distances honest, so far apart means spectrally different; UMAP and t-SNE preserve who is next to whom, not distances between groups, group sizes or densities.
%[text] - Neighbourhood purity measures whether groups form separate neighbourhoods and can be compared across maps; distance ratios between groups in a t-SNE map change with perplexity and seed.
%[text] - A cluster that survives across t-SNE perplexities is more believable than one that appears at a single setting; a small perplexity can break a group into islands.
%[text] - t-SNE cannot place new samples, while UMAP can; neither map has residuals, limits or loadings, so confirm what it suggests with PCA, a model or the spectra.
%%
%[text] ## Try this
%[text] - Run UMAP on SNV-corrected corn spectra (`patworks.Pipeline({patworks.preprocessing.SNV(), patworks.decomposition.UMAP(NumNeighbors=15, Seed=7, NJobs=1)})`). Does the instrument purity drop, and does the moisture colouring become smoother?
%[text] - Change `NumNeighbors` to 5 and to 50 for corn. Which setting splits an instrument into islands, and which merges instruments?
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

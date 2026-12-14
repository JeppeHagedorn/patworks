function states = exploreStates()
    %exploreStates - Gallery states of the Explore app window
    %   STATES = appGallery.exploreStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.exploreStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("explore-pca-scores", ...
            "Explore window on beer: PCA (5 PC) of the 40 calibration spectra, 20 test spectra projected; PC1 vs PC2 scores with the 95 % T² ellipse, coloured by the response, original extract (viridis, colour bar; circles calibration, squares test), T² vs Q with both limits, loadings of PC1 and PC2 over the wavelength axis.", ...
            "app", @appGallery.beerData, @(data, position) explorePCAState(data, position))
        appGallery.entry("explore-umap-classes", ...
            "Explore window on the coffee spectra (60, three origins): UMAP map (10 neighbours, 200 epochs) computed on demand and coloured by origin (tab10 keys in the legend), the T² vs Q plot coloured the same way, explained variance below.", ...
            "app", @coffeeData, @(data, position) exploreUMAPState(data, position))
        appGallery.entry("explore-selection", ...
            "Explore window on beer coloured by cohort, PC1 vs PC3, three samples selected (rings and names in both scatter views, the selection named in the sidebar and the status bar), explained variance with PC1 and PC3 highlighted.", ...
            "app", @appGallery.beerData, @(data, position) exploreSelectionState(data, position))
        appGallery.entry("explore-rotated-pca", ...
            "Explore window on beer: varimax-rotated PCA (4 components) of the 40 calibration spectra, 20 test spectra projected; RC1 vs RC2 rotated scores with the 95 % T² ellipse (rotated: the rotated scores correlate), T² vs Q (the PCA's: same subspace), and below the variance of each rotated score with the cumulative sum, which equals the PCA's.", ...
            "app", @appGallery.beerData, @(data, position) exploreRotatedState(data, position))
        appGallery.entry("explore-sparse-pca", ...
            "Explore window on beer: sparse PCA (3 components, L1 bound 4) of the 40 calibration spectra coloured by the response (viridis); SPC1 vs SPC2 least-squares scores with the 95 % T² ellipse, T² on the full score covariance vs Q, and the sparse loadings over the wavelength axis with their nonzero counts in the info line.", ...
            "app", @appGallery.beerData, @(data, position) exploreSparseState(data, position))
        appGallery.entry("explore-restored", ...
            "The explore-selection state reopened from its result's Restore (Restore=): PC1 vs PC3, the three samples selected and the explained variance view come back with the PCA fit, nothing fitted again.", ...
            "app", @appGallery.beerData, @(data, position) exploreRestoredState(data, position))
        ];
end

function app = openExplore(position, varargin)
    app = patworks.app.Explore(varargin{:}, Position=position, Visible="off");
end

function app = explorePCAState(data, position)
    app = openExplore(position, data, ColorBy="response:" + data.ResponseNames(1));
end

function app = exploreUMAPState(data, position)
    app = openExplore(position, data, Method="umap", ColorBy="column:Origin");
    setOption(app, "NumNeighbors", 10);
    setOption(app, "MaxIterations", 200);
    compute(app);
    showLower(app, "variance");
end

function app = exploreSelectionState(data, position)
    app = openExplore(position, data);
    showComponents(app, [1 3]);
    selectSamples(app, [6 22 47]);
    showLower(app, "variance");
end

function app = exploreRotatedState(data, position)
    app = openExplore(position, data, Method="rotatedpca", NumComponents=4);
    showLower(app, "variance");
end

function app = exploreSparseState(data, position)
    app = openExplore(position, data, Method="sparsepca", NumComponents=3, ...
        ColorBy="response:" + data.ResponseNames(1));
    setOption(app, "L1Bound", 4);
end

function app = exploreRestoredState(data, position)
    first = exploreSelectionState(data, position);
    restore = first.result().Restore;
    delete(first);
    app = openExplore(position, data, Restore=restore);
end

function data = coffeeData()
    % The coffee spectra with their origin as a categorical Samples column.
    [X, labels, info] = patworks.datasets.loadCoffee(Output="matrix");
    data = patworks.SpectralData(X, Axis=info.Axis, Name="coffee", ...
        Samples=table(categorical(labels(:)), 'VariableNames', {'Origin'}));
end

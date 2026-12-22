function states = cvSchemeStates()
    %cvSchemeStates - Gallery states of the CVScheme app window
    %   STATES = appGallery.cvSchemeStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.cvSchemeStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("cv-kfold", ...
            "CV scheme window on beer (40 calibration rows): shuffled 5-fold, map sorted by y, y per test set against all rows; no groups chosen.", ...
            "app", @appGallery.beerData, @(data, position) cvKfoldState(data, position))
        appGallery.entry("cv-compare", ...
            "Beer: venetian blinds (5 folds) beside the shuffled 5-fold held for comparison, map sorted by y.", ...
            "app", @appGallery.beerData, @(data, position) cvCompareState(data, position))
        appGallery.entry("cv-group-leak", ...
            "Glucose (728 spectra, 37 batches): shuffled 5-fold with Batch only checked, not kept together: every batch is split across training and test, flagged in coral beside the map and in the verdict.", ...
            "app", @() patworks.datasets.load("glucose"), @(data, position) cvGroupLeakState(data, position))
        appGallery.entry("cv-dense", ...
            "2000 samples (a y vector with 200 groups of replicate IDs) in 20 group folds, map sorted by test fold: the map and the y spread at full size.", ...
            "app", @() denseResponses(2000), @(data, position) cvDenseState(data, position))
        ];
end

function app = openCVScheme(position, varargin)
    app = patworks.app.CVScheme(varargin{:}, Position=position, Visible="off");
end

function app = cvKfoldState(data, position)
    app = openCVScheme(position, data, Method="kfold", SortBy="y");
end

function app = cvCompareState(data, position)
    app = openCVScheme(position, data, Method="kfold", SortBy="y");
    holdForCompare(app);
    setMethod(app, "venetian");
end

function app = cvGroupLeakState(data, position)
    app = openCVScheme(position, data, Method="kfold", Groups="Batch", KeepGroupsTogether=false, SortBy="group");
end

function app = cvDenseState(data, position)
    app = openCVScheme(position, data.y, Groups=data.groups, SampleIDs=data.groups, ...
        Method="group", NumFolds=20, SortBy="fold");
end

function data = denseResponses(count)
    % A response with drift and 10 replicate scans per specimen.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    groups = repelem((1:count / 10).', 10);
    y = 10 + 3 * randn(stream, count / 10, 1);
    data = struct('y', y(groups) + 0.2 * randn(stream, count, 1), 'groups', groups);
end

function states = variableSelectionStates()
    %variableSelectionStates - Gallery states of the VariableSelection app window
    %   STATES = appGallery.variableSelectionStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.variableSelectionStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("vs-vip-stability", ...
            "Variable selection on beer after one VIP run (support PLS 3 LVs, CV model 3 LVs) inside 5 venetian folds: mean spectrum with the regions selected in all folds (green), selection frequency with the 0.80 threshold (half the upper stack, readable 0 / 0.5 / 1 ticks), CV error with and without the selection (fold dots, pooled bar); the regions panel fits beside it.", ...
            "app", @appGallery.beerCalibration, @(data, position) vsVipState(data, position))
        appGallery.entry("vs-compare", ...
            "Two selectors side by side on beer: VIP and forward iPLS (windows of 48 variables, at most 2), iPLS shown; CV error rows for no selection, VIP and iPLS.", ...
            "app", @appGallery.beerCalibration, @(data, position) vsCompareState(data, position))
        appGallery.entry("vs-runs-heatmap", ...
            "The vs-compare runs compared by their selection frequency (Compare the runs by: Selection per run): one heat-map row per run, labelled and at least 16 px high, the colour bar beside it; iPLS framed.", ...
            "app", @appGallery.beerCalibration, @(data, position) vsHeatmapState(data, position))
        appGallery.entry("vs-accepted-ranges", ...
            "The VIP run with the threshold at 0.6 and its regions accepted as fixed ranges: the coral note says a CV on them is optimistic.", ...
            "app", @appGallery.beerCalibration, @(data, position) vsRangesState(data, position))
        appGallery.entry("vs-restored", ...
            "The vs-compare state reopened from its result's Restore (Restore=): both runs (VIP and iPLS) and their CV rows come back without running again; iPLS shown.", ...
            "app", @appGallery.beerCalibration, @(data, position) vsRestoredState(data, position))
        ];
end

function app = openVariableSelection(position, varargin)
    app = patworks.app.VariableSelection(varargin{:}, Position=position, Visible="off");
end

function app = vsVipState(data, position)
    app = openVariableSelection(position, data);
    setOption(app, "NumComponents", 3);
    run(app);
end

function app = vsCompareState(data, position)
    app = vsVipState(data, position);
    setSelector(app, "iPLS");
    setOption(app, "Width", 48);
    setOption(app, "MaxIntervals", 2);
    setOption(app, "MaxComponents", 4);
    run(app);
end

function app = vsHeatmapState(data, position)
    app = vsCompareState(data, position);
    showComparison(app, "runs");
end

function app = vsRangesState(data, position)
    app = vsVipState(data, position);
    setThreshold(app, 0.6);
    acceptAsRanges(app);
end

function app = vsRestoredState(data, position)
    first = vsCompareState(data, position);
    restore = first.result().Restore;
    delete(first);
    app = openVariableSelection(position, data, Restore=restore);
end

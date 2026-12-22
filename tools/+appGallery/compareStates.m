function states = compareStates()
    %compareStates - Gallery states of the Compare app window
    %   STATES = appGallery.compareStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.compareStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("compare-open", ...
            "Compare window on beer before a run: the five default recipes (none, SNV, MSC, SG 1st derivative, SNV + SG 1st derivative) × PLS in the leaderboard, all not run; the CV curves tile prompts Run, predicted vs reference asks for a selection.", ...
            "app", @appGallery.beerData, @(data, position) openCompare(position, data))
        appGallery.entry("compare-ranked", ...
            "After Run cross-validation (PLS 1-8 components, 5 venetian splits): the leaderboard ranked by RMSECV at the lowest-RMSECV value with RPDCV (SD/RMSE) per candidate (no clipped column), the best candidate selected (bold row); every recipe's RMSECV curve with its chosen value (diamond), the selected curve thick with its RMSEC dashed; predicted vs reference of the selected candidate with test rows predicted by the calibration fit; RPDC, RPDCV and RPDP beside RMSEC, RMSECV and RMSEP in the sidebar.", ...
            "app", @appGallery.beerData, @(data, position) rankedState(data, position))
        appGallery.entry("compare-two-models", ...
            "PLS and PCR compared over the same recipes (10 candidates) with the van der Voet rule; the SNV · PCR candidate selected, so the curves tile shows the PCR curves of every recipe.", ...
            "app", @appGallery.beerData, @(data, position) twoModelsState(data, position))
        ];
end

function app = openCompare(position, varargin)
    app = patworks.app.Compare(varargin{:}, Position=position, Visible="off");
end

function app = rankedState(data, position)
    app = openCompare(position, data);
    setGrid(app, "PLS", 1, 8);
    runCrossValidation(app);
    selectRow(app, 1);
end

function app = twoModelsState(data, position)
    app = openCompare(position, data, Estimators=["PLS" "PCR"], Rule="vanDerVoet");
    setGrid(app, "PLS", 1, 8);
    setGrid(app, "PCR", 1, 8);
    runCrossValidation(app);
    selectCandidate(app, "SNV", "PCR");
end

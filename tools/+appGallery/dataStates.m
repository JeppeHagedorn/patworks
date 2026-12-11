function states = dataStates()
    %dataStates - Gallery states of the Data app window
    %   STATES = appGallery.dataStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.dataStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("data-default", ...
            "Data window as it opens with no input: the bundled beer data (40 calibration and 20 test spectra), raw view, nothing curated.", ...
            "app", @() [], @(~, position) openData(position))
        appGallery.entry("data-curated", ...
            "Beer with the high-absorbance region 1880-2250 nm cut (coral band, listed), two spectra excluded with reasons (grey dashed lines on top, ⊘ in the list, Excluded list, counted in subtitle and legend) and a guide line at 2.5 (in the legend).", ...
            "app", @appGallery.beerData, @(data, position) curatedState(data, position))
        appGallery.entry("data-snv-view", ...
            "Beer in the SNV display view (per spectrum, nothing fitted), with 'Start the recipe with SNV' ticked; the data is unchanged.", ...
            "app", @appGallery.beerData, @(data, position) snvState(data, position))
        appGallery.entry("data-dense", ...
            "500 generated spectra x 2000 variables in the data window, every spectrum drawn as a light line (alpha 0.25, settled), sample list sorted most atypical first with the ten most atypical drawn dark.", ...
            "app", @() appGallery.syntheticSpectra(500, 2000), @(data, position) denseDataState(data, position))
        ];
end

function app = openData(position, varargin)
    app = patworks.app.Data(varargin{:}, Position=position, Visible="off");
end

function app = curatedState(data, position)
    app = openData(position, data);
    cutRange(app, 1880, 2250);
    selectSpectra(app, 5);
    excludeSelected(app, "air spectrum");
    selectSpectra(app, 23);
    excludeSelected(app, "failed scan");
    setGuide(app, 2.5);
end

function app = snvState(data, position)
    app = openData(position, data);
    setView(app, "snv");
    useViewAsFirstStep(app, true);
end

function app = denseDataState(data, position)
    % IdleDelay=Inf: no timer; settle draws every line, as idle would.
    app = openData(position, data, IdleDelay=Inf);
    settle(app);
    sortSamples(app, "atypical");
end

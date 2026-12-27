function states = preprocessingStates()
    %preprocessingStates - Gallery states of the Preprocessing app window
    %   STATES = appGallery.preprocessingStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.preprocessingStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("preprocessing-default", ...
            "Preprocessing app as it opens with no input: beer calibration spectra, empty recipe.", ...
            "app", @() [], @(~, position) openPreprocessing(position))
        appGallery.entry("preprocessing-recipe", ...
            "Three-step recipe SNV, SavGol first derivative, MeanCenter on beer; the SavGol step is selected and its settings shown.", ...
            "app", @appGallery.beerCalibration, @(data, position) recipeState(data, position))
        appGallery.entry("preprocessing-preview", ...
            "The same recipe with 'Show the selected step' on (After): the lower plot shows the spectra after SNV + SavGol.", ...
            "app", @appGallery.beerCalibration, @(data, position) previewState(data, position))
        appGallery.entry("preprocessing-rejected", ...
            "A setting the step rejects (SavGol PolyOrder 6 with Window 5), entered through the control: the status line reports it, the recipe is unchanged.", ...
            "app", @appGallery.beerCalibration, @(data, position) rejectedState(data, position))
        appGallery.entry("preprocessing-tablets", ...
            "Tablets calibration (195 NIR spectra) with MSC and SavGol, coloured by API: a medium stack.", ...
            "app", @tabletsCalibration, ...
            @(data, position) openPreprocessing(position, data, Steps=["MSC", "SavGol"]))
        appGallery.entry("preprocessing-dense", ...
            "500 generated NIR-like spectra x 2000 variables with MSC and SavGol, every spectrum drawn as a line (the idle view, benchmark scale).", ...
            "app", @() appGallery.syntheticSpectra(500, 2000), ...
            @(data, position) openPreprocessing(position, data, Steps=["MSC", "SavGol"], LineBudget=Inf))
        appGallery.entry("preprocessing-dense-editing", ...
            "The same 500 x 2000 stack straight after an edit: density image of every spectrum with the most atypical spectra as lines (the editing view).", ...
            "app", @() appGallery.syntheticSpectra(500, 2000), @(data, position) denseEditingState(data, position))
        appGallery.entry("preprocessing-dense-settled", ...
            "The 500 x 2000 stack after the same edit and the idle settle: every spectrum as a line again; window-timings.csv has the settle row (the frame the user waits for).", ...
            "app", @() appGallery.syntheticSpectra(500, 2000), @(data, position) denseSettledState(data, position))
        appGallery.entry("preprocessing-help", ...
            "The three-step beer recipe with the shortcut panel open (F1).", ...
            "app", @appGallery.beerCalibration, @(data, position) helpState(data, position))
        appGallery.entry("preprocessing-test-cohort", ...
            "Beer with its test role: SNV + SavGol fitted on the 40 calibration spectra, the 20 test spectra drawn transformed as their own cohort, coloured by cohort (blue, orange; no markers); test spectrum 45 clicked (marked in both plots, named in the status bar).", ...
            "app", @appGallery.beerData, @(data, position) testCohortState(data, position))
        appGallery.entry("preprocessing-test-cohort-by-y", ...
            "The same beer window coloured by y (Colour by: the response): viridis lines with a colour bar, calibration solid and test dashed.", ...
            "app", @appGallery.beerData, @(data, position) testCohortByYState(data, position))
        appGallery.entry("preprocessing-bypass", ...
            "The three-step beer recipe with SavGol bypassed (greyed in the list, the button reads Restore, a '% Step 2 bypassed' comment above the Pipeline in the code) and the lower plot before MeanCenter.", ...
            "app", @appGallery.beerCalibration, @(data, position) bypassState(data, position))
        appGallery.entry("preprocessing-from-pipeline", ...
            "Opened from an existing Pipeline (Recipe=): MSC, SavGol second derivative and RangeSelector 1100-2200 nm on beer calibration: the cut-away ends shaded coral in the raw plot, the second-derivative scale in the lower y label (×10 to a power) instead of above the axis.", ...
            "app", @appGallery.beerCalibration, @(data, position) fromPipelineState(data, position))
        ];
end

function app = openPreprocessing(position, varargin)
    app = patworks.app.Preprocessing(varargin{:}, Position=position, Visible="off");
end

function app = recipeState(data, position)
    app = openPreprocessing(position, data, Steps=["SNV", "SavGol", "MeanCenter"]);
    selectStep(app, 2);
end

function app = previewState(data, position)
    app = recipeState(data, position);
    previewSelected(app, true);
end

function app = rejectedState(data, position)
    % As a user would: type the value into the control and let its callback
    % run. The method setOption would throw instead of reporting it.
    app = openPreprocessing(position, data, Steps="SavGol");
    setOption(app, 1, "Window", 5);
    control = findall(app.Figure, 'Tag', 'option:PolyOrder');
    if ~isscalar(control)
        error('patworks:tools:AppGalleryState', 'No single control tagged option:PolyOrder.');
    end
    control.Value = 6;
    control.ValueChangedFcn(control, []);
end

function app = denseEditingState(data, position, delay)
    % IdleDelay=Inf keeps the editing view: no timer switches back to lines.
    % The raw plot is settled first: an edit leaves it as it is.
    if nargin < 3
        delay = Inf;
    end
    app = openPreprocessing(position, data, Steps=["MSC", "SavGol"], IdleDelay=delay);
    settle(app);
    setOption(app, 2, "Window", 17);
end

function app = denseSettledState(data, position)
    % The edit, then what the idle timer does: Timings gets a settle row.
    % The delay is that of a window: its timer also measures a legend again
    % that was laid out before its text had a size.
    app = denseEditingState(data, position, 0.7);
    % Probe: nobody settles, the window's own timer does.
    since = tic; own = timerfindall('Tag', 'PATworksAppIdle');
    while toc(since) < 20 && (any(strcmp(get(own, {'Running'}), 'on')) || toc(since) < 1)
        pause(0.05);
    end
    fprintf("  waited %.1f s, views %s %s\n", toc(since), app.Views.Raw.Mode, app.Views.Processed.Mode);
end

function app = helpState(data, position)
    app = recipeState(data, position);
    showHelp(app, true);
end

function app = testCohortState(data, position)
    app = openPreprocessing(position, data, Steps=["SNV", "SavGol"]);
    highlightSpectrum(app, 45);
end

function app = testCohortByYState(data, position)
    app = openPreprocessing(position, data, Steps=["SNV", "SavGol"]);
    colorBy(app, "value");
end

function app = bypassState(data, position)
    app = recipeState(data, position);
    bypassStep(app, 2);
    selectStep(app, 3);
    previewBefore(app, true);
end

function app = fromPipelineState(data, position)
    recipe = patworks.Pipeline({patworks.preprocessing.MSC(), ...
        patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=2), ...
        patworks.preprocessing.RangeSelector(Start=1100, End=2200)});
    app = openPreprocessing(position, data, Recipe=recipe);
end

function data = tabletsCalibration()
    data = patworks.datasets.load("tablets");
    data = data.role("calibration");
end

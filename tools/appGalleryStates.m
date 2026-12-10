function states = appGalleryStates()
    %appGalleryStates - Registry of the app windows and states renderAppGallery captures
    %   STATES = appGalleryStates() returns a struct array with one element
    %   per gallery state:
    %
    %       Name        - file-name stem, lower case with hyphens; unique
    %       Description - one sentence: what the reviewer should look at
    %       Kind        - "app": Build returns one app window (an object with
    %                     a Figure property, or a uifigure); it is captured
    %                     with exportapp at every gallery size.
    %                     "figures": every figure Build opens is captured
    %                     with exportgraphics at its own size (classic
    %                     inspectors, one window per view).
    %       Data        - function handle with no inputs that returns the
    %                     input of Build (loaded outside the timed region)
    %       Build       - function handle taking the output of Data and a
    %                     window position [left bottom width height] ([] for
    %                     "figures"); it opens the window hidden
    %                     (Visible="off") at that position, so it is never
    %                     resized before the capture, drives it to the state
    %                     through its public methods and returns it
    %
    %   To add a state, add one entry(...) line below. To add a window, add
    %   a local opener like openPreprocessing so that its class name is
    %   written once in this file.
    %
    %   Example:
    %       states = appGalleryStates();
    %       disp([states.Name].')
    %
    %   See also renderAppGallery, benchmarkPreprocessingApp

    states = [ ...
        entry("preprocessing-default", ...
            "Preprocessing app as it opens with no input: beer calibration spectra, empty recipe.", ...
            "app", @() [], @(~, position) openPreprocessing(position))
        entry("preprocessing-recipe", ...
            "Three-step recipe SNV, SavGol first derivative, MeanCenter on beer; the SavGol step is selected and its settings shown.", ...
            "app", @beerCalibration, @(data, position) recipeState(data, position))
        entry("preprocessing-preview", ...
            "The same recipe with 'Show the selected step' on (After): the lower plot shows the spectra after SNV + SavGol.", ...
            "app", @beerCalibration, @(data, position) previewState(data, position))
        entry("preprocessing-rejected", ...
            "A setting the step rejects (SavGol PolyOrder 6 with Window 5), entered through the control: the status line reports it, the recipe is unchanged.", ...
            "app", @beerCalibration, @(data, position) rejectedState(data, position))
        entry("preprocessing-tablets", ...
            "Tablets calibration (195 NIR spectra) with MSC and SavGol, coloured by API: a medium stack.", ...
            "app", @tabletsCalibration, ...
            @(data, position) openPreprocessing(position, data, Steps=["MSC", "SavGol"]))
        entry("preprocessing-dense", ...
            "500 generated NIR-like spectra x 2000 variables with MSC and SavGol, every spectrum drawn as a line (the idle view, benchmark scale).", ...
            "app", @() syntheticSpectra(500, 2000), ...
            @(data, position) openPreprocessing(position, data, Steps=["MSC", "SavGol"], LineBudget=Inf))
        entry("preprocessing-dense-editing", ...
            "The same 500 x 2000 stack straight after an edit: density image of every spectrum with the most atypical spectra as lines (the editing view).", ...
            "app", @() syntheticSpectra(500, 2000), @(data, position) denseEditingState(data, position))
        entry("preprocessing-dense-settled", ...
            "The 500 x 2000 stack after the same edit and the idle settle: every spectrum as a line again; window-timings.csv has the settle row (the frame the user waits for).", ...
            "app", @() syntheticSpectra(500, 2000), @(data, position) denseSettledState(data, position))
        entry("preprocessing-help", ...
            "The three-step beer recipe with the shortcut panel open (F1).", ...
            "app", @beerCalibration, @(data, position) helpState(data, position))
        entry("data-default", ...
            "Data window as it opens with no input: the bundled beer data (40 calibration and 20 test spectra), raw view, nothing curated.", ...
            "app", @() [], @(~, position) openData(position))
        entry("data-curated", ...
            "Beer with the high-absorbance region 1880-2250 nm cut (coral band, listed), two spectra excluded with reasons (grey dashed lines on top, ⊘ in the list, Excluded list, counted in subtitle and legend) and a guide line at 2.5 (in the legend).", ...
            "app", @beerData, @(data, position) curatedState(data, position))
        entry("data-snv-view", ...
            "Beer in the SNV display view (per spectrum, nothing fitted), with 'Start the recipe with SNV' ticked; the data is unchanged.", ...
            "app", @beerData, @(data, position) snvState(data, position))
        entry("data-dense", ...
            "500 generated spectra x 2000 variables in the data window, every spectrum drawn as a light line (alpha 0.25, settled), sample list sorted most atypical first with the ten most atypical drawn dark.", ...
            "app", @() syntheticSpectra(500, 2000), @(data, position) denseDataState(data, position))
        entry("preprocessing-test-cohort", ...
            "Beer with its test role: SNV + SavGol fitted on the 40 calibration spectra, the 20 test spectra drawn transformed as their own cohort, coloured by cohort (blue, orange; no markers); test spectrum 45 clicked (marked in both plots, named in the status bar).", ...
            "app", @beerData, @(data, position) testCohortState(data, position))
        entry("preprocessing-test-cohort-by-y", ...
            "The same beer window coloured by y (Colour by: the response): viridis lines with a colour bar, calibration solid and test dashed.", ...
            "app", @beerData, @(data, position) testCohortByYState(data, position))
        entry("preprocessing-bypass", ...
            "The three-step beer recipe with SavGol bypassed (greyed in the list, the button reads Restore, a '% Step 2 bypassed' comment above the Pipeline in the code) and the lower plot before MeanCenter.", ...
            "app", @beerCalibration, @(data, position) bypassState(data, position))
        entry("preprocessing-from-pipeline", ...
            "Opened from an existing Pipeline (Recipe=): MSC, SavGol second derivative and RangeSelector 1100-2200 nm on beer calibration: the cut-away ends shaded coral in the raw plot, the second-derivative scale in the lower y label (×10 to a power) instead of above the axis.", ...
            "app", @beerCalibration, @(data, position) fromPipelineState(data, position))
        entry("model-pls-cv", ...
            "Model window on beer (recipe RangeSelector 1100-1850 nm, SNV) after Run cross-validation: PLS, RMSECV (solid) and RMSEC (dashed) over 1-10 components with the fold range, lowest RMSECV and van der Voet marked, 4 components chosen; predicted vs reference with CV predictions for calibration, test rows predicted by the calibration model.", ...
            "app", @beerData, @(data, position) modelCVState(data, position))
        entry("model-test-cohort", ...
            "The same PLS model with test sample 45 clicked (ringed in both plots, named in the status bar) and residuals against the sample row.", ...
            "app", @beerData, @(data, position) modelTestCohortState(data, position))
        entry("model-lssvm-cv", ...
            "Another kind of model from the same window: LS-SVM (rbf) on beer, RMSECV against Gamma on a log axis (13 values), no van der Voet row.", ...
            "app", @beerData, @(data, position) modelLSSVMState(data, position))
        entry("inspect-pls-beer", ...
            "Classic inspector: patworks.inspect on a 4-component PLS model of beer (calibration and test), one figure per view.", ...
            "figures", @beerData, @(data, ~) inspectPLS(data))
        entry("preprocessing-inspector-beer", ...
            "Classic PreprocessingInspector on a fitted SNV, SavGol, PLS pipeline of beer: the figure-based counterpart of the app.", ...
            "figures", @beerData, @(data, ~) inspectPreprocessing(data))
        entry("cv-kfold", ...
            "CV scheme window on beer (40 calibration rows): shuffled 5-fold, map sorted by y, y per test set against all rows; no groups chosen.", ...
            "app", @beerData, @(data, position) cvKfoldState(data, position))
        entry("cv-compare", ...
            "Beer: venetian blinds (5 folds) beside the shuffled 5-fold held for comparison, map sorted by y.", ...
            "app", @beerData, @(data, position) cvCompareState(data, position))
        entry("cv-group-leak", ...
            "Glucose (786 spectra, 5 batches): shuffled 5-fold with Batch only checked, not kept together: every batch is split across training and test, flagged in coral beside the map and in the verdict.", ...
            "app", @() patworks.datasets.load("glucose"), @(data, position) cvGroupLeakState(data, position))
        entry("cv-dense", ...
            "2000 samples (a y vector with 200 groups of replicate IDs) in 20 group folds, map sorted by test fold: the map and the y spread at full size.", ...
            "app", @() denseResponses(2000), @(data, position) cvDenseState(data, position))
        entry("vs-vip-stability", ...
            "Variable selection on beer after one VIP run (support PLS 3 LVs, CV model 3 LVs) inside 5 venetian folds: mean spectrum with the regions selected in all folds (green), selection frequency with the 0.80 threshold, one strip, CV error with and without the selection (fold dots, pooled bar).", ...
            "app", @beerCalibration, @(data, position) vsVipState(data, position))
        entry("vs-compare", ...
            "Two selectors side by side on beer: VIP and forward iPLS (windows of 48 variables, at most 2), one strip each, iPLS shown; CV error rows for no selection, VIP and iPLS.", ...
            "app", @beerCalibration, @(data, position) vsCompareState(data, position))
        entry("vs-accepted-ranges", ...
            "The VIP run with the threshold at 0.6 and its regions accepted as fixed ranges: the coral note says a CV on them is optimistic.", ...
            "app", @beerCalibration, @(data, position) vsRangesState(data, position))
        entry("explore-pca-scores", ...
            "Explore window on beer: PCA (5 PC) of the 40 calibration spectra, 20 test spectra projected; PC1 vs PC2 scores with the 95 % T² ellipse, coloured by the response, original extract (viridis, colour bar; circles calibration, squares test), T² vs Q with both limits, loadings of PC1 and PC2 over the wavelength axis.", ...
            "app", @beerData, @(data, position) explorePCAState(data, position))
        entry("explore-umap-classes", ...
            "Explore window on the coffee spectra (60, three origins): UMAP map (10 neighbours, 200 epochs) computed on demand and coloured by origin (tab10 keys in the legend), the T² vs Q plot coloured the same way, explained variance below.", ...
            "app", @coffeeData, @(data, position) exploreUMAPState(data, position))
        entry("explore-selection", ...
            "Explore window on beer coloured by cohort, PC1 vs PC3, three samples selected (rings and names in both scatter views, the selection named in the sidebar and the status bar), explained variance with PC1 and PC3 highlighted.", ...
            "app", @beerData, @(data, position) exploreSelectionState(data, position))
        entry("class-plsda-cv", ...
            "Classification window on coffee (45 calibration and 15 test spectra, three countries; recipe SNV) after Run cross-validation: PLS-DA, CV error (1 - balanced accuracy) over 1-10 components with the fold range and the fit error, 3 components chosen; confusion matrix of the CV predictions with the per-class report (sensitivity, specificity, precision, F1) under it; LV 1 vs LV 2 scores by true class, test rows hollow squares.", ...
            "app", @coffeeClasses, @(data, position) classPLSDAState(data, position))
        entry("class-simca-coomans", ...
            "SIMCA on iris (120 calibration, 30 test rows) after Run cross-validation: Coomans plot of versicolor vs virginica with the coral class limits at 1, test rows framed, a test sample clicked (named with its true class and the classes that accept it); confusion of the test rows with a Not assigned column and the per-class-model report (sensitivity, specificity, several).", ...
            "app", @irisWithTest, @(data, position) classSIMCAState(data, position))
        ];
end

function state = entry(name, description, kind, data, build)
    state = struct('Name', string(name), 'Description', string(description), ...
        'Kind', string(kind), 'Data', data, 'Build', build);
end

% ---- windows: the class name of each window is written once -----------

function app = openPreprocessing(position, varargin)
    app = patworks.app.Preprocessing(varargin{:}, Position=position, Visible="off");
end

function app = openData(position, varargin)
    app = patworks.app.Data(varargin{:}, Position=position, Visible="off");
end

function app = openCVScheme(position, varargin)
    app = patworks.app.CVScheme(varargin{:}, Position=position, Visible="off");
end

function app = openVariableSelection(position, varargin)
    app = patworks.app.VariableSelection(varargin{:}, Position=position, Visible="off");
end

function app = openModel(position, varargin)
    app = patworks.app.Model(varargin{:}, Position=position, Visible="off");
end

function app = openExplore(position, varargin)
    app = patworks.app.Explore(varargin{:}, Position=position, Visible="off");
end

% ---- states ---------------------------------------------------------------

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

function app = vsRangesState(data, position)
    app = vsVipState(data, position);
    setThreshold(app, 0.6);
    acceptAsRanges(app);
end

function app = recipeState(data, position)
    app = openPreprocessing(position, data, Steps=["SNV", "SavGol", "MeanCenter"]);
    selectStep(app, 2);
end

function app = denseEditingState(data, position)
    % IdleDelay=Inf keeps the editing view: no timer switches back to lines.
    % The raw plot is settled first: an edit leaves it as it is.
    app = openPreprocessing(position, data, Steps=["MSC", "SavGol"], IdleDelay=Inf);
    settle(app);
    setOption(app, 2, "Window", 17);
end

function app = denseSettledState(data, position)
    % The edit, then what the idle timer does: Timings gets a settle row.
    app = denseEditingState(data, position);
    settle(app);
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

function app = modelCVState(data, position)
    % The Vis-NIR range without the noisy high-absorbance end, then SNV.
    recipe = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1100, End=1850), ...
        patworks.preprocessing.SNV()});
    app = openModel(position, data, Recipe=recipe);
    runCrossValidation(app);
    setValue(app, 4);
end

function app = modelTestCohortState(data, position)
    app = modelCVState(data, position);
    residualsAgainst(app, "sample");
    highlightSample(app, 45);
end

function app = modelLSSVMState(data, position)
    app = openModel(position, data, Model="LSSVM");
    runCrossValidation(app);
end

function inspector = inspectPLS(data)
    model = fit(patworks.regression.PLS(NumComponents=4), data.role("calibration"));
    inspector = patworks.inspect(model, data, Visible="off");
end

function inspector = inspectPreprocessing(data)
    cal = data.role("calibration");
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
        patworks.regression.PLS(NumComponents=4)});
    model = fit(recipe, cal);
    inspector = patworks.inspector.PreprocessingInspector(model, cal.X, cal.Y, Axis=data.Axis, ...
        Metadata=struct('XAxisUnits', data.AxisUnits));
    inspect(inspector, Visible="off");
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

% ---- data -----------------------------------------------------------------

function data = beerData()
    data = patworks.datasets.load("beer");
end

function data = beerCalibration()
    data = beerData();
    data = data.role("calibration");
end

function data = tabletsCalibration()
    data = patworks.datasets.load("tablets");
    data = data.role("calibration");
end

function data = coffeeData()
    % The coffee spectra with their origin as a categorical Samples column.
    [X, labels, info] = patworks.datasets.loadCoffee(Output="matrix");
    data = patworks.SpectralData(X, Axis=info.Axis, Name="coffee", ...
        Samples=table(categorical(labels(:)), 'VariableNames', {'Origin'}));
end

function data = syntheticSpectra(count, width)
    % The spectra of benchmarkPreprocessingApp: overlapping bands with
    % multiplicative scatter, offset, slope and noise.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    axisValues = linspace(1000, 2500, width);
    centres = [1150; 1210; 1450; 1690; 1730; 1940; 2100; 2310];
    widths = [30; 45; 60; 25; 35; 50; 70; 40];
    pure = exp(-((axisValues - centres) ./ widths) .^ 2);
    amounts = 0.2 + rand(stream, count, numel(centres));
    scatter = 1 + 0.15 * randn(stream, count, 1);
    offset = 0.1 * randn(stream, count, 1);
    slope = 0.05 * randn(stream, count, 1) .* linspace(-1, 1, width);
    X = scatter .* (amounts * pure) + offset + slope + 0.002 * randn(stream, count, width);
    data = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
        Y=amounts(:, 3), ResponseNames="analyte", Name="synthetic NIR");
end

function data = denseResponses(count)
    % A response with drift and 10 replicate scans per specimen.
    stream = RandStream('mt19937ar', 'Seed', 2718);
    groups = repelem((1:count / 10).', 10);
    y = 10 + 3 * randn(stream, count / 10, 1);
    data = struct('y', y(groups) + 0.2 * randn(stream, count, 1), 'groups', groups);
end

% ---- classification window ------------------------------------------------

function app = openClassification(position, varargin)
    app = patworks.app.Classification(varargin{:}, Position=position, Visible="off");
end

function app = classPLSDAState(data, position)
    app = openClassification(position, data, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()}));
    runCrossValidation(app);
    setValue(app, 3);
end

function app = classSIMCAState(data, position)
    app = openClassification(position, data, Model="SIMCA");
    runCrossValidation(app);
    ax = app.Axes.ModelView;
    addlistener(ax, 'XLim', 'PostSet', @(~, ~) tempReportLimits(ax, "XLim set"));
    addlistener(ax, 'XLimMode', 'PostSet', @(~, ~) tempReportLimits(ax, "XLimMode set"));
    addlistener(ax, 'XScale', 'PostSet', @(~, ~) tempReportLimits(ax, "XScale set"));
    setClassPair(app, "versicolor", "virginica");
    showReport(app, "test");
    highlightSample(app, 135);
    tempReportLimits(ax, "built");
end

function tempReportLimits(ax, what)
    % TEMPORARY diagnostics of the Coomans limits in the gallery.
    stack = dbstack(1);
    names = strjoin(string({stack(1:min(8, end)).name}) + ":" + string([stack(1:min(8, end)).line]), " < ");
    points = findall(ax, 'Type', 'scatter');
    x = [];
    for k = 1:numel(points)
        x = [x; points(k).XData(:)]; %#ok<AGROW>
    end
    fprintf('COOMANSDIAG %s: XLim [%g %g] %s %s; %d scatter points, x %g..%g, %d finite; %s\n', what, ...
        ax.XLim, ax.XLimMode, ax.XScale, numel(x), min(x), max(x), nnz(isfinite(x)), names);
end

function data = coffeeClasses()
    % Coffee spectra by country of origin; every fourth spectrum a test row.
    [X, labels, info] = patworks.datasets.loadCoffee(Output="matrix");
    roles = repmat("calibration", size(X, 1), 1);
    roles(4:4:end) = "test";
    samples = table(categorical(labels(:)), roles, 'VariableNames', {'Class', 'Role'});
    data = patworks.SpectralData(X, Axis=info.Axis, Samples=samples, Name="Coffee origin");
end

function data = irisWithTest()
    % Iris with every fifth sample a test row.
    data = patworks.datasets.load("iris");
    samples = data.Samples;
    samples.Role = repmat("calibration", data.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    data = patworks.SpectralData(data.X, Axis=data.Axis, Samples=samples, Name="iris");
end

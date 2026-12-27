classdef Explore < patworks.app.internal.AppWindow
    %Explore - Exploratory look at data: PCA, rotated or sparse PCA, UMAP or t-SNE, T² and Q
    %   APP = patworks.app.Explore(D) opens a window on the
    %   patworks.SpectralData D. It fits a PCA model on the calibration rows
    %   and shows three linked views: a sample map (PCA scores with the 95 %
    %   Hotelling T² ellipse, the scores of a rotated or a sparse PCA, or a
    %   UMAP or t-SNE map), the loadings over the spectral axis (or the
    %   explained variance), and the influence plot of Hotelling T² against
    %   Q residuals with their 95 % limits. Colour the samples by cohort, by
    %   a response or by a column of the sample table; click or brush
    %   samples in any view to select them in every view. Selecting never
    %   excludes anything. "Use" hands back the latent model (unfitted and
    %   fitted), the map and the selection (result, Committed event).
    %
    %   APP = patworks.app.Explore() opens the bundled beer data
    %   (calibration and test rows).
    %
    %   APP = patworks.app.Explore(X, Y, Axis=AXIS, Samples=T) opens the
    %   spectra in the rows of the matrix X with the responses Y, the axis
    %   AXIS and the sample table T (each optional; class labels go in a
    %   column of T). The window wraps them as patworks.SpectralData(X,
    %   Y=Y, Axis=AXIS, Samples=T) and the generated code does the same.
    %
    %   R = patworks.app.Explore.pick(D, ...) opens the window and waits: R
    %   is result(APP) when you press "Use", [] when you close the window.
    %
    %   APP = patworks.app.Explore(D, Model=FITTED) shows a PCA, RotatedPCA
    %   or SparsePCA fitted before (or a fitted Pipeline ending in one) as
    %   it is: nothing is refitted, its scores, loadings and explained
    %   variance are the model's own, and only the T² and Q limits are
    %   fitted, on the calibration rows of D. The method, component count,
    %   settings and recipe cannot be changed (patworks:app:GivenModel);
    %   the generated code reads the model as an input (ModelName=).
    %
    %   Latent models: Method "pca" (default), "rotatedpca"
    %   (patworks.decomposition.RotatedPCA: the PCA loadings rotated by an
    %   orthomax criterion, varimax by default) or "sparsepca"
    %   (patworks.decomposition.SparsePCA: loadings with an L1 bound, zero
    %   outside a few variables) drive every view: the scores with the T²
    %   ellipse, the loadings, T² vs Q and the explained variance. With
    %   "umap" or "tsne" the map is the embedding and the other views show
    %   the PCA. What each view means for each model:
    %       scores    - the model's XScores; the ellipse is
    %                   patworks.outliers.scoreEllipse of the two shown
    %                   (rotated when the scores correlate)
    %       loadings  - XLoadings (PCA: Components); sparse loadings name
    %                   their nonzero count
    %       T², Q     - HotellingT2 (full score covariance for rotated and
    %                   sparse scores) and QResiduals; a rotation spans the
    %                   PCA's subspace, so both equal the PCA's
    %       variance  - ExplainedVarianceRatio: PCA eigenvalue shares;
    %                   rotated, the variance of each rotated score over
    %                   the total (the same cumulative sum as the PCA);
    %                   sparse, the adjusted variance each component adds
    %                   to the projection on the earlier loadings (Shen &
    %                   Huang 2008), since sparse loadings are not orthogonal
    %
    %   Centring: PCA, RotatedPCA and SparsePCA centre on the calibration
    %   mean; UMAP and t-SNE centre too (Standardize=false, which the window
    %   keeps). There is no separate centring step; the map subtitle says
    %   "mean-centred".
    %
    %   Leak-free: every model is fitted on the calibration rows only (Role
    %   "calibration", or every row without a Role column), after the rows
    %   and ranges a Curation leaves out are removed. Test, validation and
    %   other rows are projected: the latent models and UMAP transform them;
    %   t-SNE cannot place new samples, so its map shows the calibration
    %   rows only and says so. A Recipe (an unfitted patworks.Pipeline of
    %   preprocessing steps) is fitted on the calibration rows inside each
    %   model's Pipeline. The latent model is refitted on every setting
    %   change; UMAP and t-SNE run only when you press Compute (compute),
    %   and each fit is kept, keyed by its method, settings and recipe, so
    %   switching back or undo is instant. No sample is ever left out of a
    %   view to save time.
    %
    %   Options:
    %       Model         - a fitted PCA, RotatedPCA or SparsePCA, or a fitted
    %                       Pipeline ending in one, shown without a refit
    %                       (not with Recipe=; its width must be that of
    %                       the data after the Curation)
    %       ModelName     - name of that model in the generated code: a
    %                       valid variable name other than the data's
    %                       (default model; patworks:app:ModelName)
    %       Confidence    - confidence of the T² and Q limits and of the T²
    %                       ellipse, in (0,1) (default 0.95; setConfidence)
    %       Axis          - one coordinate per variable, with a matrix only
    %       Samples       - table of sample metadata (one row per spectrum),
    %                       with a matrix only
    %       Curation      - a patworks.Curation (from patworks.app.Data): its
    %                       excluded scans and cut ranges are removed first
    %       Recipe        - an unfitted patworks.Pipeline of preprocessing
    %                       steps, fitted on the calibration rows before each
    %                       model (the code names it recipe)
    %       NumComponents - components of the latent model (default min(5,
    %                       largest allowed))
    %       Method        - map shown first: "pca" (default), "rotatedpca",
    %                       "sparsepca", "umap" or "tsne" (UMAP and t-SNE
    %                       are computed only on Compute)
    %       ColorBy       - "cohort", a column of the sample table or a
    %                       response by name ("y": the first response)
    %                       (default: cohort with several cohorts, else the
    %                       class column, else the first response)
    %       VariableName  - name of the data in the generated code (default:
    %                       the name of the variable you passed, else data,
    %                       or X for a matrix)
    %       Restore       - result(APP).Restore of an earlier Explore
    %                       window: reopen as it was (its fits and maps
    %                       reused when the inputs are the same)
    %       Title, Position, Visible - as for every app window
    %
    %   Methods (every control calls one of them):
    %       setMethod(APP, M)          - "pca", "rotatedpca", "sparsepca",
    %                                    "umap" or "tsne"
    %       setNumComponents(APP, A)   - refit the latent model with A
    %                                    components
    %       setConfidence(APP, C)      - confidence of the limits, in (0,1)
    %       setOption(APP, NAME, VALUE) - a setting of the method shown (see
    %                                    maps): RotatedPCA Rotation
    %                                    ("varimax", "quartimax", "equamax",
    %                                    "parsimax" or "gamma"), Gamma (used
    %                                    with Rotation "gamma" only) and
    %                                    Normalize (Kaiser); SparsePCA
    %                                    L1Bound (1 to sqrt of the
    %                                    variables after the recipe;
    %                                    default [] = half of that);
    %                                    the UMAP and t-SNE settings
    %       compute(APP)               - fit the UMAP or t-SNE map now
    %       useRecipe(APP, TF)         - apply the Recipe or not
    %       showComponents(APP, [I J]) - components of the scores and loadings
    %       colorBy(APP, NAME)         - "cohort", a sample-table column or
    %                                    a response (see ColorChoices)
    %       showLower(APP, VIEW)       - "loadings", "variance",
    %                                    "qcontrib", "t2contrib" (the Q
    %                                    or T² contributions of the
    %                                    selected sample) or "lvpath"
    %                                    (its Q and T² over 1 to A
    %                                    components, against the limits)
    %       selectSamples(APP, ROWS, ADD) - select rows of Data (ADD: add
    %                                    to the selection)
    %       clearSelection(APP)        - select nothing (Esc)
    %       copySelection(APP)         - the selected SampleIDs (also put
    %                                    on the clipboard as a string array)
    %       resetView(APP)             - automatic limits in every view
    %       result(APP)                - struct: PCA (the unfitted latent
    %                                    model: PCA, RotatedPCA or SparsePCA,
    %                                    or a Pipeline ending in it), Fitted,
    %                                    T2 and Q (fitted HotellingT2 and
    %                                    QResiduals), Map (fitted UMAP/TSNE
    %                                    or Pipeline, [] for a latent map),
    %                                    Samples (table Row, SampleID,
    %                                    Occurrence of the selection) and
    %                                    Restore
    %       generateCode(APP)          - the same as a MATLAB script
    %       commit(APP), undo(APP), redo(APP), close(APP)
    %       patworks.app.Explore.maps() - table of the maps offered
    %
    %   Properties:
    %       Data          - the data explored (after the Curation)
    %       Method, NumComponents, Confidence, UseRecipe, Selection,
    %       Components, ColorBy, ColorChoices, LowerView, Figure, Timings,
    %       Status, IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use" was pressed; the event data's Result is
    %                   result(APP)
    %
    %   Notes:
    %       The numbers come from the public API: PCA, RotatedPCA and
    %       SparsePCA (scores, loadings, ExplainedVarianceRatio),
    %       HotellingT2 (PredictionLimit, the limit for a new sample) and
    %       QResiduals (Jackson-Mudholkar limit), both at Confidence (95 %)
    %       and fitted on the calibration rows, the ellipse from
    %       patworks.outliers.scoreEllipse, UMAP and TSNE. The
    %       contributions are patworks.diagnostics.modelContributions (as
    %       in patworks.app.Diagnostics): signed amplitudes whose squares
    %       sum to the sample's Q or T², against the largest calibration
    %       amplitude. The path over the component count (PCA only: rotated
    %       and sparse components are not nested) takes Q and T² for 1 to A
    %       components from patworks.diagnostics.latentDiagnostics and
    %       divides them by the limits HotellingT2 and QResiduals would set
    %       with the first a components: the F-based T² limit for a new
    %       sample (on the rows the model was fitted on, as HotellingT2)
    %       and the Jackson-Mudholkar Q limit of the calibration residuals
    %       after a components. At A they are the limits of the influence
    %       plot. A whitened PCA is drawn with its raw scores (the scale
    %       of XScores, the ellipse and T²). result(APP) is
    %       identical (isequal) to what generateCode(APP) makes. Mouse
    %       actions and keys: F1 in the window. Guide: docs/APPS.md.
    %
    %   References:
    %       Kaiser, H.F. (1958). The varimax criterion for analytic rotation
    %         in factor analysis. Psychometrika 23, 187-200.
    %       Jolliffe, I.T. (2002). Principal Component Analysis, 2nd ed.,
    %         Springer, section 11.1 (rotation of principal components).
    %       Witten, D.M., Tibshirani, R. and Hastie, T. (2009). A penalized
    %         matrix decomposition, with applications to sparse principal
    %         components and canonical correlation analysis. Biostatistics
    %         10, 515-534.
    %       Shen, H. and Huang, J.Z. (2008). Sparse principal component
    %         analysis via regularized low rank matrix approximation. J.
    %         Multivariate Analysis 99, 1015-1034.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Explore(d, Visible="off");
    %       showComponents(app, [1 3]);
    %       selectSamples(app, [5 41]);
    %       setConfidence(app, 0.99);
    %       showLower(app, "qcontrib");
    %       setMethod(app, "sparsepca");
    %       setOption(app, "L1Bound", 4);
    %       r = result(app);
    %       disp(r.Fitted.NonzeroLoadings)
    %       disp(generateCode(app))
    %       close(app)
    %       pca = fit(patworks.decomposition.PCA(NumComponents=4), d.role("calibration"));
    %       app = patworks.app.Explore(d, Model=pca, Visible="off");
    %       r = result(app);
    %       isequal(r.Fitted, pca)   % true: shown as fitted, nothing refitted
    %       close(app)
    %
    %   See also patworks.decomposition.PCA, patworks.decomposition.RotatedPCA,
    %       patworks.decomposition.SparsePCA, patworks.decomposition.UMAP,
    %       patworks.decomposition.TSNE, patworks.outliers.HotellingT2,
    %       patworks.outliers.QResiduals, patworks.plot.scores,
    %       patworks.diagnostics.modelContributions,
    %       patworks.diagnostics.latentDiagnostics

    properties (Dependent, SetAccess = private)
        Method          % Map shown: "pca", "rotatedpca", "sparsepca", "umap" or "tsne"
        NumComponents   % Components of the latent model
        Confidence      % Confidence of the T² and Q limits and the T² ellipse (0.95)
        UseRecipe       % The Recipe is applied before every model
        Selection       % Selected rows of Data (column)
        ColorChoices    % Table: Key, Label and Kind of every colouring offered
    end

    properties (SetAccess = private)
        Data                                 % The data explored (after the Curation)
        Components (1,2) double = [1 2]      % Components of the scores and loadings
        ColorBy (1,1) string = "cohort"      % Point colours: a ColorChoices key ("cohort", "column:NAME", "response:NAME")
        LowerView (1,1) string = "loadings"  % Lower plot: "loadings", "variance", "qcontrib", "t2contrib" or "lvpath"
    end

    properties (Constant, Hidden)
        % Longest line (characters) of the info line of a scatter view,
        % which is broken over up to InfoLines lines (TileHeader.breakInfo;
        % a longer text ends in "…", in practice only a long recipe, which
        % the Apply-the-recipe label and tooltip give whole): 36
        % characters take about 160 px, and a 1024 px window's plots are
        % about 250 and 242 px wide, less when the y ticks are long
        % (scores of a derivative, in full: no exponent).
        InfoWidth = patworks.app.internal.TileHeader.HalfWidth
        InfoLines = 3
    end

    properties (SetAccess = private, Hidden)
        Plots = struct('Map', [], 'Diagnostics', [], 'Lower', [], 'Scale', [])   % The views
        DrawnRows = zeros(0, 1)              % Rows of Data drawn in the map
    end

    properties (Access = private)
        Original                  % The data as given (a matrix wrapped)
        Curation = []             % The Curation given, or []
        Recipe = []               % The unfitted recipe, or []
        Cal                       % Calibration rows of Data (SpectralData)
        IsCal (:,1) logical = false(0, 1)   % Row of Data is a calibration row
        Cohort (:,1) string = strings(0, 1)   % Cohort of each row ("Calibration", "Test", ...)
        SampleIDs (:,1) string = strings(0, 1)   % SampleID of each row, as text
        Keys = patworks.app.internal.SampleSelection()   % Row, SampleID and scan of every row (labels)
        InputKind (1,1) string = "data"   % "data" or "matrix"
        MatrixParts = struct()    % Which of Y, Axis, Samples a matrix came with
        VariableName (1,1) string = ""
        Library                   % The maps offered (struct array)
        MaxComponents (1,1) double = 2
        PCACache                  % containers.Map: PCA fits by key
        MapCache                  % containers.Map: UMAP/t-SNE fits by key
        Colors = struct('Key', "", 'RGB', [], 'Names', strings(0, 1), ...
            'KeyColors', zeros(0, 3), 'Limits', [], 'Label', "", 'Kind', "cohort")
        Drawn = struct('Map', "", 'Diagnostics', "", 'Lower', "", 'Colors', "")
        UI = struct()             % Controls
        Form = []                 % SettingsForm of the settings of the method shown
        RecipeWidth (1,1) double = NaN   % Variables the recipe hands the model (NaN: not yet known)
        Given = []                % The fitted model given as Model= ([]: the window fits its own)
        GivenKey (1,1) string = ""   % Library key of the given model ("pca", "rotatedpca", "sparsepca")
        GivenCount (1,1) double = 0  % Components of the given model
        ModelName (1,1) string = "model"   % Name of the given model in the generated code
        ViewCache                 % containers.Map: contributions and component paths by key
    end

    properties (Constant, Hidden)
        DefaultConfidence = 0.95   % The limits every earlier version drew
        LowerViews = ["loadings", "variance", "qcontrib", "t2contrib", "lvpath"]
        LowerLabels = ["Loadings over the axis", "Explained variance", "Q contributions", ...
            "T² contributions", "Q and T² by components"]
        % Variables the script assigns after it read the data (the last
        % four in the lines of patworks.Curation/generateCode).
        ScriptNames = ["pca", "pcaFitted", "t2", "q", "map", "selectedRows", "sampleIDs", "scans", ...
            "selectedSamples", "excluded", "ids", "scan", "cut"]
    end

    methods
        function obj = Explore(data, y, options)
            arguments
                data = []
                y = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Samples = []
                options.Curation (1,1) {mustBeA(options.Curation, 'patworks.Curation')} = patworks.Curation()
                options.Recipe {mustBeScalarOrEmpty} = []
                options.NumComponents {mustBeScalarOrEmpty, mustBeNumeric, mustBeInteger, mustBePositive} = []
                options.Model {mustBeScalarOrEmpty} = []
                options.ModelName {mustBeTextScalar} = "model"
                options.Confidence {patworks.app.Explore.mustBeConfidence} = 0.95
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["pca", "rotatedpca", "sparsepca", "umap", "tsne"])} = "pca"
                options.ColorBy {mustBeTextScalar} = ""
                options.VariableName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Explore"
                options.Restore {patworks.app.internal.AppWindow.mustBeRestore} = []
                options.Position {patworks.app.internal.AppWindow.mustBePosition} = []
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            started = tic;
            obj.VariableName = string(options.VariableName);
            if strlength(obj.VariableName) == 0 && nargin >= 1
                try
                    obj.VariableName = string(inputname(1));
                catch
                    % Called with an expression: the default name is used.
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.readData(data, y, options.Axis, options.Samples, options.Curation);
            obj.readRecipe(options.Recipe);
            obj.readModel(options.Model, options.ModelName);
            obj.PCACache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.MapCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.ViewCache = containers.Map('KeyType', 'char', 'ValueType', 'any');
            calCount = obj.Cal.NumSamples;
            obj.MaxComponents = min([20, calCount - 2, obj.Cal.NumVariables]);
            if obj.MaxComponents < 2
                error('patworks:app:TooFewSamples', ...
                    'Exploring needs at least 4 calibration spectra and 2 variables.');
            end
            obj.Library = mapLibrary(calCount, obj.Cal.NumVariables);
            count = options.NumComponents;
            method = string(options.Method);
            if obj.hasGiven()
                % The fitted model as it is: its kind and component count.
                if ~isempty(count) && count ~= obj.GivenCount
                    error('patworks:app:GivenModel', ...
                        'The model given has %d components: NumComponents=%d would refit it.', ...
                        obj.GivenCount, count);
                end
                if method ~= "pca" && method ~= obj.GivenKey
                    error('patworks:app:GivenModel', ...
                        'The model given is shown as it is (%s): Method="%s" would fit another.', ...
                        obj.GivenKey, method);
                end
                method = obj.GivenKey;
                count = obj.GivenCount;
            else
                if isempty(count)
                    count = min(5, obj.MaxComponents);
                end
                obj.mustBeComponentCount(count);
            end
            settings = struct();
            for entry = reshape(obj.Library, 1, [])
                settings.(entry.Key) = entry.Defaults;
            end
            candidate = struct('Method', method, 'NumComponents', double(count), ...
                'Settings', settings, 'UseRecipe', ~isempty(obj.Recipe), 'Selection', zeros(0, 1), ...
                'Confidence', double(options.Confidence));
            obj.ColorBy = obj.defaultColor(string(options.ColorBy));
            % Restore=: the decisions and view of an earlier result (its
            % PCA fits and maps reused when the inputs are the same).
            if ~obj.useRestore(options.Restore)
                obj.apply(candidate);
                obj.State = candidate;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use", HelpTopic="APPS", ...
                Position=options.Position);
            try
                obj.buildControls();
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
            [~, clamped] = obj.latentSettings(obj.latentOf(obj.State), obj.State);
            if strlength(clamped) > 0
                obj.setStatus(extractAfter(clamped, " · "));   % e.g. a Restore on narrower data
            end
        end

        function value = get.Method(obj)
            value = obj.State.Method;
        end

        function value = get.NumComponents(obj)
            value = obj.State.NumComponents;
        end

        function value = get.Confidence(obj)
            value = obj.State.Confidence;
        end

        function value = get.UseRecipe(obj)
            value = obj.State.UseRecipe;
        end

        function value = get.Selection(obj)
            value = obj.State.Selection;
        end

        function value = get.ColorChoices(obj)
            [keys, labels, kinds] = obj.colorItems();
            value = table(keys, labels, kinds, 'VariableNames', {'Key', 'Label', 'Kind'});
        end

        function setMethod(obj, method)
            %setMethod - Show the PCA, rotated PCA or sparse PCA scores, or a UMAP or t-SNE map
            %   setMethod(APP, "rotatedpca") or setMethod(APP, "sparsepca")
            %   fits that latent model on the calibration rows: the
            %   scores, loadings, T² vs Q and explained variance all
            %   follow. setMethod(APP, "umap") shows the UMAP map of the
            %   current settings if it was computed, else a prompt to press
            %   Compute: switching never starts a long computation.
            %
            %   See also compute, setOption
            arguments
                obj (1,1) patworks.app.Explore
                method {mustBeTextScalar}
            end
            obj.requireWindow();
            entry = obj.lookup(method);
            if obj.hasGiven() && entry.Key ~= obj.GivenKey
                obj.refuseRefit("Method " + entry.Key);
            end
            candidate = obj.State;
            candidate.Method = entry.Key;
            [~, clamped] = obj.latentSettings(obj.latentOf(candidate), candidate);
            obj.transact("Map: " + entry.Label + clamped, candidate);
        end

        function setNumComponents(obj, count)
            %setNumComponents - Refit the latent model with COUNT components
            %   The scores, loadings, explained variance, T², Q and their
            %   limits all follow (the PCA's while a UMAP or t-SNE map is
            %   shown). COUNT is 2 to the largest the data allow
            %   (calibration rows - 2, at most 20).
            arguments
                obj (1,1) patworks.app.Explore
                count (1,1) double
            end
            obj.requireWindow();
            if obj.hasGiven()
                obj.refuseRefit("NumComponents");
            end
            obj.mustBeComponentCount(count);
            candidate = obj.State;
            candidate.NumComponents = count;
            obj.transact(obj.latentOf(candidate).Model + " components → " + count, candidate);
        end

        function setConfidence(obj, confidence)
            %setConfidence - Confidence of the T² and Q limits and of the T² ellipse
            %   setConfidence(APP, C) with C in (0,1), for example 0.99:
            %   HotellingT2 and QResiduals are fitted again at C on the
            %   calibration rows (the model is not refitted); the ellipse,
            %   the limit lines, the count beyond a limit and the path over
            %   the component count follow. An edit: undo takes it back,
            %   and result(APP).Restore and the generated code carry it.
            arguments
                obj (1,1) patworks.app.Explore
                confidence
            end
            obj.requireWindow();
            patworks.app.Explore.mustBeConfidence(confidence);
            candidate = obj.State;
            candidate.Confidence = double(confidence);
            obj.transact("Limits at " + confidenceText(candidate.Confidence), candidate);
        end

        function setOption(obj, name, value)
            %setOption - Change a setting of the method shown
            %   setOption(APP, NAME, VALUE) for the method of the current
            %   Method (see patworks.app.Explore.maps for the settings):
            %   RotatedPCA Rotation (text), Gamma (a number, used with
            %   Rotation "gamma") and Normalize (true or false); SparsePCA
            %   L1Bound; the UMAP and t-SNE settings. A latent model is
            %   refitted at once; a UMAP or t-SNE map is computed again only
            %   on Compute (a map computed earlier for the same settings
            %   shows at once).
            arguments
                obj (1,1) patworks.app.Explore
                name {mustBeTextScalar}
                value
            end
            obj.requireWindow();
            entry = obj.lookup(obj.State.Method);
            name = string(name);
            if obj.hasGiven()
                obj.refuseRefit(name);
            end
            if isempty(entry.Options) || ~any([entry.Options.Name] == name)
                error('patworks:app:UnknownOption', '%s has no setting %s in this app.', entry.Label, name);
            end
            spec = entry.Options([entry.Options.Name] == name);
            switch spec.Kind
                case "choice"
                    if ~((isstring(value) && isscalar(value)) || (ischar(value) && isrow(value))) || ...
                            ~any(spec.Choices == string(value))
                        error('patworks:app:OptionValue', '%s must be one of: %s.', name, ...
                            strjoin(spec.Choices, ", "));
                    end
                    value = string(value);
                    shown = value;
                case "flag"
                    if ~((islogical(value) || isnumeric(value)) && isscalar(value) && ...
                            any(double(value) == [0 1]))
                        error('patworks:app:OptionValue', '%s must be true or false.', name);
                    end
                    value = logical(value);
                    shown = string(value);
                otherwise
                    if ~(isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value))
                        error('patworks:app:OptionValue', '%s must be a finite number.', name);
                    end
                    value = double(value);
                    if spec.Kind == "integer" && value ~= fix(value)
                        error('patworks:app:OptionValue', '%s must be a whole number.', name);
                    end
                    if entry.Key == "sparsepca" && name == "L1Bound"
                        % 1 to sqrt of the width the model is fitted on.
                        [~, ~, top] = obj.latentSettings(entry, obj.State);
                        spec.Limits = [1 top];
                    elseif entry.Key == "rotatedpca" && name == "Gamma" && ...
                            string(obj.State.Settings.rotatedpca.Rotation) ~= "gamma"
                        error('patworks:app:OptionValue', ...
                            'Gamma is the orthomax weight of Rotation "gamma": set Rotation to "gamma" first.');
                    end
                    if value < spec.Limits(1) || value > spec.Limits(2)
                        error('patworks:app:OptionValue', '%s must be between %g and %g.', name, ...
                            spec.Limits(1), spec.Limits(2));
                    end
                    shown = string(sprintf('%.4g', value));
            end
            candidate = obj.State;
            candidate.Settings.(entry.Key).(name) = value;
            obj.transact(entry.Label + " " + name + " → " + shown, candidate);
        end

        function compute(obj)
            %COMPUTE - Fit the UMAP or t-SNE map of the current settings now
            %   The map is fitted on the calibration rows (with the recipe
            %   when it is on); UMAP then places the other rows. The status
            %   bar says what runs; a map computed before is reused.
            arguments
                obj (1,1) patworks.app.Explore
            end
            obj.requireWindow();
            entry = obj.lookup(obj.State.Method);
            if ~entry.Explicit
                obj.setStatus(entry.Label + " is computed with every change: nothing to compute.");
                return
            end
            key = obj.mapKey(obj.State);
            if isKey(obj.MapCache, key)
                obj.refreshView(entry.Label + " map already computed for these settings", 0, obj.SelectBudgetMs);
                return
            end
            obj.setStatus("Computing the " + entry.Label + " map of " + obj.Cal.NumSamples + ...
                " calibration spectra…");
            if obj.hasWindow()
                drawnow;
            end
            stopwatch = tic;
            obj.mapEntry(obj.State);
            elapsed = toc(stopwatch);
            if obj.IsClosed
                return   % closed while it computed: the map stays cached
            end
            obj.refreshView(sprintf('Computed the %s map in %.1f s', entry.Label, elapsed), ...
                elapsed, obj.EditBudgetMs);
        end

        function useRecipe(obj, enabled)
            %useRecipe - Apply the Recipe before every model, or not
            arguments
                obj (1,1) patworks.app.Explore
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            if obj.hasGiven()
                obj.refuseRefit("the recipe");
            end
            if enabled && isempty(obj.Recipe)
                error('patworks:app:NoRecipe', 'No Recipe was given: open the window with Recipe=.');
            end
            candidate = obj.State;
            candidate.UseRecipe = enabled;
            action = "Recipe off: models on the spectra as they are";
            if enabled
                action = "Recipe on: " + obj.recipeText();
            end
            [~, clamped] = obj.latentSettings(obj.latentOf(candidate), candidate);
            obj.transact(action + clamped, candidate);
        end

        function showComponents(obj, components)
            %showComponents - The two components of the scores plot and the loadings
            %   showComponents(APP, [I J]) with distinct I and J between 1
            %   and NumComponents. A view setting: undo skips it.
            arguments
                obj (1,1) patworks.app.Explore
                components (1,2) double {mustBeInteger, mustBePositive}
            end
            obj.requireWindow();
            if components(1) == components(2) || any(components > obj.NumComponents)
                error('patworks:app:Components', ...
                    'Choose two different components between 1 and %d.', obj.NumComponents);
            end
            obj.Components = components;
            prefix = obj.latentOf(obj.State).Prefix;
            obj.refreshView(prefix + components(1) + " vs " + prefix + components(2), 0, obj.SelectBudgetMs);
        end

        function colorBy(obj, key)
            %colorBy - Colour the samples in every view
            %   colorBy(APP, "cohort") colours calibration blue, test
            %   orange and validation green; colorBy(APP, NAME) colours by
            %   the column NAME of the sample table or the response NAME
            %   ("y": the first response): classes (text, categorical,
            %   logical or at most 10 whole numbers) in tab10 colours,
            %   numbers on a viridis scale with a colour bar. The marker
            %   always shows the cohort. A name that is both a column and
            %   a response means the column; "response:NAME" and
            %   "column:NAME" (the Key column of ColorChoices) choose
            %   explicitly. A view setting: undo skips it.
            arguments
                obj (1,1) patworks.app.Explore
                key {mustBeTextScalar}
            end
            obj.requireWindow();
            key = obj.colorKey(string(key));
            [keys, labels] = obj.colorItems();
            obj.ColorBy = key;
            obj.refreshView("Coloured by " + labels(keys == key), 0, obj.SelectBudgetMs);
        end

        function showLower(obj, view)
            %showLower - The lower plot: loadings, explained variance, contributions or the component path
            %   showLower(APP, VIEW) with VIEW
            %       "loadings"  - the two chosen loadings over the axis
            %       "variance"  - explained variance per component
            %       "qcontrib"  - Q contributions of the selected sample:
            %                     its residual at each model-input variable
            %                     (the squares sum to its Q), against the
            %                     largest calibration amplitude
            %       "t2contrib" - T² contributions of the selected sample
            %                     (patworks.diagnostics.modelContributions)
            %       "lvpath"    - Q and T² of the selected sample with 1 to
            %                     A components, each over its limit at that
            %                     count (PCA)
            %   With several samples selected the contributions and the path
            %   are those of the first. A view setting: undo skips it.
            arguments
                obj (1,1) patworks.app.Explore
                view {mustBeTextScalar, mustBeMember(view, ["loadings", "variance", "qcontrib", "t2contrib", "lvpath"])}
            end
            obj.requireWindow();
            obj.LowerView = string(view);
            actions = ["Loadings over the axis", "Explained variance per component", ...
                "Q contributions of the selected sample", "T² contributions of the selected sample", ...
                "Q and T² of the selected sample by number of components"];
            obj.refreshView(actions(obj.LowerViews == obj.LowerView), 0, obj.SelectBudgetMs);
        end

        function selectSamples(obj, rows, add)
            %selectSamples - Select samples (rows of Data) in every view
            %   selectSamples(APP, ROWS) selects ROWS; selectSamples(APP,
            %   ROWS, true) adds them to the selection. The status bar names
            %   them. Selecting changes nothing else: no sample is excluded.
            arguments
                obj (1,1) patworks.app.Explore
                rows {mustBeNumeric, mustBeInteger, mustBePositive}
                add (1,1) logical = false
            end
            obj.requireWindow();
            rows = reshape(double(rows), [], 1);
            if any(rows > obj.Data.NumSamples)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', obj.Data.NumSamples);
            end
            if add
                rows = [obj.State.Selection; rows];
            end
            candidate = obj.State;
            candidate.Selection = sort(unique(rows));
            obj.transact(obj.selectionText(candidate.Selection), candidate, Record=false);
        end

        function clearSelection(obj)
            %clearSelection - Select nothing (Esc)
            arguments
                obj (1,1) patworks.app.Explore
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Selection = zeros(0, 1);
            obj.transact("Selection cleared", candidate, Record=false);
        end

        function ids = copySelection(obj)
            %copySelection - The SampleIDs of the selection; also on the clipboard
            %   IDS = copySelection(APP) returns a string column and puts it
            %   on the clipboard as a MATLAB string array (["S03" "S17"]).
            arguments
                obj (1,1) patworks.app.Explore
            end
            ids = string(obj.Data.SampleID(obj.State.Selection));
            ids = reshape(ids, [], 1);
            text = "[" + strjoin("""" + ids.' + """", " ") + "]";
            try
                clipboard('copy', char(text));
                obj.setStatus("Copied " + numel(ids) + " SampleIDs: " + text);
            catch
                obj.setStatus("No clipboard here: copySelection(app) returns the IDs.");
            end
        end

        function resetView(obj)
            %resetView - Automatic limits in every view
            arguments
                obj (1,1) patworks.app.Explore
            end
            obj.requireWindow();
            if ~obj.hasWindow()
                return
            end
            obj.Plots.Map.resetView();
            obj.Plots.Diagnostics.resetView();
            if obj.LowerView == "loadings"
                set(obj.Plots.Lower.Axes, 'XLimMode', 'auto');
            end
            fitLower(obj.Plots.Lower);
        end

        function value = result(obj)
            %RESULT - The latent model, unfitted and fitted, its limits, the map and the selection
            %   R = RESULT(APP) returns a struct with
            %       PCA      - the unfitted latent model: PCA, or RotatedPCA
            %                  or SparsePCA while that method is shown (a
            %                  Pipeline with the recipe in front when it is
            %                  on); [] for a model given as Model=
            %       Fitted   - fit(PCA, CAL): fitted on the calibration rows;
            %                  the model given as Model=, as it is
            %       T2, Q    - patworks.outliers.HotellingT2 and QResiduals
            %                  of Fitted, fitted on the calibration rows at
            %                  Confidence (0.95 by default)
            %       Map      - the fitted UMAP or TSNE (or Pipeline) of the
            %                  map shown; [] for latent scores. A map not
            %                  yet computed is computed now
            %       Samples  - the selection: table of Row (rows of Data),
            %                  SampleID and Occurrence (the scan of that
            %                  SampleID, 1, 2, ... in row order of the data
            %                  as given, before the Curation, as
            %                  patworks.Curation counts it), one row per
            %                  selected scan
            %       Restore  - reopens the window as it is (Restore=)
            %   PCA, Fitted, T2, Q, Map and Samples are identical (isequal)
            %   to pca, pcaFitted, t2, q, map and selectedSamples of
            %   generateCode(APP).
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Explore
            end
            state = obj.State;
            entry = obj.latentEntry(state);
            map = [];
            shown = obj.lookup(state.Method);
            if shown.Explicit
                computed = obj.mapEntry(state);
                map = computed.Model;
            end
            template = [];
            if ~obj.hasGiven()
                template = obj.withRecipe(obj.latentTemplate(state), state);
            end
            value = struct('PCA', template, 'Fitted', entry.Model, 'T2', entry.T2, 'Q', entry.Q, ...
                'Map', map, 'Samples', obj.Keys.keys(state.Selection), 'Restore', []);
            value.Restore = obj.restorePoint();
        end

        function code = generateCode(obj)
            %generateCode - The analysis as a MATLAB script
            %   CODE = generateCode(APP) fits the same models on the same
            %   rows with the public API: pca (the unfitted latent model:
            %   PCA, RotatedPCA or SparsePCA), pcaFitted,
            %   t2 and q (limits), map (UMAP or t-SNE, else []),
            %   selectedRows and selectedSamples (Row, SampleID,
            %   Occurrence).
            %   The data is the variable you passed (data, or X with y,
            %   axisValues and samples for a matrix); the Recipe is recipe;
            %   a model given as Model= is read as it is (ModelName, model
            %   by default) and pca is [].
            %   Commented lines draw the views as figures (patworks.plot).
            %
            %   See also result
            arguments
                obj (1,1) patworks.app.Explore
            end
            [lines, dataName] = obj.dataLines();
            calName = dataName;
            if ~all(obj.IsCal)
                calName = "cal";
                if dataName == "cal"
                    calName = "calRows";
                end
                lines(end+1) = calName + " = " + dataName + ...
                    ".role(""calibration"");   % every model is fitted on these rows only";
            end
            state = obj.State;
            if state.UseRecipe
                lines(end+1) = "% recipe: the unfitted Pipeline passed as Recipe (" + obj.recipeText() + ")";
            end
            if obj.hasGiven()
                lines(end+1) = "pca = [];   % pcaFitted is the model given, read at the top";
            else
                [~, pca] = obj.latentTemplate(state);
                switch obj.latentOf(state).Key
                    case "rotatedpca"
                        lines(end+1) = "% RotatedPCA centres on the calibration mean and rotates the PCA loadings";
                    case "sparsepca"
                        lines(end+1) = "% SparsePCA centres on the calibration mean; L1Bound makes the loadings sparse";
                    otherwise
                        lines(end+1) = "% PCA centres on the calibration mean";
                end
                lines(end+1) = "pca = " + obj.withRecipe(pca, state) + ";";
                lines(end+1) = "pcaFitted = fit(pca, " + calName + ");";
            end
            level = "";
            if state.Confidence ~= obj.DefaultConfidence
                level = ", Confidence=" + patworks.app.internal.EstimatorCatalogue.literal(state.Confidence);
            end
            lines(end+1) = "t2 = fit(patworks.outliers.HotellingT2(pcaFitted" + level + "), " + calName + ...
                ");   % limit: t2.PredictionLimit";
            lines(end+1) = "q = fit(patworks.outliers.QResiduals(pcaFitted" + level + "), " + calName + ...
                ");    % limit: q.CriticalValue";
            entry = obj.lookup(state.Method);
            if entry.Explicit
                call = entry.Class + "(" + optionText(entry, state.Settings.(entry.Key)) + ")";
                lines(end+1) = "map = fit(" + obj.withRecipe(call, state) + ", " + calName + ");";
                if ~entry.Transforms
                    lines(end+1) = "% t-SNE places the calibration rows only: it cannot map new samples.";
                end
            else
                lines(end+1) = "map = [];   % the scores of pcaFitted are the map";
            end
            rows = state.Selection;
            if isempty(rows)
                lines(end+1) = "selectedRows = zeros(0, 1);";
            else
                lines(end+1) = "selectedRows = " + mat2str(rows) + ";   % rows of " + dataName;
            end
            lines(end+1) = "sampleIDs = string(" + dataName + ".SampleID(:));";
            if isempty(obj.Curation)
                lines(end+1) = "% Occurrence: the scan of its SampleID (1, 2, ... in row order)";
                lines(end+1) = "scans = arrayfun(@(r) nnz(sampleIDs(1:r) == sampleIDs(r)), selectedRows);";
            else
                % Counted over the data as given (as patworks.Curation counts),
                % which the curated rows no longer show: written out.
                scans = obj.Keys.keys(rows).Occurrence;
                text = "zeros(0, 1)";
                if ~isempty(scans)
                    text = mat2str(scans);
                end
                lines(end+1) = "% Occurrence: the scan of its SampleID in the data before curation, as";
                lines(end+1) = "% patworks.Curation counts it (1, 2, ... in row order)";
                lines(end+1) = "scans = " + text + ";";
            end
            lines(end+1) = "selectedSamples = table(selectedRows, sampleIDs(selectedRows), scans, ...";
            lines(end+1) = "    'DimensionNames', {'Sample', 'Variables'}, 'VariableNames', {'Row', 'SampleID', 'Occurrence'});";
            lines = [lines, obj.figureLines(dataName, calName)];
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return what you hand back
            %   R = patworks.app.Explore.pick(D, ...) opens the window like
            %   patworks.app.Explore(D, ...) and waits. R is result(APP)
            %   when you press "Use" and [] when you close the window.
            %
            %   Example:
            %       % r = patworks.app.Explore.pick(d);   % waits for you
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));
            catch
                % An expression, or no input: the window's default name.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name);
            app = patworks.app.Explore(args{:});
            value = app.waitForResult();
        end

        function value = maps()
            %MAPS - Table of the sample maps the window offers
            %   T = patworks.app.Explore.maps() returns one row per map:
            %   Key, Label, Class, Options (the settings the window edits),
            %   Transforms (new rows can be placed on the map), Explicit
            %   (computed only on Compute) and Latent (the model behind the
            %   scores, loadings, T² vs Q and explained variance; the maps
            %   that are not latent show the PCA there).
            library = mapLibrary(40, 100);
            count = numel(library);
            options = strings(count, 1);
            for k = 1:count
                if ~isempty(library(k).Options)
                    options(k) = strjoin([library(k).Options.Name], ", ");
                end
            end
            value = table([library.Key].', [library.Label].', [library.Class].', options, ...
                [library.Transforms].', [library.Explicit].', [library.Latent].', ...
                'VariableNames', {'Key', 'Label', 'Class', 'Options', 'Transforms', 'Explicit', 'Latent'});
        end
    end

    methods (Static, Hidden)
        function mustBeConfidence(value)
            %mustBeConfidence - A confidence level: one real number strictly between 0 and 1
            if ~(isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value) && ...
                    value > 0 && value < 1)
                error('patworks:app:Confidence', ...
                    'Confidence must be one number between 0 and 1 (0.95 for 95 %% limits).');
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % Fit the PCA model the candidate needs (cached); maps are
            % computed only on Compute.
            if any(candidate.Selection > obj.Data.NumSamples)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', obj.Data.NumSamples);
            end
            patworks.app.Explore.mustBeConfidence(candidate.Confidence);
            if obj.hasGiven() && (candidate.Method ~= obj.GivenKey || ...
                    candidate.NumComponents ~= obj.GivenCount || candidate.UseRecipe)
                error('patworks:app:GivenModel', 'The model given is shown as it is: nothing can refit it.');
            end
            obj.latentEntry(candidate);
        end

        function draw(obj)
            % Bring every control and view up to date; each view is drawn
            % again only when what it shows changed.
            obj.syncControls();
            obj.phase("controls");
            % Each scatter legend is brought up to date once, at the end.
            views = [obj.Plots.Map, obj.Plots.Diagnostics];
            for view = views
                view.holdLegend(true);
            end
            release = onCleanup(@() releaseLegends(views)); %#ok<NASGU>
            obj.drawColors();
            obj.drawMap();
            obj.phase("map");
            obj.drawDiagnostics();
            obj.phase("diagnostics");
            obj.drawLower();
            obj.phase("lower plot");
            obj.drawSelection();
            obj.phase("selection");
        end

        function fields = restoreFields(obj)
            % The view settings and every PCA fit and map so far: reopened
            % with the same inputs, nothing is fitted again.
            selected = obj.Keys.keys(obj.State.Selection);
            fields = struct('Components', obj.Components, 'ColorBy', obj.ColorBy, ...
                'LowerView', obj.LowerView, ...
                'SelectedIDs', selected.SampleID, 'SelectedScans', selected.Occurrence, ...
                'PCAKeys', {keys(obj.PCACache)}, 'PCA', {values(obj.PCACache)}, ...
                'MapKeys', {keys(obj.MapCache)}, 'Maps', {values(obj.MapCache)});
        end

        function state = restoreState(obj, restore, sameInput)
            % The view settings of RESTORE; its fits only when the inputs
            % have the stamp they had.
            fields = restore.Fields;
            if isfield(fields, 'ColorBy') && any(obj.colorItems() == string(fields.ColorBy))
                obj.ColorBy = string(fields.ColorBy);
            end
            if isfield(fields, 'LowerView') && ismember(string(fields.LowerView), obj.LowerViews)
                obj.LowerView = string(fields.LowerView);
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            % A Restore from before a method was offered has no settings
            % for it: its defaults.
            if isstruct(state) && isfield(state, 'Settings') && isstruct(state.Settings)
                for entry = reshape(obj.Library, 1, [])
                    if ~isfield(state.Settings, entry.Key)
                        state.Settings.(entry.Key) = entry.Defaults;
                    end
                end
            end
            % A Restore from before the confidence was a setting: 95 %, the
            % limits it drew.
            if isstruct(state) && ~isfield(state, 'Confidence')
                state.Confidence = obj.DefaultConfidence;
            end
            % A model given as Model= is shown as it is, whatever the
            % Restore held.
            if obj.hasGiven() && isstruct(state)
                state.Method = obj.GivenKey;
                state.NumComponents = obj.GivenCount;
                state.UseRecipe = false;
            end
            if isfield(fields, 'Components') && isnumeric(fields.Components) && ...
                    numel(fields.Components) == 2 && isfield(state, 'NumComponents') && ...
                    all(fields.Components >= 1 & fields.Components <= state.NumComponents) && ...
                    fields.Components(1) ~= fields.Components(2)
                obj.Components = reshape(double(fields.Components), 1, 2);
            end
            if sameInput
                refill(obj.PCACache, fields, 'PCAKeys', 'PCA');
                refill(obj.MapCache, fields, 'MapKeys', 'Maps');
            elseif isfield(state, 'Selection')
                % Other inputs: the rows may name other scans now. Find the
                % selected scans by SampleID and scan; those gone are dropped.
                rows = zeros(0, 1);
                if isfield(fields, 'SelectedIDs') && isfield(fields, 'SelectedScans')
                    rows = obj.Keys.rowsOf(string(fields.SelectedIDs), double(fields.SelectedScans));
                end
                state.Selection = reshape(unique(rows), [], 1);
            end
        end

        function stamp = inputStamp(obj)
            % The data, its curation and the recipe: what every fit depends on.
            if obj.hasGiven()
                stamp = patworks.app.internal.AppWindow.fingerprint(obj.Original, obj.Curation, obj.Recipe, obj.Given);
            else
                stamp = patworks.app.internal.AppWindow.fingerprint(obj.Original, obj.Curation, obj.Recipe);
            end
        end

        function text = describeResult(obj, value)
            latent = obj.latentOf(obj.State);
            text = "the " + latent.Model + " model (" + obj.NumComponents + " " + latent.Prefix + ...
                ") with its T² and Q limits";
            if obj.hasGiven()
                text = "the fitted " + latent.Model + " model given (" + obj.NumComponents + " " + ...
                    latent.Prefix + ") with its T² and Q limits";
            end
            if ~isempty(value.Map)
                shown = obj.lookup(obj.Method);
                text = text + ", the " + shown.Label + " map";
            end
            text = text + " and " + height(value.Samples) + " selected samples";
        end

        function navigate(obj, offset)
            % Arrow keys move a single selection to the previous or next row.
            count = obj.Data.NumSamples;
            rows = obj.State.Selection;
            if isempty(rows)
                target = 1 + (offset < 0) * (count - 1);
            else
                target = mod(rows(end) - 1 + offset, count) + 1;
            end
            obj.selectSamples(target);
        end

        function handled = onKey(obj, event)
            % Esc clears the selection; R computes the UMAP or t-SNE map.
            handled = false;
            key = lower(string(event.Key));
            if key == "escape" && ~isempty(obj.State.Selection)
                obj.clearSelection();
                handled = true;
            elseif key == "r" && isempty(event.Modifier)
                obj.compute();
                handled = true;
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next sample"; ...
                "R", "Compute the UMAP or t-SNE map"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Hide this help, clear the selection"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "Select the nearest sample in every view (empty space: none)"; ...
                "Shift+click", "Add a sample to the selection, or take it out"; ...
                "Shift+drag", "Add the samples in the box"; ...
                "Drag", "Pan"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Reset the view"];
        end
    end

    methods (Access = private)
        % ---- data ------------------------------------------------------

        function readData(obj, data, y, axisValues, samples, curation)
            % The data as a SpectralData (a matrix wrapped as the code
            % wraps it), the Curation applied, the cohorts.
            data = patworks.app.internal.WindowInput.orBundled(data, "beer");
            if isa(data, 'patworks.SpectralData')
                if ~isscalar(data)
                    error('patworks:app:DataType', 'Give one SpectralData.');
                end
                if ~isempty(y) || ~isempty(axisValues) || ~isempty(samples)
                    error('patworks:app:AxisWithData', ...
                        'A SpectralData carries its own responses, axis and sample table; pass Y, Axis and Samples only with a matrix.');
                end
                obj.Original = data;
            elseif isnumeric(data) || islogical(data)
                X = patworks.internal.matrix(data);
                obj.InputKind = "matrix";
                args = {};
                parts = struct('Y', false, 'Axis', false, 'Samples', false);
                if ~isempty(y)
                    if ~(isnumeric(y) || islogical(y)) || size(y, 1) ~= size(X, 1) && numel(y) ~= size(X, 1)
                        error('patworks:app:TargetSize', 'Y must have one row per spectrum.');
                    end
                    args = [args, {'Y', y}];
                    parts.Y = true;
                end
                if ~isempty(axisValues)
                    if ~isvector(axisValues) || numel(axisValues) ~= size(X, 2)
                        error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                    end
                    args = [args, {'Axis', axisValues}];
                    parts.Axis = true;
                end
                if ~isempty(samples)
                    if ~istable(samples) || height(samples) ~= size(X, 1)
                        error('patworks:app:SamplesSize', 'Samples must be a table with one row per spectrum.');
                    end
                    args = [args, {'Samples', samples}];
                    parts.Samples = true;
                end
                obj.MatrixParts = parts;
                obj.Original = patworks.SpectralData(X, args{:});
            else
                error('patworks:app:DataType', 'Give a patworks.SpectralData or a numeric matrix.');
            end
            explored = obj.Original;
            if ~isequal(curation, patworks.Curation())
                obj.Curation = curation;
                explored = apply(curation, explored);
            end
            obj.Data = explored;
            count = explored.NumSamples;
            obj.SampleIDs = reshape(string(explored.SampleID), [], 1);
            % Scans are counted over the data as given, as patworks.Curation
            % counts them: a key names the same scan whatever is excluded.
            kept = [];
            if ~isempty(obj.Curation)
                kept = find(obj.Curation.keepRows(obj.Original));
            end
            obj.Keys = patworks.app.internal.SampleSelection(string(obj.Original.SampleID), Kept=kept);
            % The rule every window shares (blank roles, missing calibration).
            [obj.IsCal, roles] = patworks.app.internal.calibrationRows(explored, ...
                Purpose="the models are fitted on those rows");
            obj.Cohort = upper(extractBefore(roles, 2)) + extractAfter(roles, 1);
            if all(obj.IsCal)
                obj.Cal = explored;
            else
                obj.Cal = explored.role("calibration");
            end
        end

        function readRecipe(obj, recipe)
            if isempty(recipe)
                return
            end
            % The check every window shares.
            patworks.app.internal.checkRecipe(recipe, "the window fits it on the calibration rows");
            obj.Recipe = recipe;
        end

        function readModel(obj, model, name)
            % A fitted PCA, RotatedPCA or SparsePCA (or a fitted Pipeline
            % ending in one) given as Model=: shown as it is, never refitted.
            if isempty(model)
                return
            end
            if ~isempty(obj.Recipe)
                error('patworks:app:GivenModel', ...
                    'A model given as Model= carries its own preprocessing (a Pipeline): leave out Recipe=.');
            end
            [~, final] = patworks.internal.unnestModel(model);
            if isa(final, 'patworks.decomposition.RotatedPCA')
                key = "rotatedpca";
            elseif isa(final, 'patworks.decomposition.SparsePCA')
                key = "sparsepca";
            elseif isa(final, 'patworks.decomposition.PCA')
                key = "pca";
            else
                error('patworks:app:ModelType', ...
                    'Model must be a fitted PCA, RotatedPCA or SparsePCA, or a fitted Pipeline ending in one (this is a %s).', ...
                    class(final));
            end
            if ~(isequal(model.IsFitted, true) && isequal(final.IsFitted, true))
                error('patworks:app:NotFitted', ...
                    'Model must be fitted: fit it first, or open Explore without Model= to fit one here.');
            end
            if model.NumFeaturesIn ~= obj.Data.NumVariables
                error('patworks:app:FeatureMismatch', ...
                    'The model takes %d variables; the data has %d (after the Curation).', ...
                    model.NumFeaturesIn, obj.Data.NumVariables);
            end
            count = size(final.XLoadings, 2);
            if count < 2
                error('patworks:app:ComponentCount', ...
                    'The model has %d component; the scores plot shows two: give a model of 2 or more.', count);
            end
            name = string(name);
            if ~isvarname(name)
                error('patworks:app:ModelName', ...
                    'ModelName must be a valid MATLAB variable name (the code reads the model by it): "%s" is not.', name);
            end
            read = obj.inputNames();
            if ismember(name, read)
                error('patworks:app:ModelName', ...
                    'ModelName "%s" is a name the code reads the data by (%s): choose another.', ...
                    name, strjoin(read, ", "));
            end
            obj.Given = model;
            obj.GivenKey = key;
            obj.GivenCount = count;
            obj.ModelName = name;
        end

        function names = inputNames(obj)
            % The variables the generated code reads the data from (and
            % the copy it makes of a data name the script would assign).
            name = obj.VariableName;
            if obj.InputKind == "matrix"
                if strlength(name) == 0 || ~isvarname(name)
                    name = "X";
                end
                names = name;
                parts = obj.MatrixParts;
                optional = ["y", "axisValues", "samples"];
                names = [names, optional([parts.Y, parts.Axis, parts.Samples])];
            elseif strlength(name) == 0 || ~isvarname(name)
                names = "data";
            else
                [copy, ~] = patworks.app.internal.scriptName(name, strings(1, 0), obj.ScriptNames);
                names = unique([name, copy], 'stable');
            end
        end

        function tf = hasGiven(obj)
            % A fitted model was given as Model=.
            tf = ~isempty(obj.Given);
        end

        function refuseRefit(obj, what)
            error('patworks:app:GivenModel', ...
                'The window shows the fitted %s given as Model= as it is: %s would refit it. Open Explore without Model= to fit models here.', ...
                obj.latentOf(obj.State).Model, what);
        end

        function text = recipeText(obj)
            % "SNV → SavGol": the steps of the recipe.
            names = strings(1, numel(obj.Recipe.Steps));
            for k = 1:numel(names)
                names(k) = string(regexprep(class(obj.Recipe.Steps{k}), '^.*\.', ''));
            end
            text = strjoin(names, " → ");
        end

        function estimator = withRecipe(obj, estimator, state)
            % The model to fit: ESTIMATOR, behind the recipe when it is on
            % (objects, or their code when ESTIMATOR is text).
            if ~state.UseRecipe
                return
            end
            if isstring(estimator)
                estimator = "patworks.Pipeline([recipe.Steps, {" + estimator + "}])";
            else
                estimator = patworks.Pipeline([obj.Recipe.Steps, {estimator}]);
            end
        end

        % ---- models (cached) -------------------------------------------

        function spec = latentOf(obj, state)
            % The library entry of the latent model of STATE: the method
            % shown when it is latent, else PCA (behind UMAP and t-SNE).
            if obj.hasGiven()
                spec = obj.lookup(obj.GivenKey);
                return
            end
            spec = obj.lookup(state.Method);
            if ~spec.Latent
                spec = obj.lookup("pca");
            end
        end

        function width = latentWidth(obj, state)
            % Variables the latent model of STATE is fitted on: the
            % calibration width, or what the recipe hands on when it is on
            % (a range or index selector narrows it), found once.
            width = obj.Cal.NumVariables;
            if ~state.UseRecipe || isempty(obj.Recipe)
                return
            end
            if isnan(obj.RecipeWidth)
                prepared = transform(fit(obj.Recipe, obj.Cal), obj.Cal);
                if isa(prepared, 'patworks.SpectralData')
                    obj.RecipeWidth = prepared.NumVariables;
                else
                    obj.RecipeWidth = size(prepared, 2);
                end
            end
            width = obj.RecipeWidth;
        end

        function [settings, note, top] = latentSettings(obj, spec, state)
            % The settings the model of SPEC is fitted with in STATE.
            % SparsePCA: L1Bound [] (the default) is max(1, sqrt(p)/2) of
            % the fitted width p, as the class's own default; a stored
            % bound outside [1, sqrt(p)] (the recipe or the data became
            % narrower) is clamped, and NOTE says so.
            settings = state.Settings.(spec.Key);
            note = "";
            top = NaN;
            if spec.Key ~= "sparsepca"
                return
            end
            width = obj.latentWidth(state);
            top = sqrt(width);
            stored = settings.L1Bound;
            if isempty(stored)
                settings.L1Bound = max(1, top / 2);
                return
            end
            settings.L1Bound = min(max(stored, 1), top);
            if settings.L1Bound ~= stored
                note = sprintf(" · L1Bound %.4g used as %.4g, the largest for %d variables", ...
                    stored, settings.L1Bound, width);
            end
        end

        function [template, code] = latentTemplate(obj, state)
            % The unfitted latent model of STATE, and its constructor call.
            spec = obj.latentOf(state);
            settings = obj.latentSettings(spec, state);
            [names, values] = modelArguments(spec, settings);
            pairs = reshape([cellstr(names); values], 1, []);
            template = feval(char(spec.Class), 'NumComponents', state.NumComponents, pairs{:});
            code = spec.Class + "(NumComponents=" + state.NumComponents;
            settings = optionText(spec, settings);
            if strlength(settings) > 0
                code = code + ", " + settings;
            end
            code = code + ")";
        end

        function key = latentKey(obj, state, withLimits)
            % The cache key of the latent model of STATE (a PCA keeps the
            % key it had before rotated and sparse PCA were offered, so a
            % Restore of then finds its fits), with its limits: a
            % confidence other than 95 % adds "|c" and its value
            % (WITHLIMITS false: the key of the model alone).
            if nargin < 3
                withLimits = true;
            end
            spec = obj.latentOf(state);
            if obj.hasGiven()
                key = sprintf('given|%d', obj.GivenCount);
            elseif spec.Key == "pca"
                key = sprintf('%d|%d', state.NumComponents, state.UseRecipe);
            else
                key = char(spec.Key + "|" + optionText(spec, obj.latentSettings(spec, state)) + "|" + ...
                    state.NumComponents + "|" + double(state.UseRecipe));
            end
            if withLimits && state.Confidence ~= obj.DefaultConfidence
                key = char(key + "|c" + patworks.app.internal.EstimatorCatalogue.literal(state.Confidence));
            end
        end

        function entry = latentEntry(obj, state)
            % The latent model of STATE (PCA, RotatedPCA or SparsePCA) with
            % its limits and values for every row.
            key = obj.latentKey(state);
            if isKey(obj.PCACache, key)
                entry = obj.PCACache(key);
                return
            end
            cal = obj.Cal;
            level = state.Confidence;
            base = obj.latentKey(state, false);
            if ~strcmp(base, key) && isKey(obj.PCACache, base)
                % The same model at another confidence: only the limits
                % are fitted again.
                entry = obj.PCACache(base);
                entry.T2 = fit(patworks.outliers.HotellingT2(entry.Model, Confidence=level), cal);
                entry.Q = fit(patworks.outliers.QResiduals(entry.Model, Confidence=level), cal);
                entry.T2Values = predictResiduals(entry.T2, obj.Data);
                entry.QValues = predictResiduals(entry.Q, obj.Data);
                obj.PCACache(key) = entry;
                return
            end
            spec = obj.latentOf(state);
            if obj.hasGiven()
                model = obj.Given;   % as it is: never refitted
            else
                model = fit(obj.withRecipe(obj.latentTemplate(state), state), cal);
            end
            t2 = fit(patworks.outliers.HotellingT2(model, Confidence=level), cal);
            q = fit(patworks.outliers.QResiduals(model, Confidence=level), cal);
            estimator = model;
            axisValues = obj.Data.Axis;
            axisLabel = obj.Data.axisLabel();
            prefix = [];
            if isa(model, 'patworks.Pipeline')
                [~, estimator, steps] = patworks.internal.unnestModel(model);
                meta = cal.metadata();
                if ~isempty(steps)   % a given Pipeline may hold the model alone
                    prefix = patworks.Pipeline.fromFittedSteps(steps);
                    meta = prefix.transformMetadata(meta);
                end
                width = estimator.NumFeaturesIn;
                if isfield(meta, 'XAxis') && numel(meta.XAxis) == width
                    axisValues = reshape(double(meta.XAxis), 1, []);
                else
                    axisValues = 1:width;
                    axisLabel = "Variable";
                end
            end
            if spec.Key == "pca"
                loadings = estimator.Components.';
            else
                loadings = estimator.XLoadings;
            end
            if isa(estimator, 'patworks.decomposition.PCA') && estimator.Whiten
                % A whitened PCA (given as Model=): the raw scores, the
                % scale of XScores, the ellipse and T², not the unit
                % variance scores transform returns.
                prepared = obj.Data.X;
                if ~isempty(prefix)
                    prepared = double(transform(prefix, obj.Data));
                end
                scores = estimator.transformLatent(prepared);
            else
                scores = double(transform(model, obj.Data));
            end
            entry = struct('Model', model, 'T2', t2, 'Q', q, ...
                'Scores', scores, ...
                'CalScores', estimator.XScores, ...
                'T2Values', predictResiduals(t2, obj.Data), ...
                'QValues', predictResiduals(q, obj.Data), ...
                'Loadings', loadings, ...
                'Nonzero', sum(loadings ~= 0, 1), ...
                'Explained', 100 * reshape(estimator.ExplainedVarianceRatio, 1, []), ...
                'Axis', axisValues, 'AxisLabel', axisLabel);
            obj.PCACache(key) = entry;
        end

        function key = mapKey(obj, state)
            % The cache key of a map: method, its settings, the recipe.
            entry = obj.lookup(state.Method);
            key = char(entry.Key + "|" + optionText(entry, state.Settings.(entry.Key)) + ...
                "|" + state.UseRecipe);
        end

        function computed = mapEntry(obj, state)
            % The UMAP or t-SNE map of STATE: fitted now unless cached.
            key = obj.mapKey(state);
            if isKey(obj.MapCache, key)
                computed = obj.MapCache(key);
                return
            end
            entry = obj.lookup(state.Method);
            values = state.Settings.(entry.Key);
            pairs = reshape([cellstr(fieldnames(values).'); struct2cell(values).'], 1, []);
            template = feval(char(entry.Class), pairs{:});
            model = fit(obj.withRecipe(template, state), obj.Cal);
            estimator = model;
            if isa(model, 'patworks.Pipeline')
                estimator = model.Steps{end};
            end
            coordinates = nan(obj.Data.NumSamples, 2);
            coordinates(obj.IsCal, :) = estimator.Embedding(:, 1:2);
            placed = obj.IsCal;
            if entry.Transforms && ~all(obj.IsCal)
                others = double(transform(model, obj.Data.rows(~obj.IsCal)));
                coordinates(~obj.IsCal, :) = others(:, 1:2);
                placed(:) = true;
            end
            % How well the map keeps each calibration sample's 5 nearest
            % neighbours (of the spectra the map was made from).
            trust = NaN;
            if obj.Cal.NumSamples > 10
                spectra = obj.Cal;
                if isa(model, 'patworks.Pipeline')
                    spectra = transform(patworks.Pipeline.fromFittedSteps(model.Steps(1:end-1)), spectra);
                end
                trust = patworks.metrics.trustworthiness(spectra, estimator);
            end
            computed = struct('Model', model, 'Coordinates', coordinates, 'Placed', placed, ...
                'Trustworthiness', trust);
            obj.MapCache(key) = computed;
        end

        function entry = lookup(obj, key)
            match = [obj.Library.Key] == string(key);
            if ~any(match)
                error('patworks:app:UnknownMethod', 'Unknown map "%s". Choose one of: %s.', ...
                    string(key), strjoin([obj.Library.Key], ", "));
            end
            entry = obj.Library(match);
        end

        function mustBeComponentCount(obj, count)
            if ~(isscalar(count) && count == fix(count) && count >= 2 && count <= obj.MaxComponents)
                error('patworks:app:ComponentCount', ...
                    'NumComponents must be a whole number from 2 to %d.', obj.MaxComponents);
            end
        end

        % ---- colours ---------------------------------------------------

        function [keys, labels, kinds] = colorItems(obj)
            % Cohort, then each response, then each column of the sample table.
            d = obj.Data;
            keys = "cohort";
            labels = "Cohort";
            kinds = "cohort";
            for k = 1:d.NumResponses
                keys(end+1, 1) = "response:" + d.ResponseNames(k); %#ok<AGROW>
                labels(end+1, 1) = d.ResponseNames(k); %#ok<AGROW>
                kinds(end+1, 1) = "response"; %#ok<AGROW>
            end
            columns = string(d.Samples.Properties.VariableNames);
            columns = columns(~ismember(columns, ["SampleID", "Role"]));
            for name = columns
                values = d.Samples.(name);
                if ~(isnumeric(values) || islogical(values) || iscategorical(values) || ...
                        isstring(values) || iscellstr(values)) || size(values, 2) ~= 1
                    continue
                end
                label = name;
                if any(lower(d.ResponseNames) == lower(name))
                    label = name + " (sample table)";
                end
                keys(end+1, 1) = "column:" + name; %#ok<AGROW>
                labels(end+1, 1) = label; %#ok<AGROW>
                kinds(end+1, 1) = "column"; %#ok<AGROW>
            end
        end

        function key = defaultColor(obj, given)
            keys = obj.colorItems();
            if strlength(given) > 0
                key = obj.colorKey(given);
                return
            end
            key = "cohort";
            if numel(unique(obj.Cohort)) > 1
                return
            end
            d = obj.Data;
            if d.hasClassLabels()
                column = d.ClassColumn;
                if strlength(column) == 0
                    column = "Class";
                end
                if any(keys == "column:" + column)
                    key = "column:" + column;
                    return
                end
            end
            if d.NumResponses > 0
                key = "response:" + d.ResponseNames(1);
            end
        end

        function key = colorKey(obj, given)
            % The ColorChoices key of a ColorBy request: a key, "cohort"
            % (or "role"), a column of the sample table, a response, or
            % "y" for the first response (names in any case).
            [keys, labels] = obj.colorItems();
            index = find(keys == given, 1);
            if isempty(index)
                name = lower(given);
                columns = lower(extractAfter(keys, "column:"));
                responses = lower(extractAfter(keys, "response:"));
                if any(name == ["cohort", "role"])
                    index = 1;
                elseif any(columns == name)
                    index = find(columns == name, 1);
                elseif any(responses == name)
                    index = find(responses == name, 1);
                elseif name == "y"
                    index = find(startsWith(keys, "response:"), 1);
                end
            end
            if isempty(index)
                error('patworks:app:ColorBy', 'Colour by one of: %s.', ...
                    strjoin(["cohort"; labels(2:end)], ", "));
            end
            key = keys(index);
        end

        function text = recipeSuffix(obj, state)
            % " · after SNV → SavGol" while the recipe is on, else "".
            text = "";
            if state.UseRecipe
                text = " · after " + obj.recipeText();
            end
        end

        function colors = resolveColors(obj)
            % RGB per row of Data for ColorBy, with the legend names.
            colors = struct('Key', obj.ColorBy, 'RGB', [], 'Names', strings(0, 1), ...
                'KeyColors', zeros(0, 3), 'Limits', [], 'Label', "", 'Kind', "cohort");
            if obj.ColorBy == "cohort"
                return
            end
            d = obj.Data;
            parts = split(obj.ColorBy, ":");
            name = join(parts(2:end), ":");
            if parts(1) == "response"
                index = find(d.ResponseNames == name, 1);
                spec = patworks.plot.internal.colorSpec(d, d.Y(:, index));
                spec.Label = d.responseLabel(index);
            else
                spec = patworks.plot.internal.colorSpec(d, d.Samples.(name));
                spec.Label = name;
            end
            [grey, missingLabel] = patworks.plot.internal.missingColor();
            count = d.NumSamples;
            rgb = repmat(grey, count, 1);
            colors.Label = spec.Label;
            if spec.Kind == "categorical"
                colors.Kind = "categorical";
                groups = spec.Groups;
                keyColors = zeros(numel(groups), 3);
                extra = 0;
                for k = 1:numel(groups)
                    standard = patworks.plot.internal.isStandardRole(groups(k));
                    if groups(k) == missingLabel
                        color = grey;
                    else
                        color = patworks.plot.internal.roleStyle(groups(k), extra + 1, groups);
                    end
                    if ~standard
                        extra = extra + 1;
                    end
                    keyColors(k, :) = color;
                    members = spec.Values == groups(k);
                    rgb(members, :) = repmat(color, nnz(members), 1);
                end
                colors.Names = groups + " · " + arrayfun(@(g) nnz(spec.Values == g), groups);
                colors.KeyColors = keyColors;
            else
                colors.Kind = "continuous";
                values = spec.Values;
                finite = isfinite(values);
                limits = [min(values(finite)), max(values(finite))];
                if isempty(limits)
                    limits = [0 1];
                elseif limits(2) <= limits(1)
                    limits = limits(1) + [-0.5 0.5];
                end
                map = patworks.plotting.internal.colorMap('viridis');
                position = (values(finite) - limits(1)) / (limits(2) - limits(1));
                rgb(finite, :) = interp1(linspace(0, 1, size(map, 1)), map, position);
                colors.Limits = limits;
                if any(~finite)
                    colors.Names = missingLabel + " · " + nnz(~finite);
                    colors.KeyColors = grey;
                end
            end
            colors.RGB = rgb;
        end

        % ---- drawing ---------------------------------------------------

        function drawColors(obj)
            % The colours of every row (both scatter views take them from here).
            if obj.Drawn.Colors == obj.ColorBy
                return
            end
            obj.Colors = obj.resolveColors();
            obj.Drawn.Colors = obj.ColorBy;
            colors = obj.Colors;
            scale = obj.Plots.Scale;
            continuous = colors.Kind == "continuous";
            if continuous
                if isempty(scale) || ~isvalid(scale)
                    % Horizontal, above the two scatter views: an east bar
                    % took about 65 px of width from both of them (and the
                    % loadings) at 1024 px, where width is what they lack.
                    scale = patworks.app.internal.ColorScale( ...
                        [obj.Plots.Map.Axes, obj.Plots.Diagnostics.Axes], colors.Limits, colors.Label, ...
                        Tag="ColorScale", Tile="north");
                    obj.own(scale);
                    obj.Plots.Scale = scale;
                else
                    scale.setLimits(colors.Limits);
                    scale.Colorbar.Label.String = colors.Label;
                end
            end
            if ~isempty(scale) && isvalid(scale) && isvalid(scale.Colorbar)
                scale.Colorbar.Visible = matlab.lang.OnOffSwitchState(continuous);
            end
            % Points already drawn take the new colours in place (no
            % redraw, the zoom stays); new points take them in drawMap.
            map = obj.Plots.Map;
            % A colour bar carries continuous colours: the cohort keys show only their marker.
            map.setKeys(colors.Names, colors.KeyColors, MutedCohorts=continuous);
            if map.NumPoints == numel(obj.DrawnRows) && map.NumPoints > 0
                map.setColors(obj.rowColors(obj.DrawnRows));
            end
            diagnostics = obj.Plots.Diagnostics;
            diagnostics.setKeys(colors.Names, colors.KeyColors, MutedCohorts=continuous);
            if diagnostics.NumPoints == obj.Data.NumSamples
                diagnostics.setColors(obj.rowColors((1:obj.Data.NumSamples).'));
            end
        end

        function drawMap(obj)
            state = obj.State;
            entry = obj.lookup(state.Method);
            view = obj.Plots.Map;
            pca = obj.latentEntry(state);
            components = obj.validComponents();
            computed = [];
            if entry.Explicit && isKey(obj.MapCache, obj.mapKey(state))
                computed = obj.mapEntry(state);
            end
            signature = string(entry.Key) + "|" + mat2str(components) + "|" + state.NumComponents + ...
                "|" + state.UseRecipe + "|" + ~isempty(computed) + "|" + string(obj.mapKey(state)) + ...
                "|" + string(obj.latentKey(state));
            if signature == obj.Drawn.Map
                return
            end
            obj.Drawn.Map = signature;
            calCount = nnz(obj.IsCal);
            others = nnz(~obj.IsCal);
            if ~entry.Explicit
                rows = (1:obj.Data.NumSamples).';
                scores = pca.Scores;
                prefix = entry.Prefix;
                view.setTitle(entry.Label);
                if obj.hasGiven()
                    % The model given: its own fit, whatever rows made it.
                    info = prefix + components(1) + " vs " + prefix + components(2) + ...
                        " · fitted model given (not refitted)";
                else
                    info = prefix + components(1) + " vs " + prefix + components(2) + ...
                        latentNote(entry, obj.latentSettings(entry, state)) + " · mean-centred · fitted on " + ...
                        calCount + " calibration";
                end
                if others > 0
                    info = info + " · " + others + " projected";
                end
                view.setInfo(info + obj.recipeSuffix(state));
                labels = strings(1, 2);
                for k = 1:2
                    labels(k) = componentLabel(entry, components(k), pca.Explained(components(k)));
                end
                xlabel(view.Axes, labels(1));
                ylabel(view.Axes, labels(2));
                view.setPrompt("");
                view.setPoints(scores(:, components(1)), scores(:, components(2)), obj.Cohort, obj.SampleIDs);
                ellipse = patworks.outliers.scoreEllipse(pca.CalScores, Components=components, ...
                    Confidence=state.Confidence);
                view.setLimitCurve(ellipse.Curve(:, 1), ellipse.Curve(:, 2), "T² " + confidenceText(state.Confidence));
                view.setZeroLines(true);
            else
                view.setTitle(entry.Label + " map");
                view.setZeroLines(false);
                view.setLimitCurve([], [], "");
                xlabel(view.Axes, entry.Label + " 1");
                ylabel(view.Axes, entry.Label + " 2");
                if isempty(computed)
                    rows = zeros(0, 1);
                    view.setInfo("");
                    view.setPrompt("Press Compute to fit the " + entry.Label + " map on the " + calCount + ...
                        " calibration spectra");
                else
                    rows = find(computed.Placed);
                    info = "mean-centred · fitted on " + calCount + " calibration";
                    if others > 0 && entry.Transforms
                        info = info + " · " + others + " placed by transform";
                    elseif others > 0
                        info = info + " · cannot place the " + others + " others";
                    end
                    if isfinite(computed.Trustworthiness)
                        info = info + sprintf(" · trustworthiness %.2f", computed.Trustworthiness);
                    end
                    view.setInfo(info + obj.recipeSuffix(state));
                    view.setPrompt("");
                    view.setPoints(computed.Coordinates(rows, 1), computed.Coordinates(rows, 2), ...
                        obj.Cohort(rows), obj.SampleIDs(rows));
                end
            end
            obj.DrawnRows = rows;
            if ~isempty(rows)
                view.setColors(obj.rowColors(rows));
            end
            view.resetView();
        end

        function drawDiagnostics(obj)
            state = obj.State;
            signature = string(obj.latentKey(state));
            if signature == obj.Drawn.Diagnostics
                return
            end
            obj.Drawn.Diagnostics = signature;
            pca = obj.latentEntry(state);
            view = obj.Plots.Diagnostics;
            view.setPoints(pca.T2Values, pca.QValues, obj.Cohort, obj.SampleIDs);
            view.setColors(obj.rowColors((1:obj.Data.NumSamples).'));
            view.setLimitLines(pca.T2.PredictionLimit, pca.Q.CriticalValue, ...
                confidenceText(state.Confidence) + " limits");
            above = pca.T2Values > pca.T2.PredictionLimit | pca.QValues > pca.Q.CriticalValue;
            latent = obj.latentOf(state);
            info = state.NumComponents + " " + latent.Prefix;
            if latent.Key ~= "pca"
                % Correlated scores: T² whitens them with their covariance.
                info = info + " · T² on the full score covariance";
            end
            view.setInfo(info + " · limits from " + nnz(obj.IsCal) + ...
                char(160) + "calibration · " + nnz(above) + " beyond a limit");   % the number stays with its word
            view.resetView();
        end

        function drawLower(obj)
            state = obj.State;
            components = obj.validComponents();
            signature = obj.LowerView + "|" + mat2str(components) + "|" + string(obj.latentKey(state));
            sampleView = ismember(obj.LowerView, ["qcontrib", "t2contrib", "lvpath"]);
            if sampleView
                % The first selected sample, and how many are selected.
                signature = signature + "|" + mat2str(state.Selection(1:min(1, end))) + "|" + ...
                    numel(state.Selection);
            end
            if signature == obj.Drawn.Lower
                return
            end
            obj.Drawn.Lower = signature;
            lower = obj.Plots.Lower;
            set([lower.Band, lower.Contribution, lower.PathQ, lower.PathT2, lower.PathLimit], 'Visible', 'off');
            lower.Prompt.Visible = 'off';
            if isappdata(lower.Axes, 'PATworksPromptShown')   % by lowerPrompt
                rmappdata(lower.Axes, 'PATworksPromptShown');
                lower.Header.setFrame(true);
                patworks.app.internal.nativeNavigation(lower.Axes);   % the toolbar is back
            end
            lower.Legend.Visible = 'on';
            if sampleView
                set([lower.Lines, lower.Zero, lower.Bars, lower.Cumulative], 'Visible', 'off');
                obj.drawSampleView(state);
                placeLowerLegend(lower.Legend, lower.Axes, lower.Bars);
                return
            end
            pca = obj.latentEntry(state);
            latent = obj.latentOf(state);
            prefix = latent.Prefix;
            ax = lower.Axes;
            loadingsShown = obj.LowerView == "loadings";
            set([lower.Lines, lower.Zero], 'Visible', matlab.lang.OnOffSwitchState(loadingsShown));
            set([lower.Bars, lower.Cumulative], 'Visible', matlab.lang.OnOffSwitchState(~loadingsShown));
            if loadingsShown
                for k = 1:2
                    c = components(k);
                    set(lower.Lines(k), 'XData', pca.Axis, 'YData', pca.Loadings(:, c).', ...
                        'DisplayName', componentLabel(latent, c, pca.Explained(c)));
                end
                direction = 'normal';
                if patworks.app.internal.SpectraView.isWavenumber(pca.AxisLabel)
                    direction = 'reverse';
                end
                ax.XDir = direction;
                xlabel(ax, pca.AxisLabel);
                ylabel(ax, "Loading");
                set(ax, 'XLimMode', 'auto', 'XLimitMethod', 'tight');
                fitLower(lower);
                info = prefix + components(1) + " and " + prefix + components(2);
                switch latent.Key
                    case "rotatedpca"
                        heading = "Rotated loadings";
                    case "sparsepca"
                        heading = "Sparse loadings";
                        info = info + sprintf(' · %d and %d of %d nonzero', pca.Nonzero(components(1)), ...
                            pca.Nonzero(components(2)), size(pca.Loadings, 1));
                    otherwise
                        heading = "Loadings";
                end
                lower.Header.setTitle(heading);
                lower.Header.setInfo(info + obj.recipeSuffix(state));
                lower.Legend.PlotChildren = lower.Lines;
            else
                count = numel(pca.Explained);
                shades = repmat([0.74 0.80 0.87], count, 1);   % the other components, tinted
                tab10 = patworks.plotting.internal.colorMap('tab10');
                shades(components, :) = repmat(tab10(1, :), 2, 1);
                set(lower.Bars, 'XData', 1:count, 'YData', pca.Explained, 'CData', shades);
                set(lower.Cumulative, 'XData', 1:count, 'YData', cumsum(pca.Explained));
                set(ax, 'XDir', 'normal', 'XLimMode', 'manual', 'XLim', [0.4, count + 0.6], ...
                    'YLimMode', 'manual', 'YLim', [0 105], 'XTick', 1:count);
                xlabel(ax, "Component");
                ylabel(ax, "Explained variance (%)");
                total = sprintf('%.1f %% in %d components', sum(pca.Explained), count);
                shown = " · " + prefix + components(1) + " and " + prefix + components(2) + " highlighted";
                switch latent.Key
                    case "rotatedpca"
                        % Score variance over the total variance: a rotation
                        % keeps the subspace, so the sum is the PCA's.
                        heading = "Variance per rotated component";
                        info = total + " (as the PCA) · variance of each rotated score" + shown;
                    case "sparsepca"
                        % Sparse loadings are not orthogonal: each bar is the
                        % variance a component adds to the projection on the
                        % earlier ones (Shen & Huang 2008).
                        heading = "Adjusted explained variance";
                        info = total + " · added by each component (Shen & Huang 2008)" + shown;
                    otherwise
                        heading = "Explained variance";
                        info = total + shown;
                end
                lower.Header.setTitle(heading);
                lower.Header.setInfo(info);
                lower.Legend.PlotChildren = [lower.Bars, lower.Cumulative];
            end
            if loadingsShown
                ax.XTickMode = 'auto';
            end
            placeLowerLegend(lower.Legend, ax, lower.Bars);
        end

        function drawSampleView(obj, state)
            % The lower plot of one sample: its Q or T² contributions, or
            % its Q and T² over the component count against their limits.
            lower = obj.Plots.Lower;
            ax = lower.Axes;
            latent = obj.latentOf(state);
            kind = obj.LowerView;
            titles = ["Q contributions", "T² contributions", "Q and T² by components"];
            lower.Header.setTitle(titles(["qcontrib", "t2contrib", "lvpath"] == kind));
            rows = state.Selection;
            if isempty(rows)
                obj.lowerPrompt("Select a sample (click a point, or ↑ ↓) to see its " + ...
                    obj.LowerLabels(obj.LowerViews == kind) + ".");
                return
            end
            row = rows(1);
            name = obj.Keys.label(row);
            note = "";
            if numel(rows) > 1
                note = " (first of " + numel(rows) + " selected)";
            end
            if kind == "lvpath"
                route = obj.componentPath(state);
                if strlength(route.Reason) > 0
                    obj.lowerPrompt(route.Reason);
                    return
                end
                a = route.Components;
                set(lower.PathQ, 'XData', a, 'YData', route.Q(row, :) ./ route.QLimit, 'Visible', 'on');
                set(lower.PathT2, 'XData', a, 'YData', route.T2(row, :) ./ route.T2Limit, 'Visible', 'on');
                set(lower.PathLimit, 'XData', [a(1) - 0.4, a(end) + 0.4], 'YData', [1 1], 'Visible', 'on', ...
                    'DisplayName', char(confidenceText(state.Confidence) + " limit"));
                set(ax, 'XDir', 'normal', 'XLimMode', 'manual', 'XLim', [a(1) - 0.4, a(end) + 0.4], ...
                    'XTick', a);
                fitLower(lower);
                xlabel(ax, "Number of components");
                ylabel(ax, "Value / limit");
                lower.Legend.PlotChildren = [lower.PathQ, lower.PathT2, lower.PathLimit];
                lower.Header.setInfo(name + note + " with 1 to " + a(end) + " components · limits at each count: " + ...
                    "T² for a new sample (" + route.TrainingRows + " rows the model was fitted on), " + ...
                    "Jackson-Mudholkar Q (" + nnz(obj.IsCal) + " calibration rows)");
                return
            end
            contributions = obj.contributionsOf(state);
            if strlength(contributions.Reason) > 0
                obj.lowerPrompt(contributions.Reason);
                return
            end
            if kind == "qcontrib"
                values = contributions.QAmplitude;
                statistic = "Q";
                total = contributions.QResiduals(row);
            else
                values = contributions.T2Amplitude;
                statistic = "T²";
                total = contributions.HotellingT2(row);
            end
            band = max(abs(values(obj.IsCal, :)), [], 1);
            axisValues = contributions.Axis;
            set(lower.Band, 'XData', [axisValues, NaN, axisValues], 'YData', [band, NaN, -band], 'Visible', 'on');
            set(lower.Contribution, 'XData', axisValues, 'YData', values(row, :), 'Visible', 'on', ...
                'DisplayName', char(name));
            lower.Zero.Visible = 'on';
            direction = 'normal';
            if patworks.app.internal.SpectraView.isWavenumber(contributions.AxisLabel)
                direction = 'reverse';
            end
            set(ax, 'XDir', direction, 'XLimMode', 'auto', 'XTickMode', 'auto', 'XLimitMethod', 'tight');
            fitLower(lower);
            xlabel(ax, contributions.AxisLabel);
            ylabel(ax, statistic + " amplitude");
            lower.Legend.PlotChildren = [lower.Contribution, lower.Band];
            lower.Header.setInfo(name + note + sprintf(" · %s %.3g, the sum of the squares", statistic, total) + ...
                " · " + latent.Model + " (patworks.diagnostics.modelContributions)");
        end

        function lowerPrompt(obj, message)
            % A message in the lower plot instead of a view.
            lower = obj.Plots.Lower;
            lower.Prompt.String = char(message);
            lower.Prompt.Visible = 'on';
            lower.Legend.Visible = 'off';
            lower.Header.setInfo("");
            set(lower.Axes, 'XLimMode', 'manual', 'XLim', [0 1], 'YLimMode', 'manual', 'YLim', [0 1], ...
                'XDir', 'normal', 'XTickMode', 'auto');
            xlabel(lower.Axes, "");
            ylabel(lower.Axes, "");
            % The message alone: no empty frame, grid lines or toolbar
            % around it (undone in drawLower).
            lower.Header.setFrame(false);
            setappdata(lower.Axes, 'PATworksPromptShown', true);
            patworks.app.internal.nativeNavigation(lower.Axes);
        end

        function value = contributionsOf(obj, state)
            % patworks.diagnostics.modelContributions of the latent model of
            % STATE for every row of Data (the window's T² and Q are the row
            % sums of their squares), with the model-input axis label.
            % Cached by model; Reason says why there are none.
            key = ['contributions|' obj.latentKey(state, false)];
            if isKey(obj.ViewCache, key)
                value = obj.ViewCache(key);
                return
            end
            entry = obj.latentEntry(state);
            try
                value = patworks.diagnostics.modelContributions(entry.Model, obj.Data.X, ...
                    Metadata=obj.Data.metadata());
                value.Reason = "";
                value.AxisLabel = entry.AxisLabel;
                if numel(value.Axis) ~= numel(entry.Axis) || any(value.Axis ~= entry.Axis)
                    value.Axis = entry.Axis;   % the axis the loadings are drawn on
                end
            catch problem
                value = struct('Reason', "No contributions for this model: " + string(problem.message));
            end
            obj.ViewCache(key) = value;
        end

        function route = componentPath(obj, state)
            % Q and T² of every row of Data with 1 to A components of the
            % PCA of STATE (patworks.diagnostics.latentDiagnostics, as the
            % Diagnostics window), and the limits HotellingT2 and
            % QResiduals set at each count on the calibration rows: the T²
            % limit for a new sample (patworks.diagnostics.internal.
            % hotellingLimits) and the Jackson-Mudholkar Q limit of the
            % calibration residuals after a components. At A they are the
            % limits of the influence plot. Cached by model and confidence.
            route = struct('Reason', "", 'Components', [], 'Q', [], 'T2', [], 'QLimit', [], 'T2Limit', [], ...
                'TrainingRows', NaN);
            latent = obj.latentOf(state);
            if latent.Key ~= "pca"
                route.Reason = "Q and T² by number of components need nested components: " + latent.Model + ...
                    " components change with the count. Shown for PCA " + ...
                    "(patworks.diagnostics.latentDiagnostics).";
                return
            end
            key = ['route|' obj.latentKey(state)];
            if isKey(obj.ViewCache, key)
                route = obj.ViewCache(key);
                return
            end
            base = obj.pathBase(state);
            route.Components = base.Components;
            route.Q = base.Q;
            route.T2 = base.T2;
            route.TrainingRows = base.TrainingRows;
            route.QLimit = nan(1, numel(base.Components));
            route.T2Limit = route.QLimit;
            for k = 1:numel(base.Components)
                route.QLimit(k) = patworks.outliers.internal.jacksonMudholkar(base.Eigenvalues{k}, state.Confidence);
                if base.Informative(k) > 0
                    [~, route.T2Limit(k)] = patworks.diagnostics.internal.hotellingLimits( ...
                        base.TrainingRows, base.Informative(k), state.Confidence);
                end
            end
            obj.ViewCache(key) = route;
        end

        function base = pathBase(obj, state)
            % What componentPath needs whatever the confidence, cached by
            % model: Q and T² of every row at each count, the covariance
            % eigenvalues of the calibration residuals at each count, and
            % the informative components among the first a.
            key = ['pathBase|' obj.latentKey(state, false)];
            if isKey(obj.ViewCache, key)
                base = obj.ViewCache(key);
                return
            end
            entry = obj.latentEntry(state);
            model = entry.Model;
            cal = obj.Cal;
            args = {};
            if any(~obj.IsCal)
                others = obj.Data.rows(~obj.IsCal);
                args = {'XTest', others.X, 'TestMetadata', others.metadata()};
            end
            found = patworks.diagnostics.latentDiagnostics(model, cal.X, args{:}, ...
                'Metadata', cal.metadata());
            counts = found.Components;
            base = struct('Components', counts, 'Q', nan(obj.Data.NumSamples, numel(counts)), ...
                'T2', nan(obj.Data.NumSamples, numel(counts)), 'Eigenvalues', {cell(1, numel(counts))}, ...
                'Informative', zeros(1, numel(counts)), 'TrainingRows', entry.T2.NumSamples);
            base.Q(obj.IsCal, :) = found.Calibration.Q;
            base.T2(obj.IsCal, :) = found.Calibration.T2;
            if any(~obj.IsCal)
                base.Q(~obj.IsCal, :) = found.Test.Q;
                base.T2(~obj.IsCal, :) = found.Test.T2;
            end
            % The model input of the calibration rows (after the pipeline prefix).
            estimator = model;
            prepared = cal.X;
            if isa(model, 'patworks.Pipeline')
                [~, estimator, steps] = patworks.internal.unnestModel(model);
                if ~isempty(steps)
                    prefix = patworks.Pipeline.fromFittedSteps(steps);
                    prepared = double(transform(prefix, cal));
                end
            end
            base.Eigenvalues = obj.residualSpectra(estimator, prepared, counts);
            % T²: as HotellingT2 fitted with the first a components, the
            % N training rows of the model (its NumSamples, not the
            % calibration rows here when a model was given) and the
            % informative components among them (a score variance above
            % 1e-12 of the largest, PCA eigenvalues descending).
            scale = sqrt(reshape(estimator.ExplainedVariance, 1, []));
            informative = scale > 1e-12 * max([scale, 0]);
            for k = 1:numel(counts)
                base.Informative(k) = nnz(informative(1:counts(k)));
            end
            obj.ViewCache(key) = base;
        end

        function spectra = residualSpectra(obj, estimator, prepared, counts)
            % The nonzero covariance eigenvalues (residualEigenvalues) of
            % the calibration residuals PREPARED less the first a components
            % of the PCA ESTIMATOR, one cell for each a of COUNTS: what the
            % Jackson-Mudholkar limit (Jackson & Mudholkar 1979,
            % Technometrics 21, 341-349) is made from.
            % A PCA fitted here by SVD on exactly these rows, Xc = U S V',
            % leaves the residual sum over k > a of s_k u_k v_k' after a
            % components: its eigenvalues are the variances of components
            % a+1 to A and those of the residual after A, so one more SVD
            % serves every count. The variances must then add up to that
            % of PREPARED; otherwise, and for a model given as Model=
            % (its rows may be others), each count has its own SVD.
            residuals = @(scores, a) prepared - (scores(:, 1:a) * estimator.Components(1:a, :) + estimator.Mean);
            scores = estimator.transformLatent(prepared);
            spectra = cell(1, numel(counts));
            if ~obj.hasGiven() && string(estimator.SolverFitted) == "full"
                variances = reshape(estimator.ExplainedVariance, [], 1);
                total = sum(var(prepared, 0, 1));
                tail = patworks.outliers.internal.residualEigenvalues( ...
                    residuals(scores, numel(variances)), prepared);
                if abs(sum(variances) + sum(tail) - total) <= 1e-8 * total
                    for k = 1:numel(counts)
                        head = variances(counts(k)+1:end);
                        spectra{k} = [head(head > 1e-12 * total); tail];   % the cutoff of residualEigenvalues
                    end
                    return
                end
            end
            for k = 1:numel(counts)
                spectra{k} = patworks.outliers.internal.residualEigenvalues( ...
                    residuals(scores, counts(k)), prepared);
            end
        end

        function drawSelection(obj)
            rows = obj.State.Selection;
            [~, inMap] = ismember(rows, obj.DrawnRows);
            map = obj.Plots.Map;
            if map.NumPoints == numel(obj.DrawnRows) && map.Prompt == ""
                wanted = reshape(sort(inMap(inMap > 0)), 1, []);
                if ~isequal(map.Highlighted, wanted)
                    map.highlight(wanted);
                end
            end
            diagnostics = obj.Plots.Diagnostics;
            if ~isequal(diagnostics.Highlighted, reshape(rows, 1, []))
                diagnostics.highlight(rows);
            end
            T = patworks.app.internal.AppTheme;
            label = obj.UI.SelectionText;
            text = char(obj.selectionText(rows));
            if ~strcmp(label.Text, text)
                label.Text = text;
                label.Parent.RowHeight{label.Layout.Row} = T.wrappedHeight(text);
            end
            label.FontColor = T.MutedText;
            obj.UI.CopySelection.Enable = matlab.lang.OnOffSwitchState(~isempty(rows));
            obj.UI.ClearSelection.Enable = matlab.lang.OnOffSwitchState(~isempty(rows));
        end

        function rgb = rowColors(obj, rows)
            % Colours of ROWS, or [] (cohort colours).
            rgb = [];
            if ~isempty(obj.Colors.RGB)
                rgb = obj.Colors.RGB(rows, :);
            end
        end

        function components = validComponents(obj)
            % The chosen PCs, back to [1 2] when the model has fewer.
            if any(obj.Components > obj.State.NumComponents)
                obj.Components = [1 2];
            end
            components = obj.Components;
        end

        function text = selectionText(obj, rows)
            % "S07 · Test · T² 3.21 · Q 0.0123 · extract 12.3", or a count.
            if isempty(rows)
                text = "No sample selected";
                return
            end
            if isscalar(rows)
                pca = obj.latentEntry(obj.State);
                text = obj.Keys.label(rows) + " · " + obj.Cohort(rows) + ...
                    sprintf(" · T² %.3g · Q %.3g", pca.T2Values(rows), pca.QValues(rows));
                d = obj.Data;
                if d.NumResponses > 0 && isfinite(d.Y(rows, 1))
                    text = text + " · " + d.ResponseNames(1) + " " + sprintf('%.4g', d.Y(rows, 1));
                end
                return
            end
            text = obj.Keys.describe(rows);
        end

        function syncControls(obj)
            state = obj.State;
            entry = obj.lookup(state.Method);
            setIfChanged(obj.UI.Method, 'Value', char(entry.Key));
            setIfChanged(obj.UI.Count, 'Value', state.NumComponents);
            if abs(obj.UI.Confidence.Value / 100 - state.Confidence) > 1e-12
                obj.UI.Confidence.Value = 100 * state.Confidence;
            end
            given = obj.hasGiven();
            if given
                % Shown as it is: nothing that would refit it is offered.
                obj.UI.Method.Enable = 'off';
                obj.UI.Count.Enable = 'off';
            end
            if isempty(entry.Options) || given
                obj.Form.show("");
            else
                [settings, ~, top] = obj.latentSettings(entry, state);
                obj.Form.show(entry.Key, entry.Options, settings);
                controls = obj.Form.Controls;
                if entry.Key == "sparsepca"
                    % The L1 bound runs to sqrt of the width the model is
                    % fitted on (after the recipe when it is on).
                    setIfChanged(controls.L1Bound, 'Limits', [1 top]);
                elseif entry.Key == "rotatedpca"
                    % Gamma is the orthomax weight of Rotation "gamma" only.
                    setIfChanged(controls.Gamma, 'Enable', ...
                        matlab.lang.OnOffSwitchState(string(settings.Rotation) == "gamma"));
                end
            end
            computed = ~entry.Explicit || isKey(obj.MapCache, obj.mapKey(state));
            obj.UI.Compute.Enable = matlab.lang.OnOffSwitchState(entry.Explicit && ~computed);
            note = "";
            if entry.Explicit && computed
                note = "Computed";
            elseif entry.Explicit
                note = "Not computed for these settings";
            end
            obj.UI.ComputeNote.Text = note;
            obj.UI.Recipe.Value = state.UseRecipe;
            latent = obj.latentOf(state);
            countText = "PCA components";   % short: the label column is 120 px
            if latent.Key == "rotatedpca"
                countText = "Rotated PCs";
            elseif latent.Key == "sparsepca"
                countText = "Sparse PCs";
            end
            setIfChanged(obj.UI.CountLabel, 'Text', char(countText));
            items = latent.Prefix + string(1:state.NumComponents);
            if ~isequal(string(obj.UI.PCx.Items), items)
                set([obj.UI.PCx, obj.UI.PCy], 'Items', cellstr(items), 'ItemsData', 1:state.NumComponents);
            end
            components = obj.validComponents();
            setIfChanged(obj.UI.PCx, 'Value', components(1));
            setIfChanged(obj.UI.PCy, 'Value', components(2));
            setIfChanged(obj.UI.ColorBy, 'Value', char(obj.ColorBy));
            setIfChanged(obj.UI.Lower, 'Value', char(obj.LowerView));
            code = cellstr(splitlines(obj.generateCode()));
            if ~isequal(obj.UI.Code.Value, code)
                obj.UI.Code.Value = code;
            end
        end

        % ---- window ----------------------------------------------------

        function buildControls(obj)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            % The selection text wraps in a row of fixed height, set with
            % the text (drawSelection), never 'fit': a 'fit' row is sized
            % by the measured text, which a hidden window can take before
            % it has its size (AppTheme.wrappedHeight). The same for the
            % summary of the data.
            summary = obj.dataSummary();
            side.RowHeight = {T.wrappedHeight(summary), heading, row, row, row, 'fit', row, row, heading, row, row, row, ...
                heading, row, row, heading, '1x'};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;

            uilabel(side, 'Text', summary, 'Tooltip', summary, 'WordWrap', 'on', 'FontColor', T.MutedText, ...
                'Tag', 'Summary');
            T.heading(side, 'Map');
            library = obj.Library;
            methodRow = labelled(side, 'Method');
            obj.UI.Method = uidropdown(methodRow, 'Tag', 'Method', 'Items', cellstr([library.Label]), ...
                'ItemsData', cellstr([library.Key]), 'Value', char(obj.State.Method), ...
                'Tooltip', 'PCA, rotated PCA or sparse PCA scores (with T² ellipse), or a UMAP or t-SNE map (computed on Compute)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setMethod(source.Value)));
            [countRow, obj.UI.CountLabel] = labelled(side, 'PCA components');
            obj.UI.Count = uispinner(countRow, 'Tag', 'NumComponents', 'Limits', [2 max([3, obj.MaxComponents, obj.GivenCount])], ...
                'Step', 1, 'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%d', ...
                'Value', obj.State.NumComponents, 'Interruptible', 'off', ...
                'Tooltip', 'Components of the latent model (PCA, rotated or sparse PCA) behind the scores, loadings, T² and Q', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setNumComponents(source.Value)));
            confidenceRow = labelled(side, 'Limits (%)');
            obj.UI.Confidence = uieditfield(confidenceRow, 'numeric', 'Tag', 'Confidence', ...
                'Limits', [0 100], 'LowerLimitInclusive', 'off', 'UpperLimitInclusive', 'off', ...
                'ValueDisplayFormat', '%.6g', 'Value', 100 * obj.State.Confidence, ...
                'Tooltip', 'Confidence of the T² and Q limits and the T² ellipse, in percent (95 by default)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setConfidence(source.Value / 100)));
            emptyText = "PCA is refitted with every change.";   % rotated and sparse PCA too
            if obj.hasGiven()
                emptyText = "The fitted model given is shown as it is: nothing is refitted.";
            end
            obj.Form = patworks.app.internal.SettingsForm(side, ...
                Callback=@(name, value) obj.guarded(@() obj.setOption(name, value)), ...
                EmptyText=emptyText);
            obj.own(obj.Form);
            computeRow = uigridlayout(side, [1 2], 'ColumnWidth', {96, '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.Compute = uibutton(computeRow, 'Text', 'Compute', 'Tag', 'Compute', ...
                'Tooltip', 'Fit the UMAP or t-SNE map of these settings on the calibration rows', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.compute()));
            obj.UI.ComputeNote = uilabel(computeRow, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'ComputeNote');
            recipeText = "Apply the recipe (none given)";
            recipeTip = "Fit the recipe on the calibration rows in front of every model";
            if ~isempty(obj.Recipe)
                recipeText = "Apply the recipe: " + obj.recipeText();
                % The whole recipe: a long one is cut ("…") in the scatter
                % views' info lines and in this label.
                recipeTip = "Fit the recipe (" + obj.recipeText() + ...
                    ") on the calibration rows in front of every model";
            end
            obj.UI.Recipe = uicheckbox(side, 'Tag', 'UseRecipe', 'Text', recipeText, ...
                'Value', obj.State.UseRecipe, 'Enable', matlab.lang.OnOffSwitchState(~isempty(obj.Recipe)), ...
                'Tooltip', char(recipeTip), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.useRecipe(source.Value)));

            T.heading(side, 'View');
            pcRow = uigridlayout(side, [1 4], 'ColumnWidth', {120, '1x', 'fit', '1x'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            uilabel(pcRow, 'Text', 'Components', 'FontColor', T.Text);
            obj.UI.PCx = uidropdown(pcRow, 'Tag', 'PCx', 'Items', {'PC1'}, 'ItemsData', 1, ...
                'Tooltip', 'Component on the horizontal axis of the scores (and the first loading)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showComponents([source.Value, obj.Components(2)])));
            uilabel(pcRow, 'Text', 'vs', 'FontColor', T.MutedText);
            obj.UI.PCy = uidropdown(pcRow, 'Tag', 'PCy', 'Items', {'PC1'}, 'ItemsData', 1, ...
                'Tooltip', 'Component on the vertical axis of the scores (and the second loading)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showComponents([obj.Components(1), source.Value])));
            colorRow = labelled(side, 'Colour by');
            [keys, labels] = obj.colorItems();
            obj.UI.ColorBy = uidropdown(colorRow, 'Tag', 'ColorBy', 'Items', cellstr(labels), ...
                'ItemsData', cellstr(keys), 'Value', char(obj.ColorBy), ...
                'Tooltip', 'Colour the samples in every view; the marker shows the cohort', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.colorBy(source.Value)));
            lowerRow = labelled(side, 'Lower plot');
            obj.UI.Lower = uidropdown(lowerRow, 'Tag', 'LowerView', ...
                'Items', cellstr(obj.LowerLabels), ...
                'ItemsData', cellstr(obj.LowerViews), 'Value', char(obj.LowerView), ...
                'Tooltip', 'Loadings, explained variance, or the Q or T² contributions or the Q and T² by number of components of the selected sample', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showLower(source.Value)));

            T.heading(side, 'Selection');
            obj.UI.SelectionText = uilabel(side, 'Text', 'No sample selected', 'WordWrap', 'on', ...
                'FontColor', T.MutedText, 'Tag', 'SelectionText');
            buttons = uigridlayout(side, [1 3], 'ColumnWidth', {'1x', '1x', 'fit'}, 'Padding', [0 0 0 0], ...
                'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
            obj.UI.CopySelection = uibutton(buttons, 'Text', 'Copy IDs', 'Tag', 'CopySelection', ...
                'Tooltip', 'Copy the SampleIDs of the selection as a string array', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.copySelection()));
            obj.UI.ClearSelection = uibutton(buttons, 'Text', 'Clear', 'Tag', 'ClearSelection', ...
                'Tooltip', 'Select nothing (Esc)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearSelection()));
            uibutton(buttons, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Automatic limits in every plot (or double-click a plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));

            T.heading(side, 'Code');
            obj.UI.Code = uitextarea(side, 'Tag', 'Code', 'Editable', 'off', ...
                'FontName', T.codeFont(), 'FontSize', T.CodeFontSize, 'WordWrap', 'off');

            % Map and diagnostics side by side (three fifths of the
            % height), the loadings across the full width below.
            stack = obj.plotStack(1);
            stack.GridSize = [5 2];
            mapAxes = nexttile(stack, 1, [3 1]);
            diagnosticsAxes = nexttile(stack, 2, [3 1]);
            lowerAxes = nexttile(stack, 7, [2 2]);
            % Titles and info lines change with the method: TileHeader text
            % (FixedHeader), which the tiled layout does not measure, and
            % legends inside the plots (an outside legend is measured too).
            % Side by side in a 1024 px window each plot is about 250 px
            % wide: an info line longer than InfoWidth characters is broken
            % into lines of at most that many (at its " · " separators,
            % never by a measured width; up to InfoLines lines), so it
            % stays over its own plot at any window size.
            header = {'FixedHeader', true, 'LegendLocation', "corner", 'LegendRow', 0.042, ...
                'InfoLines', obj.InfoLines, 'InfoWidth', obj.InfoWidth};
            obj.Plots.Map = patworks.app.internal.ScatterView(mapAxes, header{:}, ...
                Title="PCA scores", Tag="MapView");
            obj.Plots.Diagnostics = patworks.app.internal.ScatterView(diagnosticsAxes, header{:}, ...
                Title="Influence: T² vs Q", XLabel="Hotelling T²", YLabel="Q residuals", ...
                Tag="DiagnosticsView");
            obj.own(obj.Plots.Map);
            obj.own(obj.Plots.Diagnostics);
            for view = [obj.Plots.Map, obj.Plots.Diagnostics]
                view.ResetFcn = @() obj.guarded(@() obj.resetView());
                % No "x10^-3" above the y axis: it would sit on the info
                % line (Q residuals are often of that order).
                view.Axes.YAxis.Exponent = 0;
            end
            obj.own(listener(obj.Plots.Map, 'PointsClicked', ...
                @(~, data) obj.guarded(@() obj.onPicked(data, true, "click"))));
            obj.own(listener(obj.Plots.Map, 'PointsBrushed', ...
                @(~, data) obj.guarded(@() obj.onPicked(data, true, "brush"))));
            obj.own(listener(obj.Plots.Diagnostics, 'PointsClicked', ...
                @(~, data) obj.guarded(@() obj.onPicked(data, false, "click"))));
            obj.own(listener(obj.Plots.Diagnostics, 'PointsBrushed', ...
                @(~, data) obj.guarded(@() obj.onPicked(data, false, "brush"))));
            obj.Plots.Lower = buildLower(lowerAxes);
        end

        function onPicked(obj, data, fromMap, gesture)
            % A click or brush in a scatter view: rows of Data.
            indices = data.Indices;
            if fromMap
                rows = obj.DrawnRows(indices);
            else
                rows = indices(:);
            end
            rows = reshape(rows, [], 1);
            if gesture == "click" && ~data.Additive
                if isempty(rows)
                    if ~isempty(obj.State.Selection)
                        obj.clearSelection();
                    end
                else
                    obj.selectSamples(rows);
                end
                return
            end
            current = obj.State.Selection;
            if gesture == "click" && ~isempty(rows) && any(current == rows(1))
                candidate = obj.State;   % Shift+click on a selected sample takes it out
                candidate.Selection = current(current ~= rows(1));
                obj.transact(obj.selectionText(candidate.Selection), candidate, Record=false);
            elseif ~isempty(rows)
                obj.selectSamples(rows, true);
            end
        end

        function text = dataSummary(obj)
            d = obj.Data;
            calCount = nnz(obj.IsCal);
            text = calCount + " spectra × " + d.NumVariables + " variables";
            if ~all(obj.IsCal)
                names = unique(lower(obj.Cohort(~obj.IsCal)), 'stable');
                text = calCount + " calibration + " + nnz(~obj.IsCal) + " " + ...
                    strjoin(reshape(names, 1, []), "/") + " · " + d.NumVariables + " variables";
            end
            if ~isempty(obj.Curation)
                text = text + " · curated";
            end
            if obj.hasGiven()
                text = text + " · fitted model given";
            end
            if strlength(d.Name) > 0
                text = d.Name + "  ·  " + text;
            end
        end

        function [lines, name] = dataLines(obj)
            % The data in the script: the matrix wrapped, the curation
            % applied. A model given as Model= is read into pcaFitted
            % before the script assigns anything else (after a copy of the
            % data it would overwrite), so no name of the script can
            % replace it.
            lines = "% Exploratory analysis built in patworks.app.Explore";
            given = strings(1, 0);
            if obj.hasGiven()
                given = ["% " + obj.ModelName + ": the fitted " + obj.latentOf(obj.State).Model + ...
                    " passed as Model=, shown as it is (nothing is refitted)", ...
                    "pcaFitted = " + obj.ModelName + ";"];
            end
            name = obj.VariableName;
            if obj.InputKind == "matrix"
                lines = [lines, given];
                source = name;
                if strlength(source) == 0 || ~isvarname(source)
                    source = "X";
                end
                parts = obj.MatrixParts;
                call = "patworks.SpectralData(" + source;
                if parts.Y
                    call = call + ", Y=y";
                end
                if parts.Axis
                    call = call + ", Axis=axisValues";
                end
                if parts.Samples
                    call = call + ", Samples=samples";
                end
                name = "data";
                lines(end+1) = name + " = " + call + ");";
            elseif strlength(name) == 0 || ~isvarname(name)
                name = "data";
                lines = [lines, given];
            else
                % The data is read again after the script assigns these.
                [name, lines] = patworks.app.internal.scriptName(name, lines, obj.ScriptNames);
                lines = [lines, given];
            end
            if ~isempty(obj.Curation)
                lines = [lines, splitlines(obj.Curation.generateCode(name, obj.Original)).'];
                name = name + "Curated";
            end
        end

        function lines = figureLines(obj, dataName, calName)
            % The views as figures, commented out.
            colorArg = "";
            if obj.ColorBy == "cohort"
                if ~all(obj.IsCal)
                    colorArg = ", ColorBy=""role""";
                end
            else
                parts = split(obj.ColorBy, ":");
                colorArg = ", ColorBy=""" + join(parts(2:end), ":") + """";
            end
            components = obj.validComponents();
            level = "";
            if obj.State.Confidence ~= obj.DefaultConfidence
                level = ", Confidence=" + patworks.app.internal.EstimatorCatalogue.literal(obj.State.Confidence);
            end
            lines = ["% The views as figures:", ...
                "% patworks.plot.scores(pcaFitted, " + dataName + ", Components=" + mat2str(components) + ...
                colorArg + level + ");", ...
                "% patworks.plot.loadings(pcaFitted, " + calName + ", Components=" + mat2str(components) + ");", ...
                "% patworks.plot.outlierMap(pcaFitted, " + dataName + ", Calibration=" + calName + colorArg + ...
                level + ");"];
            rows = obj.State.Selection;
            if ismember(obj.LowerView, ["qcontrib", "t2contrib"]) && ~isempty(rows)
                statistic = extractBefore(obj.LowerView, "contrib");
                lines(end+1) = "% patworks.plot.contributions(pcaFitted, " + dataName + ", Row=" + rows(1) + ...
                    ", Statistic=""" + statistic + """, Calibration=" + calName + ");";
            elseif obj.LowerView == "lvpath" && obj.latentOf(obj.State).Key == "pca"
                lines(end+1) = "% path = patworks.diagnostics.latentDiagnostics(pcaFitted, " + calName + ...
                    ".X, Metadata=" + calName + ".metadata()" + level + ");   % Q and T² by components";
            end
            entry = obj.lookup(obj.State.Method);
            if entry.Explicit
                target = dataName;
                if ~entry.Transforms
                    target = calName;
                end
                lines(end+1) = "% patworks.plot.embedding(map, " + target + colorArg + ");";
            end
        end
    end
end

% ---- local functions -------------------------------------------------------

function library = mapLibrary(count, width)
    % The maps the window offers, with the settings it edits (SettingsForm
    % specs) and their starting values for COUNT calibration rows of WIDTH
    % variables. The latent ones (PCA, RotatedPCA, SparsePCA) drive every
    % view; UMAP and t-SNE only the map.
    top = max(2, count - 1);
    bound = sqrt(width);   % SparsePCA: L1Bound from 1 (one variable) to sqrt(p) (no sparsity)
    rotations = ["varimax", "quartimax", "equamax", "parsimax", "gamma"];
    library = [ ...
        mapEntry("pca", "PCA scores", "patworks.decomposition.PCA", emptySpecs(), struct(), ...
            true, false, true, "PC", "PCA")
        mapEntry("rotatedpca", "Rotated PCA scores", "patworks.decomposition.RotatedPCA", [ ...
            spec("Rotation", "choice", [0 0], 0, rotations)
            spec("Gamma", "number", [0 20], 0.25)
            spec("Normalize", "flag", [0 1], 1)], ...
            struct('Rotation', "varimax", 'Gamma', 1, 'Normalize', false), true, false, true, "RC", "Rotated PCA")
        mapEntry("sparsepca", "Sparse PCA scores", "patworks.decomposition.SparsePCA", ...
            spec("L1Bound", "number", [1 bound], 0.5), ...
            struct('L1Bound', []), true, false, true, "SPC", "Sparse PCA")   % []: sqrt(p)/2 of the fitted width
        mapEntry("umap", "UMAP", "patworks.decomposition.UMAP", [ ...
            spec("NumNeighbors", "integer", [2 top], 1)
            spec("MinDist", "number", [0 1], 0.05)
            spec("MaxIterations", "integer", [10 5000], 50)
            spec("Seed", "integer", [0 1e6], 1)], ...
            struct('NumNeighbors', min(15, top), 'MinDist', 0.1, 'MaxIterations', 300, 'Seed', 0), ...
            true, true, false, "", "")
        mapEntry("tsne", "t-SNE", "patworks.decomposition.TSNE", [ ...
            spec("Perplexity", "number", [2 top], 1)
            spec("MaxIterations", "integer", [50 10000], 50)
            spec("Seed", "integer", [0 1e6], 1)], ...
            struct('Perplexity', max(2, min(30, floor((count - 1) / 3))), 'MaxIterations', 1000, 'Seed', 0), ...
            false, true, false, "", "")];
end

function entry = mapEntry(key, label, className, options, defaults, transforms, explicit, latent, ...
        prefix, model)
    % LATENT: the model behind every view, PREFIX its component names
    % ("PC1"), MODEL its name ("Rotated PCA").
    entry = struct('Key', string(key), 'Label', string(label), 'Class', string(className), ...
        'Options', options, 'Defaults', defaults, 'Transforms', transforms, 'Explicit', explicit, ...
        'Latent', latent, 'Prefix', string(prefix), 'Model', string(model));
end

function value = spec(name, kind, limits, step, choices)
    if nargin < 5
        choices = strings(1, 0);
    end
    value = struct('Name', string(name), 'Kind', string(kind), 'Limits', limits, 'Step', step, ...
        'Choices', string(choices));
end

function value = emptySpecs()
    value = struct('Name', {}, 'Kind', {}, 'Limits', {}, 'Step', {}, 'Choices', {});
end

function [names, values] = modelArguments(entry, settings)
    % The name-value arguments of the class of ENTRY for its SETTINGS.
    % RotatedPCA: Rotation "gamma" passes Gamma (the orthomax weight),
    % any other rotation passes Method; Normalize is Kaiser normalisation.
    names = strings(1, 0);
    values = cell(1, 0);
    if entry.Key == "rotatedpca"
        if string(settings.Rotation) == "gamma"
            names = ["Gamma", "Normalize"];
            values = {double(settings.Gamma), logical(settings.Normalize)};
        else
            names = ["Method", "Normalize"];
            values = {string(settings.Rotation), logical(settings.Normalize)};
        end
        return
    end
    for option = reshape(entry.Options, 1, [])
        names(end+1) = option.Name; %#ok<AGROW>
        values{end+1} = settings.(option.Name); %#ok<AGROW>
    end
end

function text = optionText(entry, values)
    % "NumNeighbors=15, MinDist=0.1, ...": the settings as name-value code,
    % each literal reading back as exactly the stored value (0.1 + 0.05 is
    % written 0.15000000000000002), so the code and the map cache key agree.
    [names, given] = modelArguments(entry, values);
    parts = strings(1, numel(names));
    for k = 1:numel(names)
        parts(k) = names(k) + "=" + patworks.app.internal.EstimatorCatalogue.literal(given{k});
    end
    text = strjoin(parts, ", ");
end

function text = latentNote(entry, settings)
    % " · varimax rotation", " · L1 ≤ 12": the settings of a rotated or
    % sparse PCA for the map's info line ("" for PCA).
    text = "";
    switch entry.Key
        case "rotatedpca"
            if string(settings.Rotation) == "gamma"
                text = " · orthomax γ = " + sprintf('%.4g', settings.Gamma);
            else
                text = " · " + string(settings.Rotation) + " rotation";
            end
            if settings.Normalize
                text = text + " (Kaiser)";
            end
        case "sparsepca"
            text = " · L1 ≤ " + sprintf('%.4g', settings.L1Bound);
    end
end

function text = confidenceText(confidence)
    % "95 %", "99.5 %": a confidence level as a percentage.
    text = string(sprintf('%g %%', 100 * confidence));
end

function text = componentLabel(entry, component, explained)
    % "PC1 (52.3 %)", "RC2 (20.1 %)", "SPC2 (adj. 5.1 %)": a component with
    % its share of the variance (adjusted for sparse PCA).
    if entry.Key == "sparsepca"
        text = sprintf('%s%d (adj. %.1f %%)', entry.Prefix, component, explained);
    else
        text = sprintf('%s%d (%.1f %%)', entry.Prefix, component, explained);
    end
end

function [row, label] = labelled(parent, text)
    % A sidebar row: a label, then the control the caller adds.
    T = patworks.app.internal.AppTheme;
    row = uigridlayout(parent, [1 2], 'ColumnWidth', {120, '1x'}, 'Padding', [0 0 0 0], ...
        'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar);
    label = uilabel(row, 'Text', text, 'FontColor', T.Text);
end

function releaseLegends(views)
    for view = views
        if isvalid(view)
            view.holdLegend(false);
        end
    end
end

function setIfChanged(control, name, value)
    if ~isequal(control.(name), value)
        control.(name) = value;
    end
end

function lower = buildLower(ax)
    % The lower plot: two loading lines over the axis, or the explained
    % variance bars with the cumulative line; both built once.
    S = patworks.plotting.Style;
    T = patworks.app.internal.AppTheme;
    hold(ax, 'on');
    T.styleAxes(ax, "spectral");
    patworks.app.internal.nativeNavigation(ax);   % MATLAB's toolbar and default zoom and pan
    % Title and info line as TileHeader text (tags LowerViewTitle and
    % LowerViewInfo): they change with the view and the method.
    header = patworks.app.internal.TileHeader(ax, Title="Loadings", Tag="LowerView", ...
        InfoLines=2, InfoWidth=patworks.app.internal.TileHeader.FullWidth);
    ax.Tag = 'LowerPlot';
    tab10 = patworks.plotting.internal.colorMap('tab10');
    quiet = {'HitTest', 'off', 'PickableParts', 'none'};
    lines = [line(ax, NaN, NaN, 'Color', tab10(1, :), 'LineWidth', S.LineWidth, 'Tag', 'PATworksLoading', quiet{:}), ...
        line(ax, NaN, NaN, 'Color', tab10(2, :), 'LineWidth', S.LineWidth, 'Tag', 'PATworksLoading', quiet{:})];
    zero = yline(ax, 0, ':', 'Color', patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
        'HandleVisibility', 'off', quiet{:});
    bars = bar(ax, 1, 0, 0.7, 'FaceColor', 'flat', 'EdgeColor', 'none', 'DisplayName', 'Explained', ...
        'Visible', 'off', 'Tag', 'PATworksExplained', quiet{:});
    cumulative = line(ax, NaN, NaN, 'Color', patworks.plotting.internal.colorRgb(S.ReferenceColor), ...
        'Marker', 'o', 'MarkerSize', 5, 'MarkerFaceColor', [1 1 1], 'LineWidth', 1.2, ...
        'DisplayName', 'Cumulative', 'Visible', 'off', 'Tag', 'PATworksCumulative', quiet{:});
    % One sample: its contributions against the calibration band, or its
    % Q and T² over the component count against the limit (value / limit).
    grey = patworks.plotting.internal.colorRgb(S.ReferenceColor);
    band = line(ax, NaN, NaN, 'Color', 0.5 * grey + 0.5, 'LineWidth', 1, 'DisplayName', 'Calibration range (|max|)', ...
        'Visible', 'off', 'Tag', 'PATworksContributionBand', quiet{:});
    contribution = line(ax, NaN, NaN, 'Color', tab10(1, :), 'LineWidth', S.LineWidth, ...
        'Visible', 'off', 'Tag', 'PATworksContribution', quiet{:});
    pathQ = line(ax, NaN, NaN, 'Color', tab10(1, :), 'LineWidth', 1.2, 'Marker', 'o', 'MarkerSize', 5, ...
        'MarkerFaceColor', tab10(1, :), 'DisplayName', 'Q / Q limit', 'Visible', 'off', ...
        'Tag', 'PATworksPathQ', quiet{:});
    pathT2 = line(ax, NaN, NaN, 'Color', tab10(2, :), 'LineWidth', 1.2, 'Marker', 's', 'MarkerSize', 5, ...
        'MarkerFaceColor', tab10(2, :), 'DisplayName', 'T² / T² limit', 'Visible', 'off', ...
        'Tag', 'PATworksPathT2', quiet{:});
    pathLimit = line(ax, NaN, NaN, 'Color', patworks.plotting.internal.colorRgb(S.ThresholdColor), ...
        'LineStyle', '--', 'LineWidth', 1.2, ...
        'Visible', 'off', 'Tag', 'PATworksPathLimit', quiet{:});
    prompt = text(ax, 0.5, 0.5, '', 'Units', 'normalized', 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'middle', 'Color', T.MutedText, 'FontSize', T.points(10), ...
        'FontName', S.FontName, 'Visible', 'off', 'Tag', 'PATworksLowerPrompt', quiet{:});
    legendHandle = legend(ax, lines, 'Location', 'northeast', 'AutoUpdate', 'off', ...
        'FontName', S.FontName, 'Interpreter', 'none');
    T.styleLegend(legendHandle, S.LegendFontSize - 1);
    % A zoom or pan moves it to the corner the view leaves clearest.
    ax.XAxis.LimitsChangedFcn = @(~, ~) placeLowerLegend(legendHandle, ax, bars);
    ax.YAxis.LimitsChangedFcn = @(~, ~) placeLowerLegend(legendHandle, ax, bars);
    lower = struct('Axes', ax, 'Lines', lines, 'Zero', zero, 'Bars', bars, ...
        'Cumulative', cumulative, 'Legend', legendHandle, 'Header', header, 'Band', band, ...
        'Contribution', contribution, 'PathQ', pathQ, 'PathT2', pathT2, 'PathLimit', pathLimit, ...
        'Prompt', prompt);
end

function fitLower(lower)
    % The y limits of the lower plot for what it shows. Curves up to the
    % frame at both sides: no tick label in a corner, where it ran into
    % one of the other axis. Q and T² by components: room for the legend
    % above the limit line, which it covered. Else automatic.
    ax = lower.Axes;
    curves = [lower.Lines(:); lower.Contribution; lower.Band].';
    curves = curves(arrayfun(@(handle) strcmp(handle.Visible, 'on'), curves));
    path = [lower.PathQ, lower.PathT2, lower.PathLimit];
    if ~isempty(curves)
        values = [curves.YData, 0];
    elseif strcmp(lower.PathLimit.Visible, 'on')
        values = [path.YData, 0];
    else
        ax.YLimMode = 'auto';
        return
    end
    values = values(isfinite(values));
    if max(values) <= min(values)
        ax.YLimMode = 'auto';
        return
    end
    limits = patworks.app.internal.openLimits(min(values), max(values));
    if isempty(curves)
        [x, y] = patworks.app.internal.linePoints(path);
        growth = patworks.app.internal.legendRoom((x - ax.XLim(1)) / diff(ax.XLim), ...
            (y - limits(1)) / diff(limits), [0.3 0.3], 0.6);
        if ~isnan(growth)
            limits(2) = limits(1) + (1 + growth) * diff(limits);
        end
    end
    ax.YLim = limits;
end

function placeLowerLegend(lgd, ax, bars)
    % The lower plot's legend in the corner its lines or bars leave
    % clearest (at a fixed upper right it hid the last bar, or the last
    % count of the component path). Nothing while a prompt hides it.
    if ~isgraphics(lgd) || ~isgraphics(ax) || ~strcmp(lgd.Visible, 'on')
        return
    end
    exclude = strings(1, 0);
    if isgraphics(bars) && strcmp(bars.Visible, 'on')
        exclude = "southwest";   % the first and largest bar
    end
    patworks.app.internal.placeLegend(lgd, ax, [0.3 0.3], exclude);
end

function refill(cache, fields, keyField, valueField)
    % Put the cached fits of a Restore back into the containers.Map CACHE.
    if ~isfield(fields, keyField) || ~isfield(fields, valueField)
        return
    end
    names = fields.(keyField);
    stored = fields.(valueField);
    for k = 1:min(numel(names), numel(stored))
        cache(char(names{k})) = stored{k};
    end
end

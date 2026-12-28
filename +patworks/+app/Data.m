classdef Data < patworks.app.internal.AppWindow
    %Data - First look at spectra: cut axis ranges and exclude spectra by hand
    %   APP = patworks.app.Data(D) opens a window on the spectra of the
    %   patworks.SpectralData D. Look at them raw or through a display
    %   transform (SNV, autoscaled, mean-centred), cut axis ranges (brush
    %   them on the plot or type them) and exclude spectra (click or brush
    %   them, give a reason). Every decision is yours: the window applies
    %   no rule, never uses y and never selects or removes anything by
    %   itself. "Use data" hands back the curated data together with a
    %   patworks.Curation record of the decisions; the original is never
    %   changed or lost.
    %
    %   APP = patworks.app.Data() opens the bundled beer data (calibration
    %   and test spectra).
    %
    %   APP = patworks.app.Data(X, Y, Axis=AXIS) opens the spectra in the
    %   rows of the matrix X, with the responses Y and the axis AXIS (both
    %   optional). The window wraps them as patworks.SpectralData(X,
    %   Axis=AXIS, Y=Y), sample IDs 1..n, and the generated code does the
    %   same.
    %
    %   R = patworks.app.Data.pick(D, ...) opens the window and waits: R is
    %   result(APP) when you press "Use data", [] when you close the window.
    %
    %   Options:
    %       Curation   - a patworks.Curation to start from, for example the
    %                    one handed back earlier: every decision is shown
    %                    again for review or reversal (default: nothing
    %                    curated). Given with Restore, it replaces the
    %                    Restore's curation, an empty patworks.Curation()
    %                    included
    %       Axis       - one coordinate per variable, with a matrix only
    %       LineBudget - most values (spectra x points) drawn as lines while
    %                    you edit (default 2e5); above it the plot shows a
    %                    density image of every spectrum with the most
    %                    atypical, the selected and the excluded spectra as
    %                    lines, and every line IdleDelay seconds later
    %       IdleDelay  - seconds without an edit before every line is drawn
    %                    again (default 0.7; Inf = only on settle)
    %       VariableName - name of the data in the generated code (default:
    %                    the name of the variable you passed, else data, or
    %                    X for a matrix)
    %       Restore    - result(APP).Restore of an earlier Data window:
    %                    reopen as it was (view, selection and curation;
    %                    a Curation given as well replaces its curation).
    %                    On other data the selection is not taken over
    %       Title      - window title (default "Data")
    %       Position   - [left bottom width height] of the window in pixels
    %       Visible    - "on" (default) or "off"
    %
    %   Methods (every control calls one of them):
    %       cutRange(APP, LOW, HIGH)   - cut the axis values in [LOW, HIGH]
    %       removeCut(APP, K)          - put cut range K back
    %       setCutMode(APP, TF)        - a drag on the plot cuts a range
    %                                    ("Brush to cut") instead of panning
    %       selectSpectra(APP, ROWS, ADD) - select spectra (rows of the
    %                                    original); ADD true adds to the
    %                                    selection
    %       clearSelection(APP)        - select nothing
    %       excludeSelected(APP, REASON) - exclude the selected spectra, with
    %                                    an optional free-text reason
    %       includeSamples(APP, IDS, Occurrence=K) - take excluded scans
    %                                    back (all scans of IDS without K)
    %       setView(APP, NAME)         - "raw", "snv", "autoscaled" or
    %                                    "meancentred" (display only)
    %       useViewAsFirstStep(APP, TF) - suggest the view's transform as
    %                                    the first recipe step in result()
    %       setGuide(APP, LEVEL)       - a horizontal guide line (NaN: none)
    %       setColorBy(APP, BY)        - colour the lines by "cohort" or
    %                                    "y" (offered when there is a y)
    %       sortSamples(APP, ORDER)    - sample list in "row" order or
    %                                    "atypical" first
    %       showAllLines(APP, TF), resetView(APP), undo(APP), redo(APP)
    %       result(APP)                - struct: Data (curated SpectralData),
    %                                    Curation, SuggestedFirstStep (an
    %                                    unfitted patworks.preprocessing step,
    %                                    or []) and Restore; the untouched
    %                                    input stays APP.Original
    %       generateCode(APP)          - the curation as a MATLAB script
    %       commit(APP)                - "Use data": fire Committed
    %       close(APP)
    %
    %   Properties:
    %       Original   - the data the window works on (a matrix input
    %                    wrapped as SpectralData); never changed
    %       Curation, View, UseViewAsFirstStep, Guide, Selected, SortOrder,
    %       CutMode, Figure, Timings, Status, IsDirty, CanUndo, CanRedo
    %
    %   Events:
    %       Committed - "Use data" was pressed; the event data's Result is
    %                   result(APP)
    %
    %   Notes:
    %       The autoscaled and mean-centred views are fitted with the
    %       public preprocessing classes on the included calibration
    %       spectra (Role "calibration"; every included spectrum when the
    %       data has no Role) and kept variables; SNV works on each
    %       spectrum alone. Every spectrum is shown on the kept variables,
    %       with a break in the lines at each cut; a view never changes
    %       the data, the curation or the result. With no included
    %       calibration spectrum the window stays on (or returns to) the
    %       raw view and says so. "Start the recipe with ..." only names it in
    %       result() and in the code, for patworks.app.Preprocessing.
    %       Excluded spectra stay visible as grey dashed lines on top of
    %       the others, and ⊘ in italic grey in the sample list. Exclusion
    %       is per scan: the selected rows go and other scans with the
    %       same SampleID stay (the Curation records SampleID and
    %       occurrence). Mouse actions and keys: F1 in the window. Guide:
    %       docs/APPS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       app = patworks.app.Data(d, Visible="off");
    %       cutRange(app, 1880, 2250);
    %       selectSpectra(app, 3);
    %       excludeSelected(app, "failed scan");
    %       r = result(app);
    %       disp(generateCode(app))
    %       close(app)
    %
    %   See also patworks.Curation, patworks.app.Preprocessing,
    %       patworks.SpectralData

    properties (Dependent, SetAccess = private)
        Curation             % The decisions (patworks.Curation)
        View                 % Display transform: "raw", "snv", "autoscaled" or "meancentred"
        UseViewAsFirstStep   % result() suggests the view's transform as the first recipe step
        Guide                % Level of the horizontal guide line (NaN = none)
        Selected             % Selected spectra: rows of Original
        SortOrder            % Sample list: "row" or "atypical"
        ColorBy              % Line colours: "cohort" or "y" (the first response)
    end

    properties (SetAccess = private)
        Original                         % The data, as given (a matrix wrapped as SpectralData)
        CutMode (1,1) logical = false    % A drag on the plot cuts a range
    end

    properties (SetAccess = private, Hidden)
        Views = struct('Spectra', [])    % The SpectraView of the plot
    end

    properties (Constant, Hidden)
        ViewNames = ["raw", "snv", "autoscaled", "meancentred"]
        ViewLabels = ["Raw", "SNV", "Autoscale", "Centre"]
        ViewSteps = ["", "patworks.preprocessing.SNV", "patworks.preprocessing.StandardScaler", ...
            "patworks.preprocessing.MeanCenter"]
    end

    properties (Access = private)
        InputKind (1,1) string = "data"     % "data", "bundled" or "matrix"
        VariableName (1,1) string = ""      % Name of the data (or matrix) in the code
        ResponseVariable (1,1) string = "y" % Name of Y in the code (matrix input)
        HasAxis (1,1) logical = false
        HasResponses (1,1) logical = false
        Curated = []                        % Curation.apply(Original) of the state
        ExcludedRows = zeros(1, 0)          % Rows of Original that are excluded
        Display = struct('Key', {{}}, 'X', [], 'Axis', [], 'Order', [])
        DisplayStamp (1,1) double = 0
        DrawnStamp (1,1) double = NaN
        SampleIDs = strings(0, 1)
        Cohort = "Calibration"
        IsCalibration (:,1) logical = false(0, 1)   % Role "calibration" (every row without a Role)
        AxisLabel (1,1) string = "Variable"
        SignalLabel (1,1) string = "Intensity (a.u.)"
        ResponseName (1,1) string = ""
        Responses = []                      % First response of each row, or []
        UI = struct()
        SampleKey = {}                      % What the sample list items were made from
        ExcludedKey = {}
        CutKey = []
        Keys = patworks.app.internal.SampleSelection()   % Row, SampleID and scan of every row (labels)
        ColoredBy (1,1) string = ""         % Colouring the view was last given
        GivenCuration = []                  % Curation= when given (it wins over a Restore's), else []
        RestoredOrder = struct('Key', {{}}, 'Curation', [], 'Order', [])   % Atypical order kept by a Restore (used once)
        OrderCuration = []                  % The curation the atypical order was ranked under
        Scale = []                          % ColorScale while the lines are coloured by y
        ViewButtonStyle = struct()          % Colours of an inactive view button
    end

    methods
        function obj = Data(data, y, options)
            arguments
                data = []
                y = []
                options.Axis {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Curation {patworks.app.Data.mustBeCuration} = []
                options.LineBudget (1,1) double {mustBePositive} = 2e5
                options.IdleDelay (1,1) double {mustBePositive} = 0.7
                options.VariableName {mustBeTextScalar} = ""
                options.Title {mustBeTextScalar} = "Data"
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
            if nargin >= 2
                try
                    named = string(inputname(2));
                    if strlength(named) > 0
                        obj.ResponseVariable = named;
                    end
                catch
                end
            end
            visible = patworks.internal.onOff(options.Visible);
            obj.readData(data, y, options.Axis);
            % Colour by cohort when there are several, else by y (if any).
            colorBy = "cohort";
            if ~isempty(obj.Responses) && isscalar(unique(obj.Cohort))
                colorBy = "y";
            end
            % Curation= given (even an empty one) wins over a Restore's.
            curationGiven = ~(isnumeric(options.Curation) && isempty(options.Curation));
            if ~curationGiven
                options.Curation = patworks.Curation();
            end
            first = struct('Curation', options.Curation, 'View', "raw", 'UseView', false, ...
                'Guide', NaN, 'Selected', zeros(1, 0), 'Sort', "row", 'ColorBy', colorBy);
            % Restore=: the view and decisions of an earlier result (a
            % Curation= given as well replaces its curation); otherwise
            % the start, where a Curation that does not fit is an error.
            obj.GivenCuration = [];
            if curationGiven
                obj.GivenCuration = options.Curation;
            end
            if ~obj.useRestore(options.Restore)
                obj.apply(first);
                obj.State = first;
            end

            obj.buildWindow(string(options.Title), PrimaryText="Use data", HelpTopic="APPS", ...
                IdleDelay=options.IdleDelay, Position=options.Position);
            try
                obj.buildControls(options.LineBudget);
            catch problem
                delete(obj);
                rethrow(problem);
            end
            obj.showWindow(visible, started);
        end

        function value = get.Curation(obj)
            value = obj.State.Curation;
        end

        function value = get.View(obj)
            value = obj.State.View;
        end

        function value = get.UseViewAsFirstStep(obj)
            value = obj.State.UseView;
        end

        function value = get.Guide(obj)
            value = obj.State.Guide;
        end

        function value = get.Selected(obj)
            value = obj.State.Selected;
        end

        function value = get.SortOrder(obj)
            value = obj.State.Sort;
        end

        function value = get.ColorBy(obj)
            value = obj.State.ColorBy;
        end

        function setColorBy(obj, by)
            %setColorBy - Colour the lines by "cohort" or by "y" (the first response)
            %   setColorBy(APP, "y") colours the spectra by their first
            %   response (viridis, with a colour bar); setColorBy(APP,
            %   "cohort") by cohort. The "Colour by" control does the same;
            %   it is offered only when the data has a response. A view
            %   option: undo skips it.
            arguments
                obj (1,1) patworks.app.Data
                by {mustBeTextScalar}
            end
            obj.requireWindow();
            by = lower(string(by));
            if ~ismember(by, ["cohort", "y"])
                error('patworks:app:ColorBy', 'Colour by "cohort" or "y".');
            end
            if by == "y" && isempty(obj.Responses)
                error('patworks:app:ColorBy', 'The data has no response to colour by.');
            end
            candidate = obj.State;
            candidate.ColorBy = by;
            action = "Lines coloured by cohort";
            if by == "y"
                action = "Lines coloured by " + obj.ResponseName;
            end
            obj.transact(action, candidate, Record=false);
        end

        function cutRange(obj, low, high)
            %cutRange - Cut the axis values in [LOW, HIGH]
            %   cutRange(APP, LOW, HIGH) records the range (axis units,
            %   either order, inclusive) in the curation; it merges with a
            %   cut it overlaps. A cut that leaves no variable is rejected.
            %   Brushing a range on the plot in "Brush to cut" mode does
            %   the same.
            %
            %   See also removeCut, setCutMode, patworks.Curation/excludeRange
            arguments
                obj (1,1) patworks.app.Data
                low (1,1) double {mustBeReal}
                high (1,1) double {mustBeReal}
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Curation = candidate.Curation.excludeRange(low, high);
            range = sort([low high]);
            obj.transact("Cut " + numberText(range(1)) + "–" + numberText(range(2)) + ...
                obj.unitSuffix(), candidate);
        end

        function removeCut(obj, index)
            %removeCut - Put a cut range back
            %   removeCut(APP, K) removes range K of Curation.ExcludedRanges
            %   (the K-th item of the list of cuts).
            %
            %   See also cutRange
            arguments
                obj (1,1) patworks.app.Data
                index (1,1) double
            end
            obj.requireWindow();
            ranges = obj.State.Curation.ExcludedRanges;
            if ~(isfinite(index) && index == fix(index) && index >= 1 && index <= size(ranges, 1))
                error('patworks:app:CutIndex', 'Choose a cut between 1 and %d.', size(ranges, 1));
            end
            candidate = obj.State;
            candidate.Curation = candidate.Curation.includeRange(ranges(index, 1), ranges(index, 2));
            obj.transact("Put back " + numberText(ranges(index, 1)) + "–" + ...
                numberText(ranges(index, 2)) + obj.unitSuffix(), candidate);
        end

        function setCutMode(obj, enabled)
            %setCutMode - Drag on the plot to cut a range ("Brush to cut")
            %   setCutMode(APP, true): a left-drag on the plot cuts the axis
            %   range dragged over (a right-drag always does). false (or
            %   Esc) makes a drag pan again. A mode of the mouse, not a
            %   decision: undo skips it.
            arguments
                obj (1,1) patworks.app.Data
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            obj.CutMode = enabled;
            if obj.hasWindow()
                obj.Views.Spectra.setRangeMode(enabled);
            end
            action = "Drag pans the plot";
            if enabled
                action = "Brush to cut: drag over the plot to cut that range (Esc ends)";
            end
            obj.refreshView(action, 0, obj.SelectBudgetMs);
        end

        function selectSpectra(obj, rows, add)
            %selectSpectra - Select spectra (rows of the original data)
            %   selectSpectra(APP, ROWS) selects the spectra ROWS (row
            %   numbers of Original); selectSpectra(APP, ROWS, true) adds
            %   them to the selection. A click on the plot, a brush and
            %   the sample list do the same. Selecting changes no data:
            %   undo skips it.
            %
            %   See also excludeSelected, clearSelection
            arguments
                obj (1,1) patworks.app.Data
                rows {mustBeNumeric, mustBeReal}
                add (1,1) logical = false
            end
            obj.requireWindow();
            rows = obj.checkRows(rows);
            candidate = obj.State;
            if add
                rows = union(candidate.Selected, rows);
            end
            if isempty(rows)
                rows = zeros(1, 0);
            end
            candidate.Selected = reshape(rows, 1, []);
            obj.transact(obj.selectionText(candidate.Selected), candidate, Record=false);
        end

        function clearSelection(obj)
            %clearSelection - Select no spectrum (Esc)
            arguments
                obj (1,1) patworks.app.Data
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Selected = zeros(1, 0);
            obj.transact("No spectrum selected", candidate, Record=false);
        end

        function excludeSelected(obj, reason)
            %excludeSelected - Exclude the selected spectra, with an optional reason
            %   excludeSelected(APP) records the selected spectra (exactly
            %   those rows: SampleID and occurrence) as excluded;
            %   excludeSelected(APP, REASON) records why (free text).
            %   Excluded spectra stay on the plot, muted, and in the
            %   Excluded list, from which includeSamples takes them back.
            %   Other scans with the same SampleID stay unless selected.
            %
            %   See also includeSamples, selectSpectra
            arguments
                obj (1,1) patworks.app.Data
                reason {mustBeTextScalar} = ""
            end
            obj.requireWindow();
            if isempty(obj.State.Selected)
                error('patworks:app:NoSelection', ...
                    'Select spectra first: click or Shift+drag on the plot, or pick them in the list.');
            end
            rows = obj.State.Selected;
            ids = obj.SampleIDs(rows);
            candidate = obj.State;
            candidate.Curation = candidate.Curation.excludeRows(obj.Original, rows, ...
                Reason=string(reason));
            candidate.Selected = zeros(1, 0);
            action = "Excluded " + describeIds(unique(ids, 'stable'));
            if strlength(string(reason)) > 0
                action = action + " (" + string(reason) + ")";
            end
            if obj.needsFit(candidate.View)
                excluded = find(~candidate.Curation.keepRows(obj.Original));
                if ~any(obj.fitRows(excluded))
                    % Nothing left to fit the view on: back to the raw view.
                    candidate.View = "raw";
                    candidate.UseView = false;
                    action = action + " · " + NoCalibrationText + ": raw view";
                end
            end
            obj.transact(action, candidate);
        end

        function includeSamples(obj, ids, options)
            %includeSamples - Take excluded scans back
            %   includeSamples(APP, IDS) takes every excluded scan with
            %   SampleID in IDS back ("Include again");
            %   includeSamples(APP, IDS, Occurrence=K) only scan K of each
            %   (one value for all or one per ID).
            %
            %   See also excludeSelected, patworks.Curation/includeSamples
            arguments
                obj (1,1) patworks.app.Data
                ids
                options.Occurrence {mustBeNumeric, mustBeFinite, mustBeInteger, mustBePositive} = []
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.Curation = candidate.Curation.includeSamples(ids, ...
                Occurrence=options.Occurrence);
            obj.transact("Included back " + describeIds(reshape(string(ids), [], 1)), candidate);
        end

        function setView(obj, name)
            %setView - Show the spectra raw or through a display transform
            %   setView(APP, NAME): "raw", "snv", "autoscaled" or
            %   "meancentred". Autoscaled and mean-centred are fitted on
            %   the included calibration spectra (all included spectra
            %   when the data has no Role) and kept variables with the
            %   public preprocessing class; SNV scales each spectrum on its
            %   own. Every spectrum is drawn; a view never changes the
            %   data, the curation or the result. With no included
            %   calibration spectrum to fit on, the view stays as it was
            %   and the status bar says so.
            %
            %   See also useViewAsFirstStep
            arguments
                obj (1,1) patworks.app.Data
                name {mustBeTextScalar}
            end
            obj.requireWindow();
            name = lower(string(name));
            if ~ismember(name, obj.ViewNames)
                error('patworks:app:UnknownView', 'View must be one of: %s.', ...
                    strjoin(obj.ViewNames, ", "));
            end
            candidate = obj.State;
            candidate.View = name;
            fitted = nnz(obj.fitRows(obj.ExcludedRows));
            if obj.needsFit(name) && fitted == 0
                obj.setStatus(NoCalibrationText, "error");
                obj.draw();   % the view buttons show the view that stays
                return
            end
            action = "View: raw spectra";
            if obj.needsFit(name)
                action = "View: " + obj.viewLabel(name) + ", fitted on the " + fitted + ...
                    " included calibration spectra (display only)";
            elseif name ~= "raw"
                action = "View: " + obj.viewLabel(name) + ", each spectrum on its own (display only)";
            end
            obj.transact(action, candidate);
        end

        function useViewAsFirstStep(obj, enabled)
            %useViewAsFirstStep - Suggest the view's transform as the first recipe step
            %   useViewAsFirstStep(APP, true) makes result(APP) return the
            %   view's preprocessing step (unfitted) as SuggestedFirstStep
            %   and generateCode name it as firstStep, for
            %   patworks.app.Preprocessing. It is never applied to the data.
            %   With the raw view there is nothing to suggest.
            arguments
                obj (1,1) patworks.app.Data
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            candidate = obj.State;
            candidate.UseView = enabled;
            action = "No first recipe step suggested";
            if enabled && candidate.View ~= "raw"
                action = obj.viewLabel(candidate.View) + ...
                    " becomes step 1 when this data goes to Preprocessing";
            end
            obj.transact(action, candidate);
        end

        function setGuide(obj, level)
            %setGuide - A horizontal guide line at LEVEL (an aid; it acts on nothing)
            %   setGuide(APP, 2.5) draws a dotted line at 2.5 (for example
            %   absorbance units) to judge saturation by eye; setGuide(APP,
            %   NaN) or setGuide(APP, []) removes it. The line selects and
            %   removes nothing.
            arguments
                obj (1,1) patworks.app.Data
                level {mustBeNumeric, mustBeReal, mustBeScalarOrEmpty} = NaN
            end
            obj.requireWindow();
            if isempty(level)
                level = NaN;
            end
            if isinf(level)
                error('patworks:app:GuideLevel', 'The guide needs a finite level.');
            end
            candidate = obj.State;
            candidate.Guide = double(level);
            action = "Guide line removed";
            if ~isnan(level)
                action = "Guide line at " + numberText(level);
            end
            obj.transact(action, candidate);
        end

        function sortSamples(obj, order)
            %sortSamples - Order of the sample list: "row" or "atypical" first
            %   sortSamples(APP, "atypical") lists the spectra farthest
            %   from the median spectrum of the current view first (NaN/Inf
            %   first of all), the ranking of the density view. An aid: it
            %   selects nothing.
            arguments
                obj (1,1) patworks.app.Data
                order {mustBeTextScalar}
            end
            obj.requireWindow();
            order = lower(string(order));
            if ~ismember(order, ["row", "atypical"])
                error('patworks:app:SortOrder', 'Order must be "row" or "atypical".');
            end
            candidate = obj.State;
            candidate.Sort = order;
            action = "Samples in row order";
            if order == "atypical"
                action = "Samples sorted: most atypical first";
            end
            obj.transact(action, candidate, Record=false);
        end

        function showAllLines(obj, enabled)
            %showAllLines - Draw every spectrum as a line, also while editing
            arguments
                obj (1,1) patworks.app.Data
                enabled (1,1) logical = true
            end
            obj.requireWindow();
            busy = obj.beginBusy(); %#ok<NASGU>
            obj.Views.Spectra.showAllLines(enabled);
            action = "Density view while editing";
            if enabled
                action = "Every line drawn while editing";
            end
            obj.refreshView(action);
        end

        function resetView(obj)
            %resetView - Show the full axis again (double-click the plot)
            arguments
                obj (1,1) patworks.app.Data
            end
            obj.requireWindow();
            if obj.hasWindow()
                obj.Views.Spectra.resetView();
            end
        end

        function value = result(obj)
            %RESULT - The curated data and the decisions
            %   R = RESULT(APP) returns a struct with
            %       Data               - apply(Curation, APP.Original): the
            %                            curated patworks.SpectralData
            %       Curation           - the patworks.Curation record
            %       SuggestedFirstStep - the view's unfitted preprocessing
            %                            step when "Start the recipe with ..."
            %                            is on, else []
            %       Restore            - reopens the window as it is
            %                            (Restore=); its InputStamp is a
            %                            fingerprint of APP.Original
            %   The original data is not repeated: it is APP.Original, the
            %   data you passed (a matrix wrapped as SpectralData). Data and
            %   SuggestedFirstStep are identical (isequal) to what
            %   generateCode(APP) makes.
            %
            %   See also generateCode, commit
            arguments
                obj (1,1) patworks.app.Data
            end
            value = struct('Data', obj.Curated, 'Curation', obj.State.Curation, ...
                'SuggestedFirstStep', [], 'Restore', obj.restorePoint());
            value.SuggestedFirstStep = obj.suggestedStep(obj.State);
        end

        function code = generateCode(obj)
            %generateCode - The curation as a MATLAB script
            %   CODE = generateCode(APP) returns the lines that derive the
            %   curated data from the original with public SpectralData
            %   methods (patworks.Curation/generateCode): the excluded
            %   SampleIDs with their reasons as comments, then the cut
            %   ranges. The curated data is the data's name + "Curated"
            %   (dataCurated, for example). A matrix input is first wrapped
            %   as SpectralData, as the window does; a suggested first
            %   recipe step is the variable firstStep, not applied. A data
            %   name that these lines assign (excluded, ids, scan, cut,
            %   firstStep) is first copied to NAME + "Data".
            %
            %   See also result, patworks.Curation/generateCode
            arguments
                obj (1,1) patworks.app.Data
            end
            name = obj.dataName();
            lines = "% Decided by hand in patworks.app.Data; the original data is kept";
            switch obj.InputKind
                case "bundled"
                    lines(end+1) = patworks.app.internal.WindowInput.loadLine(name, "beer");
                case "matrix"
                    call = name + " = patworks.SpectralData(" + obj.matrixName();
                    if obj.HasAxis
                        call = call + ", Axis=axisValues";
                    end
                    if obj.HasResponses
                        call = call + ", Y=" + obj.ResponseVariable;
                    end
                    lines(end+1) = "% The app wraps the matrix as SpectralData (SampleIDs 1..n):";
                    lines(end+1) = call + ");";
            end
            % The data is read again after the script assigns these.
            [name, lines] = patworks.app.internal.scriptName(name, lines, ...
                ["excluded", "ids", "scan", "cut", "firstStep"]);
            lines(end+1) = obj.State.Curation.generateCode(name, obj.Original);
            step = obj.suggestedStep(obj.State);
            if ~isempty(step)
                lines(end+1) = "% Suggested first recipe step (the " + obj.viewLabel(obj.State.View) + ...
                    " view), not applied:";
                lines(end+1) = "firstStep = " + class(step) + "();";
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Static)
        function value = pick(varargin)
            %PICK - Open the window, wait, and return the curated data you hand back
            %   R = patworks.app.Data.pick(D, ...) opens the window like
            %   patworks.app.Data(D, ...) and waits. R is result(APP) when
            %   you press "Use data" and [] when you close the window.
            %
            %   Example:
            %       % r = patworks.app.Data.pick(d);   % waits for you
            %
            %   See also result, commit
            name = "";
            try
                name = string(inputname(1));   % the caller's name for the data
            catch
                % An expression, or no input: the window's default name.
            end
            args = patworks.app.internal.AppWindow.pickArguments(varargin, name);
            app = patworks.app.Data(args{:});
            value = app.waitForResult();
        end
    end

    methods (Static, Hidden)
        function mustBeCuration(value)
            %mustBeCuration - Empty (not given), or one patworks.Curation
            if isnumeric(value) && isempty(value)
                return
            end
            if ~(isa(value, 'patworks.Curation') && isscalar(value))
                error('patworks:app:CurationType', 'Curation must be one patworks.Curation.');
            end
        end
    end

    methods (Access = protected)
        function apply(obj, candidate)
            % The curated data and the drawn spectra of CANDIDATE; throws
            % (leaving everything as it was) when the curation does not run.
            previous = obj.State;
            curated = obj.Curated;
            excludedRows = obj.ExcludedRows;
            if isempty(previous) || isempty(curated) || ~isequal(previous.Curation, candidate.Curation)
                curated = candidate.Curation.apply(obj.Original);
                excludedRows = reshape(find(~candidate.Curation.keepRows(obj.Original)), 1, []);
            end
            display = obj.Display;
            stamp = obj.DisplayStamp;
            key = displayKey(candidate);
            if ~isequal(key, display.Key)
                [X, axisValues] = obj.displaySpectra(candidate, excludedRows);
                display = struct('Key', {key}, 'X', X, 'Axis', axisValues, 'Order', []);
                stamp = stamp + 1;
            end
            if ~isempty(display.Order) && ~isequal(obj.fitRows(excludedRows), obj.fitRows(obj.ExcludedRows))
                % Ranked against the median of other calibration spectra
                % (the raw view keeps its spectra at an exclusion): again.
                display.Order = [];
            end
            orderCuration = obj.OrderCuration;
            restored = obj.RestoredOrder;
            if ~isempty(restored.Key) && ~isequal(restored.Curation, candidate.Curation)
                restored = struct('Key', {{}}, 'Curation', [], 'Order', []);   % ranked under another curation
            end
            if candidate.Sort == "atypical" && isempty(display.Order)
                if isequal(restored.Key, key)
                    display.Order = restored.Order;   % ranked before (Restore), same curation
                else
                    % The reference (median) is the included calibration
                    % spectra, as for the view's fit; every row is ranked.
                    reference = obj.fitRows(excludedRows);
                    if ~any(reference)
                        reference = true(size(reference));
                    end
                    display.Order = patworks.app.internal.SpectraView.rankAtypical(display.X, reference);
                end
                orderCuration = candidate.Curation;
                restored = struct('Key', {{}}, 'Curation', [], 'Order', []);   % used once
            end
            obj.RestoredOrder = restored;
            obj.OrderCuration = orderCuration;
            obj.Curated = curated;
            obj.ExcludedRows = excludedRows;
            obj.Display = display;
            obj.DisplayStamp = stamp;
        end

        function draw(obj)
            % Bring the plot and the controls up to date with the state.
            state = obj.State;
            view = obj.Views.Spectra;
            if obj.ColoredBy ~= state.ColorBy
                obj.applyColors(state.ColorBy);
            end
            if obj.DrawnStamp ~= obj.DisplayStamp
                view.setData(obj.Display.X, obj.Display.Axis, Cohort=obj.Cohort, ...
                    SampleIDs=obj.SampleIDs);
                obj.DrawnStamp = obj.DisplayStamp;
                label = obj.SignalLabel;
                if state.View ~= "raw"
                    label = obj.viewLabel(state.View) + " (display only)";
                end
                if ~strcmp(string(view.Axes.YLabel.String), label)
                    view.Axes.YLabel.String = label;
                end
            end
            if ~isequal(view.Excluded, obj.ExcludedRows)
                view.markExcluded(obj.ExcludedRows);
            end
            obj.phase("spectra");
            if ~isequal(view.Highlighted, state.Selected)
                view.highlight(state.Selected);
            end
            ranges = state.Curation.ExcludedRanges;
            if ~isequal(view.ShadedRanges, ranges)
                view.shadeRanges(ranges);
            end
            top = zeros(1, 0);
            if state.Sort == "atypical" && ~isempty(obj.Display.Order)
                % The ten most atypical included spectra, drawn dark.
                order = obj.Display.Order(~ismember(obj.Display.Order, obj.ExcludedRows));
                top = sort(order(1:min(10, end)));
            end
            if ~isequal(view.TopAtypical, top)
                view.markAtypical(top);
            end
            view.setTitle(obj.viewTitle());
            if ~isequaln(view.Guide, state.Guide)
                view.setGuide(state.Guide);
            end
            obj.phase("marks");
            obj.syncControls();
            obj.phase("controls");
        end

        function tf = sameResult(obj, a, b)
            % The selection and the sort order are only the view.
            tf = isequal(a.Curation, b.Curation) && ...
                isequal(class(obj.suggestedStep(a)), class(obj.suggestedStep(b)));
        end

        function fields = restoreFields(obj)
            % The atypical order (the one ranking that takes time):
            % reopened on the same data, it is not ranked again. The view
            % settings are in the state.
            fields = struct('OrderKey', {obj.Display.Key}, 'OrderCuration', obj.OrderCuration, ...
                'Order', obj.Display.Order);
        end

        function state = restoreState(obj, restore, sameInput)
            % The view and decisions of RESTORE; a Curation= given now
            % replaces its curation (the selection is then cleared).
            fields = restore.Fields;
            if sameInput && all(isfield(fields, {'Order', 'OrderKey', 'OrderCuration'})) && ...
                    ~isempty(fields.Order)
                obj.RestoredOrder = struct('Key', {fields.OrderKey}, ...
                    'Curation', fields.OrderCuration, 'Order', fields.Order);
            end
            state = restoreState@patworks.app.internal.AppWindow(obj, restore, sameInput);
            if ~sameInput && isstruct(state) && isfield(state, 'Selected')
                % Row numbers of the data it was made on: on other data
                % they may name other spectra ("Exclude selected" acts on them).
                state.Selected = zeros(1, 0);
            end
            if ~isempty(obj.GivenCuration) && ~isequal(state.Curation, obj.GivenCuration)
                state.Curation = obj.GivenCuration;
                state.Selected = zeros(1, 0);
            end
        end

        function stamp = inputStamp(obj)
            % The data as given: what the curation and the views apply to.
            stamp = patworks.app.internal.AppWindow.fingerprint(obj.Original);
        end

        function text = describeResult(obj, value)
            text = sprintf('the curated data (%d of %d spectra, %d of %d variables)', ...
                value.Data.NumSamples, obj.Original.NumSamples, value.Data.NumVariables, ...
                obj.Original.NumVariables);
        end

        function navigate(obj, offset)
            % Arrow keys: the previous or next spectrum of the sample list.
            order = obj.listOrder();
            if isempty(order)
                return
            end
            selected = obj.State.Selected;
            if isempty(selected)
                target = order(1 + (offset < 0) * (numel(order) - 1));
            else
                position = find(order == selected(end), 1);
                target = order(min(numel(order), max(1, position + offset)));
            end
            obj.selectSpectra(target);
        end

        function removeSelection(obj)
            % Delete excludes the selected spectra with the typed reason.
            if ~isempty(obj.State.Selected)
                reason = "";
                if isfield(obj.UI, 'Reason') && isvalid(obj.UI.Reason)
                    reason = string(obj.UI.Reason.Value);
                end
                obj.excludeSelected(reason);
            end
        end

        function handled = onKey(obj, event)
            % Esc ends "Brush to cut" and clears the selection.
            handled = false;
            if lower(string(event.Key)) ~= "escape"
                return
            end
            handled = obj.CutMode || ~isempty(obj.State.Selected);
            if obj.CutMode
                obj.setCutMode(false);
            end
            if ~isempty(obj.State.Selected)
                obj.clearSelection();
            end
        end

        function rows = shortcuts(~)
            rows = [ ...
                "Ctrl+Z", "Undo"; ...
                "Ctrl+Shift+Z", "Redo"; ...
                "↑ ↓", "Select the previous or next spectrum of the list"; ...
                "Delete", "Exclude the selected spectra (with the typed reason)"; ...
                "Ctrl+C", "Copy as code"; ...
                "F1", "Show or hide this help"; ...
                "Esc", "Clear the selection, end Brush to cut, hide this help"];
        end

        function rows = mouseActions(~)
            rows = [ ...
                "Click", "Select the nearest spectrum"; ...
                "Shift+click", "Add a spectrum to the selection"; ...
                "Shift+drag", "Add the spectra crossing the box"; ...
                "Drag", "Pan; with Brush to cut on, cut the range"; ...
                "Right-drag", "Cut the range dragged over"; ...
                "Scroll, pinch", "Zoom"; ...
                "Double-click", "Reset the view"];
        end
    end

    methods (Access = private)
        function readData(obj, data, y, axisValues)
            % The data as a SpectralData, with the labels the window shows.
            if isnumeric(data) && isempty(data) && isempty(y) && isempty(axisValues)
                data = patworks.app.internal.WindowInput.orBundled(data, "beer");
                obj.InputKind = "bundled";
            elseif isa(data, 'patworks.SpectralData')
                if ~isscalar(data)
                    error('patworks:app:DataSize', 'Give one SpectralData.');
                end
                if ~isempty(axisValues)
                    error('patworks:app:AxisWithData', ...
                        'A SpectralData carries its own axis; pass Axis only with a matrix.');
                end
                if ~isempty(y)
                    error('patworks:app:TargetWithData', ...
                        'A SpectralData carries its own responses; pass Y only with a matrix.');
                end
                obj.InputKind = "data";
            elseif (isnumeric(data) || islogical(data)) && ismatrix(data) && isreal(data)
                [count, width] = size(data);
                if ~isempty(axisValues) && (~isvector(axisValues) || numel(axisValues) ~= width)
                    error('patworks:app:AxisSize', 'Axis must contain one coordinate per variable.');
                end
                if ~isempty(y) && (~(isnumeric(y) || islogical(y)) || ~isreal(y) || ...
                        ~isvector(y) || numel(y) ~= count)
                    error('patworks:app:TargetSize', 'Y must hold one real number per spectrum.');
                end
                extra = {};
                if ~isempty(axisValues)
                    extra = [extra, {'Axis', axisValues}];
                    obj.HasAxis = true;
                end
                if ~isempty(y)
                    extra = [extra, {'Y', y}];
                    obj.HasResponses = true;
                end
                data = patworks.SpectralData(data, extra{:});
                obj.InputKind = "matrix";
            else
                error('patworks:app:DataType', ...
                    'Give a patworks.SpectralData or a numeric matrix with samples in rows.');
            end
            if data.NumVariables < 2 || data.NumSamples < 1
                error('patworks:app:TooFewVariables', ...
                    'The app needs at least one spectrum with at least two variables.');
            end
            obj.Original = data;
            obj.AxisLabel = data.axisLabel();
            if isfield(data.Info, 'SignalLabel')
                obj.SignalLabel = string(data.Info.SignalLabel);
            end
            obj.SampleIDs = reshape(string(data.SampleID), [], 1);
            obj.Keys = patworks.app.internal.SampleSelection(obj.SampleIDs);
            % The rule every window shares (blank roles); here no
            % calibration row is allowed: the views then stay raw.
            [obj.IsCalibration, roles] = patworks.app.internal.calibrationRows(data, Required=false);
            if ismember('Role', data.Samples.Properties.VariableNames)
                obj.Cohort = upper(extractBefore(roles, 2)) + extractAfter(roles, 1);
            end
            if data.NumResponses > 0
                obj.Responses = data.Y(:, 1);
                obj.ResponseName = data.ResponseNames(1);
            end
        end

        function [X, axisValues] = displaySpectra(obj, state, excludedRows)
            % Every spectrum, raw or through the view's transform fitted on
            % the included calibration spectra and kept variables (the
            % rule for anything learned from data: training rows only).
            % The cut columns of a view are NaN on the full axis, so the
            % lines break at a cut (under its shading) instead of
            % bridging it.
            X = obj.Original.X;
            axisValues = obj.Original.Axis;
            if state.View == "raw"
                return
            end
            keep = state.Curation.keepColumns(axisValues);
            rows = obj.fitRows(excludedRows);
            if ~obj.needsFit(state.View)
                rows = true(size(rows));   % SNV learns nothing: any rows do
            elseif ~any(rows)
                error('patworks:app:NoCalibration', '%s.', NoCalibrationText);
            end
            step = feval(char(obj.ViewSteps(obj.ViewNames == state.View)));
            fitted = fit(step, X(rows, keep));
            shown = transform(fitted, X(:, keep));
            X = nan(size(X));
            X(:, keep) = shown;
        end

        function rows = fitRows(obj, excludedRows)
            % Rows a view is fitted on: included and calibration.
            rows = obj.IsCalibration;
            rows(excludedRows) = false;
        end

        function tf = needsFit(obj, name)
            % Views that learn from the data (SNV does not).
            tf = ismember(name, obj.ViewNames(3:4));
        end

        function step = suggestedStep(obj, state)
            % The view's unfitted step when it is to be suggested, else [].
            step = [];
            if state.UseView && state.View ~= "raw"
                step = feval(char(obj.ViewSteps(obj.ViewNames == state.View)));
            end
        end

        function label = viewLabel(obj, name)
            label = obj.ViewLabels(obj.ViewNames == name);
        end

        function text = viewTitle(obj)
            state = obj.State;
            if state.View == "raw"
                text = "Raw spectra";
            elseif obj.needsFit(state.View)
                text = obj.viewLabel(state.View) + " view · fitted on the " + ...
                    nnz(obj.fitRows(obj.ExcludedRows)) + " included calibration spectra (display only)";
            else
                text = obj.viewLabel(state.View) + " view (per spectrum, display only)";
            end
        end

        function suffix = unitSuffix(obj)
            suffix = "";
            if strlength(obj.Original.AxisUnits) > 0
                suffix = " " + obj.Original.AxisUnits;
            end
        end

        function rows = checkRows(obj, rows)
            rows = reshape(double(rows), 1, []);
            count = obj.Original.NumSamples;
            if any(~isfinite(rows) | rows ~= round(rows) | rows < 1 | rows > count)
                error('patworks:app:SpectrumIndex', 'Spectra are rows 1 to %d.', count);
            end
            rows = reshape(unique(rows), 1, []);
        end

        function text = selectionText(obj, rows)
            % "S017 · row 17 · y = 12.3" (" · scan 2" for a replicate scan)
            % for one spectrum, else a count.
            if isempty(rows)
                text = "No spectrum selected";
            elseif isscalar(rows)
                text = obj.Keys.label(rows);
                if ~isempty(obj.Responses)
                    text = text + " · " + obj.ResponseName + " = " + ...
                        string(sprintf('%.3g', obj.Responses(rows)));
                end
                if ismember(rows, obj.ExcludedRows)
                    text = text + " · excluded";
                end
            else
                shown = obj.SampleIDs(rows(1:min(4, end)));
                text = numel(rows) + " spectra selected: " + strjoin(shown.', ", ");
                if numel(rows) > 4
                    text = text + ", …";
                end
            end
        end

        function name = dataName(obj)
            % The name of the SpectralData in the generated code.
            name = obj.VariableName;
            if obj.InputKind == "matrix"
                name = "data";
                if obj.matrixName() == "data"
                    name = "spectra";
                end
            elseif strlength(name) == 0 || ~isvarname(name)
                name = "data";
            end
        end

        function name = matrixName(obj)
            name = obj.VariableName;
            if strlength(name) == 0 || ~isvarname(name)
                name = "X";
            end
        end

        function order = listOrder(obj)
            % Rows in the order of the sample list.
            order = 1:obj.Original.NumSamples;
            if obj.State.Sort == "atypical" && ~isempty(obj.Display.Order)
                order = obj.Display.Order;
            end
        end

        function [text, tip] = summaryText(obj)
            % One line that fits the sidebar at any window size: "NAME  ·
            % 500 spectra × 2000 variables", or once the curation changed
            % the sizes "NAME  ·  500 × 2000  →  499 × 1700". TIP (the
            % tooltip) says it in full.
            original = obj.Original;
            sizes = @(d) d.NumSamples + " spectra × " + d.NumVariables + " variables";
            text = sizes(original);
            tip = text;
            curated = obj.Curated;
            if ~isempty(curated) && (curated.NumSamples ~= original.NumSamples || ...
                    curated.NumVariables ~= original.NumVariables)
                text = original.NumSamples + " × " + original.NumVariables + "  →  " + ...
                    curated.NumSamples + " × " + curated.NumVariables;
                tip = sizes(original) + ", curated to " + sizes(curated);
            end
            if strlength(original.Name) > 0
                text = original.Name + "  ·  " + text;
                tip = original.Name + ": " + tip;
            end
        end

        % ---- window ----------------------------------------------------

        function buildControls(obj, lineBudget)
            T = patworks.app.internal.AppTheme;
            row = T.RowHeight;
            heading = T.HeadingHeight;
            side = obj.Layout.Sidebar;
            data = obj.Original;
            dense = numel(data.X) > lineBudget;
            colorRow = 0;
            if ~isempty(obj.Responses)
                colorRow = row;
            end
            linesRow = 0;
            if dense
                linesRow = row;
            end
            side.RowHeight = {row, heading, row, row, row, colorRow, linesRow, heading, row, 60, row, ...
                heading, row, '1x', row, heading, 60, row};
            side.ColumnWidth = {'1x'};
            side.RowSpacing = T.Spacing / 2;
            plain = {'Padding', [0 0 0 0], 'ColumnSpacing', T.Spacing, 'BackgroundColor', T.Sidebar};

            [summary, tip] = obj.summaryText();
            obj.UI.Summary = uilabel(side, 'Text', summary, 'Tooltip', tip, ...
                'FontColor', T.MutedText, 'Tag', 'Summary');

            % View: a display transform only.
            T.heading(side, 'View (display only)');
            views = uigridlayout(side, [1 4], 'ColumnWidth', {'1x', '1x', '1x', '1x'}, plain{:});
            tags = ["ViewRaw", "ViewSNV", "ViewAutoscaled", "ViewMeanCentred"];
            tips = ["The spectra as measured", ...
                "Standard normal variate of each spectrum on its own (nothing fitted)", ...
                "Each variable centred and scaled to unit variance (fitted on the included calibration spectra)", ...
                "Each variable centred (fitted on the included calibration spectra)"];
            obj.UI.ViewButtons = gobjects(1, numel(obj.ViewNames));
            for k = 1:numel(obj.ViewNames)
                name = obj.ViewNames(k);
                obj.UI.ViewButtons(k) = uibutton(views, 'state', 'Text', obj.ViewLabels(k), ...
                    'Tag', tags(k), 'Tooltip', tips(k), 'Value', name == "raw", ...
                    'ValueChangedFcn', @(~, ~) obj.guarded(@() obj.setView(name)));
            end
            obj.ViewButtonStyle = struct('Background', obj.UI.ViewButtons(1).BackgroundColor, ...
                'Font', obj.UI.ViewButtons(1).FontColor);
            options = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            obj.UI.UseView = uicheckbox(options, 'Tag', 'UseView', 'Text', 'Start the recipe with this view', ...
                'Tooltip', 'result() suggests this view''s transform as the first preprocessing step; the data is not changed', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.useViewAsFirstStep(source.Value)));
            obj.UI.Reset = uibutton(options, 'Text', 'Reset view', 'Tag', 'ResetView', ...
                'Tooltip', 'Show the whole axis (or double-click the plot)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.resetView()));
            aids = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', 64}, plain{:});
            uilabel(aids, 'Text', 'Guide line at', 'FontColor', T.Text);
            obj.UI.Guide = uieditfield(aids, 'text', 'Tag', 'GuideLevel', 'Placeholder', 'e.g. 2.5', ...
                'Tooltip', 'A horizontal line at this level, to judge by eye; it selects nothing', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onGuideTyped(source.Value)));
            % Colour by cohort or by y (only when the data has a y).
            coloring = uigridlayout(side, [1 2], 'ColumnWidth', {'fit', '1x'}, plain{:}, ...
                'Visible', matlab.lang.OnOffSwitchState(~isempty(obj.Responses)));
            uilabel(coloring, 'Text', 'Colour by', 'FontColor', T.Text);
            responseName = char(obj.ResponseName);
            if isempty(responseName)
                responseName = 'y';
            end
            obj.UI.ColorBy = uidropdown(coloring, 'Tag', 'ColorBy', 'Items', {'Cohort', responseName}, ...
                'ItemsData', {'cohort', 'y'}, 'Value', char(obj.State.ColorBy), ...
                'Tooltip', 'Colour the spectra by cohort or by the response', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setColorBy(source.Value)));
            obj.UI.AllLines = uicheckbox(side, 'Tag', 'AllLines', 'Text', 'Every line while editing', ...
                'Tooltip', 'Above the line budget, edits show a density image of every spectrum first', ...
                'Visible', matlab.lang.OnOffSwitchState(dense), ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.showAllLines(source.Value)));

            % Cut ranges.
            T.heading(side, 'Cut ranges');
            cuts = uigridlayout(side, [1 5], 'ColumnWidth', {'1x', 'fit', '1x', 44, 'fit'}, plain{:});
            obj.UI.CutLow = uieditfield(cuts, 'text', 'Tag', 'CutLow', 'Placeholder', 'from', ...
                'Tooltip', 'Low end of the range to cut, in axis units');
            uilabel(cuts, 'Text', '–', 'FontColor', T.Text);
            obj.UI.CutHigh = uieditfield(cuts, 'text', 'Tag', 'CutHigh', 'Placeholder', 'to', ...
                'Tooltip', 'High end of the range to cut, in axis units');
            obj.UI.Cut = uibutton(cuts, 'Text', 'Cut', 'Tag', 'CutButton', ...
                'Tooltip', 'Cut the typed range', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onCutTyped()));
            obj.UI.CutMode = uibutton(cuts, 'state', 'Text', 'Brush to cut', 'Tag', 'CutMode', ...
                'Tooltip', 'Drag over the plot to cut that range (Esc ends; a right-drag always cuts)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.setCutMode(source.Value)));
            obj.UI.CutList = uilistbox(side, 'Tag', 'CutList', 'Items', {});
            cutFooter = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            obj.UI.CutCount = uilabel(cutFooter, 'Text', '', 'FontColor', T.MutedText, 'Tag', 'CutCount');
            obj.UI.RemoveCut = uibutton(cutFooter, 'Text', 'Remove cut', 'Tag', 'RemoveCut', ...
                'Tooltip', 'Put the selected range back', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onRemoveCut()));

            % Spectra: select, exclude.
            T.heading(side, 'Spectra');
            sorting = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            obj.UI.Sort = uidropdown(sorting, 'Tag', 'SortOrder', ...
                'Items', {'Row order', 'Most atypical first'}, 'ItemsData', {'row', 'atypical'}, ...
                'Value', 'row', 'Tooltip', 'Atypical: farthest from the median calibration spectrum of the view; the 10 most atypical are drawn dark (an aid; it selects nothing)', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.sortSamples(source.Value)));
            obj.UI.Clear = uibutton(sorting, 'Text', 'Clear selection', 'Tag', 'ClearSelection', ...
                'Tooltip', 'Select no spectrum (Esc)', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.clearSelection()));
            obj.UI.Samples = uilistbox(side, 'Tag', 'SampleList', 'Items', {}, 'Multiselect', 'on', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onSamplesPicked(source.Value)));
            excluding = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            obj.UI.Reason = uieditfield(excluding, 'text', 'Tag', 'Reason', ...
                'Placeholder', 'Reason (optional)', ...
                'Tooltip', 'Why the selected spectra are excluded, for the record and the code');
            obj.UI.Exclude = uibutton(excluding, 'Text', 'Exclude selected', 'Tag', 'ExcludeSelected', ...
                'Tooltip', 'Exclude the selected spectra (Delete); they stay visible, muted', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.excludeSelected(string(obj.UI.Reason.Value))));

            T.heading(side, 'Excluded spectra');
            obj.UI.Excluded = uilistbox(side, 'Tag', 'ExcludedList', 'Items', {}, 'Multiselect', 'on', ...
                'ValueChangedFcn', @(source, ~) obj.guarded(@() obj.onExcludedPicked(source.Value)));
            including = uigridlayout(side, [1 2], 'ColumnWidth', {'1x', 'fit'}, plain{:});
            obj.UI.ExcludedCount = uilabel(including, 'Text', '', 'FontColor', T.MutedText, ...
                'Tag', 'ExcludedCount');
            obj.UI.Include = uibutton(including, 'Text', 'Include again', 'Tag', 'IncludeBack', ...
                'Tooltip', 'Take the selected spectra back into the data', ...
                'ButtonPushedFcn', @(~, ~) obj.guarded(@() obj.onIncludePressed()));

            % One plot.
            stack = obj.plotStack(1);
            view = patworks.app.internal.SpectraView(stack, Title="Raw spectra", ...
                XLabel=obj.AxisLabel, YLabel=obj.SignalLabel, LineBudget=lineBudget, Tag="DataView");
            obj.addView(view);
            view.ResetFcn = @() obj.guarded(@() obj.resetView());
            obj.Views.Spectra = view;
            obj.own(addlistener(view, 'SpectrumClicked', ...
                @(~, event) obj.guarded(@() obj.selectSpectra(event.Indices, event.Additive))));
            obj.own(addlistener(view, 'SpectraBrushed', ...
                @(~, event) obj.guarded(@() obj.selectSpectra(event.Indices, event.Additive))));
            obj.own(addlistener(view, 'RangeBrushed', ...
                @(~, event) obj.guarded(@() obj.cutRange(event.Range(1), event.Range(2)))));
            obj.DrawnStamp = NaN;
        end

        function applyColors(obj, by)
            % Colour the view's lines by cohort or by y, with a colour bar for y.
            view = obj.Views.Spectra;
            if ~isempty(obj.Scale) && isvalid(obj.Scale)
                delete(obj.Scale);
            end
            obj.Scale = [];
            values = [];
            if by == "y"
                values = obj.Responses;
            end
            finite = values(isfinite(values));
            limits = [];
            if ~isempty(finite)
                limits = [min(finite), max(finite)];
                if limits(2) <= limits(1)
                    limits = limits(1) + [-0.5 0.5];
                end
            end
            view.setColorValues(values, limits);
            if ~isempty(limits)
                obj.Scale = patworks.app.internal.ColorScale(view.Axes, limits, obj.ResponseName, ...
                    Tag="ColorScale");
                obj.own(obj.Scale);
            end
            obj.ColoredBy = by;
        end

        function syncControls(obj)
            state = obj.State;
            T = patworks.app.internal.AppTheme;
            for k = 1:numel(obj.ViewNames)
                active = obj.ViewNames(k) == state.View;
                button = obj.UI.ViewButtons(k);
                if button.Value ~= active
                    button.Value = active;
                end
                % The active view: accent tint, accent text, bold (grey
                % would read as disabled).
                if active
                    set(button, 'BackgroundColor', T.ListSelection, 'FontColor', T.Accent, ...
                        'FontWeight', 'bold');
                else
                    set(button, 'BackgroundColor', obj.ViewButtonStyle.Background, ...
                        'FontColor', obj.ViewButtonStyle.Font, 'FontWeight', 'normal');
                end
            end
            obj.UI.UseView.Value = state.UseView;
            obj.UI.UseView.Enable = matlab.lang.OnOffSwitchState(state.View ~= "raw");
            text = 'Start the recipe with this view';
            if state.View ~= "raw"
                text = char("Start the recipe with " + obj.viewLabel(state.View));
            end
            if ~strcmp(obj.UI.UseView.Text, text)
                obj.UI.UseView.Text = text;
            end
            if isfield(obj.UI, 'ColorBy') && ~strcmp(obj.UI.ColorBy.Value, state.ColorBy)
                obj.UI.ColorBy.Value = char(state.ColorBy);
            end
            obj.UI.AllLines.Value = obj.Views.Spectra.AllLines;
            typed = "";
            if ~isnan(state.Guide)
                typed = numberText(state.Guide);
            end
            if ~strcmp(string(obj.UI.Guide.Value), typed)
                obj.UI.Guide.Value = char(typed);
            end
            obj.UI.CutMode.Value = obj.CutMode;
            obj.syncCuts();
            obj.syncSamples();
            obj.syncExcluded();
            obj.UI.Exclude.Enable = matlab.lang.OnOffSwitchState(~isempty(state.Selected));
            obj.UI.Clear.Enable = matlab.lang.OnOffSwitchState(~isempty(state.Selected));
            obj.UI.Sort.Value = char(state.Sort);
            [summary, tip] = obj.summaryText();
            if ~strcmp(obj.UI.Summary.Text, summary)
                set(obj.UI.Summary, 'Text', summary, 'Tooltip', tip);
            end
        end

        function syncCuts(obj)
            ranges = obj.State.Curation.ExcludedRanges;
            if isequal(ranges, obj.CutKey)
                return
            end
            count = size(ranges, 1);
            if count == 0
                set(obj.UI.CutList, 'Items', {}, 'ItemsData', []);
                obj.UI.CutCount.Text = 'Nothing cut';
            else
                labels = strings(1, count);
                axisValues = obj.Original.Axis;
                for k = 1:count
                    inside = nnz(axisValues >= ranges(k, 1) & axisValues <= ranges(k, 2));
                    labels(k) = numberText(ranges(k, 1)) + " – " + numberText(ranges(k, 2)) + ...
                        obj.unitSuffix() + "  ·  " + inside + " variables";
                end
                set(obj.UI.CutList, 'Items', cellstr(labels), 'ItemsData', 1:count);
                obj.UI.CutList.Value = count;
                kept = nnz(obj.State.Curation.keepColumns(axisValues));
                obj.UI.CutCount.Text = sprintf('%d of %d variables kept', kept, numel(axisValues));
            end
            obj.UI.RemoveCut.Enable = matlab.lang.OnOffSwitchState(count > 0);
            obj.CutKey = ranges;
        end

        function syncSamples(obj)
            % Items only when their text or order changed; the selection always.
            order = obj.listOrder();
            excluded = obj.ExcludedRows;
            key = {order, excluded};
            list = obj.UI.Samples;
            if ~isequal(key, obj.SampleKey)
                labels = reshape(obj.SampleIDs(order), 1, []);
                if ~isempty(obj.Responses)
                    values = reshape(compose("%.3g", obj.Responses(order)), 1, []);
                    labels = labels + " · " + obj.ResponseName + " " + values;
                end
                isExcluded = ismember(order, excluded);
                labels(isExcluded) = "⊘ " + labels(isExcluded);
                set(list, 'Items', cellstr(labels), 'ItemsData', order);
                % Excluded spectra in italic grey, as a bypassed step.
                try
                    removeStyle(list);
                    if any(isExcluded)
                        T = patworks.app.internal.AppTheme;
                        addStyle(list, uistyle('FontAngle', 'italic', 'FontColor', T.Excluded), ...
                            'item', find(isExcluded));
                    end
                catch
                    % The ⊘ mark still says it.
                end
                obj.SampleKey = key;
            end
            selected = obj.State.Selected;
            current = list.Value;
            if iscell(current)
                current = cell2mat(current);
            end
            if ~isequal(sort(reshape(double(current), 1, [])), selected)
                if isempty(selected)
                    try
                        list.Value = {};
                    catch
                        list.Value = zeros(1, 0);
                    end
                else
                    try
                        list.Value = selected;
                    catch
                        list.Value = num2cell(selected);
                    end
                    try
                        scroll(list, selected(1));
                    catch
                        % Scrolling is a convenience only.
                    end
                end
            end
        end

        function syncExcluded(obj)
            samples = obj.State.Curation.ExcludedSamples;
            key = {samples.SampleID, samples.Occurrence, samples.Reason};
            if isequal(key, obj.ExcludedKey)
                return
            end
            count = height(samples);
            if count == 0
                set(obj.UI.Excluded, 'Items', {}, 'ItemsData', []);
                obj.UI.ExcludedCount.Text = 'No spectrum excluded';
            else
                labels = reshape(samples.SampleID, 1, []);
                % The scan number only where the SampleID has replicates.
                replicated = arrayfun(@(id) nnz(obj.SampleIDs == id) > 1, labels);
                labels(replicated) = labels(replicated) + " (scan " + ...
                    reshape(samples.Occurrence(replicated), 1, []) + ")";
                reasons = reshape(samples.Reason, 1, []);
                noted = strlength(reasons) > 0;
                labels(noted) = labels(noted) + " — " + reasons(noted);
                set(obj.UI.Excluded, 'Items', cellstr(labels), 'ItemsData', 1:count);
                if count == 1
                    obj.UI.ExcludedCount.Text = '1 spectrum excluded';
                else
                    obj.UI.ExcludedCount.Text = sprintf('%d spectra excluded', count);
                end
            end
            obj.UI.Include.Enable = matlab.lang.OnOffSwitchState(count > 0);
            obj.ExcludedKey = key;
        end

        function onGuideTyped(obj, text)
            text = strtrim(string(text));
            if strlength(text) == 0
                obj.setGuide(NaN);
                return
            end
            level = str2double(text);
            if ~isfinite(level)
                error('patworks:app:GuideLevel', 'Type a number for the guide line, or leave it empty.');
            end
            obj.setGuide(level);
        end

        function onCutTyped(obj)
            low = str2double(string(obj.UI.CutLow.Value));
            high = str2double(string(obj.UI.CutHigh.Value));
            if ~(isfinite(low) && isfinite(high))
                error('patworks:app:RangeValue', 'Type the two ends of the range to cut as numbers.');
            end
            obj.cutRange(low, high);
            obj.UI.CutLow.Value = '';
            obj.UI.CutHigh.Value = '';
        end

        function onRemoveCut(obj)
            index = obj.UI.CutList.Value;
            if iscell(index) || isempty(index)
                error('patworks:app:CutIndex', 'Select a cut in the list first.');
            end
            obj.removeCut(index);
        end

        function onSamplesPicked(obj, value)
            if iscell(value)
                value = cell2mat(value);
            end
            if isempty(value)
                obj.clearSelection();
            else
                obj.selectSpectra(value);
            end
        end

        function onExcludedPicked(obj, picked)
            % Picking in the Excluded list selects those spectra (on the plot too).
            if iscell(picked)
                picked = cell2mat(picked);
            end
            samples = obj.State.Curation.ExcludedSamples;
            picked = reshape(picked, [], 1);
            rows = obj.Keys.rowsOf(string(samples.SampleID(picked)), double(samples.Occurrence(picked)));
            obj.selectSpectra(reshape(rows, 1, []));
        end

        function onIncludePressed(obj)
            picked = obj.UI.Excluded.Value;
            if iscell(picked)
                picked = cell2mat(picked);
            end
            if isempty(picked)
                error('patworks:app:NoSelection', 'Select samples in the Excluded list first.');
            end
            samples = obj.State.Curation.ExcludedSamples;
            obj.includeSamples(samples.SampleID(picked), Occurrence=samples.Occurrence(picked));
        end
    end
end

function key = displayKey(state)
    % What the drawn spectra depend on: the raw view on nothing else.
    if state.View == "raw"
        key = {"raw"};
    else
        key = {state.View, state.Curation.ExcludedRanges, state.Curation.ExcludedSamples.SampleID, ...
            state.Curation.ExcludedSamples.Occurrence};
    end
end

function text = describeIds(ids)
    ids = reshape(string(ids), 1, []);
    if numel(ids) <= 3
        text = strjoin(ids, ", ");
    else
        text = numel(ids) + " samples (" + strjoin(ids(1:3), ", ") + ", …)";
    end
end

function text = numberText(value)
    text = string(sprintf('%.6g', value));
end

function text = NoCalibrationText()
    text = "No calibration spectra to fit the view on";
end

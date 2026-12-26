classdef EstimatorCatalogue
    %EstimatorCatalogue - The estimators the modelling windows offer, one descriptor each
    %   ENTRIES = patworks.app.internal.EstimatorCatalogue.entries(TASK)
    %   returns a struct array with one descriptor per estimator of TASK:
    %   "regression" (the regressors of patworks.app.Model) or
    %   "classification" (the classifiers of patworks.app.Classification).
    %   The windows have no code specific to any estimator: they build,
    %   tune, cross-validate, draw and write code for an estimator only
    %   from its descriptor, so adding one is adding one entry(...) line to
    %   regressors() or classifiers() below.
    %
    %   Descriptor fields (the same for both tasks):
    %       Name        - short name shown in the window ("PLS")
    %       Task        - "regression" or "classification"
    %       Class       - the estimator class ("patworks.regression.PLS");
    %                     an unfitted value class with fit and predict
    %       Description - one line for the model list
    %       Tuning      - the main tuning parameter, cross-validated over a
    %                     grid (struct):
    %                       Name    - constructor option ("NumComponents")
    %                       Label   - axis label ("Number of components")
    %                       Scale   - "integer" (FROM:TO) or "log"
    %                                 (logspace(FROM, TO, COUNT), FROM and
    %                                 TO as powers of ten)
    %                       Start   - value the window starts with (the
    %                                 nearest grid value is chosen)
    %                       Limits  - [low high] of FROM and TO (integer:
    %                                 the values; log: the powers of ten)
    %                       Grid    - @(C) default grid struct(Scale, From,
    %                                 To, Count) for the data context C:
    %                                 NumTrain (rows of the smallest
    %                                 training fold), NumVariables,
    %                                 optionally ModelVariables (the
    %                                 variables after the window's recipe,
    %                                 which caps components instead of
    %                                 NumVariables) and, for
    %                                 classification, NumClasses and
    %                                 MinClassTrain (members of the smallest
    %                                 class in the smallest training fold)
    %       Tuning2     - a second tuning parameter the window can
    %                     cross-validate together with Tuning over a 2-D
    %                     grid (every pair), or [] when the estimator has
    %                     none; the fields of Tuning (Start is NaN: the
    %                     window starts in the middle of the grid) and
    %                       Requires - struct(Setting, Value): the setting
    %                                  that must have that value for the
    %                                  parameter to act (KernelScale only
    %                                  with Kernel "rbf")
    %                     Without 2-D tuning the option keeps its class
    %                     default (KernelScale "auto").
    %       Settings    - the other options the window shows, in the
    %                     SettingsForm format (Name, Kind, Default, Limits,
    %                     Step, Choices); every option the window does not
    %                     list keeps the class default
    %       Fixed       - struct of options always passed with their value
    %                     and not shown (NJobs=1: serial and reproducible);
    %                     struct() when there are none
    %       Suggest     - aids beyond "lowest" (the grid value with the
    %                     lowest CV error): "vanDerVoet" (the simplest value
    %                     whose cross-validated errors are not significantly
    %                     larger than at the lowest RMSECV,
    %                     patworks.metrics.randomizationTest); only for
    %                     regressors whose smaller tuning values are simpler
    %                     models (component counts)
    %       Kind        - "values" (a regressor), "labels" (one class per
    %                     sample: PLSDA, SVMDA, KNN) or "membership" (a
    %                     model per class that accepts or rejects every
    %                     sample, SIMCA, read from diagnostics(MODEL,
    %                     X).Membership)
    %       View        - the model-specific plot of a classifier (struct):
    %                       Kind   - "coomans" (patworks.plot.classScores of
    %                                two classes), "latent" (scores of
    %                                transform, first two components),
    %                                "classScores" (two columns of Method,
    %                                one per class); "" for a regressor
    %                       Method - "transform", "decisionFunction" or
    %                                "predictProba" (public methods of the
    %                                fitted Pipeline); "" otherwise
    %                       Label  - axis text of a class score ("Votes")
    %       Diagnostics - what a diagnostics view can show for a fitted
    %                     model of this kind (string row, any of):
    %                       "residuals"      - y residuals (every regressor)
    %                       "misclassified"  - wrong labels (every classifier)
    %                       "leverage"       - leverage / Hotelling T² in the
    %                                          model's latent space
    %                       "qresiduals"     - Q (X residual) of that space
    %                       "cooks"          - Cook's distance
    %                       "contributions"  - Q and T² contributions per
    %                                          variable
    %                       "lvPath"         - Q and T² against the number
    %                                          of components
    %                       "innerRelations" - X scores against y scores
    %                                          per component (PLS)
    %                       "scores"         - the fitted model's latent
    %                                          scores of every sample
    %                       "loadings"       - its X loadings over the axis
    %                       "coefficients"   - its regression coefficients
    %                                          over the axis
    %                       "alphas"         - dual coefficients per
    %                                          calibration sample (kernel
    %                                          models)
    %                       "neighbors"      - the calibration neighbours of
    %                                          a sample (k-NN)
    %                       "importance"     - permutation importance
    %                                          (patworks.explain, any model)
    %                       "shapley"        - Shapley values of a sample
    %                                          (patworks.explain, any model)
    %                     A view the model cannot show says so; nothing is
    %                     hidden.
    %
    %   Methods (static):
    %       entries(TASK)                - every descriptor of TASK
    %       lookup(NAME, TASK)           - the descriptor of estimator NAME
    %       defaults(ENTRY)              - struct of the Settings defaults
    %       build(ENTRY, VALUE, SETTINGS, VALUE2) - the unfitted estimator,
    %                                      built as the generated code
    %                                      builds it (VALUE2: the second
    %                                      tuning value; omitted or NaN
    %                                      for one parameter)
    %       constructorText(ENTRY, VALUETEXT, SETTINGS, VALUE2TEXT) - its
    %                                      MATLAB call
    %       fromFitted(ENTRY, FITTED)    - the unfitted estimator with every
    %                                      constructor option FITTED has,
    %                                      also those ENTRY does not list,
    %                                      and its MATLAB call
    %       hasTuning2(ENTRY, SETTINGS)  - true when the second parameter
    %                                      acts with these settings
    %       checkGrid(TUNING, FROM, TO, COUNT) - the grid struct of
    %                                      setGrid, or patworks:app:Grid
    %       gridValues(GRID)             - the tuning values of a grid
    %       gridText(GRID)               - the MATLAB expression of a grid
    %       literal(VALUE)               - MATLAB text that reads back as VALUE
    %
    %   Example:
    %       C = patworks.app.internal.EstimatorCatalogue;
    %       pls = C.lookup("PLS", "regression");
    %       model = C.build(pls, 4, C.defaults(pls));   % PLS(NumComponents=4, Scale=false)
    %       simca = C.lookup("SIMCA", "classification");
    %       C.constructorText(simca, "2", C.defaults(simca))
    %
    %   See also patworks.app.Model, patworks.app.Classification,
    %   patworks.app.internal.SettingsForm

    methods (Static)
        function list = entries(task)
            %entries - Every estimator of TASK, in the order of the window's list
            arguments
                task (1,1) string {mustBeMember(task, ["regression", "classification"])}
            end
            if task == "regression"
                list = patworks.app.internal.EstimatorCatalogue.regressors();
            else
                list = patworks.app.internal.EstimatorCatalogue.classifiers();
            end
        end

        function found = lookup(name, task)
            %lookup - The descriptor of estimator NAME of TASK (patworks:app:UnknownModel)
            arguments
                name
                task (1,1) string {mustBeMember(task, ["regression", "classification"])}
            end
            list = patworks.app.internal.EstimatorCatalogue.entries(task);
            match = [list.Name] == string(name);
            if ~any(match)
                noun = "model";
                if task == "classification"
                    noun = "classifier";
                end
                error('patworks:app:UnknownModel', 'Unknown %s "%s". Choose one of: %s.', ...
                    noun, string(name), strjoin([list.Name], ", "));
            end
            found = list(match);
        end

        function values = defaults(entry)
            %defaults - The starting value of every setting of ENTRY (struct)
            values = struct();
            for spec = reshape(entry.Settings, 1, [])
                values.(spec.Name) = spec.Default;
            end
        end

        function model = build(entry, value, settings, value2)
            %build - The unfitted estimator ENTRY with its tuning parameter at VALUE
            %   The arguments are those constructorText writes: the tuning
            %   option, the second tuning option (VALUE2, when given and
            %   not NaN), every setting in the descriptor's order, then the
            %   Fixed options.
            pairs = {char(entry.Tuning.Name), value};
            if nargin >= 4 && ~isnan(value2)
                pairs(end+1:end+2) = {char(entry.Tuning2.Name), value2};
            end
            for spec = reshape(entry.Settings, 1, [])
                pairs(end+1:end+2) = {char(spec.Name), settings.(spec.Name)};
            end
            for name = reshape(string(fieldnames(entry.Fixed)), 1, [])
                pairs(end+1:end+2) = {char(name), entry.Fixed.(name)};
            end
            model = feval(char(entry.Class), pairs{:});
        end

        function text = constructorText(entry, valueText, settings, value2Text)
            %constructorText - "patworks.regression.PLS(NumComponents=value, Scale=false)"
            %   constructorText(ENTRY, VALUETEXT, SETTINGS, VALUE2TEXT) also
            %   writes the second tuning option (2-D tuning).
            L = @patworks.app.internal.EstimatorCatalogue.literal;
            parts = entry.Tuning.Name + "=" + valueText;
            if nargin >= 4 && strlength(value2Text) > 0
                parts(end+1) = entry.Tuning2.Name + "=" + value2Text;
            end
            for spec = reshape(entry.Settings, 1, [])
                parts(end+1) = spec.Name + "=" + L(settings.(spec.Name)); %#ok<AGROW>
            end
            for name = reshape(string(fieldnames(entry.Fixed)), 1, [])
                parts(end+1) = name + "=" + L(entry.Fixed.(name)); %#ok<AGROW>
            end
            text = entry.Class + "(" + strjoin(parts, ", ") + ")";
        end

        function [model, text] = fromFitted(entry, fitted)
            %fromFitted - The unfitted estimator with every setting of FITTED, and its MATLAB call
            %   [MODEL, TEXT] = fromFitted(ENTRY, FITTED) takes the value of
            %   every constructor option of FITTED (an estimator of class
            %   ENTRY.Class) and nothing it learned: refitting MODEL on the
            %   rows FITTED was fitted on gives FITTED again. TEXT writes
            %   the options ENTRY lists, then every other option whose value
            %   is not the class default. The option names are read from the
            %   class (patworks.plot.internal.stepSettings), so an option
            %   the descriptor does not hold is kept too. An option "auto"
            %   stays "auto": it is chosen again in every fit.
            %   Errors patworks:app:ModelSettings when the options cannot be
            %   read or MODEL does not have the settings of FITTED.
            C = patworks.app.internal.EstimatorCatalogue;
            [~, ~, ~, options] = patworks.plot.internal.stepSettings(fitted);
            names = [entry.Tuning.Name, reshape([entry.Settings.Name], 1, []), ...
                reshape(string(fieldnames(entry.Fixed)), 1, [])];
            if ~all(ismember(names, options))
                error('patworks:app:ModelSettings', 'the options of %s cannot be read', entry.Class);
            end
            standard = feval(char(entry.Class));
            for name = options(~ismember(options, names))
                if ~isequaln(fitted.(name), standard.(name))
                    names(end+1) = name; %#ok<AGROW>
                end
            end
            pairs = cell(1, 2 * numel(names));
            parts = strings(1, numel(names));
            for k = 1:numel(names)
                value = fitted.(names(k));
                pairs(2*k-1:2*k) = {char(names(k)), value};
                parts(k) = names(k) + "=" + C.literal(value);
            end
            model = feval(char(entry.Class), pairs{:});
            for name = options
                if ~isequaln(model.(name), fitted.(name))
                    error('patworks:app:ModelSettings', 'its %s is not kept', name);
                end
            end
            text = entry.Class + "(" + strjoin(parts, ", ") + ")";
        end

        function tf = hasTuning2(entry, settings)
            %hasTuning2 - True when ENTRY has a second tuning parameter that acts with SETTINGS
            tf = ~isempty(entry.Tuning2);
            if tf
                need = entry.Tuning2.Requires;
                tf = isfield(settings, need.Setting) && isequal(string(settings.(need.Setting)), string(need.Value));
            end
        end

        function grid = checkGrid(tuning, from, to, count)
            %checkGrid - The grid struct FROM:TO (integer) or logspace(FROM, TO, COUNT) of TUNING
            %   Errors patworks:app:Grid unless the grid runs upwards within
            %   TUNING.Limits with 2 to 50 values (whole numbers for an
            %   integer parameter).
            limits = tuning.Limits;
            if tuning.Scale == "log"
                if ~(count == fix(count) && count >= 2 && count <= 50)
                    error('patworks:app:Grid', 'A log grid needs 2 to 50 values.');
                end
            else
                count = 0;
                if from ~= fix(from) || to ~= fix(to)
                    error('patworks:app:Grid', '%s takes whole numbers.', tuning.Name);
                end
            end
            if from >= to || from < limits(1) || to > limits(2)
                error('patworks:app:Grid', ...
                    'The grid of %s must run upwards within %g to %g.', tuning.Name, limits(1), limits(2));
            end
            if tuning.Scale == "integer" && to - from + 1 > 50
                error('patworks:app:Grid', 'A grid has at most 50 values.');
            end
            grid = struct('Scale', tuning.Scale, 'From', from, 'To', to, 'Count', count);
        end

        function values = gridValues(grid)
            %gridValues - Tuning values of GRID (a row), as gridText computes them
            if grid.Scale == "log"
                values = logspace(grid.From, grid.To, grid.Count);
            else
                values = grid.From:grid.To;
            end
        end

        function text = gridText(grid)
            %gridText - The grid as MATLAB code: "1:10" or "logspace(-2, 4, 13)"
            L = @patworks.app.internal.EstimatorCatalogue.literal;
            if grid.Scale == "log"
                text = "logspace(" + L(grid.From) + ", " + L(grid.To) + ", " + L(grid.Count) + ")";
            else
                text = L(grid.From) + ":" + L(grid.To);
            end
        end

        function text = literal(value)
            %literal - MATLAB source text that reads back as exactly VALUE
            %   VALUE is a logical, a text, a number or a numeric array (a
            %   vector is written element by element: "[2, 3]").
            if isnumeric(value) && ~isscalar(value)
                if isempty(value) || ~isvector(value)
                    text = string(mat2str(value, 17));
                    return
                end
                parts = strings(1, numel(value));
                for k = 1:numel(value)
                    parts(k) = patworks.app.internal.EstimatorCatalogue.literal(value(k));
                end
                separator = ", ";
                if iscolumn(value)
                    separator = "; ";
                end
                text = "[" + strjoin(parts, separator) + "]";
            elseif islogical(value)
                text = string(value);
            elseif isstring(value) || ischar(value)
                text = """" + string(value) + """";
            else
                text = string(sprintf('%.15g', value));
                if str2double(text) ~= value
                    text = string(sprintf('%.17g', value));
                end
            end
        end
    end

    methods (Static, Access = private)
        function list = regressors()
            C = patworks.app.internal.EstimatorCatalogue;
            components = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([10, c.NumTrain - 1, modelWidth(c)])), 'Count', 0);
            scale = C.option("Scale", "flag", false);
            latent = ["residuals", "leverage", "qresiduals", "cooks"];
            explain = ["importance", "shapley"];   % model-agnostic: every regressor
            list = [ ...
                C.regressor("PLS", "patworks.regression.PLS", "Partial least squares", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    scale, "vanDerVoet", [latent, "contributions", "lvPath", "innerRelations", ...
                    "scores", "loadings", "coefficients", explain]), ...
                C.regressor("PCR", "patworks.regression.PCR", "Principal component regression", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    scale, "vanDerVoet", [latent, "scores", "loadings", "coefficients", explain]), ...
                C.regressor("LSSVM", "patworks.regression.LSSVM", "Least-squares SVM (kernel ridge)", ...
                    C.tuning("Gamma", "Gamma (regularisation)", "log", 10, [-6 8], ...
                        @(~) struct('Scale', "log", 'From', -2, 'To', 4, 'Count', 13)), ...
                    [C.option("Kernel", "choice", "rbf", Choices=["rbf", "linear"]), ...
                    C.option("Scale", "flag", true)], strings(1, 0), ["residuals", "alphas", explain], ...
                    C.kernelScale()), ...
                C.regressor("KNN", "patworks.regression.KNN", "k nearest neighbours", ...
                    C.tuning("NumNeighbors", "Number of neighbours", "integer", 5, [1 200], ...
                        @(c) struct('Scale', "integer", 'From', 1, ...
                        'To', max(1, min(15, c.NumTrain)), 'Count', 0)), ...
                    [C.option("Distance", "choice", "euclidean", Choices=["euclidean", "cosine"]), ...
                    C.option("DistanceWeight", "choice", "equal", ...
                        Choices=["equal", "inverse", "squaredinverse"]), ...
                    C.option("Scale", "flag", false)], strings(1, 0), ["residuals", "neighbors", explain])];
        end

        function list = classifiers()
            C = patworks.app.internal.EstimatorCatalogue;
            components = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([10, c.NumTrain - 1, modelWidth(c)])), 'Count', 0);
            classComponents = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([6, c.MinClassTrain - 2, modelWidth(c) - 1])), 'Count', 0);
            serial = struct('NJobs', 1);
            list = [ ...
                C.classifier("PLSDA", "patworks.classification.PLSDA", "PLS discriminant analysis", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    C.option("Scale", "flag", false), struct(), "labels", ...
                    C.view("latent", "transform", "LV"), ...
                    ["misclassified", "leverage", "qresiduals"]), ...
                C.classifier("SIMCA", "patworks.classification.SIMCA", "SIMCA (one PCA per class)", ...
                    C.tuning("NumComponents", "Components per class", "integer", 2, [1 50], classComponents), ...
                    [C.option("Rule", "choice", "both", Choices=["both", "q", "t2", "combined"]), ...
                    C.option("Confidence", "number", 0.95, Limits=[0.5 0.999], Step=0.01), ...
                    C.option("Scale", "flag", false)], serial, "membership", ...
                    C.view("coomans", "", "Reduced distance"), "misclassified"), ...
                C.classifier("SVMDA", "patworks.classification.SVMDA", "Support vector machine (C-SVM)", ...
                    C.tuning("BoxConstraint", "Box constraint C", "log", 1, [-6 6], ...
                        @(~) struct('Scale', "log", 'From', -2, 'To', 3, 'Count', 11)), ...
                    [C.option("Kernel", "choice", "rbf", Choices=["rbf", "linear"]), ...
                    C.option("Scale", "flag", true)], serial, "labels", ...
                    C.view("classScores", "decisionFunction", "Votes"), "misclassified", ...
                    C.kernelScale()), ...
                C.classifier("KNN", "patworks.classification.KNN", "k nearest neighbours", ...
                    C.tuning("NumNeighbors", "Number of neighbours", "integer", 5, [1 200], ...
                        @(c) struct('Scale', "integer", 'From', 1, ...
                        'To', max(1, min(15, c.NumTrain)), 'Count', 0)), ...
                    [C.option("Distance", "choice", "euclidean", Choices=["euclidean", "cosine"]), ...
                    C.option("DistanceWeight", "choice", "equal", ...
                        Choices=["equal", "inverse", "squaredinverse"]), ...
                    C.option("Scale", "flag", false)], struct(), "labels", ...
                    C.view("classScores", "predictProba", "Vote share"), "misclassified")];
        end

        function value = regressor(name, class, description, tuning, settings, suggest, diagnostics, tuning2)
            if nargin < 8
                tuning2 = [];
            end
            C = patworks.app.internal.EstimatorCatalogue;
            value = C.descriptor(name, "regression", class, description, tuning, settings, ...
                struct(), suggest, "values", C.view("", "", ""), diagnostics, tuning2);
        end

        function value = classifier(name, class, description, tuning, settings, fixed, kind, view, ...
                diagnostics, tuning2)
            if nargin < 10
                tuning2 = [];
            end
            value = patworks.app.internal.EstimatorCatalogue.descriptor(name, "classification", ...
                class, description, tuning, settings, fixed, strings(1, 0), kind, view, diagnostics, tuning2);
        end

        function value = descriptor(name, task, class, description, tuning, settings, fixed, ...
                suggest, kind, view, diagnostics, tuning2)
            value = struct('Name', string(name), 'Task', string(task), 'Class', string(class), ...
                'Description', string(description), 'Tuning', tuning, 'Tuning2', [], ...
                'Settings', settings, 'Fixed', fixed, 'Suggest', string(suggest), ...
                'Kind', string(kind), 'View', view, 'Diagnostics', string(diagnostics));
            value.Tuning2 = tuning2;
        end

        function value = kernelScale()
            % KernelScale s of an rbf kernel, beside the regularisation:
            % nine values in quarter-decade steps, one decade either side of
            % sqrt(p) (to the nearest half decade), p the variables the
            % model gets. For autoscaled data the median heuristic ("auto")
            % gives s close to sqrt(p); the grid uses only the data's
            % width, never its values.
            value = patworks.app.internal.EstimatorCatalogue.tuning("KernelScale", ...
                "Kernel scale s", "log", NaN, [-4 6], ...
                @(c) struct('Scale', "log", 'From', round(log10(max(1, modelWidth(c)))) / 2 - 1, ...
                'To', round(log10(max(1, modelWidth(c)))) / 2 + 1, 'Count', 9));
            value.Requires = struct('Setting', "Kernel", 'Value', "rbf");
        end

        function value = tuning(name, label, scale, start, limits, grid)
            value = struct('Name', string(name), 'Label', string(label), 'Scale', string(scale), ...
                'Start', start, 'Limits', limits, 'Grid', grid);
        end

        function value = view(kind, method, label)
            value = struct('Kind', string(kind), 'Method', string(method), 'Label', string(label));
        end

        function value = option(name, kind, default, shape)
            arguments
                name (1,1) string
                kind (1,1) string
                default
                shape.Limits (1,2) double = [-Inf Inf]
                shape.Step (1,1) double = 1
                shape.Choices (1,:) string = strings(1, 0)
            end
            if kind == "choice"
                default = string(default);
            end
            value = struct('Name', name, 'Kind', kind, 'Default', {default}, ...
                'Limits', shape.Limits, 'Step', shape.Step, 'Choices', {shape.Choices});
        end
    end
end

function width = modelWidth(context)
    % Variables the model gets: after the recipe (ModelVariables) when the
    % window knows it, else the data's NumVariables.
    width = context.NumVariables;
    if isfield(context, 'ModelVariables') && context.ModelVariables > 0
        width = context.ModelVariables;
    end
end

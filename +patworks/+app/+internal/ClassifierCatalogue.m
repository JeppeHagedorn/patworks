classdef ClassifierCatalogue
    %ClassifierCatalogue - The classifiers patworks.app.Classification offers, one descriptor each
    %   ENTRIES = patworks.app.internal.ClassifierCatalogue.entries() returns
    %   a struct array with one descriptor per classifier. The window has no
    %   code specific to any classifier: it builds, tunes, cross-validates,
    %   draws and writes code for a classifier only from its descriptor, so
    %   adding one (DiscriminantAnalysis, RandomForest, ...) is adding one
    %   entry(...) line to entries() below.
    %
    %   The descriptor format is that of the Model window's regressors
    %   (patworks.app.internal.ModelCatalogue): Name, Class, Description,
    %   Tuning (Name, Label, Scale, Start, Limits, Grid), Settings
    %   (SettingsForm specs) and Suggest, plus three fields for classifiers:
    %       Fixed  - struct of options always passed with their value and
    %                not shown (NJobs=1: serial and reproducible)
    %       Kind   - "labels": one class per sample (PLSDA, SVMDA, KNN);
    %                "membership": a model per class that accepts or
    %                rejects every sample (SIMCA), read from
    %                diagnostics(MODEL, X).Membership
    %       View   - the model-specific plot (struct):
    %                  Kind   - "coomans" (patworks.plot.classScores of two
    %                           classes), "latent" (scores of transform,
    %                           first two components) or "classScores" (two
    %                           columns of Method, one per class)
    %                  Method - "transform", "decisionFunction" or
    %                           "predictProba" (public methods of the
    %                           fitted Pipeline); "" for "coomans"
    %                  Label  - axis text of a class score ("Votes",
    %                           "Vote share", "LV")
    %   Grid(C) receives the data context C with fields NumTrain (rows of
    %   the smallest training fold), NumVariables, NumClasses and
    %   MinClassTrain (members of the smallest class in the smallest
    %   training fold).
    %
    %   Methods (static):
    %       entries(), lookup(NAME), defaults(ENTRY), build(ENTRY, VALUE,
    %       SETTINGS), constructorText(ENTRY, VALUETEXT, SETTINGS),
    %       gridValues(GRID), gridText(GRID), literal(VALUE) - as in
    %       ModelCatalogue; build and constructorText add the Fixed options
    %
    %   Example:
    %       C = patworks.app.internal.ClassifierCatalogue;
    %       simca = C.lookup("SIMCA");
    %       model = C.build(simca, 2, C.defaults(simca));   % SIMCA(NumComponents=2, ...)
    %
    %   See also patworks.app.Classification, patworks.app.internal.SettingsForm

    methods (Static)
        function list = entries()
            %entries - Every classifier the window offers, in the order of its list
            C = patworks.app.internal.ClassifierCatalogue;
            components = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([10, c.NumTrain - 1, c.NumVariables])), 'Count', 0);
            classComponents = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([6, c.MinClassTrain - 2, c.NumVariables - 1])), 'Count', 0);
            serial = struct('NJobs', 1);
            list = [ ...
                C.entry("PLSDA", "patworks.classification.PLSDA", "PLS discriminant analysis", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    C.option("Scale", "flag", false), struct(), "labels", ...
                    C.view("latent", "transform", "LV")), ...
                C.entry("SIMCA", "patworks.classification.SIMCA", "SIMCA (one PCA per class)", ...
                    C.tuning("NumComponents", "Components per class", "integer", 2, [1 50], classComponents), ...
                    [C.option("Rule", "choice", "both", Choices=["both", "q", "t2", "combined"]), ...
                    C.option("Confidence", "number", 0.95, Limits=[0.5 0.999], Step=0.01), ...
                    C.option("Scale", "flag", false)], serial, "membership", ...
                    C.view("coomans", "", "Reduced distance")), ...
                C.entry("SVMDA", "patworks.classification.SVMDA", "Support vector machine (C-SVM)", ...
                    C.tuning("BoxConstraint", "Box constraint C", "log", 1, [-6 6], ...
                        @(~) struct('Scale', "log", 'From', -2, 'To', 3, 'Count', 11)), ...
                    [C.option("Kernel", "choice", "rbf", Choices=["rbf", "linear"]), ...
                    C.option("Scale", "flag", true)], serial, "labels", ...
                    C.view("classScores", "decisionFunction", "Votes")), ...
                C.entry("KNN", "patworks.classification.KNN", "k nearest neighbours", ...
                    C.tuning("NumNeighbors", "Number of neighbours", "integer", 5, [1 200], ...
                        @(c) struct('Scale', "integer", 'From', 1, ...
                        'To', max(1, min(15, c.NumTrain)), 'Count', 0)), ...
                    [C.option("Distance", "choice", "euclidean", Choices=["euclidean", "cosine"]), ...
                    C.option("DistanceWeight", "choice", "equal", ...
                        Choices=["equal", "inverse", "squaredinverse"]), ...
                    C.option("Scale", "flag", false)], struct(), "labels", ...
                    C.view("classScores", "predictProba", "Vote share"))];
        end

        function found = lookup(name)
            %lookup - The descriptor of classifier NAME (patworks:app:UnknownModel)
            list = patworks.app.internal.ClassifierCatalogue.entries();
            match = [list.Name] == string(name);
            if ~any(match)
                error('patworks:app:UnknownModel', 'Unknown classifier "%s". Choose one of: %s.', ...
                    string(name), strjoin([list.Name], ", "));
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

        function model = build(entry, value, settings)
            %build - The unfitted classifier ENTRY with its tuning parameter at VALUE
            %   The arguments are those constructorText writes: the tuning
            %   option, every setting in the descriptor's order, then the
            %   Fixed options.
            pairs = {char(entry.Tuning.Name), value};
            for spec = reshape(entry.Settings, 1, [])
                pairs(end+1:end+2) = {char(spec.Name), settings.(spec.Name)};
            end
            for name = reshape(string(fieldnames(entry.Fixed)), 1, [])
                pairs(end+1:end+2) = {char(name), entry.Fixed.(name)};
            end
            model = feval(char(entry.Class), pairs{:});
        end

        function text = constructorText(entry, valueText, settings)
            %constructorText - "patworks.classification.SIMCA(NumComponents=value, Rule=""both"", ...)"
            L = @patworks.app.internal.ClassifierCatalogue.literal;
            parts = entry.Tuning.Name + "=" + valueText;
            for spec = reshape(entry.Settings, 1, [])
                parts(end+1) = spec.Name + "=" + L(settings.(spec.Name)); %#ok<AGROW>
            end
            for name = reshape(string(fieldnames(entry.Fixed)), 1, [])
                parts(end+1) = name + "=" + L(entry.Fixed.(name)); %#ok<AGROW>
            end
            text = entry.Class + "(" + strjoin(parts, ", ") + ")";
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
            %gridText - The grid as MATLAB code: "1:10" or "logspace(-2, 3, 11)"
            L = @patworks.app.internal.ClassifierCatalogue.literal;
            if grid.Scale == "log"
                text = "logspace(" + L(grid.From) + ", " + L(grid.To) + ", " + L(grid.Count) + ")";
            else
                text = L(grid.From) + ":" + L(grid.To);
            end
        end

        function text = literal(value)
            %literal - MATLAB source text that reads back as exactly VALUE
            if islogical(value)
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
        function value = entry(name, class, description, tuning, settings, fixed, kind, view)
            value = struct('Name', string(name), 'Class', string(class), ...
                'Description', string(description), 'Tuning', tuning, ...
                'Settings', settings, 'Suggest', strings(1, 0), 'Fixed', fixed, ...
                'Kind', string(kind), 'View', view);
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

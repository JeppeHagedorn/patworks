classdef ModelCatalogue
    %ModelCatalogue - The regressors patworks.app.Model offers, one descriptor each
    %   ENTRIES = patworks.app.internal.ModelCatalogue.entries() returns a
    %   struct array with one descriptor per model. The Model window has no
    %   code specific to any model: it builds, tunes, cross-validates and
    %   writes code for a model only from its descriptor, so adding a
    %   regressor is adding one entry(...) line to entries() below.
    %
    %   Descriptor fields:
    %       Name        - short name shown in the window ("PLS")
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
    %                                 To, Count) for the data C (fields
    %                                 NumTrain: rows of the smallest
    %                                 training fold, NumVariables)
    %       Settings    - the other options the window shows, in the
    %                     SettingsForm format (Name, Kind, Default, Limits,
    %                     Step, Choices); every option the window does not
    %                     list keeps the class default
    %       Suggest     - aids beyond "lowest" (the grid value with the
    %                     lowest RMSECV, every model): "vanDerVoet" (the
    %                     simplest value whose cross-validated errors are
    %                     not significantly larger than at the lowest
    %                     RMSECV, patworks.metrics.randomizationTest);
    %                     only for models whose smaller tuning values are
    %                     simpler models (component counts)
    %
    %   Methods (static):
    %       entries()                    - every descriptor
    %       lookup(NAME)                 - the descriptor of model NAME
    %       defaults(ENTRY)              - struct of the Settings defaults
    %       build(ENTRY, VALUE, SETTINGS) - the unfitted estimator, built as
    %                                      the generated code builds it
    %       constructorText(ENTRY, VALUETEXT, SETTINGS) - its MATLAB call
    %       gridValues(GRID)             - the tuning values of a grid
    %       gridText(GRID)               - the MATLAB expression of a grid
    %       literal(VALUE)               - MATLAB text that reads back as VALUE
    %
    %   Example:
    %       C = patworks.app.internal.ModelCatalogue;
    %       pls = C.lookup("PLS");
    %       model = C.build(pls, 4, C.defaults(pls));   % PLS(NumComponents=4, Scale=false)
    %
    %   See also patworks.app.Model, patworks.app.internal.SettingsForm

    methods (Static)
        function list = entries()
            %entries - Every model the window offers, in the order of its list
            C = patworks.app.internal.ModelCatalogue;
            components = @(c) struct('Scale', "integer", 'From', 1, ...
                'To', max(1, min([10, c.NumTrain - 1, c.NumVariables])), 'Count', NaN);
            scale = C.option("Scale", "flag", false);
            list = [ ...
                C.entry("PLS", "patworks.regression.PLS", "Partial least squares", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    scale, "vanDerVoet"), ...
                C.entry("PCR", "patworks.regression.PCR", "Principal component regression", ...
                    C.tuning("NumComponents", "Number of components", "integer", 2, [1 100], components), ...
                    scale, "vanDerVoet"), ...
                C.entry("LSSVM", "patworks.regression.LSSVM", "Least-squares SVM (kernel ridge)", ...
                    C.tuning("Gamma", "Gamma (regularisation)", "log", 10, [-6 8], ...
                        @(~) struct('Scale', "log", 'From', -2, 'To', 4, 'Count', 13)), ...
                    [C.option("Kernel", "choice", "rbf", Choices=["rbf", "linear"]), ...
                    C.option("Scale", "flag", true)], strings(1, 0)), ...
                C.entry("KNN", "patworks.regression.KNN", "k nearest neighbours", ...
                    C.tuning("NumNeighbors", "Number of neighbours", "integer", 5, [1 200], ...
                        @(c) struct('Scale', "integer", 'From', 1, ...
                        'To', max(1, min(15, c.NumTrain)), 'Count', NaN)), ...
                    [C.option("Distance", "choice", "euclidean", Choices=["euclidean", "cosine"]), ...
                    C.option("DistanceWeight", "choice", "equal", ...
                        Choices=["equal", "inverse", "squaredinverse"]), ...
                    C.option("Scale", "flag", false)], strings(1, 0))];
        end

        function found = lookup(name)
            %lookup - The descriptor of the model NAME (patworks:app:UnknownModel)
            list = patworks.app.internal.ModelCatalogue.entries();
            match = [list.Name] == string(name);
            if ~any(match)
                error('patworks:app:UnknownModel', 'Unknown model "%s". Choose one of: %s.', ...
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
            %build - The unfitted estimator ENTRY with its tuning parameter at VALUE
            %   The arguments are those constructorText writes: the tuning
            %   option first, then every setting in the descriptor's order.
            pairs = {char(entry.Tuning.Name), value};
            for spec = reshape(entry.Settings, 1, [])
                pairs(end+1:end+2) = {char(spec.Name), settings.(spec.Name)};
            end
            model = feval(char(entry.Class), pairs{:});
        end

        function text = constructorText(entry, valueText, settings)
            %constructorText - "patworks.regression.PLS(NumComponents=value, Scale=false)"
            parts = entry.Tuning.Name + "=" + valueText;
            for spec = reshape(entry.Settings, 1, [])
                parts(end+1) = spec.Name + "=" + ...
                    patworks.app.internal.ModelCatalogue.literal(settings.(spec.Name)); %#ok<AGROW>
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
            %gridText - The grid as MATLAB code: "1:10" or "logspace(-2, 4, 13)"
            L = @patworks.app.internal.ModelCatalogue.literal;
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
        function value = entry(name, class, description, tuning, settings, suggest)
            value = struct('Name', string(name), 'Class', string(class), ...
                'Description', string(description), 'Tuning', tuning, ...
                'Settings', settings, 'Suggest', string(suggest));
        end

        function value = tuning(name, label, scale, start, limits, grid)
            value = struct('Name', string(name), 'Label', string(label), 'Scale', string(scale), ...
                'Start', start, 'Limits', limits, 'Grid', grid);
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

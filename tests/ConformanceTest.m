classdef ConformanceTest < matlab.unittest.TestCase
    %ConformanceTest - One contract checked on every estimator, transformer and selector
    %   Like scikit-learn's check_estimator: the class list is built by
    %   scanning +patworks for concrete value classes with a public fit
    %   method (testSupport.conformanceRecipes), so a new class is picked up
    %   without editing this file. tests/fixtures/conformance_recipes.json
    %   says how to construct and fit the classes that need more than
    %   Class() and the default data of their namespace, which checks a slow
    %   class runs, and which classes are skipped (with a reason).
    %
    %   Checks, one Test method each:
    %       a  templateIsNotChangedByFit (check "valueSemantics"),
    %          fittedObjectIsIndependent ("independence")
    %       b  spectralDataMatchesMatrix
    %       c  wrongWidthIsRejected (patworks:estimator:FeatureMismatch)
    %       d  nonFiniteXIsRejected, missingResponseIsRejected
    %       e  edgeShapesWorkOrFailCleanly (one and two samples, one
    %          variable, n < p, too many components, constant column and
    %          response, row-vector y, unused category, one-member class)
    %       f  saveLoadRoundTrip
    %       g  fitIsDeterministicAndKeepsGlobalStream
    %       h  noFiguresOrAnonymousWarnings
    %       i  outputSizesMatch
    %   Slow classes ("slow": true) run a, b, c and f only; a recipe can
    %   also exclude single checks, with a reason ("exclude").
    %
    %   An error is acceptable only when it is clean
    %   (testSupport.isCleanError): a patworks:* or argument-validation
    %   identifier. MATLAB's internal errors (index out of range, missing
    %   field, dimension mismatch, ...) must never reach the user. Known
    %   bugs listed in a recipe are recorded with assumeFail("Known bug: ...").
    %   Figures, the global random stream, warnings and temporary files are
    %   restored or removed after every case.
    %
    %   See also testSupport.conformanceRecipes, testSupport.conformanceData,
    %   testSupport.isCleanError, OptionContractTest

    properties (TestParameter)
        ClassName = ConformanceTest.runnableClasses()
    end

    properties (SetAccess = private)
        Recipes
        Data
        Wide
    end

    methods (TestClassSetup)
        function prepare(testCase)
            visibility = get(groot, 'DefaultFigureVisible');
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
            state = rng;
            testCase.addTeardown(@() rng(state));
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() ConformanceTest.closeNewFigures(before));
            testCase.Recipes = testSupport.conformanceRecipes();
            testCase.Data = testSupport.conformanceData();
            testCase.Wide = testSupport.conformanceData(10, 200, Seed=4022);
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() ConformanceTest.closeNewFigures(before));
            state = rng;
            testCase.addTeardown(@() rng(state));
            [message, identifier] = lastwarn;
            testCase.addTeardown(@() lastwarn(message, identifier));
        end
    end

    methods (Test)
        function everyDiscoveredClassIsRunnableOrSkipped(testCase)
            [recipes, discovered, skipped, problems] = testSupport.conformanceRecipes();
            testCase.verifyEmpty(problems, "Fix tests/fixtures/conformance_recipes.json:" + newline + ...
                strjoin(problems, newline));
            covered = [string(keys(recipes)), string(keys(skipped))];
            testCase.verifyEmpty(setdiff(discovered, covered), ...
                "Discovered classes without a runnable recipe or a skip reason.");
            testCase.verifyGreaterThan(numel(discovered), 50, ...
                "Class discovery found suspiciously few estimators.");
        end

        function templateIsNotChangedByFit(testCase, ClassName)
            % (a) fit returns a new object; the template stays unfitted.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "valueSemantics");
            if isempty(recipe)
                return
            end
            before = template;
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            testCase.verifyTrue(isequaln(template, before), ...
                "fit changed the template object.");
            if isprop(template, 'IsFitted')
                testCase.verifyFalse(logical(template.IsFitted), "The template reports IsFitted.");
                testCase.verifyTrue(logical(fitted.IsFitted), "The fitted object does not report IsFitted.");
            end
        end

        function fittedObjectIsIndependent(testCase, ClassName)
            % (a) Fitting the template again does not change an earlier fit.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "independence");
            if isempty(recipe)
                return
            end
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            first = ConformanceTest.applyWith(recipe, fitted, X, y);
            snapshot = fitted;
            reversed = size(X, 1):-1:1;
            [~] = ConformanceTest.fitWith(recipe, template, ConformanceTest.takeRows(X, reversed) * 1.1, ...
                ConformanceTest.takeRows(y, reversed));
            again = ConformanceTest.applyWith(recipe, fitted, X, y);
            testCase.verifyTrue(isequaln(fitted, snapshot), "A second fit changed the first fitted object.");
            testCase.verifyTrue(isequaln(again, first), ...
                "Predictions of the first fitted object changed after a second fit.");
        end

        function spectralDataMatchesMatrix(testCase, ClassName)
            % (b) Fitting and applying on SpectralData (default axis) gives
            % the numbers of the matrix call.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "spectralData");
            if isempty(recipe)
                return
            end
            if startsWith(recipe.Kind, "tensor")
                return
            end
            data = patworks.SpectralData(X);
            fromMatrix = ConformanceTest.applyWith(recipe, ...
                ConformanceTest.fitWith(recipe, template, X, y), X, y);
            fromData = ConformanceTest.applyWith(recipe, ...
                ConformanceTest.fitWith(recipe, template, data, y), data, y);
            fromMatrix = ConformanceTest.asArray(fromMatrix);
            fromData = ConformanceTest.asArray(fromData);
            testCase.verifyEqual(class(fromData), class(fromMatrix), ...
                "SpectralData input changed the output class.");
            if isnumeric(fromMatrix) && isnumeric(fromData)
                testCase.verifyEqual(fromData, fromMatrix, 'AbsTol', 1e-10, 'RelTol', 1e-10, ...
                    "SpectralData and matrix inputs give different outputs.");
            else
                testCase.verifyTrue(isequaln(fromData, fromMatrix), ...
                    "SpectralData and matrix inputs give different outputs.");
            end
        end

        function wrongWidthIsRejected(testCase, ClassName)
            % (c) predict/transform on data with one variable fewer.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "wrongWidth");
            if isempty(recipe)
                return
            end
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            narrow = ConformanceTest.dropLastVariable(X);
            [identifier, detail] = ConformanceTest.attempt(@() ConformanceTest.applyWith(recipe, fitted, narrow, y));
            if testCase.isKnownBug(recipe, "wrongWidth", ~ismember(identifier, recipe.FeatureMismatchId))
                return
            end
            testCase.verifyTrue(~ismissing(identifier) && ismember(identifier, recipe.FeatureMismatchId), ...
                "Expected " + strjoin(recipe.FeatureMismatchId, " or ") + " for a narrower input, got " + ...
                ConformanceTest.label(identifier) + newline + detail);
        end

        function nonFiniteXIsRejected(testCase, ClassName)
            % (d) NaN and Inf in X at fit raise a clean error unless the
            % class accepts missing X (then it works or fails cleanly).
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "nonFiniteX");
            if isempty(recipe)
                return
            end
            missingAllowed = recipe.MissingX || ConformanceTest.acceptsMissing(template);
            problems = strings(0, 1);
            badValues = [NaN, Inf];
            for k = 1:numel(badValues)
                bad = X;
                bad(3, 5) = badValues(k);
                [identifier, detail] = ConformanceTest.attempt(@() ConformanceTest.fitWith(recipe, template, bad, y));
                inputLabel = string(num2str(badValues(k))) + " in X";
                if ismissing(identifier)
                    if ~(missingAllowed && isnan(badValues(k)))
                        problems(end + 1, 1) = inputLabel + " was accepted at fit."; %#ok<AGROW>
                    end
                elseif ~testSupport.isCleanError(identifier)
                    problems(end + 1, 1) = inputLabel + " raised " + ConformanceTest.label(identifier) + ...
                        ": " + detail; %#ok<AGROW>
                end
            end
            testCase.reportProblems(recipe, "nonFiniteX", problems);
        end

        function missingResponseIsRejected(testCase, ClassName)
            % (d) NaN in y (an undefined label for classifiers) at fit.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "missingY");
            if isempty(recipe) || ~ConformanceTest.isSupervised(recipe)
                return
            end
            bad = y;
            bad(3) = missing;
            [identifier, detail] = ConformanceTest.attempt(@() ConformanceTest.fitWith(recipe, template, X, bad));
            allowed = recipe.MissingY || iscategorical(y) || ...
                (isprop(template, 'MissingY') && string(template.MissingY) == "omit");
            problems = strings(0, 1);
            if ismissing(identifier)
                if ~allowed
                    problems = "A missing response was accepted at fit.";
                end
            elseif ~testSupport.isCleanError(identifier)
                problems = "A missing response raised " + ConformanceTest.label(identifier) + ": " + detail;
            end
            testCase.reportProblems(recipe, "missingY", problems);
        end

        function edgeShapesWorkOrFailCleanly(testCase, ClassName)
            % (e) Each degenerate input either works (finite output of the
            % right size) or raises a clean error; never an internal crash.
            [recipe, ~, X, y] = testCase.prepareCase(ClassName, "edgeShapes");
            if isempty(recipe)
                return
            end
            cases = ConformanceTest.edgeCases(recipe, X, y, testCase.Wide);
            problems = strings(0, 1);
            known = strings(0, 1);
            for k = 1:numel(cases)
                problem = ConformanceTest.runEdgeCase(recipe, cases(k));
                if strlength(problem) == 0
                    continue
                end
                key = "edgeShapes:" + cases(k).Name;
                if isKey(recipe.KnownBugs, char(key))
                    known(end + 1, 1) = cases(k).Name + " (" + recipe.KnownBugs(char(key)) + ")"; %#ok<AGROW>
                else
                    problems(end + 1, 1) = cases(k).Name + ": " + problem; %#ok<AGROW>
                end
            end
            testCase.verifyEmpty(problems, recipe.Class + " failed edge cases:" + newline + ...
                strjoin(problems, newline));
            if isempty(problems) && ~isempty(known)
                testCase.assumeFail("Known bug: " + recipe.Class + " " + strjoin(known, "; "));
            end
        end

        function saveLoadRoundTrip(testCase, ClassName)
            % (f) A fitted object saved to a MAT-file predicts identically.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "saveLoad");
            if isempty(recipe)
                return
            end
            % Saved before the first call, so a fitted random stream
            % (augmenters) starts from the same state in both copies.
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            file = [tempname, '.mat'];
            testCase.addTeardown(@() ConformanceTest.deleteFile(file));
            save(file, 'fitted');
            expected = ConformanceTest.applyWith(recipe, fitted, X, y);
            loaded = load(file);
            testCase.assertTrue(isfield(loaded, 'fitted'), "The fitted object did not load.");
            actual = ConformanceTest.applyWith(recipe, loaded.fitted, X, y);
            testCase.verifyTrue(isequaln(ConformanceTest.asArray(actual), ConformanceTest.asArray(expected)), ...
                "Predictions of the reloaded object differ.");
        end

        function fitIsDeterministicAndKeepsGlobalStream(testCase, ClassName)
            % (g) Two fits give identical results; fit and predict leave the
            % global random stream untouched.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "determinism");
            if isempty(recipe)
                return
            end
            rng(20261206, 'twister');
            state = rng;
            firstRun = ConformanceTest.applyWith(recipe, ConformanceTest.fitWith(recipe, template, X, y), X, y);
            secondRun = ConformanceTest.applyWith(recipe, ConformanceTest.fitWith(recipe, template, X, y), X, y);
            problems = strings(0, 1);
            if ~isequal(rng, state)
                problems(end + 1, 1) = "fit or " + recipe.Method + " changed the global random stream.";
            end
            if ~isequaln(ConformanceTest.asArray(firstRun), ConformanceTest.asArray(secondRun))
                problems(end + 1, 1) = "Two fits on the same data gave different outputs.";
            end
            testCase.reportProblems(recipe, "determinism", problems);
        end

        function noFiguresOrAnonymousWarnings(testCase, ClassName)
            % (h) fit and predict open no figures and every warning has an
            % identifier (so users can turn it off).
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "sideEffects");
            if isempty(recipe)
                return
            end
            before = findall(groot, 'Type', 'figure');
            problems = strings(0, 1);
            lastwarn('', '');
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            problems = [problems; ConformanceTest.anonymousWarning("fit")];
            lastwarn('', '');
            [~] = ConformanceTest.applyWith(recipe, fitted, X, y);
            problems = [problems; ConformanceTest.anonymousWarning(recipe.Method)];
            after = findall(groot, 'Type', 'figure');
            if any(~ismember(after, before))
                problems(end + 1, 1) = "fit or " + recipe.Method + " left a figure open.";
            end
            testCase.reportProblems(recipe, "sideEffects", problems);
        end

        function outputSizesMatch(testCase, ClassName)
            % (i) predict gives n-by-q, transform n-by-k with k matching
            % NumFeaturesOut, the output feature names and the metadata axis.
            [recipe, template, X, y] = testCase.prepareCase(ClassName, "outputSizes");
            if isempty(recipe)
                return
            end
            fitted = ConformanceTest.fitWith(recipe, template, X, y);
            out = ConformanceTest.asArray(ConformanceTest.applyWith(recipe, fitted, X, y));
            problems = strings(0, 1);
            n = size(X, 1);
            if ~(isnumeric(out) || islogical(out) || iscategorical(out) || isstring(out) || iscellstr(out))
                problems(end + 1, 1) = recipe.Method + " returned a " + class(out) + ".";
            elseif size(out, 1) ~= n
                problems(end + 1, 1) = recipe.Method + " returned " + size(out, 1) + " rows for " + n + " samples.";
            elseif recipe.Method == "predict"
                q = 1;
                if ~isempty(recipe.OutputColumns)
                    q = recipe.OutputColumns;
                end
                if size(out, 2) ~= q
                    problems(end + 1, 1) = "predict returned " + size(out, 2) + " columns, expected " + q + ".";
                end
            elseif recipe.Method == "transform" && ~startsWith(recipe.Kind, "tensor")
                problems = [problems; ConformanceTest.transformWidthProblems(fitted, size(out, 2), size(X, 2))];
            end
            if recipe.Method ~= "transform" && isa(fitted, 'patworks.Transformer') && ...
                    ~startsWith(recipe.Kind, "tensor")
                % A Transformer that predicts (PLS, envelopes, paired
                % regressors) must also describe its transform output.
                [identifier, ~, scores] = ConformanceTest.attempt(@() transform(fitted, X));
                if ismissing(identifier) && isnumeric(scores)
                    problems = [problems; ConformanceTest.transformWidthProblems(fitted, size(scores, 2), size(X, 2))];
                end
            end
            testCase.reportProblems(recipe, "outputSizes", problems);
        end
    end

    methods (Access = private)
        function [recipe, template, X, y] = prepareCase(testCase, name, check)
            % Recipe, template and default data of one class. The recipe is
            % empty when the check does not run for this class: excluded
            % in its recipe, or one of the full checks of a slow class. The
            % test then passes without running.
            arguments
                testCase
                name (1,1) string
                check (1,1) string
            end
            recipe = testCase.Recipes(char(name));
            if recipe.Requires == "statistics"
                testCase.assumeTrue(ConformanceTest.hasStatistics(), ...
                    "Statistics and Machine Learning Toolbox is not callable/licensed.");
            end
            [X, y] = ConformanceTest.inputs(recipe, testCase.Data);
            template = [];
            if isKey(recipe.Exclude, char(check)) || ...
                    (recipe.Slow && ~any(check == ["valueSemantics", "independence", "spectralData", "wrongWidth", "saveLoad"]))
                recipe = [];
                return
            end
            template = ConformanceTest.construct(recipe, X, y);
        end

        function known = isKnownBug(testCase, recipe, check, failing)
            known = false;
            if failing && isKey(recipe.KnownBugs, char(check))
                known = true;
                testCase.assumeFail("Known bug: " + recipe.Class + " " + check + ": " + ...
                    recipe.KnownBugs(char(check)));
            end
        end

        function reportProblems(testCase, recipe, check, problems)
            if isempty(problems)
                return
            end
            if testCase.isKnownBug(recipe, check, true)
                return
            end
            testCase.verifyFail(recipe.Class + " (" + check + "):" + newline + strjoin(problems, newline));
        end
    end

    methods (Static)
        function classes = runnableClasses()
            % TestParameter: one field per runnable class.
            recipes = testSupport.conformanceRecipes();
            names = sort(string(keys(recipes)));
            classes = struct();
            for k = 1:numel(names)
                key = matlab.lang.makeValidName(char(replace(extractAfter(names(k), "patworks."), ".", "_")));
                classes.(key) = names(k);
            end
        end
    end

    methods (Static, Access = private)
        function [X, y] = inputs(recipe, data)
            X = data.X;
            if startsWith(recipe.Kind, "tensor")
                X = data.Tensor;
            end
            y = data.y;
            if recipe.Kind == "X,labels"
                y = data.labels;
            end
        end

        function template = construct(recipe, X, y)
            makeTemplate = str2func("@(X, y) " + recipe.Construct);
            template = makeTemplate(X, y);
        end

        function fitted = fitWith(recipe, template, X, y)
            M = X;
            if isa(X, 'patworks.SpectralData')
                M = X.X;
            end
            fitCall = str2func("@(obj, X, y, M) " + recipe.Fit);
            fitted = fitCall(template, X, y, M);
        end

        function out = applyWith(recipe, fitted, X, y)
            M = X;
            if isa(X, 'patworks.SpectralData')
                M = X.X;
            end
            applyCall = str2func("@(fitted, X, y, M) " + recipe.Apply);
            out = applyCall(fitted, X, y, M);
        end

        function supervised = isSupervised(recipe)
            supervised = any(recipe.Kind == ["X,y", "X,labels", "tensor,y"]) || ...
                contains(recipe.Fit, ", y");
        end

        function tf = acceptsMissing(template)
            tf = false;
            if ismethod(template, 'acceptsMissingX')
                tf = logical(acceptsMissingX(template));
            end
        end

        function cases = edgeCases(recipe, X, y, wide)
            % Degenerate inputs for check (e): the data to fit and the
            % template expression of each case.
            supervised = ConformanceTest.isSupervised(recipe);
            isLabels = iscategorical(y);
            isTensor = startsWith(recipe.Kind, "tensor");
            base = recipe.Construct;
            cases = [ConformanceTest.edge("oneSample", ConformanceTest.takeRows(X, 1), ...
                    ConformanceTest.takeRows(y, 1), base), ...
                ConformanceTest.edge("twoSamples", ConformanceTest.takeRows(X, 1:2), ...
                    ConformanceTest.takeRows(y, 1:2), base), ...
                ConformanceTest.edge("oneVariable", X(:, 1, :), y, base)];
            if ~isTensor
                wideY = wide.y;
                if isLabels
                    wideY = wide.labels;
                end
                cases(end + 1) = ConformanceTest.edge("fewerSamplesThanVariables", wide.X, wideY, base);
            end
            many = ConformanceTest.manyComponents(recipe);
            if strlength(many) > 0
                cases(end + 1) = ConformanceTest.edge("tooManyComponents", X, y, many);
            end
            constantX = X;
            constantX(:, 5, :) = 1;
            cases(end + 1) = ConformanceTest.edge("constantColumn", constantX, y, base);
            if supervised
                if isLabels
                    flatResponse = categorical(repmat("A", size(y)), categories(y));
                else
                    flatResponse = 0.5 * ones(size(y));
                end
                cases(end + 1) = ConformanceTest.edge("constantResponse", X, flatResponse, base);
                cases(end + 1) = ConformanceTest.edge("rowVectorResponse", X, reshape(y, 1, []), base);
            end
            if supervised && isLabels
                cases(end + 1) = ConformanceTest.edge("unusedCategory", X, addcats(y, "D"), base);
                oneMember = y;
                members = find(oneMember == "C");
                oneMember(members(2:end)) = "B";
                cases(end + 1) = ConformanceTest.edge("singleMemberClass", X, oneMember, base);
            end
        end

        function c = edge(name, X, y, construct)
            c = struct('Name', name, 'X', X, 'y', y, 'Construct', construct);
        end

        function expression = manyComponents(recipe)
            % Template with NumComponents = 50 (more than min(n, p) = 24).
            expression = recipe.ManyComponents;
            if expression == "none"
                expression = "";
                return
            end
            if strlength(expression) > 0
                return
            end
            if ~isempty(regexp(recipe.Construct, 'NumComponents=\d+', 'once'))
                expression = regexprep(recipe.Construct, 'NumComponents=\d+', 'NumComponents=50');
                return
            end
            if recipe.Construct ~= recipe.Class + "()"
                return
            end
            mc = meta.class.fromName(char(recipe.Class));
            names = string({mc.PropertyList.Name});
            if any(names == "NumComponents")
                expression = recipe.Class + "(NumComponents=50)";
            end
        end

        function problem = runEdgeCase(recipe, c)
            problem = "";
            fitted = [];
            lastwarn('', '');
            makeTemplate = str2func("@(X, y) " + c.Construct);
            [identifier, detail, template] = ConformanceTest.attempt(@() makeTemplate(c.X, c.y));
            if ismissing(identifier)
                [identifier, detail, fitted] = ConformanceTest.attempt( ...
                    @() ConformanceTest.fitWith(recipe, template, c.X, c.y));
            end
            out = [];
            if ismissing(identifier)
                [identifier, detail, out] = ConformanceTest.attempt( ...
                    @() ConformanceTest.applyWith(recipe, fitted, c.X, c.y));
            end
            if ~ismissing(identifier)
                if ~testSupport.isCleanError(identifier)
                    problem = "raised " + ConformanceTest.label(identifier) + ": " + detail;
                end
                return
            end
            out = ConformanceTest.asArray(out);
            n = size(c.X, 1);
            if (isnumeric(out) || islogical(out) || iscategorical(out)) && size(out, 1) ~= n
                problem = recipe.Method + " returned " + size(out, 1) + " rows for " + n + " samples.";
            elseif isnumeric(out) && ~all(isfinite(out), 'all')
                % NaN is acceptable only when announced by a PATworks
                % warning (documented, e.g. a flat spectrum in SNV); a
                % silent NaN or Inf is a bug.
                [~, warningId] = lastwarn;
                if ~startsWith(string(warningId), "patworks:")
                    problem = recipe.Method + " returned non-finite values (NaN or Inf) without an error or warning.";
                end
            end
        end

        function problems = transformWidthProblems(fitted, k, p)
            problems = strings(0, 1);
            if isprop(fitted, 'NumFeaturesOut') && fitted.NumFeaturesOut > 0 && fitted.NumFeaturesOut ~= k
                problems(end + 1, 1) = "transform returned " + k + " columns but NumFeaturesOut is " + ...
                    fitted.NumFeaturesOut + ".";
            end
            if ismethod(fitted, 'getFeatureNamesOut')
                [identifier, detail, names] = ConformanceTest.attempt(@() getFeatureNamesOut(fitted));
                if ~ismissing(identifier)
                    problems(end + 1, 1) = "getFeatureNamesOut raised " + ConformanceTest.label(identifier) + ...
                        ": " + detail;
                elseif numel(names) ~= k
                    problems(end + 1, 1) = "getFeatureNamesOut returned " + numel(names) + ...
                        " names for " + k + " output columns.";
                end
            end
            if ismethod(fitted, 'transformMetadata')
                metadata = struct('XAxis', 1:p, 'XAxisUnits', "");
                [identifier, detail, metadata] = ConformanceTest.attempt(@() transformMetadata(fitted, metadata));
                if ~ismissing(identifier)
                    if ~testSupport.isCleanError(identifier)
                        problems(end + 1, 1) = "transformMetadata raised " + ConformanceTest.label(identifier) + ...
                            ": " + detail;
                    end
                elseif isstruct(metadata) && isfield(metadata, 'XAxis') && numel(metadata.XAxis) ~= p && ...
                        numel(metadata.XAxis) ~= k
                    problems(end + 1, 1) = "transformMetadata gives an axis of " + numel(metadata.XAxis) + ...
                        " values for " + k + " output columns.";
                end
            end
        end

        function problem = anonymousWarning(stage)
            problem = strings(0, 1);
            [message, identifier] = lastwarn;
            if ~isempty(message) && isempty(identifier)
                problem = stage + " issued a warning without an identifier: " + string(message);
            end
        end

        function [identifier, detail, out] = attempt(fn)
            identifier = string(missing);
            detail = "";
            out = [];
            try
                out = fn();
            catch problem
                identifier = string(problem.identifier);
                detail = string(problem.message);
            end
        end

        function out = asArray(out)
            if isa(out, 'patworks.SpectralData')
                out = out.X;
            end
        end

        function X = takeRows(X, index)
            if ndims(X) == 3
                X = X(index, :, :);
            else
                X = X(index, :);
            end
        end

        function X = dropLastVariable(X)
            if ndims(X) == 3
                X = X(:, 1:end - 1, :);
            else
                X = X(:, 1:end - 1);
            end
        end

        function description = label(identifier)
            if ismissing(identifier)
                description = "no error";
            elseif strlength(identifier) == 0
                description = "an error without an identifier";
            else
                description = identifier;
            end
        end

        function tf = hasStatistics()
            tf = ~isempty(which('fitrsvm')) && license('test', 'Statistics_Toolbox');
        end

        function deleteFile(file)
            if isfile(file)
                delete(file);
            end
        end

        function closeNewFigures(before)
            figures = findall(groot, 'Type', 'figure');
            delete(figures(~ismember(figures, before)));
        end
    end
end

classdef AppExploreTest < matlab.unittest.TestCase
    %AppExploreTest - The explore window shows public-API numbers and hands back what its code makes
    %   The window is driven through its methods, its controls' callbacks,
    %   its key handler and simulated mouse gestures, always hidden. Every
    %   number drawn is compared with the public API called independently
    %   (PCA, HotellingT2, QResiduals, scoreEllipse, UMAP, TSNE), and
    %   result() with eval(generateCode()) (isequal).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function closingKeepsTheResultAndRefusesChanges(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            app.selectSamples([2 5]);
            expected = app.result();
            code = app.generateCode();
            close(app);
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyError(@() app.selectSamples(3), 'patworks:app:Closed');
            testCase.verifyError(@() app.setNumComponents(3), 'patworks:app:Closed');
            testCase.verifyError(@() app.showLower("variance"), 'patworks:app:Closed');
            testCase.verifyEqual(app.result(), expected);
        end

        function opensBeerWithAPCAModelOfTheCalibrationRows(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            cal = d.role("calibration");

            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Explore");
            testCase.verifyEqual(app.Method, "pca");
            testCase.verifyEqual(app.NumComponents, 5);
            testCase.verifyEqual(app.ColorBy, "cohort");
            testCase.verifyFalse(app.UseRecipe);
            testCase.verifyEmpty(app.Selection);

            % Every number comes from the public API, fitted on calibration only.
            model = fit(patworks.decomposition.PCA(NumComponents=5), cal);
            t2 = fit(patworks.outliers.HotellingT2(model), cal);
            q = fit(patworks.outliers.QResiduals(model), cal);
            r = app.result();
            testCase.verifyTrue(isequal(r.Fitted, model));
            testCase.verifyEqual(r.PCA, patworks.decomposition.PCA(NumComponents=5));
            testCase.verifyEqual(r.Samples.Properties.VariableNames, {'Row', 'SampleID', 'Occurrence'});
            testCase.verifyEqual(height(r.Samples), 0);
            testCase.verifyTrue(isequal(r.T2, t2));
            testCase.verifyTrue(isequal(r.Q, q));
            testCase.verifyEmpty(r.Map);
            scores = transform(model, d);
            map = app.Plots.Map;
            testCase.verifyEqual(map.X, scores(:, 1));
            testCase.verifyEqual(map.Y, scores(:, 2));
            testCase.verifyEqual(map.Cohort(1), "Calibration");
            testCase.verifyEqual(map.Cohort(end), "Test");
            ellipse = patworks.outliers.scoreEllipse(model.XScores, Components=[1 2]);
            curve = findall(map.Axes, 'Tag', 'PATworksLimitCurve');
            testCase.verifyEqual(curve.XData(:), ellipse.Curve(:, 1));
            testCase.verifyEqual(curve.YData(:), ellipse.Curve(:, 2));
            testCase.verifySubstring(string(map.Axes.XLabel.String), ...
                sprintf("PC1 (%.1f %%)", 100 * model.ExplainedVarianceRatio(1)));
            diagnostics = app.Plots.Diagnostics;
            testCase.verifyEqual(diagnostics.X, predictResiduals(t2, d));
            testCase.verifyEqual(diagnostics.Y, predictResiduals(q, d));
            limits = [findall(diagnostics.Axes, 'Tag', 'PATworksLimitX'), ...
                findall(diagnostics.Axes, 'Tag', 'PATworksLimitY')];
            testCase.verifyEqual([limits.Value], [t2.PredictionLimit, q.CriticalValue]);
            lines = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksLoading');
            testCase.verifyEqual(sort(vertcat(lines.YData), 1), ...
                sort([model.Components(1, :); model.Components(2, :)], 1));
            testCase.verifyEqual(lines(1).XData, d.Axis);
            % The legend names the cohorts with their counts, the limit.
            legendText = string(map.Axes.Legend.String);
            testCase.verifyEqual(legendText, ["Calibration · 40", "Test · 20", "T² 95 %"]);
            testCase.verifySubstring(string(control(app, 'Summary').Text), "40 calibration + 20 test");
            testCase.verifyGreaterThan(app.StartupSeconds, 0);
        end

        function resultIsWhatTheGeneratedCodeMakes(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            app.setNumComponents(3);
            app.showComponents([1 3]);
            app.colorBy("response:" + d.ResponseNames(1));
            app.selectSamples([5 41]);

            code = app.generateCode();
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifySubstring(code, "PCA(NumComponents=3)");
            testCase.verifySubstring(code, "selectedRows = [5;41];");
            testCase.verifySubstring(code, "% patworks.plot.scores(pcaFitted, data, Components=[1 3]");
            out = runScript(code, d);
            r = app.result();
            testCase.verifyTrue(isequal(withoutRestore(r), out));
            testCase.verifyEqual(r.Samples.SampleID, string(d.SampleID([5; 41])));
            testCase.verifyEqual(r.Samples.Row, [5; 41]);
            testCase.verifyEqual(r.Samples.Occurrence, [1; 1]);
        end

        function everyPlotUsesMatlabsOwnNavigation(testCase)
            % iPad check 2026-12-13: MATLAB's own axes toolbar and default
            % interactions on every tile (no PATworks push buttons); a
            % zoom is view-only and leaves the selection and the code.
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            for ax = [app.Plots.Map.Axes, app.Plots.Diagnostics.Axes, app.Plots.Lower.Axes]
                testCase.verifyEqual(string(ax.Toolbar.Visible), "on", string(ax.Tag));
                testCase.verifyEmpty(findobj(ax.Toolbar.Children, '-regexp', 'Tag', '^PATworksNav'), string(ax.Tag));
                testCase.verifyFalse(isappdata(ax, 'PATworksInteractionsOff'), string(ax.Tag));
            end
            code = app.generateCode();
            ax = app.Plots.Map.Axes;
            ax.XLim = ax.XLim(1) + [0.25 0.75] * diff(ax.XLim);   % what a native zoom does
            testCase.verifyEmpty(app.Selection);
            testCase.verifyEqual(app.generateCode(), code);
        end

        function umapIsComputedOnDemandAndPlacesTheTestRows(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyTrue(app.UseRecipe);
            app.setMethod("umap");
            map = app.Plots.Map;
            testCase.verifySubstring(map.Prompt, "Press Compute");
            testCase.verifyEqual(string(control(app, 'Compute').Enable), "on");
            app.setOption("NumNeighbors", 8);
            app.setOption("MaxIterations", 60);

            started = app.NumLogged;
            press(control(app, 'Compute'));
            testCase.verifyGreaterThan(app.NumLogged, started);
            testCase.verifyEqual(map.Prompt, "");
            testCase.verifyEqual(string(control(app, 'Compute').Enable), "off");
            testCase.verifyEqual(string(control(app, 'ComputeNote').Text), "Computed");
            cal = d.role("calibration");
            reference = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.decomposition.UMAP(NumNeighbors=8, MinDist=0.1, MaxIterations=60, Seed=0)}), cal);
            placed = transform(reference, d.role("test"));
            testCase.verifyEqual(map.NumPoints, 60);
            testCase.verifyEqual(map.X(1:40), reference.Steps{end}.Embedding(:, 1));
            testCase.verifyEqual(map.Y(41:60), placed(:, 2));
            testCase.verifySubstring(map.InfoString, "20 placed by transform");
            trust = patworks.metrics.trustworthiness(transform(fit(patworks.Pipeline( ...
                {patworks.preprocessing.SNV()}), cal), cal), reference.Steps{end});
            testCase.verifySubstring(map.InfoString, sprintf("trustworthiness %.2f", trust));

            % A second Compute reuses the map; so do undo and redo.
            app.compute();
            testCase.verifySubstring(app.Status, "already computed");
            app.setOption("NumNeighbors", 9);
            testCase.verifySubstring(map.Prompt, "Press Compute");
            app.undo();
            testCase.verifyEqual(map.Prompt, "");
            testCase.verifyEqual(map.X(1:40), reference.Steps{end}.Embedding(:, 1));

            app.selectSamples(45);
            r = app.result();
            out = runScript(app.generateCode(), d, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyTrue(isequal(withoutRestore(r), out));
            testCase.verifyTrue(isequal(r.Map, reference));
            testCase.verifySubstring(app.generateCode(), "patworks.Pipeline([recipe.Steps, {");

            % The recipe can be switched off; the PCA model follows.
            change(app, 'UseRecipe', false);
            testCase.verifyFalse(app.UseRecipe);
            testCase.verifyClass(app.result().Fitted, 'patworks.decomposition.PCA');
        end

        function mapSettingsRoundTripExactlyInTheCode(testCase)
            % A spinner step can store 0.1 + 0.05 (not 0.15): the code writes
            % a literal that reads back as the stored value, and the cache
            % tells the two values apart.
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="umap");
            app.setOption("MaxIterations", 30);
            app.setOption("MinDist", 0.1 + 0.05);
            key(app, 'r');
            testCase.verifyEqual(app.Plots.Map.Prompt, "");
            r = app.result();
            testCase.verifyEqual(r.Map.MinDist, 0.1 + 0.05);
            out = runScript(app.generateCode(), d);
            testCase.verifyTrue(isequal(withoutRestore(r), out));
            app.setOption("MinDist", 0.15);
            testCase.verifySubstring(app.Plots.Map.Prompt, "Press Compute", ...
                '0.15 is another setting than 0.1 + 0.05: not taken from the cache.');
        end

        function tsneShowsTheCalibrationRowsOnlyAndSaysSo(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="tsne");
            map = app.Plots.Map;
            testCase.verifySubstring(map.Prompt, "t-SNE");
            app.setOption("MaxIterations", 100);
            app.setOption("Perplexity", 8);
            app.compute();
            cal = d.role("calibration");
            reference = fit(patworks.decomposition.TSNE(Perplexity=8, MaxIterations=100, Seed=0), cal);
            testCase.verifyEqual(map.NumPoints, 40);
            testCase.verifyEqual([map.X, map.Y], reference.Embedding(:, 1:2));
            testCase.verifySubstring(map.InfoString, "cannot place the 20 others");
            testCase.verifySubstring(map.InfoString, sprintf("trustworthiness %.2f", ...
                patworks.metrics.trustworthiness(cal, reference)));
            testCase.verifySubstring(app.generateCode(), "% t-SNE places the calibration rows only");

            % A test row can be selected in the diagnostics view; the map
            % has no point for it.
            app.selectSamples([2 50]);
            testCase.verifyEqual(map.Highlighted, 2);
            testCase.verifyEqual(app.Plots.Diagnostics.Highlighted, [2 50]);
            out = runScript(app.generateCode(), d);
            testCase.verifyTrue(isequal(withoutRestore(app.result()), out));

            % Back to PCA: nothing to compute (R is the Compute key).
            change(app, 'Method', 'pca');
            key(app, 'r');
            testCase.verifySubstring(app.Status, "nothing to compute");
            testCase.verifyEqual(map.NumPoints, 60);
        end

        function aMatrixWithClassesIsWrappedAsTheCodeWrapsIt(testCase)
            [X, axisValues, y, samples] = exampleData();
            app = testCase.launch(X, y, Axis=axisValues, Samples=samples, NumComponents=3);
            testCase.verifyEqual(app.ColorBy, "column:Class");
            choices = app.ColorChoices;
            testCase.verifyEqual(choices.Key, ["cohort"; "response:y"; "column:Class"; "column:Batch"]);
            map = app.Plots.Map;
            keys = findall(map.Axes, 'Tag', 'PATworksColorKey');
            testCase.verifyEqual(sort(string({keys.DisplayName})), ["a · 6", "b · 6", "c · 6"]);
            testCase.verifyNotEmpty(app.Data.Axis);
            code = app.generateCode();
            testCase.verifySubstring(code, "data = patworks.SpectralData(X, Y=y, Axis=axisValues, Samples=samples);");
            out = runScript(code, [], X=X, y=y, axisValues=axisValues, samples=samples);
            testCase.verifyTrue(isequal(withoutRestore(app.result()), out));

            % A numeric column: colours on a viridis scale with a colour bar.
            app.colorBy("column:Batch");
            scale = findall(app.Figure, 'Tag', 'ColorScale');
            testCase.assertNumElements(scale, 1);
            testCase.verifyEqual(string(scale.Visible), "on");
            testCase.verifyEqual(string(scale.Label.String), "Batch");
            % Horizontal above the two scatter views: it takes no width
            % from them or from the loadings (narrow at 1024 px).
            testCase.verifyEqual(string(scale.Layout.Tile), "north");
            testCase.verifyEmpty(findall(map.Axes, 'Tag', 'PATworksColorKey'));
            app.colorBy("response:y");
            testCase.verifyEqual(string(scale.Label.String), "y");
            app.colorBy("cohort");
            testCase.verifyEqual(string(scale.Visible), "off");
            testCase.verifyEqual(string(map.Axes.Legend.String(1)), "Calibration · 18");
        end

        function aCurationIsAppliedFirst(testCase)
            d = patworks.datasets.load("beer");
            curation = patworks.Curation();
            curation = excludeRange(curation, 1880, 2250);
            curation = excludeRows(curation, d, [3 45], Reason="air spectrum");
            app = testCase.launch(d, Curation=curation, NumComponents=2);
            curated = apply(curation, d);
            testCase.verifyEqual(app.Data, curated);
            testCase.verifyEqual(app.Plots.Map.NumPoints, 58);
            testCase.verifySubstring(string(control(app, 'Summary').Text), "curated");
            code = app.generateCode();
            testCase.verifySubstring(code, "dataCurated");
            out = runScript(code, d);
            testCase.verifyTrue(isequal(withoutRestore(app.result()), out));
            reference = fit(patworks.decomposition.PCA(NumComponents=2), curated.role("calibration"));
            testCase.verifyTrue(isequal(app.result().Fitted, reference));
        end

        function editsUndoRedoAndCommit(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            testCase.verifyFalse(app.IsDirty);
            change(app, 'NumComponents', 4);
            testCase.verifyEqual(app.NumComponents, 4);
            testCase.verifyTrue(app.IsDirty);
            testCase.verifyEqual(numel(app.Plots.Lower.Bars.YData), 1);   % loadings view: bars untouched
            app.showLower("variance");
            model = app.result().Fitted;
            testCase.verifyEqual(app.Plots.Lower.Bars.YData, 100 * model.ExplainedVarianceRatio(:).', ...
                AbsTol=1e-12);
            testCase.verifyEqual(app.Plots.Lower.Header.Title, "Explained variance");
            change(app, 'LowerView', 'loadings');
            testCase.verifyEqual(app.Plots.Lower.Header.Title, "Loadings");
            app.showComponents([2 4]);
            app.setNumComponents(3);
            testCase.verifyEqual(app.Components, [1 2]);   % PC4 no longer exists
            app.undo();
            testCase.verifyEqual(app.NumComponents, 4);
            app.undo();
            testCase.verifyEqual(app.NumComponents, 5);
            testCase.verifyFalse(app.IsDirty);
            app.redo();
            testCase.verifyEqual(app.NumComponents, 4);

            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(app, 'Committed', @(~, data) recordInto(received, data)); %#ok<NASGU>
            press(control(app, 'Primary'));
            testCase.verifyEqual(double(received.Count), 1);
            testCase.verifyTrue(isequal(received(1).Result, app.result()));
            testCase.verifyFalse(app.IsDirty);
            testCase.verifySubstring(app.Status, "PCA model (4 PC)");
        end

        function selectionIsLinkedAcrossViewsAndNeverExcludes(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            map = app.Plots.Map;
            diagnostics = app.Plots.Diagnostics;
            drawnow;
            verifyLegendIsClear(testCase, map, "map");
            verifyLegendIsClear(testCase, diagnostics, "diagnostics");

            % A click on a point in the map selects it in both views.
            map.simulateGesture("normal", [map.X(7), map.Y(7)]);
            testCase.verifyEqual(app.Selection, 7);
            testCase.verifyEqual(diagnostics.Highlighted, 7);
            testCase.verifySubstring(app.Status, string(d.SampleID(7)));
            testCase.verifySubstring(app.Status, "T²");
            verifyLegendIsClear(testCase, map, "map, one selected");
            verifyLegendIsClear(testCase, diagnostics, "diagnostics, one selected");
            labels = findall(map.Axes, 'Tag', 'PATworksPointLabel', 'Visible', 'on');
            testCase.verifyEqual(string(strtrim(labels.String)), string(d.SampleID(7)));

            % Shift+click in the diagnostics adds; again takes it out.
            diagnostics.simulateGesture("extend", [diagnostics.X(50), diagnostics.Y(50)]);
            testCase.verifyEqual(app.Selection, [7; 50]);
            testCase.verifyEqual(map.Highlighted, [7 50]);
            diagnostics.simulateGesture("extend", [diagnostics.X(50), diagnostics.Y(50)]);
            testCase.verifyEqual(app.Selection, 7);

            % Shift+drag brushes a box in the map.
            box = [min(map.X) - 1, max(map.X) + 1; min(map.Y) - 1, max(map.Y) + 1];
            map.simulateGesture("extend", box(:, 1).', box(:, 2).');
            testCase.verifyEqual(app.Selection, (1:60).');
            testCase.verifySubstring(app.Status, "60 selected");
            testCase.verifyEqual(string(control(app, 'CopySelection').Enable), "on");
            ids = app.copySelection();
            testCase.verifyEqual(ids, string(d.SampleID));
            press(control(app, 'CopySelection'));

            % A drag without Shift pans: no selection change.
            map.simulateGesture("normal", [0 0], [1 1]);
            testCase.verifyEqual(numel(app.Selection), 60);
            % A click on empty space clears.
            far = [max(map.X) + 10 * (max(map.X) - min(map.X)), max(map.Y) + 10 * (max(map.Y) - min(map.Y))];
            map.Axes.XLim = [min(map.X), far(1)];
            map.Axes.YLim = [min(map.Y), far(2)];
            map.simulateGesture("normal", far);
            testCase.verifyEmpty(app.Selection);
            map.simulateGesture("normal", far);   % nothing to clear
            testCase.verifyEmpty(app.Selection);

            % Arrow keys step through the samples; Esc clears.
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selection, 1);
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selection, 60);
            key(app, 'escape');
            testCase.verifyEmpty(app.Selection);
            app.selectSamples(3);
            press(control(app, 'ClearSelection'));
            testCase.verifyEmpty(app.Selection);
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selection, 60);

            % Selecting changes no model and excludes nothing.
            testCase.verifyEqual(app.Data.NumSamples, 60);
            testCase.verifyFalse(app.CanUndo);
            map.simulateGesture("open", [0 0]);
            testCase.verifyEqual(string(map.Axes.XLimMode), "auto");
            press(control(app, 'ResetView'));
            map.simulateGesture("alt", [0 0]);
            map.simulateGesture("extend", [0 0], [1 1], Release=false);
            map.simulateGesture("normal", [map.X(2), map.Y(2)]);
            testCase.verifyEqual(app.Selection, 2);
        end

        function keysInTheCodePaneNeverChangeTheSelection(testCase)
            % The code pane is read-only: arrows move its caret, Esc and
            % Delete are its own. Reading or copying the script must not
            % replace or clear the selection, which has no undo.
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            app.selectSamples([4 9 12]);
            code = control(app, 'Code');
            try
                app.Figure.CurrentObject = code;
            catch problem
                testCase.assumeFail("CurrentObject cannot be set here: " + string(problem.message));
            end
            testCase.assumeEqual(app.Figure.CurrentObject, code);
            for name = ["downarrow" "uparrow" "escape" "delete" "backspace" "return" "space"]
                key(app, char(name));
                testCase.verifyEqual(app.Selection, [4; 9; 12], name);
            end
            key(app, 'a', {'control'});
            testCase.verifyEqual(app.Selection, [4; 9; 12]);
            % F1 still shows the help; Esc there only hides it.
            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            key(app, 'escape');
            testCase.verifyFalse(app.HelpShown);
            testCase.verifyEqual(app.Selection, [4; 9; 12]);
        end

        function controlsCallThePublicMethods(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            change(app, 'PCx', 3);
            testCase.verifyEqual(app.Components, [3 2]);
            change(app, 'PCy', 4);
            testCase.verifyEqual(app.Components, [3 4]);
            change(app, 'PCy', 3);   % the same PC twice: rejected, reported
            testCase.verifyEqual(app.Components, [3 4]);
            testCase.verifySubstring(app.Status, "Not applied");
            testCase.verifyEqual(control(app, 'PCy').Value, 4);
            change(app, 'ColorBy', char("response:" + d.ResponseNames(1)));
            testCase.verifyEqual(app.ColorBy, "response:" + d.ResponseNames(1));
            change(app, 'Method', 'umap');
            testCase.verifyEqual(app.Method, "umap");
            neighbours = control(app, 'option:NumNeighbors');
            testCase.assertNumElements(neighbours, 1);
            neighbours.Value = 6;
            neighbours.ValueChangedFcn(neighbours, []);
            testCase.verifySubstring(app.generateCode(), "NumNeighbors=6,");
            testCase.verifyEqual(string(control(app, 'UseRecipe').Enable), "off");
            app.showHelp(true);
            testCase.verifyTrue(app.HelpShown);
            testCase.verifyEqual(string(control(app, 'Code').Value{1}), ...
                "% Exploratory analysis built in patworks.app.Explore");
        end

        function rejectsWhatItCannotShow(testCase)
            d = patworks.datasets.load("beer");
            testCase.verifyError(@() patworks.app.Explore(d, NumComponents=1, Visible="off"), ...
                'patworks:app:ComponentCount');
            testCase.verifyError(@() patworks.app.Explore(d, Axis=d.Axis, Visible="off"), ...
                'patworks:app:AxisWithData');
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV()}), d.role("calibration"));
            testCase.verifyError(@() patworks.app.Explore(d, Recipe=fitted, Visible="off"), ...
                'patworks:app:FittedRecipe');
            testCase.verifyError(@() patworks.app.Explore(d, Recipe=patworks.preprocessing.SNV(), Visible="off"), ...
                'patworks:app:RecipeType');
            % The recipe check every window shares: no model step.
            withModel = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS()});
            testCase.verifyError(@() patworks.app.Explore(d, Recipe=withModel, Visible="off"), ...
                'patworks:app:RecipeHasModel');
            testCase.verifyError(@() patworks.app.Explore("text", Visible="off"), 'patworks:app:DataType');
            testCase.verifyError(@() patworks.app.Explore(d, ColorBy="nothing", Visible="off"), ...
                'patworks:app:ColorBy');
            testCase.verifyError(@() patworks.app.Explore(d, Curation="none", Visible="off"), ...
                'MATLAB:validators:mustBeA');
            [X, ~, y] = exampleData();
            testCase.verifyError(@() patworks.app.Explore(X, y(1:3), Visible="off"), 'patworks:app:TargetSize');
            testCase.verifyError(@() patworks.app.Explore(X, Axis=1:3, Visible="off"), 'patworks:app:AxisSize');
            testCase.verifyError(@() patworks.app.Explore(X, Samples=table(1), Visible="off"), ...
                'patworks:app:SamplesSize');
            testCase.verifyError(@() patworks.app.Explore(X(1:3, :), Visible="off"), ...
                'patworks:app:TooFewSamples');

            testRows = d.role("test");
            samples = testRows.Samples;
            testCase.verifyError(@() patworks.app.Explore(testRows, Visible="off"), 'patworks:app:NoCalibration');
            samples.Role = string(samples.Role);
            samples.Role(1) = "calibration";
            samples.Role(2) = "";
            missing = patworks.SpectralData(testRows.X, Samples=samples);
            testCase.verifyError(@() patworks.app.Explore(missing, Visible="off"), 'patworks:app:MissingRole');

            app = testCase.launch(d);
            testCase.verifyError(@() app.setNumComponents(99), 'patworks:app:ComponentCount');
            testCase.verifyError(@() app.showComponents([2 2]), 'patworks:app:Components');
            testCase.verifyError(@() app.colorBy("response:none"), 'patworks:app:ColorBy');
            testCase.verifyError(@() app.setOption("NumNeighbors", 5), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.useRecipe(true), 'patworks:app:NoRecipe');
            testCase.verifyError(@() app.selectSamples(61), 'patworks:app:SampleIndex');
            testCase.verifyError(@() app.setMethod("lda"), 'patworks:app:UnknownMethod');
            app.setMethod("umap");
            testCase.verifyError(@() app.setOption("NumNeighbors", 2.5), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("NumNeighbors", 400), 'patworks:app:OptionValue');
            testCase.verifyFalse(app.CanRedo);
        end

        function theSelectionTextWrapsInARowOfFixedHeight(testCase)
            % A wrapping label in a 'fit' row is sized by the browser's
            % measurement, which a hidden window can take before it has
            % its size: the selection text gets a pixel height for every
            % line it wraps to, set with the text.
            [X, axisValues, y] = exampleData();
            app = testCase.launch(patworks.SpectralData(X, Axis=axisValues, Y=y), NumComponents=2);
            label = control(app, 'SelectionText');
            rowHeight = @() label.Parent.RowHeight{label.Layout.Row};
            testCase.verifyEqual(rowHeight(), patworks.app.internal.AppTheme.RowHeight, ...
                '"No sample selected" is one line.');
            app.selectSamples(3);
            text = string(label.Text);
            testCase.verifySubstring(text, "T²");
            testCase.verifyClass(rowHeight(), 'double', 'A pixel height, not ''fit''.');
            testCase.verifyEqual(rowHeight(), patworks.app.internal.AppTheme.wrappedHeight(text));
            app.clearSelection();
            testCase.verifyEqual(rowHeight(), patworks.app.internal.AppTheme.RowHeight);
        end

        function replicateScansAreNamedBySampleIDAndOccurrence(testCase)
            % Samples names each selected scan unambiguously (per-scan rule).
            [X, axisValues, y] = exampleData();
            ids = compose("S%02d", ceil((1:size(X, 1)).' / 2));
            d = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids);
            app = testCase.launch(d, NumComponents=2);
            app.selectSamples([3 4 7]);
            r = app.result();
            testCase.verifyEqual(r.Samples.Row, [3; 4; 7]);
            testCase.verifyEqual(r.Samples.SampleID, ids([3; 4; 7]));
            testCase.verifyEqual(r.Samples.Occurrence, [1; 2; 1]);
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(app.generateCode(), d)));
        end

        function keysCountScansOverTheDataAsGiven(testCase)
            % With a curation that removes an earlier scan of a SampleID,
            % the key Explore hands back still names the same scan as
            % patworks.Curation does: it round-trips to the same row.
            [X, axisValues, y] = exampleData();
            ids = compose("S%02d", ceil((1:size(X, 1)).' / 2));
            d = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids);
            c = excludeRows(patworks.Curation(), d, 3, Reason="failed scan");   % S02, scan 1
            app = testCase.launch(d, Curation=c, NumComponents=2);
            app.selectSamples(3);   % curated row 3: original row 4, S02 scan 2
            r = app.result();
            testCase.verifyEqual(r.Samples.Row, 3);
            testCase.verifyEqual(r.Samples.SampleID, "S02");
            testCase.verifyEqual(r.Samples.Occurrence, 2);
            flagged = excludeSamples(c, r.Samples.SampleID, Occurrence=r.Samples.Occurrence, Reason="flagged");
            testCase.verifyEqual(find(~flagged.keepRows(d)), [3; 4]);
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(app.generateCode(), d)));
        end

        function aRestoreOnOtherRowsFindsTheSameScans(testCase)
            % The selection comes back by SampleID and scan, not by row
            % number; a scan the new curation removes is dropped.
            [X, axisValues, y] = exampleData();
            ids = compose("S%02d", ceil((1:size(X, 1)).' / 2));
            d = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids);
            app = testCase.launch(d, NumComponents=2);
            app.selectSamples([5 6 9]);   % S03 scans 1 and 2, S05 scan 1
            restore = app.result().Restore;
            c = excludeRows(patworks.Curation(), d, [2 9]);
            again = testCase.launch(d, Curation=c, Restore=restore);
            testCase.verifyEqual(again.Restored, "state");
            testCase.verifyEqual(again.Selection, [4; 5]);   % rows 5 and 6 of d, one row up
            samples = again.result().Samples;
            testCase.verifyEqual(samples.SampleID, ["S03"; "S03"]);
            testCase.verifyEqual(samples.Occurrence, [1; 2]);
        end

        function pickReturnsTheResultOrNothing(testCase)
            d = patworks.datasets.load("beer");
            previous = patworks.app.internal.AppWindow.pickHook(@(app) commitAfterSelecting(app));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Explore.pick(d, Visible="off");
            testCase.verifyEqual(r.Samples.Row, 4);
            patworks.app.internal.AppWindow.pickHook(@(app) close(app));
            testCase.verifyEqual(patworks.app.Explore.pick(d, Visible="off"), []);
        end

        function colorByTakesPlainNames(testCase)
            % The owner's call: a matrix, the coffee origins as a string
            % column, ColorBy by the column's name.
            [X, Y, info] = patworks.datasets.loadCoffee(Output="matrix");
            app = testCase.launch(X, [], Axis=info.Axis, Samples=table(Y, VariableNames="Origin"), ...
                ColorBy="Origin");
            testCase.verifyEqual(app.ColorBy, "column:Origin");
            keys = findall(app.Plots.Map.Axes, 'Tag', 'PATworksColorKey');
            testCase.verifyNumElements(keys, 3);
            app.colorBy("Cohort");
            testCase.verifyEqual(app.ColorBy, "cohort");
            app.colorBy("origin");
            testCase.verifyEqual(app.ColorBy, "column:Origin");
            testCase.verifyError(@() app.colorBy("y"), 'patworks:app:ColorBy');

            [X, axisValues, y, samples] = exampleData();
            app = testCase.launch(X, y, Axis=axisValues, Samples=samples, ColorBy="y");
            testCase.verifyEqual(app.ColorBy, "response:y");
            app.colorBy("Batch");
            testCase.verifyEqual(app.ColorBy, "column:Batch");
            app.colorBy("response:y");
            testCase.verifyEqual(app.ColorBy, "response:y");
            app.colorBy("role");
            testCase.verifyEqual(app.ColorBy, "cohort");
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, ColorBy=d.ResponseNames(1));
            testCase.verifyEqual(app.ColorBy, "response:" + d.ResponseNames(1));
            % Continuous colours: the colour bar keys them, so the cohort
            % keys (calibration, test) are grey and show only their marker.
            muted = patworks.app.internal.AppTheme.MutedText;
            for view = [app.Plots.Map, app.Plots.Diagnostics]
                testCase.verifyTrue(view.MutedCohorts);
                entries = view.Axes.Legend.PlotChildren;
                cohorts = entries(startsWith(string(get(entries, 'DisplayName')), ["Calibration" "Test"]));
                testCase.verifyNotEmpty(cohorts);
                for k = 1:numel(cohorts)
                    testCase.verifyEqual(cohorts(k).MarkerFaceColor, muted, AbsTol=1e-12);
                end
            end
            app.colorBy("cohort");
            testCase.verifyFalse(app.Plots.Map.MutedCohorts);
        end

        function theMapSubtitleSaysMeanCentred(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            map = app.Plots.Map;
            testCase.verifyEqual(map.InfoString, ...
                "PC1 vs PC2 · mean-centred · fitted on 40 calibration · 20 projected");
            testCase.verifySubstring(app.generateCode(), "% PCA centres on the calibration mean");
            % PCA centres on the calibration mean itself: no centring step.
            testCase.verifyEqual(app.result().Fitted.Mean, mean(d.role("calibration").X, 1), AbsTol=1e-12);
            testCase.verifyEmpty(findall(app.Figure, 'Tag', 'Centring'));

            recipe = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.SavGol()});
            app = testCase.launch(d, Recipe=recipe);
            map = app.Plots.Map;
            testCase.verifyEqual(map.InfoString, ...
                "PC1 vs PC2 · mean-centred · fitted on 40 calibration · 20 projected · after SNV → SavGol");
            testCase.verifySubstring(app.Plots.Lower.Header.Info, "after SNV → SavGol");
            app.useRecipe(false);
            testCase.verifyFalse(contains(map.InfoString, "after"));
            testCase.verifyFalse(contains(app.generateCode(), "Standardize"));
        end

        function dataPreprocessingExploreHandOff(testCase)
            % Data -> Preprocessing -> Explore, as the owner chains them.
            d = patworks.datasets.load("beer");
            dataApp = patworks.app.Data(d, Visible="off");
            testCase.addTeardown(@() closeApp(dataApp));
            cutRange(dataApp, 1880, 2250);
            selectSpectra(dataApp, 5);
            excludeSelected(dataApp, "air spectrum");
            cur = result(dataApp);
            preApp = patworks.app.Preprocessing(cur.Data, Steps=["SNV", "SavGol"], Visible="off");
            testCase.addTeardown(@() closeApp(preApp));
            pre = result(preApp);
            testCase.verifyClass(pre.Recipe, 'patworks.Pipeline');

            % The curated data with the recipe.
            app = testCase.launch(cur.Data, Recipe=pre.Recipe, NumComponents=3);
            app.selectSamples([2 50]);
            r = app.result();
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(app.generateCode(), cur.Data, Recipe=pre.Recipe)));
            reference = fit(patworks.Pipeline([pre.Recipe.Steps, ...
                {patworks.decomposition.PCA(NumComponents=3)}]), cur.Data.role("calibration"));
            testCase.verifyTrue(isequal(r.Fitted, reference));

            % The original data with the Curation and the recipe: the same models.
            app = testCase.launch(d, Curation=cur.Curation, Recipe=pre.Recipe, NumComponents=3);
            app.selectSamples([2 50]);
            again = app.result();
            testCase.verifyTrue(isequal(withoutRestore(again), runScript(app.generateCode(), d, Recipe=pre.Recipe)));
            testCase.verifyTrue(isequal(again.Fitted, reference));
            testCase.verifyEqual(again.Samples, r.Samples);
        end

        function rotatedPCADrivesEveryViewWithTheClassNumbers(testCase)
            % RotatedPCA: rotated scores and loadings, the variance of each
            % rotated score; T² and Q equal the PCA's (same subspace).
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            app = testCase.launch(d, NumComponents=4);
            app.setMethod("rotatedpca");
            app.setOption("Rotation", "quartimax");
            app.setOption("Normalize", true);
            template = patworks.decomposition.RotatedPCA(NumComponents=4, Method="quartimax", Normalize=true);
            model = fit(template, cal);
            t2 = fit(patworks.outliers.HotellingT2(model), cal);
            q = fit(patworks.outliers.QResiduals(model), cal);
            r = app.result();
            testCase.verifyEqual(r.PCA, template);
            testCase.verifyTrue(isequal(r.Fitted, model));
            testCase.verifyTrue(isequal(r.T2, t2));
            testCase.verifyTrue(isequal(r.Q, q));
            testCase.verifyEmpty(r.Map);

            map = app.Plots.Map;
            scores = transform(model, d);
            testCase.verifyEqual(map.X, scores(:, 1));
            testCase.verifyEqual(map.Y, scores(:, 2));
            testCase.verifyEqual(map.TitleString, "Rotated PCA scores");
            testCase.verifySubstring(map.InfoString, "RC1 vs RC2 · quartimax rotation (Kaiser) · mean-centred");
            testCase.verifySubstring(string(map.Axes.XLabel.String), ...
                sprintf("RC1 (%.1f %%)", 100 * model.ExplainedVarianceRatio(1)));
            ellipse = patworks.outliers.scoreEllipse(model.XScores, Components=[1 2]);
            curve = findall(map.Axes, 'Tag', 'PATworksLimitCurve');
            testCase.verifyEqual(curve.XData(:), ellipse.Curve(:, 1));
            testCase.verifyEqual(curve.YData(:), ellipse.Curve(:, 2));
            testCase.verifyEqual(string(control(app, 'PCx').Items), "RC" + (1:4));

            diagnostics = app.Plots.Diagnostics;
            testCase.verifyEqual(diagnostics.X, predictResiduals(t2, d));
            testCase.verifyEqual(diagnostics.Y, predictResiduals(q, d));
            % An orthogonal rotation spans the PCA's subspace: T² (full
            % score covariance) and Q are those of the 4-PC PCA.
            base = fit(patworks.decomposition.PCA(NumComponents=4), cal);
            baseT2 = predictResiduals(fit(patworks.outliers.HotellingT2(base), cal), d);
            baseQ = predictResiduals(fit(patworks.outliers.QResiduals(base), cal), d);
            testCase.verifyEqual(diagnostics.X, baseT2, AbsTol=1e-8 * max(baseT2));
            testCase.verifyEqual(diagnostics.Y, baseQ, AbsTol=1e-8 * max(baseQ));
            testCase.verifySubstring(diagnostics.InfoString, "4 RC · T² on the full covariance · limits from ");

            lines = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksLoading');
            testCase.verifyEqual(sort(vertcat(lines.YData), 1), ...
                sort([model.XLoadings(:, 1).'; model.XLoadings(:, 2).'], 1));
            testCase.verifyEqual(app.Plots.Lower.Header.Title, "Rotated loadings");
            app.showLower("variance");
            lower = app.Plots.Lower;
            testCase.verifyEqual(lower.Bars.YData, 100 * model.ExplainedVarianceRatio(:).', AbsTol=1e-12);
            % The variance of each rotated score over the total: the rotated
            % components share the PCA's cumulative variance.
            testCase.verifyEqual(lower.Bars.YData, 100 * var(model.XScores, 0, 1) / sum(var(cal.X, 0, 1)), ...
                AbsTol=1e-8);
            testCase.verifyEqual(lower.Cumulative.YData(end), 100 * sum(base.ExplainedVarianceRatio), AbsTol=1e-8);
            testCase.verifyEqual(lower.Header.Title, "Variance per rotated component");

            code = app.generateCode();
            testCase.verifySubstring(code, ...
                "pca = patworks.decomposition.RotatedPCA(NumComponents=4, Method=""quartimax"", Normalize=true);");
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(code, d)));

            % A custom orthomax weight passes Gamma instead of Method.
            app.setOption("Rotation", "gamma");
            app.setOption("Gamma", 0.5);
            r = app.result();
            testCase.verifyEqual(r.PCA, patworks.decomposition.RotatedPCA(NumComponents=4, Gamma=0.5, Normalize=true));
            testCase.verifyEqual(r.Fitted.RotationInfo.Gamma, 0.5);
            testCase.verifySubstring(app.Plots.Map.InfoString, "orthomax γ = 0.5 (Kaiser)");
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(app.generateCode(), d)));
            app.undo();
            app.undo();
            testCase.verifyEqual(app.result().PCA, template);

            testCase.verifyError(@() app.setOption("Rotation", "oblimin"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("Normalize", 2), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("Gamma", -1), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("L1Bound", 3), 'patworks:app:UnknownOption');

            % UMAP and t-SNE show the PCA in the other views.
            app.setMethod("umap");
            testCase.verifyClass(app.result().Fitted, 'patworks.decomposition.PCA');
            testCase.verifyEqual(string(control(app, 'PCx').Items), "PC" + (1:4));
        end

        function sparsePCADrivesEveryViewWithTheClassNumbers(testCase)
            % SparsePCA: least-squares scores on sparse loadings, adjusted
            % explained variance (Shen & Huang 2008), T² on the full
            % covariance of the correlated scores.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            p = cal.NumVariables;
            app = testCase.launch(d, Method="sparsepca", NumComponents=3);
            testCase.verifyEqual(app.Method, "sparsepca");
            first = fit(patworks.decomposition.SparsePCA(NumComponents=3, L1Bound=max(1, sqrt(p) / 2)), cal);
            testCase.verifyTrue(isequal(app.result().Fitted, first), 'default L1Bound: sqrt(p)/2');

            app.setOption("L1Bound", 4);
            template = patworks.decomposition.SparsePCA(NumComponents=3, L1Bound=4);
            model = fit(template, cal);
            t2 = fit(patworks.outliers.HotellingT2(model), cal);
            q = fit(patworks.outliers.QResiduals(model), cal);
            r = app.result();
            testCase.verifyEqual(r.PCA, template);
            testCase.verifyTrue(isequal(r.Fitted, model));
            testCase.verifyTrue(isequal(r.T2, t2));
            testCase.verifyTrue(isequal(r.Q, q));

            map = app.Plots.Map;
            scores = transform(model, d);
            testCase.verifyEqual(map.X, scores(:, 1));
            testCase.verifyEqual(map.Y, scores(:, 2));
            testCase.verifyEqual(map.TitleString, "Sparse PCA scores");
            testCase.verifySubstring(map.InfoString, "SPC1 vs SPC2 · L1 ≤ 4 · mean-centred");
            testCase.verifySubstring(string(map.Axes.XLabel.String), ...
                sprintf("SPC1 (adj. %.1f %%)", 100 * model.ExplainedVarianceRatio(1)));
            ellipse = patworks.outliers.scoreEllipse(model.XScores, Components=[1 2]);
            curve = findall(map.Axes, 'Tag', 'PATworksLimitCurve');
            testCase.verifyEqual(curve.XData(:), ellipse.Curve(:, 1));

            % T² of correlated scores: the Mahalanobis distance with their
            % calibration covariance (N-1 divisor).
            diagnostics = app.Plots.Diagnostics;
            testCase.verifyEqual(diagnostics.X, predictResiduals(t2, d));
            testCase.verifyEqual(diagnostics.Y, predictResiduals(q, d));
            centred = scores - mean(model.XScores, 1);
            mahalanobis = sum((centred / cov(model.XScores)) .* centred, 2);
            testCase.verifyEqual(diagnostics.X, mahalanobis, RelTol=1e-8);
            % Q: the residual of the projection on the span of the loadings.
            Z = d.X - model.Mean;
            P = model.XLoadings;
            residual = Z - Z * (P / (P.' * P)) * P.';
            testCase.verifyEqual(diagnostics.Y, sum(residual.^2, 2), AbsTol=1e-8 * max(diagnostics.Y));

            lines = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksLoading');
            testCase.verifyEqual(sort(vertcat(lines.YData), 1), ...
                sort([model.XLoadings(:, 1).'; model.XLoadings(:, 2).'], 1));
            testCase.verifyEqual(app.Plots.Lower.Header.Title, "Sparse loadings");
            testCase.verifySubstring(app.Plots.Lower.Header.Info, sprintf("%d and %d of %d nonzero", ...
                model.NonzeroLoadings(1), model.NonzeroLoadings(2), p));
            testCase.verifyLessThan(model.NonzeroLoadings(1), p);

            app.showLower("variance");
            lower = app.Plots.Lower;
            testCase.verifyEqual(lower.Bars.YData, 100 * model.ExplainedVarianceRatio(:).', AbsTol=1e-12);
            % Adjusted variance (Shen & Huang 2008): the share of the
            % calibration variance in the projection on the first k loadings.
            Zcal = cal.X - model.Mean;
            cumulative = zeros(1, 3);
            for k = 1:3
                Pk = P(:, 1:k);
                cumulative(k) = sum((Zcal * (Pk / (Pk.' * Pk)) * Pk.').^2, 'all') / sum(Zcal.^2, 'all');
            end
            testCase.verifyEqual(lower.Cumulative.YData, 100 * cumulative, AbsTol=1e-8);
            testCase.verifyEqual(lower.Header.Title, "Adjusted explained variance");
            testCase.verifySubstring(lower.Header.Info, "Shen & Huang 2008");

            code = app.generateCode();
            testCase.verifySubstring(code, "pca = patworks.decomposition.SparsePCA(NumComponents=3, L1Bound=4);");
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(code, d)));

            testCase.verifyError(@() app.setOption("L1Bound", 0.5), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("L1Bound", sqrt(p) + 1), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("Rotation", "varimax"), 'patworks:app:UnknownOption');
        end

        function rotatedAndSparseSettingsComeFromTheForm(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            change(app, 'Method', 'rotatedpca');
            testCase.verifyEqual(app.Method, "rotatedpca");
            testCase.verifyEqual(string(control(app, 'Compute').Enable), "off");
            labels = findall(app.Figure, 'Type', 'uilabel', 'Text', 'Rotated PCs');
            testCase.verifyNumElements(labels, 1);
            change(app, 'option:Rotation', 'equamax');
            testCase.verifyEqual(app.result().PCA.Method, "equamax");
            change(app, 'option:Normalize', true);
            testCase.verifyTrue(app.result().PCA.Normalize);
            change(app, 'Method', 'sparsepca');
            change(app, 'option:L1Bound', 5);
            testCase.verifyEqual(app.result().PCA.L1Bound, 5);
            testCase.verifySubstring(app.generateCode(), "SparsePCA(NumComponents=5, L1Bound=5)");
            % Back to rotated PCA: its settings and fit come back.
            change(app, 'Method', 'rotatedpca');
            testCase.verifyEqual(app.result().PCA, ...
                patworks.decomposition.RotatedPCA(NumComponents=5, Method="equamax", Normalize=true));
        end

        function aRestoreReopensRotatedAndSparsePCA(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="sparsepca", NumComponents=3);
            app.setOption("L1Bound", 6);
            app.showLower("variance");
            app.selectSamples([4 44]);
            r = app.result();
            again = testCase.launch(d, Restore=r.Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Method, "sparsepca");
            testCase.verifyEqual(again.LowerView, "variance");
            testCase.verifyTrue(isequal(withoutRestore(again.result()), withoutRestore(r)));
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(again.generateCode(), d)));

            % A Restore made before rotated and sparse PCA were offered (its
            % settings name UMAP and t-SNE only) opens with their defaults.
            old = testCase.launch(d).result().Restore;
            old.State.Settings = rmfield(old.State.Settings, {'rotatedpca', 'sparsepca'});
            reopened = testCase.launch(d, Restore=old);
            testCase.verifyEqual(reopened.Restored, "state+cache");
            reopened.setMethod("rotatedpca");
            testCase.verifyEqual(reopened.result().PCA, patworks.decomposition.RotatedPCA(NumComponents=5));
        end

        function sparsePCAFollowsTheWidthAfterTheRecipe(testCase)
            % A recipe that keeps 100 of the variables: SparsePCA sees 100,
            % so L1Bound runs from 1 to sqrt(100) = 10 and starts at 5.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            p = cal.NumVariables;
            recipe = patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=1:100)});
            app = testCase.launch(d, Recipe=recipe, Method="sparsepca", NumComponents=3);
            testCase.verifyTrue(app.UseRecipe);
            reference = fit(patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=1:100), ...
                patworks.decomposition.SparsePCA(NumComponents=3, L1Bound=5)}), cal);
            r = app.result();
            testCase.verifyTrue(isequal(r.Fitted, reference));
            testCase.verifyEqual(r.PCA.Steps{end}.L1Bound, 5);
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(app.generateCode(), d, Recipe=recipe)));
            testCase.verifyEqual(control(app, 'option:L1Bound').Limits, [1 10]);
            testCase.verifyError(@() app.setOption("L1Bound", 11), 'patworks:app:OptionValue');

            % Without the recipe every variable: the default and the range follow.
            app.useRecipe(false);
            testCase.verifyEqual(app.result().PCA.L1Bound, max(1, sqrt(p) / 2));
            testCase.verifyEqual(control(app, 'option:L1Bound').Limits, [1 sqrt(p)]);
            app.setOption("L1Bound", 20);
            % The recipe back on: 20 is clamped to 10, and the status says so.
            app.useRecipe(true);
            testCase.verifyTrue(app.UseRecipe);
            testCase.verifyEqual(app.result().PCA.Steps{end}.L1Bound, 10);
            testCase.verifySubstring(app.Status, "L1Bound 20 used as 10");
            testCase.verifyTrue(isequal(withoutRestore(app.result()), ...
                runScript(app.generateCode(), d, Recipe=recipe)));

            % Opened on the PCA scores, switching to sparse PCA works too.
            other = testCase.launch(d, Recipe=recipe);
            other.setMethod("sparsepca");
            testCase.verifyEqual(other.result().PCA.Steps{end}.L1Bound, 5);
        end

        function aRestoreOnNarrowerDataClampsTheL1Bound(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="sparsepca", NumComponents=3);
            app.setOption("L1Bound", 20);
            restore = app.result().Restore;
            % Cut all but the first 100 variables.
            curation = excludeRange(patworks.Curation(), d.Axis(101), d.Axis(end));
            narrow = testCase.launch(d, Curation=curation, Restore=restore);
            testCase.verifyEqual(narrow.Data.NumVariables, 100);
            testCase.verifyEqual(narrow.Restored, "state");
            testCase.verifyEqual(narrow.Method, "sparsepca");
            testCase.verifyEqual(narrow.result().PCA.L1Bound, 10);
            testCase.verifySubstring(narrow.Status, "L1Bound 20 used as 10");
            testCase.verifyTrue(isequal(withoutRestore(narrow.result()), runScript(narrow.generateCode(), d)));
        end

        function gammaIsEditableOnlyForTheGammaRotation(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="rotatedpca");
            gamma = control(app, 'option:Gamma');
            testCase.verifyEqual(string(gamma.Enable), "off");
            steps = app.CanUndo;
            dirty = app.IsDirty;
            testCase.verifyError(@() app.setOption("Gamma", 0.5), 'patworks:app:OptionValue');
            testCase.verifyEqual(app.CanUndo, steps, 'A refused Gamma records no undo step.');
            testCase.verifyEqual(app.IsDirty, dirty);
            app.setOption("Rotation", "gamma");
            testCase.verifyEqual(string(gamma.Enable), "on");
            app.setOption("Gamma", 0.5);
            testCase.verifyEqual(app.result().PCA.Gamma, 0.5);
            % A choice takes one text value.
            testCase.verifyError(@() app.setOption("Rotation", ["varimax" "quartimax"]), ...
                'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption("Rotation", 3), 'patworks:app:OptionValue');
        end

        function workflowNamesTheLatentModelExploreHandedBack(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Method="rotatedpca", NumComponents=3);
            ws = accept(patworks.app.WorkflowState(d), "Explore", app.result());
            testCase.verifySubstring(generateCode(ws), "% Explore: the rotated PCA (RotatedPCA) looked at");
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() closeApp(wb));
            summary = overview(wb).Summary;
            testCase.verifySubstring(summary(2), "Rotated PCA 3 RC");
            app.setMethod("sparsepca");
            ws = accept(patworks.app.WorkflowState(d), "Explore", app.result());
            testCase.verifySubstring(generateCode(ws), "% Explore: the sparse PCA (SparsePCA) looked at");
        end

        function theMapsAreADataDrivenCatalogue(testCase)
            catalogue = patworks.app.Explore.maps();
            testCase.verifyEqual(catalogue.Key, ["pca"; "rotatedpca"; "sparsepca"; "umap"; "tsne"]);
            testCase.verifyEqual(catalogue.Transforms, [true; true; true; true; false]);
            testCase.verifyEqual(catalogue.Explicit, [false; false; false; true; true]);
            testCase.verifyEqual(catalogue.Latent, [true; true; true; false; false]);
            testCase.verifyEqual(catalogue.Options(2), "Rotation, Gamma, Normalize");
            testCase.verifyEqual(catalogue.Options(3), "L1Bound");
            testCase.verifySubstring(catalogue.Options(4), "NumNeighbors");
            testCase.verifyEqual(catalogue.Class(5), "patworks.decomposition.TSNE");
        end

        function scatterInfoLinesStayOverTheirOwnPlot(testCase)
            % Side by side in a 1024x768 window the map and the influence
            % plot are each about 250 px wide (PHASE3_STATUS section 8: the
            % map's info line ran into the influence plot's). No line of
            % their info is longer than Explore.InfoWidth characters
            % (TileHeader.breakInfo: at " · ", inside a part at " → " and
            % at spaces; text beyond Explore.InfoLines lines ends in "…"),
            % so at 1024x768 and 1280x800 each line ends over its own plot
            % (Linux and Windows fonts), and no y-axis exponent sits on
            % them. Two texts that do not fit are cut: a long recipe in one
            % unbreakable part, and t-SNE's "cannot place" with a recipe;
            % the cut is marked and the whole recipe is in the label and
            % tooltip of Apply the recipe. The bold title stays inside the
            % room the layout reserves (its padding was once about 7 pt
            % too tall). Each plot is at least 220 px wide (about 250 px on
            % Linux, 242 px on Windows, 230 px there with the derivative
            % recipe's long y ticks). The window is opened at each size
            % (a hidden window does not reflow when resized; see
            % AppPreprocessingTest).
            d = patworks.datasets.load("beer");
            short = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.SavGol()});
            long = patworks.Pipeline({patworks.preprocessing.PolynomialBaseline(), patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(), patworks.preprocessing.NorrisWilliamsDerivative()});
            setups = {{"sparsepca", {}}, {"pca", {"Recipe", long}}, {"tsne", {"Recipe", short}}};
            width = patworks.app.Explore.InfoWidth;
            count = patworks.app.Explore.InfoLines;
            blank = string(char(160));
            for extent = [1024 768; 1280 800].'
                for s = 1:numel(setups)
                    setup = setups{s};
                    app = testCase.launch(d, setup{2}{:}, Method=setup{1}, NumComponents=3, ...
                        Position=[60 60 extent.']);
                    if setup{1} == "sparsepca"
                        app.setOption("L1Bound", 4);
                    elseif setup{1} == "tsne"
                        app.setOption("MaxIterations", 100);
                        app.setOption("Perplexity", 8);
                        app.compute();
                    end
                    views = [app.Plots.Map, app.Plots.Diagnostics];
                    boxes = settledBoxes([views.Axes]);
                    capture = captureWindow(app.Figure);
                    % A window larger than the screen (1280x800 on the
                    % Windows runner's 1024x768) is clamped there, and its
                    % capture does not match its figure coordinates.
                    screen = get(groot, 'ScreenSize');
                    drawn = all(extent.' <= screen(3:4)) && ...
                        abs(size(capture, 1) - app.Figure.Position(4)) <= 1;
                    where = sprintf(" (%s at %dx%d, plots %.0f and %.0f px wide)", setup{1}, extent, ...
                        boxes(1, 3), boxes(2, 3));
                    for k = 1:2
                        view = views(k);
                        header = view.Header;
                        info = header.InfoText;
                        lines = reshape(string(info.String), 1, []);
                        testCase.verifyNumElements(lines, count, "Reserved info lines" + where);
                        shown = lines(lines ~= blank);
                        [expected, cut] = patworks.app.internal.TileHeader.breakInfo(view.InfoString, count, width);
                        testCase.verifyEqual(shown, expected, "The info line, broken" + where);
                        testCase.verifyEqual(header.Shortened, cut, where);
                        testCase.verifyLessThanOrEqual(max(strlength(shown)), width, ...
                            "Longest info line: " + shown(find(strlength(shown) == max(strlength(shown)), 1)) + where);
                        if cut
                            % Marked, and only a recipe is ever cut: the
                            % whole recipe is beside it in the sidebar.
                            testCase.verifyTrue(endsWith(shown(end), "…"), where);
                            testCase.verifySubstring(view.InfoString, " · after ", where);
                            recipeBox = control(app, 'UseRecipe');
                            steps = extractAfter(view.InfoString, " · after ");
                            testCase.verifySubstring(string(recipeBox.Text), steps, where);
                            testCase.verifySubstring(string(recipeBox.Tooltip), steps, where);
                        else
                            testCase.verifyEqual(infoWords(shown), infoWords(view.InfoString), ...
                                "Every word of the info line is shown" + where);
                        end
                        testCase.verifyGreaterThanOrEqual(boxes(k, 3), 220, "Plot width" + where);
                        box = info.Extent;   % normalized to the axes box
                        right = boxes(k, 1) + (box(1) + box(3)) * boxes(k, 3);
                        testCase.verifyLessThanOrEqual(right, boxes(k, 1) + boxes(k, 3) + 1, ...
                            sprintf("Info line of %s ends at %.0f px, its plot at %.0f px", ...
                            view.Axes.Tag, right, boxes(k, 1) + boxes(k, 3)) + where);
                        testCase.verifyEqual(double(view.Axes.YAxis.Exponent), 0, "No y exponent" + where);
                        testCase.verifyEqual(reshape(string(view.Axes.Subtitle.String), 1, []), ...
                            repmat(" ", 1, count), "Blank subtitle lines reserve the room" + where);
                        % The bold title as drawn (the window's capture):
                        % its top no higher above the axes than the room
                        % the layout reserves over them (TightInset, which
                        % the blank title and subtitle lines make), and its
                        % bottom above the info lines. MATLAB's Extent of
                        % the multi-line title text is no guide here: it
                        % put the top 100 px above the axes, while the
                        % drawn title is about 63 px above.
                        if ~drawn
                            testCase.log(1, "Drawn title not checked: the window is clamped to the screen" + where);
                            continue
                        end
                        [glyphTop, glyphBottom] = titleRows(capture, view.Axes);
                        reserved = topInset(view.Axes);
                        testCase.verifyLessThanOrEqual(glyphTop, reserved + 1, sprintf( ...
                            "Title of %s drawn up to %.0f px above the axes, the reserved room %.0f px", ...
                            view.Axes.Tag, glyphTop, reserved) + where);
                        testCase.verifyGreaterThanOrEqual(glyphBottom, 10 * numel(shown), sprintf( ...
                            "Title of %s drawn down to %.0f px above the axes, over %d info lines", ...
                            view.Axes.Tag, glyphBottom, numel(shown)) + where);
                    end
                    closeApp(app);
                end
            end
        end

        function opensTheBundledDataWithoutInputs(testCase)
            app = patworks.app.Explore(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            testCase.verifyEqual(app.Data.NumSamples, 60);
            testCase.verifySubstring(app.generateCode(), "cal = data.role(""calibration"");");
            testCase.verifyEqual(app.Timings.Properties.VariableNames, ...
                {'Action', 'ComputeMs', 'DrawMs', 'TotalMs', 'UpdateMs'});
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function scatterViewDrawsCohortsKeysAndPrompts(testCase)
            fig = uifigure(Visible="off");
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            view = patworks.app.internal.ScatterView(ax, Title="Map", XLabel="a", YLabel="b", Tag="V");
            testCase.addTeardown(@() delete(view));
            cohort = [repmat("Calibration", 4, 1); "Test"; "Batch 9"];
            view.setPoints((1:6).', (6:-1:1).', cohort, "S" + (1:6).');
            handles = findall(ax, 'Tag', 'PATworksPoints');
            testCase.verifyNumElements(handles, 3);
            testCase.verifyEqual(string(ax.Legend.String), ["Calibration · 4", "Test · 1", "Batch 9 · 1"]);
            view.setKeys(["x", "y"], [1 0 0; 0 1 0]);
            testCase.verifyEqual(string(ax.Legend.String(1:2)), ["x", "y"]);
            view.setColors(repmat([0 0 1], 6, 1));
            testCase.verifyError(@() view.setColors(ones(2, 3)), 'patworks:app:ColorSize');
            testCase.verifyError(@() view.setPoints(1, [1 2], "a"), 'patworks:app:PointsSize');
            testCase.verifyError(@() view.highlight(9), 'patworks:app:PointIndex');
            view.setKeys();
            view.holdLegend(true);
            view.highlight(1);
            testCase.verifyFalse(any(string(ax.Legend.String) == "Selected · S1"));   % held
            view.holdLegend(false);
            testCase.verifyEqual(string(ax.Legend.String(end)), "Selected · S1");
            view.holdLegend(false);   % nothing waiting
            view.highlight([1 2]);
            testCase.verifyEqual(string(ax.Legend.String(end)), "Selected · 2");
            view.setLimitLines(2, NaN, "limits");
            view.setZeroLines(true);
            view.setPrompt("Wait");
            testCase.verifyEqual(string(ax.Visible), "off");
            testCase.verifyEqual(string(findall(ax, 'Tag', 'PATworksLimitX').Visible), "off");
            view.setPrompt("Wait");
            view.setPrompt("");
            testCase.verifyEqual(string(findall(ax, 'Tag', 'PATworksLimitX').Visible), "on");
            testCase.verifyEqual(string(findall(ax, 'Tag', 'PATworksLimitY').Visible), "off");
            view.setLimitCurve([0 1], [0 1], "curve");
            view.setLimitCurve();
            clicked = view.clickAt(1, 6);
            testCase.verifyEqual(clicked, 1);
            testCase.verifyEqual(view.brush([0 2.5], [0 10]), [1 2]);
            view.setTitle("Other");
            view.setInfo("info");
            testCase.verifyEqual(string(ax.Title.String), "Other");
            % The same cohorts again: the objects are reused.
            view.setPoints((1:6).' + 1, (1:6).', cohort);
            testCase.verifyEqual(findall(ax, 'Tag', 'PATworksPoints'), handles);
        end

        function aFittedPCAIsShownAsItIsWithItsOwnNumbers(testCase)
            % Model=: no refit; every number is that of the model given,
            % checked against the PCA algebra written out here.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            cal = d.role("calibration");
            fitted = fit(patworks.decomposition.PCA(NumComponents=4), cal);
            app = testCase.launch(d, Model=fitted);
            testCase.verifyEqual(app.Method, "pca");
            testCase.verifyEqual(app.NumComponents, 4);
            testCase.verifyEqual(app.Confidence, 0.95);
            r = app.result();
            testCase.verifyTrue(isequal(r.Fitted, fitted));
            testCase.verifyEmpty(r.PCA);

            centred = d.X - fitted.Mean;
            scores = centred * fitted.Components.';
            map = app.Plots.Map;
            scale = max(abs(scores), [], 'all');
            testCase.verifyEqual(map.X, scores(:, 1), AbsTol=1e-10 * scale);
            testCase.verifyEqual(map.Y, scores(:, 2), AbsTol=1e-10 * scale);
            testCase.verifySubstring(map.InfoString, "fitted model given (not refitted)");
            summary = control(app, 'Summary');
            testCase.verifyTrue(logical(summary.WordWrap));
            testCase.verifyEqual(summary.Parent.RowHeight{summary.Layout.Row}, ...
                patworks.app.internal.AppTheme.wrappedHeight(summary.Text));
            t2 = sum(scores .^ 2 ./ fitted.ExplainedVariance(:).', 2);
            residual = centred - scores * fitted.Components;
            q = sum(residual .^ 2, 2);
            diagnostics = app.Plots.Diagnostics;
            testCase.verifyEqual(diagnostics.X, t2, AbsTol=1e-9 * max(t2));
            testCase.verifyEqual(diagnostics.Y, q, AbsTol=1e-9 * max(q));
            n = nnz(isCal);
            limits = [findall(diagnostics.Axes, 'Tag', 'PATworksLimitX'), ...
                findall(diagnostics.Axes, 'Tag', 'PATworksLimitY')];
            testCase.verifyEqual([limits.Value], ...
                [hotellingNewLimit(n, 4, 0.95), jacksonMudholkarLimit(residual(isCal, :), cal.X, 0.95)], ...
                RelTol=1e-8);

            code = app.generateCode();
            testCase.verifySubstring(code, "pcaFitted = model;");
            testCase.verifySubstring(code, "pca = [];");
            testCase.verifyFalse(contains(code, "fit(pca"));
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(code, d, Model=fitted)));

            % Nothing that would refit it is offered.
            testCase.verifyEqual(string(control(app, 'Method').Enable), "off");
            testCase.verifyEqual(string(control(app, 'NumComponents').Enable), "off");
            testCase.verifyError(@() app.setNumComponents(3), 'patworks:app:GivenModel');
            testCase.verifyError(@() app.setMethod("sparsepca"), 'patworks:app:GivenModel');
            testCase.verifyError(@() app.setMethod("umap"), 'patworks:app:GivenModel');
            testCase.verifyError(@() app.setOption("L1Bound", 3), 'patworks:app:GivenModel');
            testCase.verifyEqual(app.NumComponents, 4);

            % The limits are the window's: undo, redo, Restore.
            app.setConfidence(0.99);
            testCase.verifyEqual(app.result().T2.PredictionLimit, hotellingNewLimit(n, 4, 0.99), RelTol=1e-8);
            testCase.verifyTrue(isequal(app.result().Fitted, fitted));
            app.undo();
            testCase.verifyEqual(app.Confidence, 0.95);
            app.redo();
            r = app.result();
            again = testCase.launch(d, Model=fitted, Restore=r.Restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Confidence, 0.99);
            testCase.verifyTrue(isequal(withoutRestore(again.result()), withoutRestore(r)));
        end

        function aFittedPipelineKeepsItsPreprocessing(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            pipe = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.decomposition.SparsePCA(NumComponents=3, L1Bound=6)}), cal);
            app = testCase.launch(d, Model=pipe, ModelName="sparseModel");
            testCase.verifyEqual(app.Method, "sparsepca");
            testCase.verifyEqual(app.NumComponents, 3);
            r = app.result();
            testCase.verifyTrue(isequal(r.Fitted, pipe));
            final = pipe.Steps{end};
            prepared = transform(patworks.Pipeline.fromFittedSteps(pipe.Steps(1)), d);
            scores = double(transform(final, prepared));
            testCase.verifyEqual(app.Plots.Map.X, scores(:, 1), AbsTol=1e-10 * max(abs(scores), [], 'all'));
            lines = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksLoading');
            testCase.verifyEqual(sort(vertcat(lines.YData), 1), ...
                sort([final.XLoadings(:, 1).'; final.XLoadings(:, 2).'], 1));
            code = app.generateCode();
            testCase.verifySubstring(code, "pcaFitted = sparseModel;");
            testCase.verifyFalse(contains(code, "recipe"));
            % The path over the component count is defined for PCA only.
            app.selectSamples(3);
            app.showLower("lvpath");
            prompt = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksLowerPrompt');
            testCase.verifyEqual(string(prompt.Visible), "on");
            testCase.verifySubstring(string(prompt.String), "nested");
        end

        function aNestedPipelineIsShownAsTheFlatOne(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            snv = patworks.preprocessing.SNV();
            savgol = patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1);
            pca = patworks.decomposition.PCA(NumComponents=3);
            flat = fit(patworks.Pipeline({snv, savgol, pca}), cal);
            nested = fit(patworks.Pipeline({snv, patworks.Pipeline({savgol, pca})}), cal);
            reference = testCase.launch(d, Model=flat);
            app = testCase.launch(d, Model=nested);
            testCase.verifyEqual(app.Method, "pca");
            testCase.verifyEqual(app.NumComponents, 3);
            for name = ["Map" "Diagnostics"]
                expected = reference.Plots.(name);
                shown = app.Plots.(name);
                testCase.verifyEqual(shown.X, expected.X, 'AbsTol', 1e-12, name);
                testCase.verifyEqual(shown.Y, expected.Y, 'AbsTol', 1e-12, name);
            end
            for lower = ["loadings" "qcontrib" "lvpath"]
                for window = [reference app]
                    window.selectSamples(5);
                    window.showLower(lower);
                end
                testCase.verifyEqual(lowerLines(app), lowerLines(reference), lower);
            end
            r = app.result();
            testCase.verifyEqual(r.T2.PredictionLimit, reference.result().T2.PredictionLimit, RelTol=1e-12);
            testCase.verifyEqual(r.Q.Limit, reference.result().Q.Limit, RelTol=1e-12);
            code = app.generateCode();
            testCase.verifyEqual(code, reference.generateCode());
            testCase.verifyTrue(isequaln(withoutRestore(r), runScript(code, d, Model=nested)));
        end

        function aFittedModelItCannotShowIsRefused(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            pca = fit(patworks.decomposition.PCA(NumComponents=3), cal);
            openWith = @(varargin) patworks.app.Explore(d, varargin{:}, Visible="off");
            testCase.verifyError(@() openWith(Model=patworks.decomposition.PCA(NumComponents=3)), ...
                'patworks:app:NotFitted');
            testCase.verifyError(@() openWith(Model=fit(patworks.regression.PLS(NumComponents=3), cal)), ...
                'patworks:app:ModelType');
            testCase.verifyError(@() openWith(Model=pca, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()})), ...
                'patworks:app:GivenModel');
            testCase.verifyError(@() openWith(Model=pca, NumComponents=4), 'patworks:app:GivenModel');
            testCase.verifyError(@() openWith(Model=pca, Method="umap"), 'patworks:app:GivenModel');
            narrow = fit(patworks.decomposition.PCA(NumComponents=3), cal.X(:, 1:100));
            testCase.verifyError(@() openWith(Model=narrow), 'patworks:app:FeatureMismatch');
            oneComponent = fit(patworks.decomposition.PCA(NumComponents=1), cal);
            testCase.verifyError(@() openWith(Model=oneComponent), 'patworks:app:ComponentCount');
            % NumComponents equal to the model's, and Method="pca", are accepted.
            app = testCase.launch(d, Model=pca, NumComponents=3, Method="pca");
            testCase.verifyTrue(isequal(app.result().Fitted, pca));
        end

        function contributionsSplitQAndT2OverTheVariables(testCase)
            % The Q and T² contributions of the selected sample: the
            % residual and the normalised scores on the orthonormal
            % loadings, whose squares sum to the Q and T² the window shows.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            cal = d.role("calibration");
            app = testCase.launch(d, NumComponents=3);
            lower = app.Plots.Lower;
            app.showLower("qcontrib");
            prompt = findall(lower.Axes, 'Tag', 'PATworksLowerPrompt');
            testCase.verifyEqual(string(prompt.Visible), "on");   % nothing selected yet
            testCase.verifySubstring(string(prompt.String), "Select a sample");
            testCase.verifyEqual(string(lower.Axes.XAxis.Visible), "off");   % no empty frame around it
            testCase.verifyEqual(string(lower.Axes.Box), "off");
            testCase.verifyEqual(string(lower.Axes.Visible), "on", 'It keeps the room for the title.');
            testCase.verifyEqual(lower.Header.Title, "Q contributions");

            row = 45;
            app.selectSamples(row);
            testCase.verifyEqual(string(prompt.Visible), "off");
            testCase.verifyEqual(string(lower.Axes.XAxis.Visible), "on");
            testCase.verifyEqual(string(lower.Axes.Box), "on");
            testCase.verifyFalse(isappdata(lower.Axes, 'PATworksPromptShown'));
            model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
            centred = d.X - model.Mean;
            scores = centred * model.Components.';
            residual = centred - scores * model.Components;
            main = findall(lower.Axes, 'Tag', 'PATworksContribution');
            testCase.verifyEqual(string(main.Visible), "on");
            testCase.verifyEqual(main.XData, d.Axis);
            scale = max(abs(residual(row, :)));
            testCase.verifyEqual(main.YData, residual(row, :), AbsTol=1e-9 * scale);
            testCase.verifyEqual(sum(main.YData .^ 2), app.Plots.Diagnostics.Y(row), RelTol=1e-9);
            band = findall(lower.Axes, 'Tag', 'PATworksContributionBand');
            p = d.NumVariables;
            testCase.verifyEqual(band.YData(1:p), max(abs(residual(isCal, :)), [], 1), ...
                AbsTol=1e-9 * max(abs(residual), [], 'all'));
            testCase.verifySubstring(lower.Header.Info, "patworks.diagnostics.modelContributions");
            code = app.generateCode();
            testCase.verifySubstring(code, ...
                "% patworks.plot.contributions(pcaFitted, data, Row=45, Statistic=""q"", Calibration=cal);");

            change(app, 'LowerView', 't2contrib');
            testCase.verifyEqual(app.LowerView, "t2contrib");
            testCase.verifyEqual(lower.Header.Title, "T² contributions");
            amplitude = (scores ./ sqrt(model.ExplainedVariance(:).')) * model.Components;
            testCase.verifyEqual(main.YData, amplitude(row, :), AbsTol=1e-9 * max(abs(amplitude(row, :))));
            testCase.verifyEqual(sum(main.YData .^ 2), app.Plots.Diagnostics.X(row), RelTol=1e-9);
            testCase.verifySubstring(app.generateCode(), "Statistic=""t2""");

            % Several selected: the first; a view setting, not an edit.
            app.selectSamples([12 45], false);
            testCase.verifyEqual(main.YData, amplitude(12, :), AbsTol=1e-9 * max(abs(amplitude(12, :))));
            testCase.verifySubstring(lower.Header.Info, "first of 2 selected");
            app.showLower("loadings");
            testCase.verifyEqual(string(main.Visible), "off");
            testCase.verifyEqual(lower.Header.Title, "Loadings");
            testCase.verifyEqual(string(lower.Legend.Location), ...
                patworks.plotting.internal.chooseCorner(lower.Axes, BoxSize=[0.3 0.3]));
        end

        function theComponentPathDividesQAndT2ByTheirLimitsAtEachCount(testCase)
            % Q and T² of the selected sample with 1, 2, ..., A components,
            % each over the limit QResiduals and HotellingT2 set with that
            % many components on the calibration rows; written out here.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            cal = d.role("calibration");
            app = testCase.launch(d, NumComponents=4);
            row = find(~isCal, 1) + 3;   % a test row
            app.selectSamples(row);
            app.showLower("lvpath");
            lower = app.Plots.Lower;
            testCase.verifyEqual(lower.Header.Title, "Q and T² by components");
            % The whole explanation, in two lines of the lower plot.
            testCase.verifyFalse(lower.Header.Shortened, lower.Header.Info);
            model = fit(patworks.decomposition.PCA(NumComponents=4), cal);
            for confidence = [0.95 0.99]
                if confidence ~= 0.95
                    app.setConfidence(confidence);
                end
                [qRatio, t2Ratio, qLimit] = pathByHand(model, d.X, cal.X, row, confidence);
                pathQ = findall(lower.Axes, 'Tag', 'PATworksPathQ');
                pathT2 = findall(lower.Axes, 'Tag', 'PATworksPathT2');
                testCase.verifyEqual(pathQ.XData, 1:4);
                testCase.verifyEqual(pathQ.YData, qRatio, RelTol=1e-10);
                testCase.verifyEqual(pathT2.YData, t2Ratio, RelTol=1e-7);
                limit = findall(lower.Axes, 'Tag', 'PATworksPathLimit');
                testCase.verifyEqual(string(limit.DisplayName), sprintf("%g %% limit", 100 * confidence));
                % At A components the limits are those of the influence plot.
                r = app.result();
                testCase.verifyEqual(r.Q.CriticalValue, qLimit(end), RelTol=1e-8);
                testCase.verifyEqual(pathQ.YData(end), app.Plots.Diagnostics.Y(row) / r.Q.CriticalValue, ...
                    RelTol=1e-8);
                testCase.verifyEqual(pathT2.YData(end), app.Plots.Diagnostics.X(row) / r.T2.PredictionLimit, ...
                    RelTol=1e-8);
            end
            testCase.verifySubstring(app.generateCode(), ...
                "% path = patworks.diagnostics.latentDiagnostics(pcaFitted, cal.X, Metadata=cal.metadata(), Confidence=0.99);");
            app.setMethod("rotatedpca");
            prompt = findall(lower.Axes, 'Tag', 'PATworksLowerPrompt');
            testCase.verifyEqual(string(prompt.Visible), "on");
            testCase.verifySubstring(string(prompt.String), "nested");
        end

        function theLowerLegendLeavesTheClearestCorner(testCase)
            % At a fixed upper right it hid the last value: in every view
            % the corner chooseCorner finds clearest, also after a zoom.
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, NumComponents=4);
            app.selectSamples(50);
            lower = app.Plots.Lower;
            clearest = @(varargin) patworks.plotting.internal.chooseCorner(lower.Axes, varargin{:}, BoxSize=[0.3 0.3]);
            for kind = ["lvpath" "qcontrib" "t2contrib" "loadings"]
                app.showLower(kind);
                testCase.verifyEqual(string(lower.Legend.Visible), "on", kind);
                testCase.verifyEqual(string(lower.Legend.Location), clearest(), kind);
                if kind == "lvpath" && startsWith(string(lower.Legend.Location), "north")
                    % Under the legend, not behind it: the limit line.
                    testCase.verifyLessThan((1 - lower.Axes.YLim(1)) / diff(lower.Axes.YLim), 0.98 - 0.3);
                end
            end
            % Variance: the cumulative line ends at the top right, and the
            % first bar fills the lower left corner.
            app.showLower("variance");
            testCase.verifyFalse(ismember(string(lower.Legend.Location), ["northeast" "southwest"]));
            set(lower.Axes, 'XLim', [2.5 4.6], 'YLim', [0 60]);
            drawnow;
            testCase.verifyEqual(string(lower.Legend.Location), clearest('Exclude', "southwest"));
        end

        function thePathMeetsTheHandComputationForFittedAndGivenModels(testCase)
            % The window's own PCA (one SVD for the Q limits of every
            % count) and the same PCA given as Model= (one SVD per count),
            % behind a recipe and on data of rank 3 with noise.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            snv = (d.X - mean(d.X, 2)) ./ std(d.X, 1, 2);
            snvModel = fit(patworks.decomposition.PCA(NumComponents=4), snv(isCal, :));
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            snvGiven = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.decomposition.PCA(NumComponents=4)}), d.role("calibration"));
            stream = RandStream('mt19937ar', 'Seed', 7);
            X = 5 + 3 * randn(stream, 30, 3) * randn(stream, 3, 200) + 1e-3 * randn(stream, 30, 200);
            noisy = fit(patworks.decomposition.PCA(NumComponents=5), X);
            testRow = find(~isCal, 1) + 3;
            cases = { ...
                "own PCA after SNV", {d, 'Recipe', recipe, 'NumComponents', 4}, snvModel, snv, snv(isCal, :), testRow; ...
                "given PCA after SNV", {d, 'Model', snvGiven}, snvModel, snv, snv(isCal, :), testRow; ...
                "own PCA, rank 3", {X, 'NumComponents', 5}, noisy, X, X, 7; ...
                "given PCA, rank 3", {X, 'Model', noisy}, noisy, X, X, 7};
            for k = 1:size(cases, 1)
                [name, inputs, model, input, calInput, row] = cases{k, :};
                app = testCase.launch(inputs{:});
                app.selectSamples(row);
                app.showLower("lvpath");
                for confidence = [0.95 0.99]
                    if confidence ~= 0.95
                        app.setConfidence(confidence);
                    end
                    [qRatio, t2Ratio, qLimit] = pathByHand(model, input, calInput, row, confidence);
                    pathQ = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksPathQ');
                    pathT2 = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksPathT2');
                    testCase.verifyEqual(pathQ.YData, qRatio, name, RelTol=1e-10);
                    testCase.verifyEqual(pathT2.YData, t2Ratio, name, RelTol=1e-7);
                    % The limit drawn at a: that of a PCA of a components.
                    drawn = qRatio .* qLimit ./ pathQ.YData;
                    for a = 1:numel(drawn)
                        alone = fit(patworks.decomposition.PCA(NumComponents=a), calInput);
                        q = fit(patworks.outliers.QResiduals(alone, Confidence=confidence), calInput);
                        testCase.verifyEqual(drawn(a), q.CriticalValue, name, RelTol=1e-10);
                    end
                end
            end
        end

        function thePathOfALargePCAIsTimed(testCase)
            % Logged, not asserted (shared runners): the first component
            % path of the window's own PCA and of the same PCA given.
            stream = RandStream('mt19937ar', 'Seed', 11);
            X = randn(stream, 60, 2000);
            given = fit(patworks.decomposition.PCA(NumComponents=10), X);
            inputs = {{X, 'NumComponents', 10}, {X, 'Model', given}};
            seconds = zeros(1, 2);
            drawn = zeros(2, 10);
            for k = 1:2
                app = testCase.launch(inputs{k}{:});
                app.selectSamples(1);
                started = tic;
                app.showLower("lvpath");
                seconds(k) = toc(started);
                pathQ = findall(app.Plots.Lower.Axes, 'Tag', 'PATworksPathQ');
                testCase.assertNumElements(pathQ.YData, 10);
                drawn(k, :) = pathQ.YData;
            end
            testCase.verifyEqual(drawn(1, :), drawn(2, :), RelTol=1e-10);
            testCase.log(1, sprintf(['Explore, Q and T² by components, 60 x 2000, 10 components: ' ...
                'own PCA %.3f s, given PCA %.3f s'], seconds));
        end

        function dataNamedLikeACurationVariableIsCopied(testCase)
            % The curation lines assign excluded, ids, scan and cut: data of
            % that name is copied before them.
            [X, axisValues, y] = exampleData();
            ids = compose("S%02d", ceil((1:size(X, 1)).' / 2));
            d = patworks.SpectralData(X, Axis=axisValues, Y=y, SampleIDs=ids);
            c = excludeRows(patworks.Curation(), d, 3, Reason="failed scan");   % one of two scans
            c = excludeRange(c, 1480, 1560);   % inside the axis: a column mask
            for name = ["cut", "excluded", "ids", "scan"]
                app = testCase.launch(d, Curation=c, NumComponents=2, VariableName=name);
                app.selectSamples([3 7]);
                code = app.generateCode();
                testCase.verifySubstring(code, name + "Data = " + name + ";");
                % The input Model of runScript is put in the variable ModelName: here the data.
                out = runScript(code, [], Model=d, ModelName=name);
                testCase.verifyTrue(isequal(withoutRestore(app.result()), out), name);
            end
        end

        function theConfidenceIsAnUndoableSettingCarriedEverywhere(testCase)
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            cal = d.role("calibration");
            n = nnz(isCal);
            app = testCase.launch(d, Confidence=0.99);
            testCase.verifyEqual(app.Confidence, 0.99);
            model = fit(patworks.decomposition.PCA(NumComponents=5), cal);
            r = app.result();
            testCase.verifyTrue(isequal(r.Fitted, model));
            testCase.verifyEqual(r.T2.Confidence, 0.99);
            testCase.verifyEqual(r.Q.Confidence, 0.99);
            residual = (cal.X - model.Mean) - (cal.X - model.Mean) * (model.Components.' * model.Components);
            testCase.verifyEqual(r.T2.PredictionLimit, hotellingNewLimit(n, 5, 0.99), RelTol=1e-8);
            testCase.verifyEqual(r.Q.CriticalValue, jacksonMudholkarLimit(residual, cal.X, 0.99), RelTol=1e-7);
            diagnostics = app.Plots.Diagnostics;
            limits = [findall(diagnostics.Axes, 'Tag', 'PATworksLimitX'), ...
                findall(diagnostics.Axes, 'Tag', 'PATworksLimitY')];
            testCase.verifyEqual([limits.Value], [r.T2.PredictionLimit, r.Q.CriticalValue]);
            map = app.Plots.Map;
            testCase.verifyEqual(string(map.Axes.Legend.String(end)), "T² 99 %");
            % The ellipse: every vertex at the 99 % T² limit of 2
            % components, on the mean and covariance of the calibration scores.
            curve = findall(map.Axes, 'Tag', 'PATworksLimitCurve');
            calScores = model.XScores(:, 1:2);
            offsets = [curve.XData(:), curve.YData(:)] - mean(calScores, 1);
            reach = sum((offsets / cov(calScores)) .* offsets, 2);
            testCase.verifyEqual(reach, repmat(hotellingNewLimit(n, 2, 0.99), numel(reach), 1), RelTol=1e-8);

            code = app.generateCode();
            testCase.verifySubstring(code, "t2 = fit(patworks.outliers.HotellingT2(pcaFitted, Confidence=0.99), cal);");
            testCase.verifySubstring(code, "q = fit(patworks.outliers.QResiduals(pcaFitted, Confidence=0.99), cal);");
            testCase.verifySubstring(code, ...
                "% patworks.plot.scores(pcaFitted, data, Components=[1 2], ColorBy=""role"", Confidence=0.99);");
            testCase.verifySubstring(code, ...
                "% patworks.plot.outlierMap(pcaFitted, data, Calibration=cal, ColorBy=""role"", Confidence=0.99);");
            testCase.verifyTrue(isequal(withoutRestore(r), runScript(code, d)));

            % An undoable edit; the control calls the method.
            change(app, 'Confidence', 97.5);
            testCase.verifyEqual(app.Confidence, 0.975);
            testCase.verifyEqual(app.result().T2.PredictionLimit, hotellingNewLimit(n, 5, 0.975), RelTol=1e-8);
            testCase.verifyTrue(isequal(app.result().Fitted, model));   % the model is not refitted
            testCase.verifyTrue(app.IsDirty);
            app.undo();
            testCase.verifyEqual(app.Confidence, 0.99);
            testCase.verifyEqual(control(app, 'Confidence').Value, 99, AbsTol=1e-12);
            app.redo();
            testCase.verifyEqual(app.Confidence, 0.975);

            % Restore carries it; a Restore from before it was a setting opens at 95 %.
            restore = app.result().Restore;
            again = testCase.launch(d, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Confidence, 0.975);
            testCase.verifyTrue(isequal(withoutRestore(again.result()), withoutRestore(app.result())));
            old = restore;
            old.State = rmfield(old.State, 'Confidence');
            before = testCase.launch(d, Restore=old);
            testCase.verifyEqual(before.Confidence, 0.95);
            testCase.verifyTrue(isequal(before.result().T2, fit(patworks.outliers.HotellingT2(model), cal)));

            % Validated, in the constructor and in the method.
            for bad = {1, 0, -0.5, NaN, Inf, 95, "0.9", [0.9 0.95], 0.9i}
                testCase.verifyError(@() patworks.app.Explore(d, Confidence=bad{1}, Visible="off"), ...
                    'patworks:app:Confidence');
                testCase.verifyError(@() app.setConfidence(bad{1}), 'patworks:app:Confidence');
            end
            testCase.verifyEqual(app.Confidence, 0.975);
            testCase.verifyFalse(app.CanRedo);
        end

        function thePathOfAModelFittedOnOtherRowsMeetsTheInfluenceLimits(testCase)
            % A model given as Model= fitted on all 60 rows: T² limits use
            % its 60 training rows (as HotellingT2) at every count, so the
            % path at A meets the influence plot's limits.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            fitted = fit(patworks.decomposition.PCA(NumComponents=4), d);
            testCase.assertEqual(fitted.NumSamples, 60);
            app = testCase.launch(d, Model=fitted);
            row = find(~isCal, 1) + 2;
            app.selectSamples(row);
            app.showLower("lvpath");
            r = app.result();
            testCase.verifyEqual(r.T2.PredictionLimit, hotellingNewLimit(60, 4, 0.95), RelTol=1e-8);
            lower = app.Plots.Lower;
            pathQ = findall(lower.Axes, 'Tag', 'PATworksPathQ');
            pathT2 = findall(lower.Axes, 'Tag', 'PATworksPathT2');
            diagnostics = app.Plots.Diagnostics;
            testCase.verifyEqual(pathT2.YData(end), diagnostics.X(row) / r.T2.PredictionLimit, RelTol=1e-8);
            testCase.verifyEqual(pathQ.YData(end), diagnostics.Y(row) / r.Q.CriticalValue, RelTol=1e-8);
            centred = d.X(row, :) - fitted.Mean;
            for a = 1:4
                t = centred * fitted.Components(1:a, :).';
                t2 = sum(t .^ 2 ./ reshape(fitted.ExplainedVariance(1:a), 1, []));
                testCase.verifyEqual(pathT2.YData(a), t2 / hotellingNewLimit(60, a, 0.95), RelTol=1e-8);
            end
            testCase.verifySubstring(lower.Header.Info, "60 rows the model was fitted on");
            testCase.verifySubstring(lower.Header.Info, nnz(isCal) + " calibration rows");
        end

        function aWhitenedPCAIsDrawnOnTheRawScale(testCase)
            % Points, ellipse and T² on one scale: the raw scores.
            d = patworks.datasets.load("beer");
            isCal = string(d.Samples.Role) == "calibration";
            cal = d.role("calibration");
            fitted = fit(patworks.decomposition.PCA(NumComponents=3, Whiten=true), cal);
            app = testCase.launch(d, Model=fitted);
            raw = (d.X - fitted.Mean) * fitted.Components.';
            map = app.Plots.Map;
            scale = max(abs(raw), [], 'all');
            testCase.verifyEqual(map.X, raw(:, 1), AbsTol=1e-10 * scale);
            testCase.verifyEqual(map.Y, raw(:, 2), AbsTol=1e-10 * scale);
            testCase.verifyEqual(var(map.X(isCal)), fitted.ExplainedVariance(1), RelTol=1e-8);
            curve = findall(map.Axes, 'Tag', 'PATworksLimitCurve');
            calScores = raw(isCal, 1:2);
            offsets = [curve.XData(:), curve.YData(:)] - mean(calScores, 1);
            reach = sum((offsets / cov(calScores)) .* offsets, 2);
            testCase.verifyEqual(reach, repmat(hotellingNewLimit(nnz(isCal), 2, 0.95), numel(reach), 1), ...
                RelTol=1e-6);
            % A point's T² is its squared distance on that scale.
            t2 = sum(raw .^ 2 ./ reshape(fitted.ExplainedVariance, 1, []), 2);
            testCase.verifyEqual(app.Plots.Diagnostics.X, t2, AbsTol=1e-9 * max(t2));
        end

        function theModelNameIsAVariableTheCodeCanRead(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            fitted = fit(patworks.decomposition.PCA(NumComponents=3), cal);
            testCase.verifyError(@() patworks.app.Explore(d, Model=fitted, ModelName="1model", Visible="off"), ...
                'patworks:app:ModelName');
            testCase.verifyError(@() patworks.app.Explore(d, Model=fitted, ModelName="for", Visible="off"), ...
                'patworks:app:ModelName');
            % The name the code reads the data by.
            testCase.verifyError(@() patworks.app.Explore(d, Model=fitted, VariableName="data", ...
                ModelName="data", Visible="off"), 'patworks:app:ModelName');
            testCase.verifyError(@() patworks.app.Explore(d, Model=fitted, VariableName="beer", ...
                ModelName="beer", Visible="off"), 'patworks:app:ModelName');
            [X, ~, y] = exampleData();
            small = fit(patworks.decomposition.PCA(NumComponents=3), X);
            testCase.verifyError(@() patworks.app.Explore(X, y, Model=small, ModelName="y", Visible="off"), ...
                'patworks:app:ModelName');
            % A name the script assigns later: the model is read first.
            for name = ["cal", "t2", "pca", "selectedSamples"]
                app = testCase.launch(d, Model=fitted, ModelName=name);
                code = app.generateCode();
                lines = splitlines(string(code));
                first = find(startsWith(lines, "pcaFitted = " + name + ";"), 1);
                assigned = find(startsWith(lines, name + " = "), 1);
                testCase.verifyLessThan(first, assigned, name);
                out = runScript(code, d, Model=fitted, ModelName=name);
                testCase.verifyTrue(isequal(withoutRestore(app.result()), out), name);
            end
        end

        function theDefaultConfidenceLeavesTheCodeAsItWas(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d);
            testCase.verifyEqual(app.Confidence, 0.95);
            code = app.generateCode();
            testCase.verifyFalse(contains(code, "Confidence"));
            testCase.verifySubstring(code, "t2 = fit(patworks.outliers.HotellingT2(pcaFitted), cal);");
            testCase.verifyEqual(control(app, 'Confidence').Value, 95, AbsTol=1e-12);
            testCase.verifyTrue(any(string(app.Plots.Diagnostics.Axes.Legend.String) == "95 % limits"));
        end
    end

    methods
        function app = launch(testCase, varargin)
            app = patworks.app.Explore(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end
    end
end

function verifyLegendIsClear(testCase, view, note)
    % No sample inside the box of the legend of a ScatterView with linear axes.
    ax = view.Axes;
    box = view.LegendBox;
    where = string(ax.Legend.Location);
    u = (view.X - ax.XLim(1)) / diff(ax.XLim);
    v = (view.Y - ax.YLim(1)) / diff(ax.YLim);
    beside = u <= 0.02 + box(1);
    if endsWith(where, "east")
        beside = u >= 0.98 - box(1);
    end
    level = v <= 0.02 + box(2);
    if startsWith(where, "north")
        level = v >= 0.98 - box(2);
    end
    inView = u >= 0 & u <= 1 & v >= 0 & v <= 1;
    testCase.verifyFalse(any(beside & level & inView), note + ": " + where);
end

function commitAfterSelecting(app)
    app.selectSamples(4);
    app.commit();
end

function out = runScript(code, data, inputs)
    % Run generated code on the names it documents (data, recipe, X, y,
    % axisValues, samples); return what it makes in the shape of result().
    arguments
        code
        data %#ok<INUSA> used by the generated code
        inputs.Recipe = []
        inputs.X = []
        inputs.y = []
        inputs.axisValues = []
        inputs.samples = []
        inputs.Model = []
        inputs.ModelName (1,1) string = "model"
    end
    recipe = inputs.Recipe; %#ok<NASGU>
    X = inputs.X; %#ok<NASGU>
    y = inputs.y; %#ok<NASGU>
    axisValues = inputs.axisValues; %#ok<NASGU>
    samples = inputs.samples; %#ok<NASGU>
    pca = [];
    pcaFitted = [];
    t2 = [];
    q = [];
    map = [];
    selectedSamples = [];
    eval(inputs.ModelName + " = inputs.Model;");   % the model given, by the name the code reads
    eval(code);
    out = struct('PCA', pca, 'Fitted', pcaFitted, 'T2', t2, 'Q', q, 'Map', map, ...
        'Samples', selectedSamples);
end

function values = lowerLines(app)
    % The data of every line of the lower plot, in drawing order.
    lines = findall(app.Plots.Lower.Axes, 'Type', 'line');
    values = cell(numel(lines), 2);
    for k = 1:numel(lines)
        values(k, :) = {lines(k).XData, lines(k).YData};
    end
end

function value = withoutRestore(r)
    % The result without its Restore (the window's own reopening record).
    value = rmfield(r, 'Restore');
end

function [X, axisValues, y, samples] = exampleData()
    % Eighteen smooth spectra in three classes and two batches; no random numbers.
    axisValues = linspace(1100, 2300, 41);
    sample = (1:18).';
    X = (1 + 0.1 * sample) .* exp(-((axisValues - 1500) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.02 * sample + 1e-4 * sin(sample) .* (axisValues - 1100) + ...
        0.05 * mod(sample, 3) .* exp(-((axisValues - 1700) / 60) .^ 2);
    y = 0.5 * sample;
    classes = ["a"; "b"; "c"];
    samples = table(categorical(classes(mod(sample - 1, 3) + 1)), 1 + 0.25 * sample, ...
        'VariableNames', {'Class', 'Batch'});
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
end

function change(app, tag, value)
    % Change a control as a user would: set its value, run its callback.
    target = control(app, tag);
    target.Value = value;
    target.ValueChangedFcn(target, []);
end

function press(button)
    button.ButtonPushedFcn(button, []);
end

function key(app, name, modifiers)
    if nargin < 3
        modifiers = {};
    end
    app.Figure.WindowKeyPressFcn(app.Figure, struct('Key', name, 'Modifier', {modifiers}));
end

function pixels = captureWindow(fig)
    % The window as drawn (exportapp), at one image pixel per figure pixel.
    file = [tempname '.png'];
    cleanup = onCleanup(@() delete(file));
    exportapp(fig, file);
    pixels = imread(file);
    scale = size(pixels, 2) / fig.Position(3);
    if abs(scale - 1) > 0.01
        pixels = pixels(round(1:scale:end), round(1:scale:end), :);
    end
end

function [top, bottom] = titleRows(pixels, ax)
    % Highest and lowest rows of title-coloured (dark) pixels above the
    % axes AX, at its left 60 px, in pixels above the top of its plot box
    % (NaN when none). The muted info text (about 110 of 255) is lighter
    % than the threshold, the title text (about 40) darker.
    box = getpixelposition(ax, true);
    rows = size(pixels, 1);
    axesTop = rows - round(box(2) + box(4)) + 1;          % image row of the box top
    columns = round(box(1)) + (2:60);
    above = (max(1, axesTop - 160):axesTop - 3).';
    band = pixels(above, columns, :);
    dark = any(all(band < 80, 3), 2);
    top = NaN;
    bottom = NaN;
    if any(dark)
        top = axesTop - above(find(dark, 1, 'first'));
        bottom = axesTop - above(find(dark, 1, 'last'));
    end
end

function value = topInset(ax)
    % Room the layout keeps above the plot box of AX for its title and
    % subtitle, in pixels.
    units = ax.Units;
    ax.Units = 'pixels';
    inset = ax.TightInset;
    ax.Units = units;
    value = inset(4);
end

function words = infoWords(lines)
    % The words of info lines, without their separators.
    words = split(strjoin(reshape(string(lines), 1, []), " ")).';
    words = words(~ismember(words, ["·", "→", ""]));
end

function boxes = settledBoxes(axesList)
    % Pixel inner boxes (one row per axes, figure coordinates) once the
    % layout has stopped changing: a hidden window lays out after drawnow
    % returns. An exportapp capture first makes it lay out, as in the app
    % gallery. Waits at most 3 s.
    fig = ancestor(axesList(1), 'figure');
    file = [tempname '.png'];
    exportapp(fig, file);
    delete(file);
    previous = NaN(numel(axesList), 4);
    started = tic;
    while true
        drawnow;
        pause(0.1);
        boxes = zeros(numel(axesList), 4);
        for k = 1:numel(axesList)
            boxes(k, :) = getpixelposition(axesList(k), true);
        end
        if all(abs(boxes - previous) < 0.5, 'all') || toc(started) > 3
            return
        end
        previous = boxes;
    end
end

function recordInto(store, data)
    store(double(store.Count) + 1) = data;
end

function limit = hotellingNewLimit(n, a, confidence)
    % T² limit for a new sample: a(n²-1)/(n(n-a)) F^-1(C; a, n-a), the F
    % quantile from the inverse regularised incomplete beta function.
    x = betaincinv(confidence, a / 2, (n - a) / 2);
    quantile = (n - a) * x / (a * (1 - x));
    limit = a * (n ^ 2 - 1) / (n * (n - a)) * quantile;
end

function limit = jacksonMudholkarLimit(residual, X, confidence)
    % Jackson & Mudholkar (1979) on the covariance eigenvalues of the
    % calibration residuals (eig of the covariance, above 1e-12 of the
    % total variance of X), with the normal quantile from erfcinv.
    covariance = cov(residual);
    values = eig((covariance + covariance.') / 2);
    values = values(values > 1e-12 * sum(var(X, 0, 1)));
    theta = [sum(values), sum(values .^ 2), sum(values .^ 3)];
    h0 = 1 - 2 * theta(1) * theta(3) / (3 * theta(2) ^ 2);
    z = -sqrt(2) * erfcinv(2 * confidence);
    limit = theta(1) * (z * h0 * sqrt(2 * theta(2)) / theta(1) + 1 + ...
        theta(2) * h0 * (h0 - 1) / theta(1) ^ 2) ^ (1 / h0);
end

function [qRatio, t2Ratio, qLimit] = pathByHand(model, X, calX, row, confidence)
    % Q and T² of ROW with the first a components, over the limits of a
    % PCA of a components on the calibration rows, a = 1..A.
    count = size(model.Components, 1);
    n = size(calX, 1);
    qRatio = zeros(1, count);
    t2Ratio = zeros(1, count);
    qLimit = zeros(1, count);
    centred = X - model.Mean;
    calCentred = calX - model.Mean;
    for a = 1:count
        P = model.Components(1:a, :);
        t = centred(row, :) * P.';
        q = sum((centred(row, :) - t * P) .^ 2);
        variances = reshape(model.ExplainedVariance(1:a), 1, []);
        t2 = sum(t .^ 2 ./ variances);
        calResidual = calCentred - calCentred * (P.' * P);
        qLimit(a) = jacksonMudholkarLimit(calResidual, calX, confidence);
        qRatio(a) = q / qLimit(a);
        t2Ratio(a) = t2 / hotellingNewLimit(n, a, confidence);
    end
end

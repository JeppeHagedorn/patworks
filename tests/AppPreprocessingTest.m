classdef AppPreprocessingTest < matlab.unittest.TestCase
    %AppPreprocessingTest - The preprocessing app edits a recipe and hands back what a Pipeline gives
    %   The app is driven through its methods, its controls' callbacks and
    %   its key handler, always with a hidden window. Spectra are compared
    %   with closed forms (SNV, mean centering, column selection) or with a
    %   patworks.Pipeline built independently of the app; result() and the
    %   generated code must agree exactly (isequal).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function opensOnAMatrixWithAnEmptyRecipe(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X);

            testCase.verifyInstanceOf(app, 'patworks.app.internal.AppWindow');
            testCase.verifyClass(app.Figure, 'matlab.ui.Figure');
            testCase.verifyEqual(string(app.Figure.Visible), "off");
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Preprocessing");
            testCase.verifyEqual(app.processed(), X);
            testCase.verifyEmpty(app.Pipeline);
            testCase.verifyEmpty(app.Steps);
            testCase.verifyEqual(app.Selected, 0);
            testCase.verifyEqual(height(app.Timings), 1);
            testCase.verifyEqual(app.Timings.Properties.VariableNames, ...
                {'Action', 'ComputeMs', 'DrawMs', 'TotalMs', 'UpdateMs'});
            testCase.verifyGreaterThan(app.StartupSeconds, 0);
            testCase.verifySubstring(app.generateCode(), "Add a step");
            testCase.verifyEqual(titleOf(app), "Preprocessed spectra");
            % The lower plot asks for a step instead of repeating the raw spectra.
            prompt = control(app, 'ProcessedViewPrompt');
            testCase.verifyEqual(string(prompt.Visible), "on");
            testCase.verifyEqual(string(prompt.String), "Add a step to see the preprocessed spectra");
            testCase.verifyEqual(string(app.Views.Processed.Axes.Visible), "off");
            r = app.result();
            testCase.verifyEmpty(r.Recipe);
            testCase.verifyEmpty(r.Fitted);
            testCase.verifyEqual(r.Processed, X);

            % The legend names the cohort and its size; a matrix is calibration.
            lgd = app.Views.Raw.Axes.Legend;
            testCase.assertNumElements(lgd, 1);
            testCase.verifyEqual(string(lgd.String), "Calibration · 12");
            keys = findall(app.Views.Raw.Axes, 'Tag', 'PATworksCohortKey');
            testCase.assertNumElements(keys, 1);
            testCase.verifyEqual(keys.Color(1:3), [78 121 167] / 255, AbsTol=1e-3);
            testCase.verifyEqual(string(app.Views.Raw.Axes.YLabel.String), "Intensity (a.u.)");
            testCase.verifyEqual(string(control(app, 'Primary').Text), "Use recipe");
            % Within the line budget there is no density view to turn off.
            testCase.verifyEqual(string(control(app, 'AllLines').Visible), "off");

            % The first step replaces the prompt with the spectra.
            app.addStep("MeanCenter");
            testCase.verifyEqual(string(prompt.Visible), "off");
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape((X - mean(X, 1)).', 1, []), AbsTol=1e-12);
            testCase.verifyEqual(string(processedAxes.YLabel.String), "Preprocessed (a.u.)");
        end

        function opensTheBundledSpectraWithoutInputs(testCase)
            app = patworks.app.Preprocessing(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("beer");
            testCase.verifyEqual(app.processed(), d.role("calibration").X);
            % The labels come from the data: beer is Vis-NIR absorbance in nm.
            testCase.verifyEqual(string(app.Views.Raw.Axes.YLabel.String), "Absorbance");
            testCase.verifyEqual(string(app.Views.Processed.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(app.Views.Raw.Axes.XDir), "normal");
            lgd = app.Views.Raw.Axes.Legend;
            testCase.verifyEqual(string(lgd.String), "Calibration · 40");
            app.addStep("SNV");
            testCase.verifySubstring(app.generateCode(), "fit(recipe, cal)");
        end

        function snvMatchesItsClosedForm(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X);

            app.addStep("SNV");

            expected = (X - mean(X, 2)) ./ std(X, 1, 2);
            testCase.verifyEqual(app.processed(), expected, AbsTol=1e-12);
            testCase.verifyEqual(app.processed(0), X);
            testCase.verifyClass(app.Pipeline, 'patworks.Pipeline');
            testCase.verifyTrue(app.Pipeline.IsFitted);
            testCase.verifyEqual(app.Selected, 1);
            testCase.verifyEqual(app.Timings.Action(end), "Added SNV");
            testCase.verifyEqual(app.Status, string(control(app, 'Status').Text));
        end

        function recipeMatchesAnIndependentPipeline(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["MSC", "SavGol", "MeanCenter"]);
            app.setOption(2, "Window", 11);
            app.setOption(2, "Derivative", 2);

            reference = patworks.Pipeline({patworks.preprocessing.MSC(Method="mean"), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=2), ...
                patworks.preprocessing.MeanCenter()});
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);
            % The handed-back pipeline is Pipeline/fit of the same recipe.
            testCase.verifyTrue(isequal(app.Pipeline, fit(reference, X)));
            r = app.result();
            testCase.verifyEqual(r.Recipe, reference);

            % A change to the first step refits every later step.
            app.setOption(1, "Method", "median");
            reference = patworks.Pipeline({patworks.preprocessing.MSC(Method="median"), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=2), ...
                patworks.preprocessing.MeanCenter()});
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);
            testCase.verifyTrue(isequal(app.Pipeline, fit(reference, X)));
            first = fit(patworks.preprocessing.MSC(Method="median"), X);
            testCase.verifyEqual(app.processed(1), transform(first, X), AbsTol=1e-12);
            testCase.verifyEqual(app.Steps(2).Values, struct('Window', 11, 'PolyOrder', 2, 'Derivative', 2));
        end

        function movingAndRemovingStepsKeepsTheRecipeConsistent(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MeanCenter"]);

            app.moveStep(3, -2);
            testCase.verifyEqual([app.Steps.Name], ["MeanCenter", "SNV", "SavGol"]);
            testCase.verifyEqual(app.Selected, 1);
            reference = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)});
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);

            app.moveStep(1, 1);
            testCase.verifyEqual([app.Steps.Name], ["SNV", "MeanCenter", "SavGol"]);
            testCase.verifyEqual(app.Selected, 2);

            app.removeStep(2);
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
            testCase.verifyEqual(app.Selected, 2);
            reference = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(Window=15, PolyOrder=2, Derivative=1)});
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);

            app.addStep("MeanCenter", 1);
            testCase.verifyEqual([app.Steps.Name], ["MeanCenter", "SNV", "SavGol"]);
            testCase.verifyEqual(app.processed(1), X - mean(X, 1), AbsTol=1e-12);

            app.removeStep(3);
            app.removeStep(2);
            app.removeStep(1);
            testCase.verifyEmpty(app.Steps);
            testCase.verifyEqual(app.Selected, 0);
            testCase.verifyEqual(app.processed(), X);
        end

        function undoAndRedoRestoreTheRecipeAndItsSpectra(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol"]);
            testCase.verifyFalse(app.CanUndo, 'Starting steps are the input, not a change.');
            start = app.processed();

            app.setOption(2, "Window", 7);
            app.selectStep(1);   % selecting is not a change
            app.addStep("MeanCenter");
            edited = app.processed();
            app.undo();
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
            testCase.verifyEqual(app.Steps(2).Values.Window, 7);
            app.undo();
            testCase.verifyEqual(app.Steps(2).Values.Window, 15);
            testCase.verifyEqual(app.processed(), start);
            testCase.verifyFalse(app.CanUndo);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(start.', 1, []));

            app.redo();
            app.redo();
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol", "MeanCenter"]);
            testCase.verifyEqual(app.processed(), edited);
            r = app.result();
            testCase.verifyTrue(isequal(app.Pipeline, fit(r.Recipe, X)));
            testCase.verifyEqual(app.Timings.Action(end-1:end), ["Redo"; "Redo"]);
            testCase.verifyTrue(app.IsDirty);
            testCase.verifyTrue(endsWith(string(app.Figure.Name), char(8226)));

            % Undo back to the opening recipe: nothing left to hand back,
            % whichever step is selected.
            app.undo();
            app.undo();
            app.selectStep(1);
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(string(app.Figure.Name), "PATworks | Preprocessing");
        end

        function rejectedChangeLeavesTheRecipeUntouched(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="SavGol");
            before = app.processed();
            logged = height(app.Timings);

            testCase.verifyError(@() app.setOption(1, "PolyOrder", 20), ...
                'patworks:preprocessing:InvalidPolynomialOrder');

            testCase.verifyEqual(app.Steps(1).Values.PolyOrder, 2);
            testCase.verifyEqual(app.processed(), before);
            testCase.verifyEqual(height(app.Timings), logged);
            testCase.verifyFalse(app.CanUndo);
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [X, axisValues, y] = exampleSpectra();
            create = @(varargin) patworks.app.Preprocessing(varargin{:}, Visible="off");
            testCase.verifyError(@() create(X, Steps="Nope"), 'patworks:app:UnknownStep');
            testCase.verifyError(@() create(X, Axis=axisValues(1:5)), 'patworks:app:AxisSize');
            % A SpectralData has its own axis: a second one would make the
            % preview differ from result() and the generated code.
            withAxis = patworks.SpectralData(X, Axis=axisValues);
            testCase.verifyError(@() create(withAxis, Axis=axisValues + 1), 'patworks:app:AxisWithData');
            testCase.verifyError(@() create(X, y(1:3)), 'patworks:app:TargetSize');
            testCase.verifyError(@() create(X(:, 1)), 'patworks:app:TooFewVariables');

            app = testCase.launch(X);
            testCase.verifyError(@() app.addStep("Nope"), 'patworks:app:UnknownStep');
            testCase.verifyError(@() app.addStep("SNV", 3), 'patworks:app:StepIndex');
            testCase.verifyError(@() app.removeStep(1), 'patworks:app:StepIndex');
            testCase.verifyError(@() app.selectStep(4), 'patworks:app:StepIndex');
            testCase.verifyError(@() app.processed(2), 'patworks:app:StepIndex');

            app.addStep("SavGol");
            app.addStep("MSC");
            app.addStep("StandardScaler");
            app.addStep("WhittakerFilter");
            testCase.verifyError(@() app.moveStep(1, -1), 'patworks:app:StepIndex');
            testCase.verifyError(@() app.setOption(1, "Nope", 1), 'patworks:app:UnknownOption');
            testCase.verifyError(@() app.setOption(1, "Window", "wide"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption(2, "Method", "mode"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption(3, "WithStd", "no"), 'patworks:app:OptionValue');
            testCase.verifyError(@() app.setOption(4, "Lambda", 0), 'patworks:app:OptionValue');
            testCase.verifyEqual(numel(app.Steps), 4);
        end

        function controlsEditTheSameRecipe(testCase)
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="SavGol");
            window = control(app, 'option:Window');

            testCase.change(app, 'option:Window', 5);
            testCase.verifyEqual(app.Steps(1).Values.Window, 5);
            testCase.verifyEqual(app.Status, "SavGol Window → 5");
            testCase.verifySubstring(app.generateCode(), "Window=5");
            code = strjoin(reshape(string(control(app, 'Code').Value), 1, []), newline);
            testCase.verifyEqual(code, app.generateCode());
            testCase.verifySubstring(control(app, 'StepList').Items{1}, 'Window 5');
            testCase.verifyTrue(isequal(control(app, 'option:Window'), window), ...
                'An edit updates the settings controls in place.');

            % PolyOrder must stay below Window: the step rejects it, the
            % app reports it and puts the control back.
            testCase.change(app, 'option:PolyOrder', 6);
            testCase.verifyEqual(app.Steps(1).Values.PolyOrder, 2);
            testCase.verifyTrue(startsWith(app.Status, "Not applied"));
            testCase.verifyEqual(control(app, 'option:PolyOrder').Value, 2);
            % ... and shows the reason under the settings, in coral.
            inline = control(app, 'SettingsError');
            testCase.verifyTrue(startsWith(string(inline.Text), "PolyOrder 6 not applied: "), ...
                'The control is back at 2: the text names the refused value.');
            testCase.verifyEqual(inline.FontColor, patworks.app.internal.AppTheme.Error, AbsTol=1e-12);
            testCase.verifyEqual(inline.FontSize, 11);
            testCase.change(app, 'option:PolyOrder', 3);
            testCase.verifyEqual(string(inline.Text), "");

            names = patworks.app.Preprocessing.catalogue().Name;
            testCase.change(app, 'AddStep', find(names == "MSC"));
            testCase.verifyEqual([app.Steps.Name], ["SavGol", "MSC"]);
            testCase.verifyEqual(control(app, 'AddStep').Value, 0);
            testCase.change(app, 'option:Method', 'median');
            testCase.verifyEqual(app.Steps(2).Values.Method, "median");

            testCase.change(app, 'AddStep', find(names == "WhittakerFilter"));
            testCase.change(app, 'option:Lambda', 6);
            testCase.verifyEqual(app.Steps(3).Values.Lambda, 1e6);

            testCase.change(app, 'AddStep', find(names == "StandardScaler"));
            testCase.change(app, 'option:WithStd', false);
            testCase.verifyFalse(app.Steps(4).Values.WithStd);

            testCase.change(app, 'AddStep', find(names == "RangeSelector"));
            testCase.change(app, 'option:Start', 1500);
            testCase.verifyEqual(size(app.processed(), 2), nnz(axisValues >= 1500));

            testCase.change(app, 'StepList', 1);
            testCase.verifyEqual(app.Selected, 1);
            testCase.verifyEqual(string(control(app, 'MoveUp').Enable), "off");
            press(control(app, 'MoveDown'));
            testCase.verifyEqual([app.Steps.Name], ...
                ["MSC", "SavGol", "WhittakerFilter", "StandardScaler", "RangeSelector"]);
            testCase.verifyEqual(app.Selected, 2);
            press(control(app, 'MoveUp'));
            testCase.verifyEqual(app.Selected, 1);
            press(control(app, 'Remove'));
            testCase.verifyEqual([app.Steps.Name], ...
                ["MSC", "WhittakerFilter", "StandardScaler", "RangeSelector"]);

            % Adding from the list puts the step after the selected one.
            app.selectStep(1);
            testCase.change(app, 'AddStep', find(names == "SNV"));
            testCase.verifyEqual([app.Steps.Name], ...
                ["MSC", "SNV", "WhittakerFilter", "StandardScaler", "RangeSelector"]);

            testCase.change(app, 'Preview', true);
            testCase.verifyTrue(app.PreviewSelected);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(2).', 1, []), AbsTol=1e-12);

            press(control(app, 'ResetView'));
            press(control(app, 'CopyCode'));
            testCase.verifyTrue(startsWith(app.Status, ["Code copied", "No clipboard"]));
            testCase.change(app, 'AllLines', true);
            testCase.verifyTrue(app.Views.Processed.AllLines);
            testCase.verifyTrue(app.Views.Raw.AllLines);
        end

        function keysInTheCodePaneLeaveTheRecipe(testCase)
            % Delete in the read-only code pane does not remove the
            % selected step and the arrows do not move the selection;
            % Ctrl+Z still undoes the last edit.
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MeanCenter"]);
            key(app, 'delete');
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
            code = control(app, 'Code');
            try
                app.Figure.CurrentObject = code;
            catch problem
                testCase.assumeFail("CurrentObject cannot be set here: " + string(problem.message));
            end
            testCase.assumeEqual(app.Figure.CurrentObject, code);
            selected = app.Selected;
            for name = ["delete" "backspace" "uparrow" "downarrow" "escape" "return"]
                key(app, char(name));
                testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"], name);
                testCase.verifyEqual(app.Selected, selected, name);
            end
            key(app, 'z', {'control'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol", "MeanCenter"]);
            % Command undoes and redoes there too (an iPad keyboard), and
            % Ctrl+. is Esc: it hides the help and changes nothing else.
            % (Cmd+. is not: MATLAB Online closes the figure on it.)
            key(app, 'z', {'command', 'shift'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
            key(app, 'z', {'command'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol", "MeanCenter"]);
            key(app, 'y', {'command'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
            limits = app.Views.Raw.Axes.XLim;
            key(app, 'equal');   % + is no zoom key
            testCase.verifyEqual(app.Views.Raw.Axes.XLim, limits);
            app.showHelp(true);
            key(app, 'period', {'control'});
            testCase.verifyFalse(app.HelpShown);
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol"]);
        end

        function keysEditTheRecipe(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MeanCenter"]);
            testCase.verifyEqual(app.Selected, 3);
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selected, 2);
            key(app, 'uparrow');
            key(app, 'uparrow');
            testCase.verifyEqual(app.Selected, 1);
            key(app, 'downarrow');
            testCase.verifyEqual(app.Selected, 2);
            key(app, 'delete');
            testCase.verifyEqual([app.Steps.Name], ["SNV", "MeanCenter"]);
            key(app, 'z', {'control'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol", "MeanCenter"]);
            key(app, 'z', {'control', 'shift'});
            testCase.verifyEqual([app.Steps.Name], ["SNV", "MeanCenter"]);
            key(app, 'f1');
            testCase.verifyTrue(app.HelpShown);
            texts = string(get(findall(control(app, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(any(texts == "Remove the selected step"));
        end

        function drawnSpectraFollowTheRecipe(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="SNV");
            [rawAxes, processedAxes] = plotAxes(app);
            expected = (X - mean(X, 2)) ./ std(X, 1, 2);

            % Without colour values every spectrum is in one line object.
            testCase.verifyNumElements(findall(processedAxes, 'Tag', 'PATworksSpectra'), 1);
            testCase.verifyEqual(drawnValues(rawAxes), reshape(X.', 1, []));
            testCase.verifyEqual(drawnValues(processedAxes), reshape(expected.', 1, []), AbsTol=1e-12);
            line = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyEqual(line.XData(1:numel(axisValues)), axisValues);
            testCase.verifyEqual(string(processedAxes.XLabel.String), "Axis value");
            testCase.verifyEqual(string(processedAxes.XLimitMethod), "tight");
            testCase.verifyEmpty(findall(app.Figure, 'Type', 'colorbar'));
            title = string(control(app, 'RawViewTitle').String);
            testCase.verifyEqual(title(1), "Raw spectra");

            % Colour values: at most one line object per colour level and
            % ONE colour bar beside both plots; the key line is grey.
            colored = testCase.launch(X, y, Axis=axisValues, Steps="SNV");
            [~, processedAxes] = plotAxes(colored);
            lines = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyLessThanOrEqual(numel(lines), size(X, 1));
            testCase.verifyGreaterThan(numel(lines), 1);
            testCase.verifyEqual(sort(drawnValues(processedAxes)), sort(reshape(expected, 1, [])), AbsTol=1e-12);
            bars = findall(colored.Figure, 'Type', 'colorbar');
            testCase.assertNumElements(bars, 1);
            testCase.verifyEqual(bars.Limits, [min(y), max(y)]);
            key = findall(processedAxes, 'Tag', 'PATworksCohortKey');
            testCase.verifyEqual(key.Color(1:3), patworks.app.internal.AppTheme.Heading, AbsTol=1e-12);
        end

        function colourValuesMayBeMissingOrConstant(testCase)
            [X, ~, y] = exampleSpectra();
            y(2) = NaN;
            app = testCase.launch(X, y);
            [rawAxes, ~] = plotAxes(app);
            lines = findall(rawAxes, 'Tag', 'PATworksSpectra');
            grey = false;
            for k = 1:numel(lines)
                grey = grey || isequal(lines(k).Color(1:3), [0.6 0.6 0.6]);
            end
            testCase.verifyTrue(grey, 'A spectrum without a value is drawn in grey.');
            testCase.verifyEqual(sort(drawnValues(rawAxes)), sort(reshape(X, 1, [])));

            constant = testCase.launch(X, ones(size(X, 1), 1));
            bar = findall(constant.Figure, 'Type', 'colorbar');
            testCase.verifyEqual(bar.Limits, [0.5 1.5]);
        end

        function aboveTheLineBudgetEditsShowEverySpectrumAsDensity(testCase)
            [X, ~, ~] = exampleSpectra();
            before = numel(timerfindall('Tag', 'PATworksAppIdle'));
            app = testCase.launch(X, Steps="MeanCenter", LineBudget=100, IdleDelay=Inf);
            views = app.Views;
            testCase.verifyEqual(string(control(app, 'AllLines').Visible), "on");
            app.settle();
            testCase.verifyEqual(views.Raw.Mode, "lines");

            app.addStep("SNV");
            testCase.verifyEqual(views.Processed.Mode, "density");
            testCase.verifyEqual(views.Raw.Mode, "lines", ...
                'The raw spectra did not change: that plot stays as it is.');
            testCase.verifyGreaterThanOrEqual(sum(views.Processed.Density.Counts, 'all'), numel(X));
            testCase.verifyLessThanOrEqual(views.Processed.NumVertices, 20 * size(X, 2));
            testCase.verifyEqual(numel(timerfindall('Tag', 'PATworksAppIdle')), before, ...
                'IdleDelay=Inf creates no idle timer.');

            logged = height(app.Timings);
            app.settle();
            % Settling is an update of its own: one Timings row.
            testCase.verifyEqual(height(app.Timings), logged + 1);
            testCase.verifyEqual(app.Timings.Action(end), "Settled: every line drawn");
            testCase.verifyGreaterThan(app.Timings.DrawMs(end), 0);
            app.settle();
            testCase.verifyEqual(height(app.Timings), logged + 1, 'Nothing to settle: no row.');
            % Each update records where its draw time went.
            phases = app.Phases;
            testCase.verifyEqual(phases.Properties.VariableNames, {'Action', 'Phase', 'Ms'});
            added = phases(phases.Action == "Added SNV", :);
            testCase.verifyTrue(all(ismember(["controls", "lower plot: setData", "render (drawnow)"], ...
                added.Phase)));
            centred = X - mean(X, 1);
            expected = (centred - mean(centred, 2)) ./ std(centred, 1, 2);
            testCase.verifyEqual(app.processed(), expected, AbsTol=1e-12);
            [rawAxes, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(expected.', 1, []), AbsTol=1e-12);
            testCase.verifyEqual(drawnValues(rawAxes), reshape(X.', 1, []));

            % "Draw every line while editing" turns the density view off.
            app.showAllLines(true);
            app.removeStep(1);
            testCase.verifyEqual(views.Processed.Mode, "lines");
            testCase.verifyEqual(views.Raw.Mode, "lines");
        end

        function theOnlyPlotNamesItsAxis(testCase)
            % Without a step the raw plot is the only one: it names the
            % axis. With a step the lower plot does, and after undo the raw
            % one again. The empty lower plot has no toolbar button.
            [X, axisValues, ~] = exampleSpectra();
            cal = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm");
            app = testCase.launch(cal);
            waited = tic;
            while app.NavigationPending && toc(waited) < 20
                drawnow;
                pause(0.02);
            end
            testCase.assertFalse(app.NavigationPending);
            [rawAxes, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(rawAxes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(processedAxes.Visible), "off");
            testCase.verifyEqual(string(rawAxes.Toolbar.Visible), "on");
            testCase.verifyEqual(string(processedAxes.Toolbar.Visible), "off");
            app.addStep("SNV");
            testCase.verifyEqual(strlength(string(rawAxes.XLabel.String)), 0);
            testCase.verifyEqual(string(processedAxes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(processedAxes.Toolbar.Visible), "on");
            app.undo();
            testCase.verifyEqual(string(rawAxes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(processedAxes.Toolbar.Visible), "off");
        end

        function theCutsOfTheRawPlotHaveAUnit(testCase)
            % The axis is named under the lower plot only; the legend of
            % the raw plot gives the cuts in its unit all the same.
            [X, axisValues, ~] = exampleSpectra();
            cal = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm");
            app = testCase.launch(cal, Steps="RangeSelector");
            app.setOption(1, "Start", 1500);
            testCase.verifyEqual(size(app.Views.Raw.ShadedRanges), [1 2]);
            entries = string(app.Views.Raw.Axes.Legend.String);
            cut = entries(startsWith(entries, "Cut · "));
            testCase.assertNumElements(cut, 1);
            testCase.verifyTrue(endsWith(cut, " nm"), cut);
        end

        function rangeSelectorKeepsAxisValuesOrIndices(testCase)
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="RangeSelector");
            testCase.verifyEqual(app.processed(), X);
            testCase.verifyEqual(app.Steps.Values, struct('Start', axisValues(1), 'End', axisValues(end)));

            app.setOption(1, "Start", 1500);
            app.setOption(1, "End", 1900);
            kept = axisValues >= 1500 & axisValues <= 1900;
            testCase.verifyEqual(app.processed(), X(:, kept));
            [~, processedAxes] = plotAxes(app);
            line = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyEqual(line.XData(1:nnz(kept)), axisValues(kept));
            testCase.verifyEqual(runRecipe(app.generateCode(), X, axisValues, []), X(:, kept));
            % The raw plot shades what the recipe cuts away.
            below = axisValues(axisValues < 1500);
            above = axisValues(axisValues > 1900);
            testCase.verifyEqual(app.Views.Raw.ShadedRanges, ...
                [min(below), max(below); min(above), max(above)]);
            testCase.verifyEmpty(app.Views.Processed.ShadedRanges);
            app.bypassStep(1);
            testCase.verifyEmpty(app.Views.Raw.ShadedRanges);
            app.bypassStep(1, false);
            testCase.verifyEqual(size(app.Views.Raw.ShadedRanges), [2 2]);

            % Without an axis the positions are indices and End is not kept.
            indexed = testCase.launch(X, Steps="RangeSelector");
            testCase.verifyEqual(indexed.Steps.Values, struct('Start', 1, 'End', size(X, 2) + 1));
            testCase.verifyEqual(indexed.processed(), X);
            indexed.setOption(1, "Start", 3);
            indexed.setOption(1, "End", 11);
            testCase.verifyEqual(indexed.processed(), X(:, 3:10));
            [~, processedAxes] = plotAxes(indexed);
            line = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyEqual(line.XData(1:8), 3:10);
            testCase.verifyEqual(indexed.Views.Raw.ShadedRanges, [1 2; 11 size(X, 2)]);
        end

        function rangeSelectorKeepsEveryVariableOfAnIndexAxis(testCase)
            % On the axis 1:p RangeSelector reads indices (End is the first
            % variable not kept), so a step that keeps everything ends at p+1.
            stream = RandStream('mt19937ar', 'Seed', 3);
            X = rand(stream, 12, 50);
            d = patworks.SpectralData(X);
            testCase.assertEqual(nnz(getSupport(fit(patworks.preprocessing.RangeSelector(), d))), 50);
            app = testCase.launch(d, Steps="RangeSelector");
            testCase.verifyEqual(app.Steps.Values, struct('Start', 1, 'End', 51));
            testCase.verifyEqual(app.processed(), X);
            testCase.verifyEmpty(app.Views.Raw.ShadedRanges);
            testCase.verifyEqual(runRecipe(app.generateCode(), [], [], d), X);

            onAxis = testCase.launch(X, Axis=1:50, Steps="RangeSelector");
            testCase.verifyEqual(onAxis.Steps.Values, struct('Start', 1, 'End', 51));
            testCase.verifyEqual(onAxis.processed(), X);
            testCase.verifyEqual(runRecipe(onAxis.generateCode(), X, 1:50, []), X);

            % An end left empty in a recipe.
            given = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=10)});
            fromRecipe = testCase.launch(d, Recipe=given);
            testCase.verifyEqual(fromRecipe.Steps.Values, struct('Start', 10, 'End', 51));
            testCase.verifyEqual(fromRecipe.processed(), X(:, 10:50));

            % A second Range step: after 1 to 20 the axis is 1:20 again
            % (indices), after 10 to 50 it is not (axis values, End kept).
            app.setOption(1, "End", 21);
            app.addStep("RangeSelector");
            testCase.verifyEqual(app.Steps(2).Values, struct('Start', 1, 'End', 21));
            testCase.verifyEqual(app.processed(), X(:, 1:20));
            fromRecipe.addStep("RangeSelector");
            testCase.verifyEqual(fromRecipe.Steps(2).Values, struct('Start', 10, 'End', 50));
            testCase.verifyEqual(fromRecipe.processed(), X(:, 10:50));
        end

        function oneSidedRangeOfARecipeOnADescendingAxis(testCase)
            % An empty Start is the first stored variable and an empty End
            % the last: on 4000 to 400 a Start of 1800 keeps 1800 to 400.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            axisValues = 4000:-2:400;
            stream = RandStream('mt19937ar', 'Seed', 5);
            X = rand(stream, 20, numel(axisValues));
            context = struct('XAxis', axisValues);
            cases = { ...
                patworks.preprocessing.RangeSelector(Start=1800), 1800, 400, axisValues <= 1800; ...
                patworks.preprocessing.RangeSelector(End=1800), 4000, 1800, axisValues >= 1800; ...
                patworks.preprocessing.RangeSelector(), 400, 4000, true(size(axisValues))};
            widths = [701 1101 1801];
            for k = 1:size(cases, 1)
                [step, first, last, kept] = cases{k, :};
                given = patworks.Pipeline({step});
                app = testCase.launch(X, Axis=axisValues, Recipe=given);
                testCase.verifyEqual(app.Steps.Values, struct('Start', first, 'End', last));
                testCase.verifyEqual(app.processed(), X(:, kept));
                testCase.verifySize(app.processed(), [20, widths(k)]);
                library = transform(fit(given, X, [], Metadata=context), X, Metadata=context);
                testCase.verifyEqual(app.processed(), library);
                recipe = app.result().Recipe;
                testCase.verifyEqual(transform(fit(recipe, X, [], Metadata=context), X, Metadata=context), library);
                testCase.verifyEqual(runRecipe(app.generateCode(), X, axisValues, []), library);

                % From a file: the recipe the window saves, and the one given.
                file = fullfile(folder, sprintf('recipe%d.mat', k));
                app.saveRecipe(file);
                other = testCase.launch(X, Axis=axisValues);
                other.loadRecipe(file);
                testCase.verifyEqual(other.Steps.Values, app.Steps.Values);
                recipe = given; %#ok<NASGU> saved by name
                save(file, 'recipe');
                other.loadRecipe(file);
                testCase.verifyEqual(other.Steps.Values, app.Steps.Values);
                testCase.verifyEqual(other.processed(), library);
            end
        end

        function smallValuesPutTheirScaleInTheLabel(testCase)
            % A derivative-sized scale goes into the y label, not above the axis.
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X * 1e-4, Axis=axisValues, Steps="MeanCenter");
            power = floor(log10(max(abs(app.processed()), [], 'all')));
            testCase.assertLessThanOrEqual(power, -3);
            processedAxes = app.Views.Processed.Axes;
            testCase.verifyEqual(double(processedAxes.YAxis.Exponent), power);
            testCase.verifySubstring(string(processedAxes.YLabel.String), "Preprocessed (×10⁻");
            testCase.verifySubstring(string(processedAxes.YLabel.String), ", a.u.)");
            app.addStep("SNV");
            testCase.verifyEqual(string(processedAxes.YLabel.String), "Preprocessed (a.u.)");
        end

        function resultIsIdenticalToTheGeneratedCode(testCase)
            % Optional-GUI guarantee (GUI_SPEC section 4): eval(generateCode)
            % on the same inputs gives result() exactly.
            [X, axisValues, y] = exampleSpectra();
            steps = ["EMSC", "SavGol", "WhittakerFilter", "ParetoScaler"];

            app = testCase.launch(X, Steps=steps);
            app.setOption(3, "Lambda", 10 ^ 5.5);   % needs 17 digits in the code
            app.setOption(4, "P", 0.3);
            testCase.verifySubstring(app.generateCode(), "import patworks.preprocessing.*");
            testCase.verifySubstring(app.generateCode(), "    ParetoScaler(P=0.3)});");
            testCase.verifySubstring(app.generateCode(), "fit(recipe, Xcal)");
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), X, [], []));

            withAxis = testCase.launch(X, Axis=axisValues, Steps=[steps, "RangeSelector"]);
            withAxis.setOption(5, "Start", 1500);
            testCase.verifySubstring(withAxis.generateCode(), "Metadata=context");
            testCase.verifyEqual(withoutRestore(withAxis.result()), runScript(withAxis.generateCode(), X, axisValues, []));

            cal = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
                Y=y, ResponseNames="API", Name="demo");
            fromData = testCase.launch(cal, Steps=steps);
            testCase.verifySubstring(fromData.generateCode(), "fit(recipe, cal)");
            r = fromData.result();
            testCase.verifyEqual(withoutRestore(r), runScript(fromData.generateCode(), [], [], cal));
            testCase.verifyClass(r.Processed, 'patworks.SpectralData');

            % The caller's variable name, or VariableName, names the data.
            spectra = X;
            named = patworks.app.Preprocessing(spectra, Steps="SNV", Visible="off");
            testCase.addTeardown(@() closeApp(named));
            testCase.verifySubstring(named.generateCode(), "fit(recipe, spectra)");
            renamed = testCase.launch(X, Steps="SNV", VariableName="Xtrain");
            testCase.verifySubstring(renamed.generateCode(), "transform(fitted, Xtrain)");
            % Every line fits the code box.
            testCase.verifyLessThanOrEqual(max(strlength(splitlines(app.generateCode()))), 60);

            % A Test matrix: transformed in the code too, with the axis.
            calRows = 1:8;
            testRows = 9:12;
            withTest = testCase.launch(X(calRows, :), Axis=axisValues, Test=X(testRows, :), ...
                Steps=[steps, "RangeSelector"]);
            withTest.setOption(5, "End", 2000);
            code = withTest.generateCode();
            testCase.verifySubstring(code, "XtestPre = transform(fitted, Xtest, Metadata=context);");
            r = withTest.result();
            testCase.verifyEqual(withoutRestore(r), runScript(code, X(calRows, :), axisValues, [], X(testRows, :)));
            testCase.verifyEqual(size(r.TestProcessed), [numel(testRows), nnz(axisValues <= 2000)]);

            % Bypassed steps, the last one among them: commented out in the code.
            withTest.bypassStep(2);
            withTest.bypassStep(5);
            code = withTest.generateCode();
            testCase.verifySubstring(code, "% Step 2 bypassed (not in the recipe): SavGol(Window=15, PolyOrder=2, Derivative=1)");
            testCase.verifySubstring(code, "% Step 5 bypassed (not in the recipe): RangeSelector(Start=");
            testCase.verifyEqual(withoutRestore(withTest.result()), runScript(code, X(calRows, :), axisValues, [], X(testRows, :)));

            % A SpectralData with test and validation rows, split in the code.
            roles = repmat("calibration", 12, 1);
            roles([3 7]) = "test";
            roles([10 12]) = "validation";
            data = patworks.SpectralData(X, Axis=axisValues, Y=y, Samples=table(roles, 'VariableNames', {'Role'}));
            byRole = testCase.launch(data, Steps=steps);
            code = byRole.generateCode();
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifySubstring(code, "test = data.role([""test"" ""validation""]);");
            testCase.verifySubstring(code, "testPre = transform(fitted, test);");
            r = byRole.result();
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], [], data));
            testCase.verifyEqual(string(r.TestProcessed.Samples.Role), roles([3 7 10 12]));
            % Named cal: the line that replaces cal comes after the one that reads it.
            named = testCase.launch(data, Steps="SNV", VariableName="cal");
            testCase.verifyEqual(withoutRestore(named.result()), runScript(named.generateCode(), [], [], data));

            % Every step bypassed: no recipe, the spectra pass unchanged.
            byRole.bypassStep(1);
            byRole.bypassStep(2);
            byRole.bypassStep(3);
            byRole.bypassStep(4);
            code = byRole.generateCode();
            testCase.verifySubstring(code, "recipe = [];");
            r = byRole.result();
            testCase.verifyEmpty(r.Recipe);
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], [], data));
            testCase.verifyEqual(r.Processed, data.role("calibration"));

            % A recipe given as a Pipeline.
            given = patworks.Pipeline({patworks.preprocessing.MSC(Method="median"), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=3, Derivative=2)});
            started = testCase.launch(X, Axis=axisValues, Recipe=given);
            r = started.result();
            testCase.verifyEqual(r.Recipe, given);
            testCase.verifyEqual(withoutRestore(r), runScript(started.generateCode(), X, axisValues, []));
        end

        function testSpectraAreTransformedWithTheCalibrationFit(testCase)
            % Leak-free: the recipe is fitted on the calibration rows only;
            % the test rows go through the fitted steps, as transform does.
            [X, axisValues, ~] = exampleSpectra();
            Xcal = X(1:8, :);
            Xtest = X(9:12, :);
            app = testCase.launch(Xcal, Axis=axisValues, Test=Xtest, Steps="MeanCenter");
            r = app.result();
            fitted = fit(r.Recipe, Xcal, [], Metadata=struct('XAxis', axisValues));
            testCase.verifyEqual(r.TestProcessed, transform(fitted, Xtest, Metadata=struct('XAxis', axisValues)));
            expected = Xtest - mean(Xcal, 1);
            testCase.verifyEqual(r.TestProcessed, expected, AbsTol=1e-12);
            testCase.verifyEqual(app.processed(), Xcal - mean(Xcal, 1), AbsTol=1e-12);
            % Centred on every row instead, the test rows would differ.
            testCase.verifyGreaterThan(max(abs(r.TestProcessed - (Xtest - mean(X, 1))), [], 'all'), 1e-3);

            % Drawn as their own cohort (orange), named in the legend with its size.
            [rawAxes, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(processedAxes.Legend.String), ["Calibration · 8", "Test · 4"]);
            testCase.verifyEqual(string(rawAxes.Legend.String), ["Calibration · 8", "Test · 4"]);
            orange = validatecolor(patworks.plotting.Style.DatasetColors.test);
            testLine = cohortLine(processedAxes, orange);
            testCase.assertNumElements(testLine, 1);
            testCase.verifyEqual(finiteValues(testLine), reshape(expected.', 1, []), AbsTol=1e-12);
            testCase.verifyEqual(finiteValues(cohortLine(rawAxes, orange)), reshape(Xtest.', 1, []));
            testCase.verifySubstring(control(app, 'Summary').Text, '8 calibration + 4 test spectra');

            % An edit refits on the calibration rows and moves the test rows with it.
            app.addStep("SNV", 1);
            r = app.result();
            testCase.verifyEqual(r.TestProcessed, transform(fit(r.Recipe, Xcal, [], ...
                Metadata=struct('XAxis', axisValues)), Xtest, Metadata=struct('XAxis', axisValues)));
            testCase.verifyEqual(finiteValues(cohortLine(processedAxes, orange)), reshape(r.TestProcessed.', 1, []), ...
                AbsTol=1e-12);

            % Colour values: with two cohorts the window starts by cohort,
            % without markers; by y the cohorts differ by line style.
            [X, ~, y] = exampleSpectra();
            colored = testCase.launch(X(1:8, :), y(1:8), Test=X(9:12, :), TestY=y(9:12), Steps="SNV");
            testCase.verifyEqual(colored.ColorBy, "cohort");
            testCase.verifyEqual(string(control(colored, 'ColorBy').Value), "cohort");
            testCase.verifyEqual(string(control(colored, 'ColorBy').Items), ["Cohort", "y"]);
            bar = findall(colored.Figure, 'Type', 'colorbar');
            testCase.assertNumElements(bar, 1);
            testCase.verifyEqual(string(bar.Visible), "off");
            [~, processedAxes] = plotAxes(colored);
            spectra = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyNumElements(spectra, 2);
            testCase.verifyEqual(unique(string(get(spectra, 'Marker'))), "none");

            testCase.change(colored, 'ColorBy', 'value');
            testCase.verifyEqual(colored.ColorBy, "value");
            testCase.verifyEqual(string(bar.Visible), "on");
            testCase.verifyEqual(bar.Limits, [min(y), max(y)]);
            spectra = findall(processedAxes, 'Tag', 'PATworksSpectra');
            testCase.verifyGreaterThan(numel(spectra), 2);
            testCase.verifyEqual(unique(string(get(spectra, 'Marker'))), "none");
            testCase.verifyEqual(sort(unique(string(get(spectra, 'LineStyle')))), ["-"; "--"]);
            testCase.verifyEqual(sort(drawnValues(processedAxes)), ...
                sort(reshape([colored.processed(); colored.result().TestProcessed], 1, [])), AbsTol=1e-12);
            testCase.verifyFalse(colored.CanUndo, 'Colouring is not a change of the recipe.');
            colored.colorBy("cohort");
            testCase.verifyEqual(string(bar.Visible), "off");
            % No y: only cohort colours.
            testCase.verifyError(@() app.colorBy("value"), 'patworks:app:NoColorValues');
            testCase.verifyEqual(string(control(app, 'ColorBy').Enable), "off");
        end

        function rolesOfSpectralDataAreSplitIntoCohorts(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.launch(d, Steps=["SNV", "SavGol", "MeanCenter"]);
            cal = d.role("calibration");
            test = d.role("test");
            r = app.result();
            testCase.verifyEqual(r.Processed, transform(fit(r.Recipe, cal), cal));
            testCase.verifyEqual(r.TestProcessed, transform(fit(r.Recipe, cal), test));
            testCase.verifyEqual(app.processed(), r.Processed.X, AbsTol=1e-10);
            testCase.verifyEqual(size(app.processed(0)), size(cal.X));
            lgd = app.Views.Processed.Axes.Legend;
            testCase.verifyEqual(string(lgd.String), ["Calibration · 40", "Test · 20"]);
            testCase.verifySubstring(control(app, 'Summary').Text, '40 calibration + 20 test spectra');
            code = app.generateCode();
            testCase.verifySubstring(code, "cal = data.role(""calibration"");");
            testCase.verifySubstring(code, "test = data.role(""test"");");
            testCase.verifyEqual(withoutRestore(r), runScript(code, [], [], [], [], d));
        end

        function rolesMustNameTheCalibrationRows(testCase)
            [X, axisValues, ~] = exampleSpectra();
            create = @(varargin) patworks.app.Preprocessing(varargin{:}, Visible="off");
            roles = repmat("test", 12, 1);
            testCase.verifyError(@() create(patworks.SpectralData(X, Samples=table(roles, ...
                'VariableNames', {'Role'}))), 'patworks:app:NoCalibration');
            roles(1:6) = "calibration";
            roles(7) = "";
            testCase.verifyError(@() create(patworks.SpectralData(X, Samples=table(roles, ...
                'VariableNames', {'Role'}))), 'patworks:app:MissingRole');
            testCase.verifyError(@() create(patworks.SpectralData(X), Test=X), 'patworks:app:TestWithData');
            testCase.verifyError(@() create(X, Test=X(:, 1:5)), 'patworks:app:TestSize');
            testCase.verifyError(@() create(X, TestY=1:3), 'patworks:app:TestSize');
            testCase.verifyError(@() create(X, Test=X, TestY=1:3), 'patworks:app:TestSize');
            % No Role column, or none set: every row is calibration.
            app = testCase.launch(patworks.SpectralData(X, Axis=axisValues), Steps="MeanCenter");
            testCase.verifyEqual(app.processed(), X - mean(X, 1), AbsTol=1e-12);
            testCase.verifyEmpty(app.result().TestProcessed);
        end

        function bypassedStepsAreLeftOutOfTheRecipe(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MeanCenter"]);
            app.bypassStep(2);
            testCase.verifyTrue(app.Steps(2).Bypassed);
            testCase.verifyEqual(app.Selected, 2);
            reference = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
            r = app.result();
            testCase.verifyEqual(r.Recipe, reference);
            testCase.verifyTrue(isequal(app.Pipeline, fit(reference, X)));
            testCase.verifyEqual(app.processed(2), app.processed(1));
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed().', 1, []), AbsTol=1e-12);
            testCase.verifySubstring(control(app, 'StepList').Items{2}, '⊘ SavGol');
            testCase.verifyTrue(control(app, 'Bypass').Value);
            testCase.verifyEqual(string(control(app, 'Bypass').Text), "Restore");
            testCase.verifySubstring(app.generateCode(), ...
                "% Step 2 bypassed (not in the recipe): SavGol(Window=15, PolyOrder=2, Derivative=1)");
            testCase.verifyEqual(titleOf(app), "After all 3 steps (1 bypassed)");
            testCase.verifyEqual(app.Timings.Action(end), "Bypassed SavGol");
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), X, [], []));

            % Undoable, and the control switches it on again.
            app.undo();
            testCase.verifyFalse(app.Steps(2).Bypassed);
            testCase.verifyFalse(control(app, 'Bypass').Value);
            testCase.verifyEqual(string(control(app, 'Bypass').Text), "Bypass");
            app.redo();
            testCase.verifyTrue(app.Steps(2).Bypassed);
            testCase.change(app, 'Bypass', false);
            testCase.verifyFalse(app.Steps(2).Bypassed);
            testCase.verifyEqual(app.Timings.Action(end), "Switched SavGol on again");

            % A bypassed step keeps its settings and can still be edited;
            % only the steps that are on are in the Pipeline.
            app.bypassStep(2);
            app.bypassStep(3);
            app.setOption(2, "Window", 9);
            testCase.verifyEqual(app.Steps(2).Values.Window, 9);
            testCase.verifySubstring(app.generateCode(), "recipe = patworks.Pipeline({ ..." + newline + "    SNV()});");
            testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), X, [], []));

            % Every step off: nothing to fit, the spectra pass unchanged.
            app.bypassStep(1);
            testCase.verifyEmpty(app.Pipeline);
            r = app.result();
            testCase.verifyEmpty(r.Recipe);
            testCase.verifyEqual(r.Processed, X);
            testCase.verifyEqual(app.processed(), X);
            testCase.verifyEqual(withoutRestore(r), runScript(app.generateCode(), X, [], []));
        end

        function recipeOptionStartsFromAPipeline(testCase)
            [X, axisValues, ~] = exampleSpectra();
            given = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.RangeSelector()});
            app = testCase.launch(X, Axis=axisValues, Recipe=given);
            testCase.verifyEqual([app.Steps.Name], ["SNV", "SavGol", "RangeSelector"]);
            testCase.verifyEqual(app.Steps(2).Values, struct('Window', 11, 'PolyOrder', 2, 'Derivative', 1));
            % An empty range keeps every variable: the app writes the axis ends.
            testCase.verifyEqual(app.Steps(3).Values, struct('Start', axisValues(1), 'End', axisValues(end)));
            testCase.verifyEqual(app.Selected, 3);
            testCase.verifyFalse(app.CanUndo, 'The starting recipe is the input, not a change.');
            context = struct('XAxis', axisValues);
            testCase.verifyEqual(app.processed(), ...
                transform(fit(given, X, [], Metadata=context), X, Metadata=context), AbsTol=1e-12);

            create = @(varargin) patworks.app.Preprocessing(X, varargin{:}, Visible="off");
            withModel = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.verifyError(@() create(Recipe=withModel), 'patworks:app:UnsupportedStep');
            padded = patworks.Pipeline({patworks.preprocessing.SavGol(Window=11, PolyOrder=2, ...
                PaddingMode="mirror")});
            testCase.verifyError(@() create(Recipe=padded), 'patworks:app:UnsupportedStep');
            testCase.verifyError(@() create(Recipe=fit(given, X)), 'patworks:app:FittedRecipe');
            testCase.verifyError(@() create(Recipe=given, Steps="SNV"), 'patworks:app:RecipeAndSteps');
            testCase.verifyError(@() create(Recipe="SNV"), 'patworks:app:RecipeType');
        end

        function recipesAreSavedAndLoaded(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol"]);
            app.setOption(2, "Window", 9);
            file = fullfile(folder, 'recipe.mat');
            app.saveRecipe(file);
            saved = load(file);
            testCase.verifyEqual(fieldnames(saved), {'recipe'});
            testCase.verifyEqual(saved.recipe, app.result().Recipe);
            testCase.verifyFalse(saved.recipe.IsFitted);

            other = testCase.launch(X, Steps="MeanCenter");
            other.loadRecipe(file);
            testCase.verifyEqual([other.Steps.Name], ["SNV", "SavGol"]);
            testCase.verifyEqual(other.Steps(2).Values.Window, 9);
            testCase.verifyEqual(other.result().Recipe, saved.recipe);
            testCase.verifyEqual(other.Timings.Action(end), "Loaded the recipe recipe.mat");
            testCase.verifyTrue(isequal(other.Pipeline, app.Pipeline));
            % One change: undo brings the old recipe back.
            other.undo();
            testCase.verifyEqual([other.Steps.Name], "MeanCenter");
            testCase.verifyNumElements(findall(app.Figure, 'Tag', 'SaveRecipe'), 1);
            testCase.verifyNumElements(findall(app.Figure, 'Tag', 'LoadRecipe'), 1);

            empty = testCase.launch(X);
            testCase.verifyError(@() empty.saveRecipe(fullfile(folder, 'none.mat')), 'patworks:app:EmptyRecipe');
            testCase.verifyError(@() empty.loadRecipe(fullfile(folder, 'missing.mat')), 'patworks:app:RecipeFile');
            something = 1; %#ok<NASGU>
            save(fullfile(folder, 'other.mat'), 'something');
            testCase.verifyError(@() empty.loadRecipe(fullfile(folder, 'other.mat')), 'patworks:app:RecipeFile');
            testCase.verifyEmpty(empty.Steps);
        end

        function clickingASpectrumNamesItInBothPlots(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X(1:8, :), y(1:8), Axis=axisValues, Test=X(9:12, :), ...
                TestY=y(9:12), Steps="SNV");
            % A click exactly on spectrum 10 (the second test spectrum).
            app.Views.Raw.clickAt(axisValues(30), X(10, 30));
            testCase.verifyEqual(app.Highlighted, 10);
            testCase.verifyEqual(app.Views.Raw.Highlighted, 10);
            testCase.verifyEqual(app.Views.Processed.Highlighted, 10);
            testCase.verifyEqual(app.Status, "Test 2 · test row 2 · y = 5");
            testCase.verifyFalse(app.CanUndo, 'Marking a spectrum is not a change.');
            % Marks survive an edit; Esc clears them.
            app.addStep("MeanCenter");
            testCase.verifyEqual(app.Views.Processed.Highlighted, 10);
            key(app, 'escape');
            testCase.verifyEqual(app.Highlighted, 0);
            testCase.verifyEmpty(app.Views.Raw.Highlighted);
            testCase.verifyEmpty(app.Views.Processed.Highlighted);
            app.highlightSpectrum(3);
            testCase.verifyEqual(app.Status, "Spectrum 3 · row 3 · y = 1.5");
            testCase.verifyError(@() app.highlightSpectrum(13), 'patworks:app:SpectrumIndex');

            % A SpectralData: the sample's name, its row and its role.
            d = patworks.datasets.load("beer");
            beer = testCase.launch(d, Steps="SNV");
            beer.highlightSpectrum(45);
            ids = string(d.Samples.SampleID);
            testCase.verifyTrue(startsWith(beer.Status, ids(45) + " · row 45 · Test"), beer.Status);
            key(beer, 'f1');
            texts = string(get(findall(control(beer, 'HelpPanel'), 'Type', 'uilabel'), 'Text'));
            testCase.verifyTrue(any(texts == "Name the spectrum, mark it in both plots (Esc clears)"));
            testCase.verifyTrue(any(texts == "Spectra before or after the selected step"));
        end

        function theMarkStaysOnItsOwnRows(testCase)
            % The marked spectrum is a row number: a Restore takes it back
            % on the same data only.
            cal = patworks.datasets.load("beer").role("calibration");
            app = testCase.launch(cal, Steps="SNV");
            app.highlightSpectrum(5);
            restore = app.result().Restore;
            other = testCase.launch(cal.rows([1 3:40]), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual([other.Steps.Name], "SNV");
            testCase.verifyEqual(other.Highlighted, 0);
            testCase.verifyEmpty(other.Views.Raw.Highlighted);
            same = testCase.launch(cal, Restore=restore);
            testCase.verifyEqual(same.Restored, "state+cache");
            testCase.verifyEqual(same.Highlighted, 5);
        end

        function beforeAndAfterTheSelectedStep(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol"]);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(control(app, 'Compare').Enable), "off");
            app.selectStep(2);
            app.previewBefore(true);
            testCase.verifyTrue(app.PreviewSelected);
            testCase.verifyTrue(app.PreviewBefore);
            testCase.verifyEqual(titleOf(app), "Before step 2 of 2: SavGol");
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(1).', 1, []), AbsTol=1e-12);
            testCase.verifyEqual(string(control(app, 'Compare').Value), "Before");
            testCase.verifyEqual(string(control(app, 'Compare').Enable), "on");

            testCase.change(app, 'Compare', 'After');
            testCase.verifyFalse(app.PreviewBefore);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(2).', 1, []), AbsTol=1e-12);
            key(app, 'b');
            testCase.verifyTrue(app.PreviewBefore);
            app.selectStep(1);
            testCase.verifyEqual(titleOf(app), "Before step 1 of 2: SNV");
            testCase.verifyEqual(drawnValues(processedAxes), reshape(X.', 1, []));
            app.previewSelected(false);
            testCase.verifyFalse(app.PreviewBefore);
            testCase.verifyEqual(titleOf(app), "After both steps");
            testCase.verifyEqual(string(control(app, 'Compare').Enable), "off");
        end

        function settingsFormsOfTheRecipeAreBuiltAtOpen(testCase)
            % Selecting a step of the starting recipe only switches forms.
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MSC"]);
            testCase.verifyEqual(app.Selected, 3);
            for name = ["SNV", "SavGol", "MSC"]
                testCase.verifyNumElements(findall(app.Figure, 'Tag', "Settings:" + name), 1, name);
            end
            testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'Settings:MSC').Visible), "on");
            testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'Settings:SavGol').Visible), "off");
            testCase.verifyEqual(height(app.Timings), 1);
        end

        function useRecipeFiresCommitted(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="SNV");
            app.addStep("MeanCenter");
            testCase.verifyTrue(app.IsDirty);
            received = containers.Map('KeyType', 'double', 'ValueType', 'any');
            listener = event.listener(app, 'Committed', @(~, data) recordInto(received, data));
            testCase.addTeardown(@() delete(listener));
            press(control(app, 'Primary'));
            testCase.assertEqual(double(received.Count), 1);
            data = received(1);
            testCase.verifyTrue(isequal(data.Result, app.result()));
            testCase.verifyFalse(app.IsDirty);
            testCase.verifyEqual(app.Status, ...
                "Handed back the recipe SNV → MeanCenter. result(app) returns it.");
        end

        function pickReturnsTheRecipeWithoutBlockingTests(testCase)
            [X, ~, ~] = exampleSpectra();
            previous = patworks.app.internal.AppWindow.pickHook(@(app) useAfterAdding(app, "SNV"));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(previous));
            r = patworks.app.Preprocessing.pick(X, Visible="off");
            testCase.verifyEqual(r.Processed, (X - mean(X, 2)) ./ std(X, 1, 2), AbsTol=1e-12);
            testCase.verifyClass(r.Recipe, 'patworks.Pipeline');

            patworks.app.internal.AppWindow.pickHook(@(app) close(app));
            testCase.verifyEqual(patworks.app.Preprocessing.pick(X, Visible="off"), []);
        end

        function selectingStepsReusesTheirSettingsForms(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol", "MSC", "SavGol"]);
            form = findall(app.Figure, 'Tag', 'SettingsForm');
            testCase.assertNumElements(form, 1);
            app.selectStep(2);
            window = control(app, 'option:Window');
            testCase.assertNumElements(window, 1);
            app.selectStep(3);
            app.selectStep(1);
            app.selectStep(4);
            % One form per kind of step, built once: the controls are the same.
            testCase.verifyNumElements(findall(app.Figure, 'Tag', 'option:Window'), 1);
            testCase.verifyTrue(isequal(control(app, 'option:Window'), window));
            testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'Settings:SavGol').Visible), "on");
            testCase.verifyEqual(string(findall(app.Figure, 'Tag', 'Settings:MSC').Visible), "off");
            testCase.verifyEqual(app.Status, "Step 4: SavGol");
            app.setOption(4, "Window", 9);
            app.selectStep(2);
            testCase.verifyEqual(window.Value, 15, 'The shared form shows the values of the selected step.');
            app.selectStep(4);
            testCase.verifyEqual(window.Value, 9);

            % Only the form shown takes height: a short form after a tall
            % one leaves no gap (each form has a row; the others are 0).
            area = findobj(form.Children, 'flat', 'Type', 'uigridlayout');
            testCase.assertNumElements(area, 1);
            savgol = findall(app.Figure, 'Tag', 'Settings:SavGol');
            testCase.verifyEqual(area.RowHeight{savgol.Layout.Row}, 'fit');
            testCase.verifyEqual(nnz(cellfun(@(h) isequal(h, 0), area.RowHeight)), ...
                numel(area.RowHeight) - 1);
            app.selectStep(3);
            msc = findall(app.Figure, 'Tag', 'Settings:MSC');
            testCase.verifyEqual(area.RowHeight{msc.Layout.Row}, 'fit');
            testCase.verifyEqual(area.RowHeight{savgol.Layout.Row}, 0);
            app.selectStep(0);
            testCase.verifyEqual(area.RowHeight{1}, 'fit', 'The empty text has row 1.');
            testCase.verifyEqual(area.RowHeight{msc.Layout.Row}, 0);
        end

        function idleCoordinatorSettlesTheWindowOnce(testCase)
            % The one test with the real timer, with a short delay.
            [X, ~, ~] = exampleSpectra();
            idle = @() timerfindall('Tag', 'PATworksAppIdle');
            before = numel(idle());
            app = testCase.launch(X, Steps="MeanCenter", LineBudget=100, IdleDelay=0.05);
            testCase.verifyEqual(app.IdleDelay, 0.05);
            testCase.verifyEqual(numel(idle()), before + 1, 'One timer for the window.');
            waitForLines(app);
            testCase.verifyEqual(app.Views.Raw.Mode, "lines");
            testCase.verifyEqual(app.Views.Processed.Mode, "lines");
            % The timer leaves the rendering to MATLAB: its row has none.
            row = app.Timings(find(app.Timings.Action == "Settled: every line drawn", 1, 'last'), :);
            testCase.verifyEqual(row.DrawMs, row.UpdateMs);

            app.addStep("SNV");
            testCase.verifyEqual(app.Views.Processed.Mode, "density");
            testCase.verifyEqual(app.Views.Raw.Mode, "lines");
            testCase.verifyEqual(numel(idle()), before + 1, 'Still one timer after more edits.');
            waitForLines(app);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed().', 1, []), AbsTol=1e-12);

            close(app);
            testCase.verifyEqual(numel(idle()), before, 'Closing deletes the timer.');
        end

        function timersWaitForAnExportToEnd(testCase)
            % A timer that draws while MATLAB exports a window can stop
            % MATLAB for good, so it waits. saveas below is a stand-in that
            % only pauses: the timers know an export by its name.
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="MeanCenter", LineBudget=100, IdleDelay=0.05);
            testCase.assertFalse(patworks.app.internal.isDrawing());
            waitForLines(app);
            app.addStep("SNV");
            duringExport = saveas(@() app.Views.Processed.Mode);
            testCase.verifyEqual(duringExport, "density", 'Nothing is drawn during an export.');
            waitForLines(app);
            testCase.verifyEqual(app.Views.Processed.Mode, "lines", 'The timer tries again after it.');

            other = testCase.launch(X, Steps="MeanCenter");
            if other.NavigationPending
                testCase.verifyTrue(saveas(@() other.NavigationPending));
            end
            waited = tic;
            while other.NavigationPending && toc(waited) < 20
                pause(0.05);
            end
            testCase.verifyFalse(other.NavigationPending);
        end

        function timersWaitForALegend(testCase)
            % MATLAB also runs timers inside legend, on whichever window it
            % works: every window waits. legend below is a stand-in that
            % only asks, inside a timer, and pauses.
            answers = containers.Map('KeyType', 'double', 'ValueType', 'any');
            ask = @() recordInto(answers, patworks.app.internal.isDrawing());
            asks = timer('StartDelay', 0.2, 'TimerFcn', @(~, ~) ask());
            testCase.addTeardown(@() delete(asks));
            start(asks);
            legend(@() []);
            testCase.assertEqual(double(answers.Count), 1);
            testCase.verifyTrue(answers(1), 'In legend.');
            start(asks);
            pause(0.6);
            testCase.assertEqual(double(answers.Count), 2);
            testCase.verifyFalse(answers(2), 'In other code.');
        end

        function timersWaitForAnotherWindow(testCase)
            % The idle timer of one window, due while another one works: a
            % layout then stopped MATLAB for good, inside the drawnow of
            % the other window (Linux).
            [X, ~, ~] = exampleSpectra();
            other = testCase.launch(X, Steps="MeanCenter");
            modes = containers.Map('KeyType', 'double', 'ValueType', 'any');
            app = testCase.launch(X, Steps="MeanCenter", LineBudget=100, IdleDelay=0.05);
            waitForLines(app);
            listener = event.listener(other, 'Committed', ...
                @(~, ~) pauseAndRecordMode(modes, app));
            testCase.addTeardown(@() delete(listener));
            app.addStep("SNV");
            other.commit();
            testCase.assertEqual(double(modes.Count), 1);
            testCase.verifyEqual(modes(1), "density", ...
                'Nothing is drawn while the other window works.');
            waitForLines(app);
            testCase.verifyEqual(app.Views.Processed.Mode, "lines", 'The timer tries again after it.');
        end

        function theIdleTimerWaitsForTheEndOfCode(testCase)
            % A drawnow in someone's script is not on the call stack, so
            % the timer draws only when no code runs, or in a uiwait.
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="MeanCenter", LineBudget=100, IdleDelay=0.05);
            waitForLines(app);
            testCase.assertEqual(app.Views.Processed.Mode, "lines", 'It draws in a uiwait.');
            app.addStep("SNV");
            pause(1.2);
            testCase.verifyEqual(app.Views.Processed.Mode, "density", 'This test is running.');
            app.settle();
            testCase.verifyEqual(app.Views.Processed.Mode, "lines", 'settle draws at once.');
        end

        function aTimerRestsAfterSomethingWasDrawn(testCase)
            fig = figure(Visible='off');
            testCase.addTeardown(@() delete(fig));
            answers = containers.Map('KeyType', 'double', 'ValueType', 'any');
            asks = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.2, 'TasksToExecute', 6, ...
                'TimerFcn', @(~, ~) recordInto(answers, patworks.app.internal.isResting()));
            testCase.addTeardown(@() delete(asks));
            letTimersRun(fig, 0.1);      % the first uiwait may take a while
            patworks.app.internal.isResting("drawn");
            start(asks);
            letTimersRun(fig, 4);
            testCase.assertEqual(double(answers.Count), 6);
            testCase.verifyFalse(answers(1), 'MATLAB may still be rendering it.');
            testCase.verifyTrue(answers(6));
        end

        function colouringHoldsTheIdleTimer(testCase)
            % colorBy draws both plots before refreshView: the idle timer,
            % due in the middle of it, must not draw them as well.
            [X, ~, y] = exampleSpectra();
            app = testCase.launch(X, y, Steps="MeanCenter", LineBudget=100, IdleDelay=0.3);
            waitForLines(app);
            app.addStep("SNV");
            settled = @() nnz(app.Timings.Action == "Settled: every line drawn");
            before = settled();
            other = "value";
            if app.ColorBy == "value"
                other = "cohort";
            end
            % The density view needs another legend: MATLAB deletes this one.
            calls = containers.Map('KeyType', 'double', 'ValueType', 'any');
            app.Views.Raw.Axes.Legend.DeleteFcn = @(~, ~) pauseAndRecord(calls);
            app.colorBy(other);
            testCase.verifyEqual(settled(), before);
            testCase.verifyEqual(app.Views.Raw.Mode, "density");
            testCase.verifyEqual(app.Views.Processed.Mode, "density");
            testCase.verifyEqual(double(calls.Count), 1, 'The timer was due during colorBy.');
            waitForLines(app);
            testCase.verifyEqual(app.Views.Raw.Mode, "lines");
            testCase.verifyEqual(app.Views.Processed.Mode, "lines");
        end

        function aPromptLeavesNothingToSettle(testCase)
            % Undoing the only step hides the lower plot in its density
            % view: the idle timer must not start again and again for it.
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, LineBudget=100, IdleDelay=0.05);
            app.addStep("SNV");
            app.undo();
            testCase.assertEqual(app.Views.Processed.Mode, "density");
            waited = tic;
            while app.Views.Raw.Mode == "density" && toc(waited) < 10
                letTimersRun(app.Figure, 0.1);
            end
            testCase.assertEqual(app.Views.Raw.Mode, "lines");
            logged = height(app.Timings);
            letTimersRun(app.Figure, 1);
            app.settle();
            testCase.verifyEqual(height(app.Timings), logged, 'Nothing to settle: no row.');
            app.addStep("SNV");      % the spectra come back, and settle
            waitForLines(app);
            testCase.verifyEqual(app.Views.Processed.Mode, "lines");
        end

        function plotsFollowTheWindowSize(testCase)
            % Both plots are tiles of one tiledlayout: their x axes line up
            % and they fill the plot area at any window size; the colour
            % bar sits in the east tile, beside both.
            %
            % This is not a resize test. Setting Figure.Position on a hidden
            % window does not reflow its grid in CI (the pane kept the
            % uipanel default width, 260 px), so, as the gallery does, the
            % window is opened at each size. Resizing a visible window is an
            % owner check on a real display (docs/design/REVIEW_LOOP.md).
            [X, axisValues, y] = exampleSpectra();
            for extent = [1024 768; 1280 800].'
                app = testCase.launch(X, y, Axis=axisValues, Steps="SNV", Position=[60 60 extent.']);
                stack = findall(app.Figure, 'Type', 'tiledlayout');
                testCase.assertNumElements(stack, 1);
                testCase.verifyEqual(stack.GridSize, [2 1]);
                testCase.verifySameHandle(app.Views.Raw.Axes.Parent, stack);
                testCase.verifySameHandle(app.Views.Processed.Axes.Parent, stack);
                bar = findall(app.Figure, 'Type', 'colorbar');
                testCase.assertNumElements(bar, 1);
                testCase.verifyEqual(string(bar.Layout.Tile), "east");
                testCase.verifyEqual(app.Views.Raw.Axes.CLim, app.Views.Processed.Axes.CLim);
                pane = findall(app.Figure, 'Tag', 'PlotArea');
                testCase.assertNumElements(pane, 1);
                [box, area] = settledWidths(app.Views.Raw.Axes, pane);
                actual = round(app.Figure.Position(3:4));
                where = sprintf(' (opened at %dx%d, window %dx%d; plot box %.0f px, pane %.0f px)', ...
                    extent, actual, box(3), area(3));
                % The pane has been laid out: it is the window less the
                % sidebar, not a default-sized panel.
                testCase.assertGreaterThan(area(3), 0.5 * (actual(1) - patworks.app.internal.AppTheme.SidebarWidth), ...
                    "Plot pane laid out" + where);
                raw = app.Views.Raw.Axes.InnerPosition;
                processed = app.Views.Processed.Axes.InnerPosition;
                testCase.verifyEqual(processed([1 3]), raw([1 3]), ...
                    "x axes aligned" + where, AbsTol=1e-6);
                % No wide empty gutters: in pixels, the plot box takes most
                % of the pane beside the sidebar (about 0.76 at 1024 wide
                % with the colour bar in the screenshots; the old
                % pixel-gutter layout gave about 0.45).
                testCase.verifyGreaterThan(box(3) / area(3), 0.6, "Plot width / pane width" + where);
                % MATLAB's own axes toolbar is on in both plots (iPad check
                % of 2026-12-13): it floats over the plot and takes no
                % room, so the checks above hold.
                testCase.verifyEqual(string(app.Views.Raw.Axes.Toolbar.Visible), "on");
                testCase.verifyEqual(string(app.Views.Processed.Axes.Toolbar.Visible), "on");
                closeApp(app);
            end
        end

        function panningOnePlotMovesTheOther(testCase)
            % Without linkaxes: a pan or zoom (manual limits) in one plot
            % shows the same range in the other; reset gives both back
            % their automatic limits.
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="SNV");
            [rawAxes, processedAxes] = plotAxes(app);
            zoomed = axisValues([10 40]);
            rawAxes.XLim = zoomed;
            rawAxes.XAxis.LimitsChangedFcn(rawAxes.XAxis, struct('NewLimits', zoomed));
            testCase.verifyEqual(processedAxes.XLim, zoomed);
            testCase.verifyEqual(string(processedAxes.XLimMode), "manual");
            other = axisValues([20 50]);
            processedAxes.XLim = other;
            processedAxes.XAxis.LimitsChangedFcn(processedAxes.XAxis, struct('NewLimits', other));
            testCase.verifyEqual(rawAxes.XLim, other);
            app.resetView();
            testCase.verifyEqual(string(rawAxes.XLimMode), "auto");
            testCase.verifyEqual(string(processedAxes.XLimMode), "auto");
        end

        function windowOpensAtTheGivenPosition(testCase)
            app = testCase.launch(exampleSpectra(), Position=[40 30 900 640]);
            testCase.verifyEqual(app.Figure.Position, [40 30 900 640]);
            testCase.verifyError(@() patworks.app.Preprocessing(Position=[0 0 -1 5], Visible="off"), ...
                'patworks:app:Position');
        end

        function aLongSummaryWrapsAndIsNeverCut(testCase)
            % The data summary wraps in a row tall enough for every line:
            % a long name and the counts are both there, never cut.
            [X, axisValues] = exampleSpectra();
            name = strjoin(repmat("Long process batch name", 1, 6), " ");
            data = patworks.SpectralData(X, Axis=axisValues, Name=name);
            app = testCase.launch(data, Steps="SNV");
            label = control(app, 'Summary');
            testCase.verifyEqual(string(label.WordWrap), "on");
            testCase.verifySubstring(string(label.Text), name);
            testCase.verifySubstring(string(label.Text), "12 spectra × 61 variables");
            % 143 characters of name at most about 50 a line (308 px of
            % sidebar), and the counts on their own line: at least four
            % lines of 12 pt text (about 16 px each).
            grid = label.Parent;
            testCase.verifyGreaterThanOrEqual(grid.RowHeight{label.Layout.Row}, 4 * 16);
            % A short summary keeps one control row.
            short = testCase.launch(exampleSpectra(), Steps="SNV");
            label = control(short, 'Summary');
            testCase.verifyEqual(label.Parent.RowHeight{label.Layout.Row}, ...
                patworks.app.internal.AppTheme.RowHeight);
        end

        function spectralDataSuppliesAxisColourAndName(testCase)
            [X, axisValues, y] = exampleSpectra();
            cal = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
                Y=y, ResponseNames="API", Name="demo");
            app = testCase.launch(cal, Steps="SNV");

            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(processedAxes.XLabel.String), "Wavelength (nm)");
            scale = findall(app.Figure, 'Type', 'colorbar');
            testCase.assertNumElements(scale, 1);
            testCase.verifyEqual(string(scale.Label.String), "API");
            % Roles name the cohorts; without them the data is calibration.
            withRoles = patworks.datasets.load("beer");
            both = testCase.launch(withRoles, Steps="SNV");
            lgd = both.Views.Processed.Axes.Legend;
            testCase.verifyEqual(string(lgd.String), ["Calibration · 40", "Test · 20"]);
            testCase.verifySubstring(control(app, 'Summary').Text, 'demo');
            testCase.verifySubstring(control(app, 'Summary').Text, '12 spectra');
        end

        function everyCatalogueStepRuns(testCase)
            [X, axisValues, ~] = exampleSpectra();
            steps = patworks.app.Preprocessing.catalogue();
            testCase.verifyEqual(steps.Properties.VariableNames, {'Name', 'Group', 'Class', 'Options'});
            testCase.verifyEqual(height(steps), 15);
            testCase.verifyEqual(steps.Options(steps.Name == "SavGol"), "Window, PolyOrder, Derivative");
            testCase.verifyEqual(steps.Options(steps.Name == "SNV"), "");
            app = testCase.launch(X, Axis=axisValues);
            for k = 1:height(steps)
                testCase.verifyEqual(exist(steps.Class(k), 'class'), 8, steps.Class(k));
                app.addStep(steps.Name(k));
                testCase.verifyEqual(size(app.processed()), size(X), steps.Name(k));
                testCase.verifyTrue(all(isfinite(app.processed()), 'all'), steps.Name(k));
                testCase.verifyEqual(string(class(app.Pipeline.Steps{1})), steps.Class(k));
                testCase.verifyEqual(withoutRestore(app.result()), runScript(app.generateCode(), X, axisValues, []), ...
                    steps.Name(k));
                app.removeStep(1);
            end
        end

        function previewShowsTheSelectedStep(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol"]);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(titleOf(app), "After both steps");

            app.previewSelected(true);
            app.selectStep(1);
            testCase.verifyEqual(titleOf(app), "After step 1 of 2: SNV");
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(1).', 1, []), AbsTol=1e-12);
            testCase.verifyTrue(control(app, 'Preview').Value);

            app.selectStep(0);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed().', 1, []), AbsTol=1e-12);
            testCase.verifyEmpty(control(app, 'StepList').Value);
            testCase.verifyEqual(string(control(app, 'Remove').Enable), "off");

            app.previewSelected(false);
            app.removeStep(2);
            testCase.verifyEqual(titleOf(app), "After SNV");
        end

        function closingTheWindowEndsTheAppAndItsTimers(testCase)
            [X, ~, ~] = exampleSpectra();
            idle = @() numel(timerfindall('Tag', 'PATworksAppIdle'));
            before = idle();
            app = testCase.launch(X, Steps="SNV", LineBudget=100);
            app.addStep("MeanCenter");
            testCase.verifyGreaterThan(idle(), before);
            expected = app.result();
            code = app.generateCode();
            window = app.Figure;
            window.CloseRequestFcn(window, []);
            testCase.verifyFalse(isvalid(window));
            testCase.verifyEqual(idle(), before, 'Closing leaves no timer behind.');
            % The app stays for its result and code (owner: r = app.result()
            % after closing); changes need the window.
            testCase.assertTrue(isvalid(app));
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(app.generateCode(), code);
            testCase.verifyEqual([app.Steps.Name], ["SNV", "MeanCenter"], 'The steps stay readable.');
            testCase.verifyError(@() app.addStep("SNV"), 'patworks:app:Closed');
            testCase.verifyError(@() app.colorBy("cohort"), 'patworks:app:Closed');
            testCase.verifyError(@() app.previewSelected(true), 'patworks:app:Closed');
            testCase.verifyError(@() app.showAllLines(true), 'patworks:app:Closed');
            testCase.verifyError(@() app.undo(), 'patworks:app:Closed');
            testCase.verifyEqual(app.result(), expected);
            testCase.verifyEqual(idle(), before);

            % A window deleted behind the app's back leaves the recipe usable.
            headless = testCase.launch(X, LineBudget=100);
            delete(headless.Figure);
            testCase.verifyEqual(idle(), before);
            headless.addStep("MeanCenter");
            headless.resetView();
            headless.showAllLines(true);
            testCase.verifyEqual(headless.processed(), X - mean(X, 1), AbsTol=1e-12);
            testCase.verifyEqual(headless.Timings.Action(end), "Every line drawn while editing");
            testCase.verifyEqual(idle(), before);
        end

        function benchmarkReportsEveryScenario(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [report, data, drawing] = benchmarkPreprocessingApp(NumSpectra=30, NumVariables=120, ...
                LineBudget=1000, Repeats=2, Visible="off", Folder=folder);

            testCase.verifyEqual(report.Properties.VariableNames, ...
                {'View', 'Scenario', 'Edits', 'ComputeMs', 'DrawMs', 'TotalMs', 'WorstMs'});
            testCase.verifyEqual(unique(report.View, 'stable').', ["density", "lines"]);
            testCase.verifyEqual(report.Scenario(1:7).', ["startup", "edit last step", ...
                "edit first step", "add and remove", "select and preview", "select step", "undo and redo"]);
            testCase.verifyEqual(report.Edits(1:7).', [1 2 2 4 2 2 4]);
            testCase.verifyTrue(all(isfinite(report{:, 4:7}), 'all'));
            testCase.verifyGreaterThanOrEqual(report.WorstMs, report.TotalMs);
            testCase.verifyEqual([data.NumSamples, data.NumVariables], [30 120]);
            testCase.verifyTrue(isfile(fullfile(folder, 'benchmarkPreprocessingApp.csv')));

            % Drawing cost: lines, the density view, the switch, a quarter of the points.
            testCase.verifyEqual(drawing.Change.', ["nothing", "title label", "lines", ...
                "density", "density to lines", "lines, 1 point in 4"]);
            testCase.verifyEqual(drawing.Vertices(3), 30 * 120);
            testCase.verifyLessThanOrEqual(drawing.Vertices(4), 20 * 120);
            testCase.verifyEqual(drawing.Vertices(5), 30 * 120);
            testCase.verifyEqual(drawing.Vertices(6), 30 * numel(1:4:120));
            testCase.verifyTrue(all(isfinite(drawing.DrawMs) & drawing.DrawMs >= 0));
            testCase.verifyTrue(isfile(fullfile(folder, 'benchmarkPreprocessingAppDrawing.csv')));
        end

        function spikeScaleTimingsAreRecorded(testCase)
            % 500 x 2000 with a hidden window: the compute times are real,
            % the draw times are a lower bound. Printed for the CI log and
            % saved with a screenshot (when the session can take one).
            root = fileparts(fileparts(mfilename('fullpath')));
            folder = fullfile(root, 'artifacts');
            profile = getenv('PATWORKS_CI_PROFILE');
            if ~isempty(profile)
                folder = fullfile(folder, 'ci', profile);
            end
            report = benchmarkPreprocessingApp(Repeats=5, Visible="off", Folder=folder, Screenshot=true);
            testCase.verifyEqual(height(report), 14);
            testCase.verifyTrue(all(report.TotalMs >= 0));
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.app.Preprocessing(varargin{:}, Visible="off");
            testCase.addTeardown(@() closeApp(app));
        end

        function change(testCase, app, tag, value)
            % Change a control as a user would: set its value, run its callback.
            target = control(app, tag);
            testCase.assertNumElements(target, 1, "No control tagged " + tag);
            target.Value = value;
            target.ValueChangedFcn(target, []);
        end
    end
end

function [X, axisValues, y] = exampleSpectra()
    % Twelve smooth spectra with scatter, offset and slope; no random numbers.
    axisValues = linspace(1100, 2300, 61);
    sample = (1:12).';
    X = (1 + 0.1 * sample) .* exp(-((axisValues - 1500) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.02 * sample + 1e-4 * sin(sample) .* (axisValues - 1100);
    y = 0.5 * sample;
end

function closeApp(app)
    if isvalid(app)
        delete(app);
    end
end

function target = control(app, tag)
    target = findall(app.Figure, 'Tag', tag);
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

function recordInto(store, data)
    store(double(store.Count) + 1) = data;
end

function text = titleOf(app)
    text = app.Views.Processed.TitleString;
end

function [rawAxes, processedAxes] = plotAxes(app)
    rawAxes = app.Views.Raw.Axes;
    processedAxes = app.Views.Processed.Axes;
end

function [box, pane] = settledWidths(ax, holder)
    % Pixel inner box of AX and pixel position of the pane HOLDER once the
    % layout has stopped changing: a hidden window lays out asynchronously,
    % after drawnow returns. An exportapp capture first makes the window lay
    % out, as in the gallery. Waits at most 3 s.
    layOut(ancestor(holder, 'figure'));
    previous = [NaN NaN];
    started = tic;
    while true
        drawnow;
        pause(0.1);
        units = ax.Units;
        ax.Units = 'pixels';
        box = ax.InnerPosition;
        ax.Units = units;
        pane = getpixelposition(holder, true);
        current = [box(3), pane(3)];
        if all(abs(current - previous) < 0.5) || toc(started) > 3
            return
        end
        previous = current;
    end
end

function layOut(fig)
    % Capture the window once (and discard the image) so that a hidden
    % window computes its layout.
    file = [tempname '.png'];
    cleanup = onCleanup(@() deleteIfThere(file));
    exportapp(fig, file);
    clear cleanup
end

function deleteIfThere(file)
    if isfile(file)
        delete(file);
    end
end

function useAfterAdding(app, name)
    app.addStep(name);
    app.commit();
end

function value = saveas(read)
    % Stands in for an export: long enough for every timer to fire.
    pause(0.6);
    value = read();
end

function value = legend(read)
    % Stands in for MATLAB's legend, which this file does not call.
    pause(0.6);
    value = read();
end

function pauseAndRecord(calls)
    pause(0.6);
    calls(double(calls.Count) + 1) = true;
end

function pauseAndRecordMode(modes, app)
    pause(0.6);
    modes(double(modes.Count) + 1) = app.Views.Processed.Mode;
end

function waitForLines(app)
    deadline = tic;
    while (app.Views.Raw.Mode == "density" || app.Views.Processed.Mode == "density") && toc(deadline) < 10
        letTimersRun(app.Figure, 0.1);
    end
end

function values = drawnValues(ax)
    % Vertices of the spectrum line objects, without the NaN separators.
    lines = findall(ax, 'Tag', 'PATworksSpectra');
    values = zeros(1, 0);
    for k = numel(lines):-1:1
        y = lines(k).YData;
        values = [values, y(~isnan(y))]; %#ok<AGROW>
    end
end

function out = runRecipe(code, Xcal, axisValues, cal) %#ok<INUSD>
    % Run generated code on the names it documents; return the spectra.
    Xpre = [];
    pre = [];
    eval(code);
    out = Xpre;
    if isa(pre, 'patworks.SpectralData')
        out = pre.X;
    elseif ~isempty(pre)
        out = pre;
    end
end

function out = runScript(code, Xcal, axisValues, cal, Xtest, data) %#ok<INUSD>
    % Run generated code on the names it documents (Xcal, axisValues, cal,
    % Xtest, data); return what it makes in the shape of result().
    if nargin < 5
        Xtest = []; %#ok<NASGU>
    end
    if nargin < 6
        data = []; %#ok<NASGU>
    end
    Xpre = [];
    pre = [];
    XtestPre = [];
    testPre = [];
    eval(code);
    processedOut = Xpre;
    if ~isempty(pre)
        processedOut = pre;
    end
    testOut = XtestPre;
    if ~isempty(testPre)
        testOut = testPre;
    end
    out = struct('Recipe', recipe, 'Fitted', fitted, 'Processed', processedOut, 'TestProcessed', testOut);
end

function value = withoutRestore(r)
    % The result without its Restore (the window's own reopening record).
    value = rmfield(r, 'Restore');
end

function line = cohortLine(ax, color)
    % The spectrum line object drawn in COLOR (one per cohort without colour values).
    lines = findall(ax, 'Tag', 'PATworksSpectra');
    keep = false(size(lines));
    for k = 1:numel(lines)
        keep(k) = max(abs(lines(k).Color(1:3) - color)) < 1e-3;
    end
    line = lines(keep);
end

function values = finiteValues(line)
    y = line.YData;
    values = y(~isnan(y));
end

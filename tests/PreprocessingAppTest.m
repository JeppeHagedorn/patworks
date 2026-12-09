classdef PreprocessingAppTest < matlab.unittest.TestCase
    %PreprocessingAppTest - The preprocessing app edits a recipe and shows what a Pipeline gives
    %   The app is driven through its methods and through the callbacks of
    %   its controls, always with a hidden window. Spectra are compared with
    %   closed forms (SNV, mean centering, column selection) or with a
    %   patworks.Pipeline built independently of the app.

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

            testCase.verifyClass(app.Figure, 'matlab.ui.Figure');
            testCase.verifyEqual(string(app.Figure.Visible), "off");
            testCase.verifyEqual(app.processed(), X);
            testCase.verifyEmpty(app.Pipeline);
            testCase.verifyEmpty(app.Steps);
            testCase.verifyEqual(app.Selected, 0);
            testCase.verifyEqual(app.NumShown, size(X, 1));
            testCase.verifyEqual(height(app.Timings), 1);
            testCase.verifyEqual(app.Timings.Properties.VariableNames, ...
                {'Action', 'Step', 'ComputeMs', 'DrawMs', 'TotalMs'});
            testCase.verifyGreaterThan(app.StartupSeconds, 0);
            testCase.verifySubstring(app.generateCode(), "Add a step");
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(processedAxes.Title.String), "No steps yet: raw spectra");
            testCase.verifyEqual(drawnValues(processedAxes), reshape(X.', 1, []));

            % One legend entry names the cohort (calibration spectra: Train).
            lgd = findall(app.Figure, 'Type', 'legend');
            testCase.assertNumElements(lgd, 1);
            testCase.verifyEqual(string(lgd.String), "Train");
            key = findall(app.Figure, 'Tag', 'PATworksCohortKey');
            testCase.assertNumElements(key, 1);
            testCase.verifyEqual(key.Color(1:3), [78 121 167] / 255, AbsTol=1e-3);
        end

        function opensTheBundledSpectraWithoutInputs(testCase)
            app = patworks.inspector.PreprocessingApp(Visible="off");
            testCase.addTeardown(@() closeApp(app));
            d = patworks.datasets.load("beer");
            testCase.verifyEqual(app.processed(), d.role("calibration").X);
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
            testCase.verifyEqual(app.Timings.Action(end), "add SNV");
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
            testCase.verifyEqual(transform(app.Pipeline, X), app.processed(), AbsTol=1e-12);

            % A change to the first step refits every later step.
            app.setOption(1, "Method", "median");
            reference = patworks.Pipeline({patworks.preprocessing.MSC(Method="median"), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=2), ...
                patworks.preprocessing.MeanCenter()});
            testCase.verifyEqual(app.processed(), transform(fit(reference, X), X), AbsTol=1e-12);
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
        end

        function invalidRequestsHaveIdentifiers(testCase)
            [X, axisValues, y] = exampleSpectra();
            create = @(varargin) patworks.inspector.PreprocessingApp(varargin{:}, Visible="off");
            testCase.verifyError(@() create(X, Steps="Nope"), 'patworks:inspector:UnknownStep');
            testCase.verifyError(@() create(X, Axis=axisValues(1:5)), 'patworks:inspector:AxisSize');
            testCase.verifyError(@() create(X, y(1:3)), 'patworks:inspector:TargetSize');
            testCase.verifyError(@() create(X(:, 1)), 'patworks:inspector:TooFewVariables');

            app = testCase.launch(X);
            testCase.verifyError(@() app.addStep("Nope"), 'patworks:inspector:UnknownStep');
            testCase.verifyError(@() app.addStep("SNV", 3), 'patworks:inspector:StepIndex');
            testCase.verifyError(@() app.removeStep(1), 'patworks:inspector:StepIndex');
            testCase.verifyError(@() app.selectStep(4), 'patworks:inspector:StepIndex');
            testCase.verifyError(@() app.processed(2), 'patworks:inspector:StepIndex');

            app.addStep("SavGol");
            app.addStep("MSC");
            app.addStep("StandardScaler");
            app.addStep("WhittakerFilter");
            testCase.verifyError(@() app.moveStep(1, -1), 'patworks:inspector:StepIndex');
            testCase.verifyError(@() app.setOption(1, "Nope", 1), 'patworks:inspector:UnknownOption');
            testCase.verifyError(@() app.setOption(1, "Window", "wide"), 'patworks:inspector:OptionValue');
            testCase.verifyError(@() app.setOption(2, "Method", "mode"), 'patworks:inspector:OptionValue');
            testCase.verifyError(@() app.setOption(3, "WithStd", "no"), 'patworks:inspector:OptionValue');
            testCase.verifyError(@() app.setOption(4, "Lambda", 0), 'patworks:inspector:OptionValue');
            testCase.verifyEqual(numel(app.Steps), 4);
        end

        function controlsEditTheSameRecipe(testCase)
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="SavGol");

            testCase.change(app, 'option:Window', 5);
            testCase.verifyEqual(app.Steps(1).Values.Window, 5);
            testCase.verifySubstring(app.generateCode(), "Window=5");
            code = strjoin(reshape(string(control(app, 'Code').Value), 1, []), newline);
            testCase.verifyEqual(code, app.generateCode());
            testCase.verifySubstring(control(app, 'StepList').Items{1}, 'Window 5');

            % PolyOrder must stay below Window: the step rejects it, the
            % app reports it and puts the control back.
            testCase.change(app, 'option:PolyOrder', 6);
            testCase.verifyEqual(app.Steps(1).Values.PolyOrder, 2);
            testCase.verifyTrue(startsWith(app.Status, "Not applied"));
            testCase.verifyEqual(control(app, 'option:PolyOrder').Value, 2);

            names = patworks.inspector.PreprocessingApp.catalogue().Name;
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

            testCase.change(app, 'Preview', true);
            testCase.verifyTrue(app.PreviewSelected);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(1).', 1, []), AbsTol=1e-12);

            press(control(app, 'ResetView'));
            press(control(app, 'CopyCode'));
            testCase.verifyTrue(startsWith(app.Status, ["Code copied", "No clipboard"]));
        end

        function drawnSpectraFollowTheRecipe(testCase)
            [X, axisValues, y] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues, Steps="SNV");
            [rawAxes, processedAxes] = plotAxes(app);
            expected = (X - mean(X, 2)) ./ std(X, 1, 2);

            % Without colour values every spectrum is in one line object.
            testCase.verifyNumElements(findall(processedAxes, 'Type', 'line'), 1);
            testCase.verifyEqual(drawnValues(rawAxes), reshape(X.', 1, []));
            testCase.verifyEqual(drawnValues(processedAxes), reshape(expected.', 1, []), AbsTol=1e-12);
            line = findall(processedAxes, 'Type', 'line');
            testCase.verifyEqual(line.XData(1:numel(axisValues)), axisValues);
            testCase.verifyEqual(string(processedAxes.XLabel.String), "Axis value");
            testCase.verifyEqual(string(processedAxes.XLimitMethod), "tight");
            testCase.verifyEmpty(findall(app.Figure, 'Type', 'colorbar'));

            % Colour values: at most one line object per colour level.
            colored = testCase.launch(X, y, Axis=axisValues, Steps="SNV");
            [~, processedAxes] = plotAxes(colored);
            lines = findall(processedAxes, 'Type', 'line');
            testCase.verifyLessThanOrEqual(numel(lines), size(X, 1));
            testCase.verifyGreaterThan(numel(lines), 1);
            testCase.verifyEqual(sort(drawnValues(processedAxes)), sort(reshape(expected, 1, [])), AbsTol=1e-12);
            testCase.verifyEqual(processedAxes.CLim, [min(y), max(y)]);
            testCase.verifyNumElements(findall(colored.Figure, 'Type', 'colorbar'), 1);

            % Renderer "lines": one line object per spectrum, coloured by its value.
            perSpectrum = testCase.launch(X, y, Axis=axisValues, Steps="SNV", Renderer="lines");
            testCase.verifyEqual(perSpectrum.Renderer, "lines");
            [~, processedAxes] = plotAxes(perSpectrum);
            lines = findall(processedAxes, 'Type', 'line');
            testCase.verifyNumElements(lines, size(X, 1));
            map = patworks.plotting.internal.colorMap('viridis');
            lowest = [];
            highest = [];
            shown = perSpectrum.processed();
            for k = 1:numel(lines)
                values = lines(k).YData(1:numel(axisValues));
                if isequal(values, shown(1, :))
                    lowest = lines(k);
                elseif isequal(values, shown(end, :))
                    highest = lines(k);
                end
            end
            testCase.assertNotEmpty(lowest);
            testCase.assertNotEmpty(highest);
            testCase.verifyEqual(lowest.Color(1:3), map(1, :), AbsTol=1e-12);
            testCase.verifyEqual(highest.Color(1:3), map(end, :), AbsTol=1e-12);
        end

        function colourValuesMayBeMissingOrConstant(testCase)
            [X, ~, y] = exampleSpectra();
            y(2) = NaN;
            app = testCase.launch(X, y);
            [rawAxes, ~] = plotAxes(app);
            lines = findall(rawAxes, 'Type', 'line');
            grey = false;
            for k = 1:numel(lines)
                grey = grey || isequal(lines(k).Color(1:3), [0.6 0.6 0.6]);
            end
            testCase.verifyTrue(grey, 'A spectrum without a value is drawn in grey.');
            testCase.verifyEqual(sort(drawnValues(rawAxes)), sort(reshape(X, 1, [])));

            constant = testCase.launch(X, ones(size(X, 1), 1));
            [rawAxes, ~] = plotAxes(constant);
            testCase.verifyEqual(rawAxes.CLim, [0.5 1.5]);
        end

        function maxSpectraDrawsASubsetButFitsEverySpectrum(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="MeanCenter", MaxSpectra=5);

            testCase.verifyEqual(app.NumShown, 5);
            testCase.verifyEqual(app.processed(), X - mean(X, 1), AbsTol=1e-12);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyNumElements(drawnValues(processedAxes), 5 * size(X, 2));
            testCase.verifySubstring(control(app, 'Summary').Text, '5 drawn');
        end

        function verticalRangeFollowsTheVisibleAxisRange(testCase)
            [X, axisValues, ~] = exampleSpectra();
            app = testCase.launch(X, Axis=axisValues);
            [rawAxes, ~] = plotAxes(app);

            xlim(rawAxes, [1400 1600]);
            rawAxes.XAxis.LimitsChangedFcn(rawAxes.XAxis, []);

            visible = X(:, axisValues >= 1400 & axisValues <= 1600);
            span = max(visible, [], 'all') - min(visible, [], 'all');
            testCase.verifyEqual(rawAxes.YLim, ...
                [min(visible, [], 'all') - 0.04 * span, max(visible, [], 'all') + 0.04 * span], AbsTol=1e-12);

            app.resetView();
            span = max(X, [], 'all') - min(X, [], 'all');
            testCase.verifyEqual(rawAxes.XLim, [axisValues(1), axisValues(end)]);
            testCase.verifyEqual(rawAxes.YLim, ...
                [min(X, [], 'all') - 0.04 * span, max(X, [], 'all') + 0.04 * span], AbsTol=1e-12);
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
            line = findall(processedAxes, 'Type', 'line');
            testCase.verifyEqual(line.XData(1:nnz(kept)), axisValues(kept));
            testCase.verifyEqual(runRecipe(app.generateCode(), X, axisValues, []), X(:, kept));

            % Without an axis the positions are indices and End is not kept.
            indexed = testCase.launch(X, Steps="RangeSelector");
            testCase.verifyEqual(indexed.Steps.Values, struct('Start', 1, 'End', size(X, 2) + 1));
            testCase.verifyEqual(indexed.processed(), X);
            indexed.setOption(1, "Start", 3);
            indexed.setOption(1, "End", 11);
            testCase.verifyEqual(indexed.processed(), X(:, 3:10));
            [~, processedAxes] = plotAxes(indexed);
            line = findall(processedAxes, 'Type', 'line');
            testCase.verifyEqual(line.XData(1:8), 3:10);
        end

        function generatedCodeReproducesTheApp(testCase)
            [X, axisValues, y] = exampleSpectra();
            steps = ["EMSC", "SavGol", "ParetoScaler"];

            app = testCase.launch(X, Steps=steps);
            app.setOption(3, "P", 0.3);
            testCase.verifySubstring(app.generateCode(), "patworks.preprocessing.ParetoScaler(P=0.3)");
            testCase.verifyEqual(runRecipe(app.generateCode(), X, [], []), app.processed(), AbsTol=1e-12);

            withAxis = testCase.launch(X, Axis=axisValues, Steps=steps);
            testCase.verifySubstring(withAxis.generateCode(), "Metadata=context");
            testCase.verifyEqual(runRecipe(withAxis.generateCode(), X, axisValues, []), ...
                withAxis.processed(), AbsTol=1e-12);

            cal = patworks.SpectralData(X, Axis=axisValues, AxisName="Wavelength", AxisUnits="nm", ...
                Y=y, ResponseNames="API", Name="demo");
            fromData = testCase.launch(cal, Steps=steps);
            testCase.verifySubstring(fromData.generateCode(), "fit(recipe, cal)");
            testCase.verifyEqual(runRecipe(fromData.generateCode(), [], [], cal), ...
                fromData.processed(), AbsTol=1e-12);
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
            testCase.verifyEqual(string(findall(app.Figure, 'Type', 'legend').String), "Train");
            testCase.verifySubstring(control(app, 'Summary').Text, 'demo');
            testCase.verifySubstring(control(app, 'Summary').Text, '12 spectra');
        end

        function everyCatalogueStepRuns(testCase)
            [X, axisValues, ~] = exampleSpectra();
            steps = patworks.inspector.PreprocessingApp.catalogue();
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
                testCase.verifyEqual(runRecipe(app.generateCode(), X, axisValues, []), ...
                    app.processed(), 'AbsTol', 1e-12, steps.Name(k));
                app.removeStep(1);
            end
        end

        function previewShowsTheSelectedStep(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps=["SNV", "SavGol"]);
            [~, processedAxes] = plotAxes(app);
            testCase.verifyEqual(string(processedAxes.Title.String), "After all 2 steps");

            app.previewSelected(true);
            app.selectStep(1);
            testCase.verifyEqual(string(processedAxes.Title.String), "After step 1 of 2: SNV");
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed(1).', 1, []), AbsTol=1e-12);
            testCase.verifyTrue(control(app, 'Preview').Value);

            app.selectStep(0);
            testCase.verifyEqual(drawnValues(processedAxes), reshape(app.processed().', 1, []), AbsTol=1e-12);
            testCase.verifyEmpty(control(app, 'StepList').Value);
            testCase.verifyEqual(string(control(app, 'Remove').Enable), "off");

            app.previewSelected(false);
            app.removeStep(2);
            testCase.verifyEqual(string(processedAxes.Title.String), "After SNV");
        end

        function closingTheWindowEndsTheApp(testCase)
            [X, ~, ~] = exampleSpectra();
            app = testCase.launch(X, Steps="SNV");
            window = app.Figure;
            window.CloseRequestFcn(window, []);
            testCase.verifyFalse(isvalid(app));
            testCase.verifyFalse(isvalid(window));

            % A window deleted behind the app's back leaves the recipe usable.
            headless = testCase.launch(X);
            delete(headless.Figure);
            headless.addStep("MeanCenter");
            headless.resetView();
            testCase.verifyEqual(headless.processed(), X - mean(X, 1), AbsTol=1e-12);
            testCase.verifyEqual(headless.Timings.Action(end), "add MeanCenter");
        end

        function benchmarkReportsEveryScenario(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [report, data, drawing] = benchmarkPreprocessingApp(NumSpectra=30, NumVariables=120, ...
                Repeats=2, Visible="off", Folder=folder);

            testCase.verifyEqual(report.Properties.VariableNames, ...
                {'Renderer', 'Scenario', 'Edits', 'ComputeMs', 'DrawMs', 'TotalMs', 'WorstMs'});
            testCase.verifyEqual(unique(report.Renderer, 'stable').', ["batched", "lines"]);
            testCase.verifyEqual(report.Scenario(1:6).', ["startup", "edit last step", ...
                "edit first step", "add and remove", "select and preview", "select step"]);
            testCase.verifyEqual(report.Edits(1:6).', [1 2 2 4 2 2]);
            testCase.verifyTrue(all(isfinite(report{:, 4:7}), 'all'));
            testCase.verifyGreaterThanOrEqual(report.WorstMs, report.TotalMs);
            testCase.verifyEqual([data.NumSamples, data.NumVariables], [30 120]);
            testCase.verifyTrue(isfile(fullfile(folder, 'benchmarkPreprocessingApp.csv')));

            % Drawing cost: the same spectra, opaque, thin, then a quarter of the points.
            testCase.verifyEqual(drawing.Change.', ["nothing", "title only", "spectra", ...
                "spectra, opaque", "spectra, 0.5 pt", "spectra, 1 point in 4"]);
            testCase.verifyEqual(drawing.Vertices(1:5).', repmat(30 * 120, 1, 5));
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
            testCase.verifyEqual(height(report), 12);
            testCase.verifyTrue(all(report.TotalMs >= 0));
        end
    end

    methods (Access = private)
        function app = launch(testCase, varargin)
            app = patworks.inspector.PreprocessingApp(varargin{:}, Visible="off");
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

function [rawAxes, processedAxes] = plotAxes(app)
    list = findall(app.Figure, 'Type', 'axes');
    rawAxes = [];
    processedAxes = [];
    for k = 1:numel(list)
        if string(list(k).YLabel.String) == "Raw"
            rawAxes = list(k);
        else
            processedAxes = list(k);
        end
    end
end

function values = drawnValues(ax)
    % Vertices of every line object in the axes, without the NaN separators.
    lines = findall(ax, 'Type', 'line');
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

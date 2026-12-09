classdef GuiIndependenceTest < matlab.unittest.TestCase
    %GuiIndependenceTest - Code outside the GUI namespaces runs without any GUI
    %   The owner's rule (docs/design/GUI_SPEC.md, section 4): every toolbox
    %   function runs without the GUIs and gives the same result. This test
    %   reads the source text of every .m file under +patworks (nothing is
    %   executed for the scan) and checks it, after removing full-line and
    %   block comments (help text may point at an inspector in See also):
    %
    %   Scanned: everything except the GUI namespaces +inspector, +app and
    %   +plotting (interactive views, apps and the drawing classes behind
    %   them). +plot IS scanned: it is the one-call figure facade, draws
    %   through the +plotting helpers and must never depend on an inspector
    %   or an app, nor open a UI window.
    %
    %   Rules for the scanned files:
    %     1. No reference to patworks.inspector.* or patworks.app.*.
    %     2. No UI components or dialogs (uifigure, uicontrol, uigridlayout,
    %        the other ui* components, waitbar, msgbox, ...).
    %     3. No figure creation (figure(...), figure;, bare figure, gcf, gca),
    %        except in FigureRenderers: files that render a figure on
    %        purpose, for export or for a lesson. Each entry must still
    %        create a figure, so the list cannot go stale.
    %     4. Nothing calls a GUI entry point (patworks.inspect,
    %        methodPerformanceApp).
    %     5. +diagnostics does not use patworks.plot or patworks.plotting:
    %        the numbers do not depend on any drawing code.
    %
    %   GuiEntryPoints are the two GUI launchers that live outside the GUI
    %   namespaces; they are skipped by the scan, and rule 4 keeps them
    %   leaves that nothing else calls.
    %
    %   The other tests check that the patworks.diagnostics functions and
    %   their old patworks.inspector names give identical results, that the
    %   triage behind summarizeWorkflow equals the OutlierTriagePlot table,
    %   and that writeModelReport (which no longer builds a PLSInspector)
    %   reports the numbers the inspector computes.

    properties (Constant)
        GuiNamespaces = ["+patworks/+inspector/" "+patworks/+app/" "+patworks/+plotting/"]
        GuiEntryPoints = [ ...
            "+patworks/inspect.m"                        % opens the inspector windows
            "+patworks/+validation/methodPerformanceApp.m"]  % uifigure app
        FigureRenderers = [ ...
            "+patworks/+report/Report.m"                 % lays out report pages on an invisible figure for PDF export
            "+patworks/+validation/plotMethodPerformance.m"  % plot function; writeMethodPerformanceReport exports it
            "+patworks/+internal/+learn/newFigure.m"]    % figure helper of the Learn Live Scripts
        UiFunctions = ["uifigure" "uicontrol" "uigridlayout" "uipanel" "uitabgroup" ...
            "uitab" "uitable" "uibutton" "uiaxes" "uimenu" "uilabel" "uidropdown" ...
            "uieditfield" "uitextarea" "uilistbox" "uicheckbox" "uislider" "uitree" ...
            "uiimage" "uihtml" "uigetfile" "uiputfile" "uigetdir" "uialert" "uiconfirm" ...
            "uiprogressdlg" "uiwait" "waitbar" "msgbox" "questdlg" "inputdlg" ...
            "errordlg" "warndlg" "exportapp"]
    end

    properties
        Root
    end

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (Test)
        function nonGuiCodeDoesNotReferToGuiNamespaces(testCase)
            problems = testCase.violations("patworks\.(inspector|app)\.", testCase.scannedFiles());
            testCase.verifyEmpty(problems, "Non-GUI code refers to a GUI namespace:" + newline + ...
                strjoin(problems, newline));
        end

        function nonGuiCodeCreatesNoUiComponents(testCase)
            pattern = "(?<![\w.'""])(" + strjoin(testCase.UiFunctions, "|") + ")(?![\w'""])";
            problems = testCase.violations(pattern, testCase.scannedFiles());
            testCase.verifyEmpty(problems, "Non-GUI code creates UI components:" + newline + ...
                strjoin(problems, newline));
        end

        function onlyListedRenderersCreateFigures(testCase)
            files = testCase.scannedFiles();
            files = files(~ismember(files, testCase.FigureRenderers));
            problems = testCase.violations(GuiIndependenceTest.figurePattern(), files);
            testCase.verifyEmpty(problems, "Non-GUI code creates a figure (add it to " + ...
                "FigureRenderers only if it renders one on purpose):" + newline + strjoin(problems, newline));
        end

        function figureRenderersStillRenderFigures(testCase)
            for file = testCase.FigureRenderers.'
                testCase.assertTrue(isfile(fullfile(testCase.Root, file)), file + " no longer exists.");
                found = regexp(GuiIndependenceTest.code(fullfile(testCase.Root, file)), ...
                    GuiIndependenceTest.figurePattern(), 'once', 'lineanchors');
                testCase.verifyNotEmpty(found, file + " creates no figure; remove it from FigureRenderers.");
            end
        end

        function guiEntryPointsAreNotCalled(testCase)
            for file = testCase.GuiEntryPoints.'
                testCase.verifyTrue(isfile(fullfile(testCase.Root, file)), file + " no longer exists.");
            end
            problems = testCase.violations("patworks\.inspect\s*\(|methodPerformanceApp", ...
                testCase.scannedFiles());
            testCase.verifyEmpty(problems, "Non-GUI code calls a GUI entry point:" + newline + ...
                strjoin(problems, newline));
        end

        function diagnosticsDoNotDependOnPlotting(testCase)
            files = testCase.scannedFiles();
            files = files(startsWith(files, "+patworks/+diagnostics/"));
            testCase.assertNotEmpty(files);
            problems = testCase.violations("patworks\.(plotting|plot)\.", files);
            testCase.verifyEmpty(problems, "patworks.diagnostics uses plotting code:" + newline + ...
                strjoin(problems, newline));
        end

        function scanSeesTheNonGuiNamespaces(testCase)
            files = testCase.scannedFiles();
            for folder = ["+patworks/+diagnostics/" "+patworks/+validation/" "+patworks/+plot/" "+patworks/+outliers/"]
                testCase.verifyTrue(any(startsWith(files, folder)), folder + " is not scanned.");
            end
            testCase.verifyFalse(any(startsWith(files, testCase.GuiNamespaces)));
        end

        function oldInspectorNamesGiveIdenticalResults(testCase)
            [model, X, y, Xtest] = GuiIndependenceTest.regressionData();
            testCase.verifyTrue(isequaln( ...
                patworks.inspector.latentDiagnostics(model, X, XTest=Xtest), ...
                patworks.diagnostics.latentDiagnostics(model, X, XTest=Xtest)));
            testCase.verifyTrue(isequaln( ...
                patworks.inspector.modelContributions(model, Xtest), ...
                patworks.diagnostics.modelContributions(model, Xtest)));
            testCase.verifyTrue(isequaln( ...
                patworks.inspector.plsInnerRelations(model, X, y, YScoreMode="unit-direction"), ...
                patworks.diagnostics.plsInnerRelations(model, X, y, YScoreMode="unit-direction")));
            testCase.verifyTrue(isequaln( ...
                patworks.inspector.regressionInfluence(model, X, y), ...
                patworks.diagnostics.regressionInfluence(model, X, y)));
            [oldSummary, oldJson] = patworks.inspector.summarizeWorkflow(model, X, y);
            [newSummary, newJson] = patworks.diagnostics.summarizeWorkflow(model, X, y);
            testCase.verifyTrue(isequaln(oldSummary, newSummary));
            testCase.verifyEqual(oldJson, newJson);
        end

        function oldInspectorNamesKeepTheirErrors(testCase)
            [model, X] = GuiIndependenceTest.regressionData();
            testCase.verifyError(@() patworks.inspector.latentDiagnostics(model, X, Components=99), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() patworks.diagnostics.latentDiagnostics(model, X, Components=99), ...
                'patworks:inspector:InvalidComponent');
        end

        function summaryTriageEqualsTheTriagePlot(testCase)
            [model, X, y, Xtest, ytest] = GuiIndependenceTest.regressionData();
            triageView = patworks.plotting.OutlierTriagePlot(model, X, y, XTest=Xtest, YTest=ytest);
            triage = patworks.diagnostics.internal.outlierTriage(model, X, y, XTest=Xtest, YTest=ytest);
            testCase.verifyTrue(isequaln(triageView.TriageTable, triage.TriageTable));
            testCase.verifyTrue(isequaln(triageView.Limits, triage.Limits));
            testCase.verifyTrue(isequaln(triageView.getSampleMap(), triage.SampleMap));
            summary = patworks.diagnostics.summarizeWorkflow(model, X, y, XTest=Xtest, YTest=ytest);
            calibration = triage.TriageTable(triage.TriageTable.Cohort == "calibration", :);
            testCase.verifyEqual(summary.OutlierTriage.SpectralResidualAnomalies, ...
                calibration.OriginalRow(calibration.Archetype == "spectral-residual").');
        end

        function modelReportMatchesTheInspectorNumbers(testCase)
            [model, X, y, Xtest, ytest] = GuiIndependenceTest.regressionData();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            before = sort(double(findall(groot, 'Type', 'figure')));
            report = patworks.validation.writeModelReport(model, X, y, XTest=Xtest, YTest=ytest, ...
                OutputFolder=fullfile(folder, 'report'));
            testCase.verifyEqual(sort(double(findall(groot, 'Type', 'figure'))), before);
            summary = jsondecode(fileread(report.SummaryFile));
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);
            testCase.addTeardown(@() inspector.closeFigures());
            for split = ["train" "test"]
                data = inspector.getDataset(split);
                expected = patworks.regression.internal.predictionMetrics( ...
                    double(data.Y), inspector.getPredictions(split));
                actual = summary.Splits.(split);
                testCase.verifyEqual(actual.Samples, size(data.X, 1));
                for name = ["RMSE" "MAE" "Bias" "SEP" "Syx" "R2" "Slope" "Intercept"]
                    % report.json holds the values as decimal text; allow
                    % for that round trip only.
                    testCase.verifyEqual(actual.(name), expected.(name), RelTol=1e-13, AbsTol=1e-15, ...
                        split + " " + name);
                end
            end
            testCase.verifyTrue(all(isfile(report.FigureFiles)));
        end

        function modelReportRejectsWhatTheInspectorRejected(testCase)
            [model, X, y, Xtest] = GuiIndependenceTest.regressionData();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.verifyError(@() patworks.validation.writeModelReport(model, X, y, ...
                XTest=Xtest, OutputFolder=fullfile(folder, 'a')), 'patworks:validation:MissingResponses');
            testCase.verifyError(@() patworks.validation.writeModelReport(model, X, y, ...
                XTest=Xtest(:, 1:end-1), YTest=ones(size(Xtest, 1), 1), OutputFolder=fullfile(folder, 'b')), ...
                'patworks:validation:FeatureMismatch');
            pca = fit(patworks.decomposition.PCA(NumComponents=2), X);
            testCase.verifyError(@() patworks.validation.writeModelReport(pca, X, y, ...
                OutputFolder=fullfile(folder, 'c')), 'patworks:validation:InvalidModel');
        end
    end

    methods
        function files = scannedFiles(testCase)
            listing = dir(fullfile(testCase.Root, '+patworks', '**', '*.m'));
            files = strings(numel(listing), 1);
            for k = 1:numel(listing)
                full = string(fullfile(listing(k).folder, listing(k).name));
                files(k) = replace(extractAfter(full, strlength(testCase.Root) + 1), "\", "/");
            end
            files = files(~startsWith(files, testCase.GuiNamespaces) & ...
                ~ismember(files, testCase.GuiEntryPoints));
            files = sort(files);
        end

        function problems = violations(testCase, pattern, files)
            problems = strings(0, 1);
            for file = reshape(files, 1, [])
                text = GuiIndependenceTest.code(fullfile(testCase.Root, file));
                found = regexp(text, pattern, 'match', 'lineanchors');
                if ~isempty(found)
                    problems(end+1, 1) = file + ": " + strjoin(unique(string(strtrim(found))), ", "); %#ok<AGROW>
                end
            end
        end
    end

    methods (Static)
        function pattern = figurePattern()
            pattern = "(?<![\w.'""])(figure\s*(\(|;|$)|gcf(?![\w'""])|gca(?![\w'""]))";
        end

        function text = code(file)
            % Source text without full-line comments and %{ ... %} blocks.
            lines = splitlines(string(fileread(file)));
            keep = true(size(lines));
            inBlock = false;
            for k = 1:numel(lines)
                trimmed = strtrim(lines(k));
                if inBlock
                    keep(k) = false;
                    inBlock = trimmed ~= "%}";
                elseif trimmed == "%{"
                    keep(k) = false;
                    inBlock = true;
                elseif startsWith(trimmed, "%")
                    keep(k) = false;
                end
            end
            text = char(strjoin(lines(keep), newline));
        end

        function [model, X, y, Xtest, ytest] = regressionData()
            t = linspace(-1, 1, 30).';
            X = [t t.^2 sin(2*t) cos(3*t) exp(.4*t) t.^3];
            X(7, 3) = X(7, 3) + 0.4;
            y = 2*t - .1*t.^2 + .6*sin(2*t) + 0.01*cos(17*t);
            s = linspace(-.9, .9, 8).';
            Xtest = [s s.^2 sin(2*s) cos(3*s) exp(.4*s) s.^3];
            ytest = 2*s - .1*s.^2 + .6*sin(2*s) + 0.02;
            model = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=3)}), X, y);
        end
    end
end

classdef GuiIndependenceTest < matlab.unittest.TestCase
    %GuiIndependenceTest - Code outside the GUI namespaces runs without any GUI
    %   The owner's rule (docs/design/GUI_SPEC.md, section 4): every toolbox
    %   function runs without the GUIs and gives the same result. Two kinds
    %   of check:
    %
    %   Static lint. The source text of every .m file under +patworks is
    %   read (nothing is executed) after removing full-line and block
    %   comments (help text may point at an inspector in See also). Rules:
    %     1. No reference to patworks.inspector.* or patworks.app.*.
    %        Applies to everything except +inspector and +app, so also to
    %        +plotting: the drawing classes must not need an inspector.
    %     2. No UI components or dialogs (uifigure, uicontrol, uigridlayout,
    %        the other ui* components, waitbar, msgbox, ...).
    %     3. No explicit figure creation: figure(...), figure;, a bare
    %        figure, gcf or gca. A fast lint only: it cannot see a figure
    %        made implicitly (plot or line without a target axes, axes(...),
    %        subplot, newplot, hold on, "figure," on one line, or a call
    %        into drawing code). The runtime check below covers those.
    %        FigureRenderers render a figure on purpose (for export or a
    %        lesson); each entry must still create one, so the list cannot
    %        go stale.
    %     4. Nothing calls a GUI entry point (patworks.inspect,
    %        methodPerformanceApp).
    %     5. +diagnostics does not use patworks.plot or patworks.plotting:
    %        the numbers do not depend on any drawing code.
    %   Rules 2 and 3 skip +inspector, +app and +plotting (interactive
    %   views, apps and the drawing classes behind them); rules 1 and 4
    %   skip only +inspector and +app. +plot (the one-call figure facade)
    %   is checked by every rule. GuiEntryPoints are the two GUI launchers
    %   that live outside the GUI namespaces; the scan skips them and rule
    %   4 keeps them leaves that nothing else calls.
    %
    %   Runtime check. Every entry of tests/fixtures/minimal_calls.json
    %   with real inputs, outside the drawing and GUI namespaces, is called
    %   (as OptionContractTest calls it) with a figure trap installed
    %   (DefaultFigureCreateFcn on groot, restored afterwards). No call may
    %   create a figure, not even one it closes again. The trap is tested
    %   on an implicit figure first. RuntimeFigureRenderers are the
    %   exceptions; each must still create figures and leave none open.
    %
    %   The last tests check that the old patworks.inspector names still
    %   forward to patworks.diagnostics. The equality of the moved numbers
    %   is tested where they are used: the triage kernel against
    %   OutlierTriagePlot in SummarizeWorkflowTest, writeModelReport
    %   against PLSInspector in ImportReportHandoffExpansionTest.

    properties (Constant)
        GuiNamespaces = ["+patworks/+inspector/" "+patworks/+app/" "+patworks/+plotting/"]
        % Skipped by every rule; +plotting is still checked by rules 1 and 4.
        FullyExemptNamespaces = ["+patworks/+inspector/" "+patworks/+app/"]
        GuiEntryPoints = [ ...
            "+patworks/inspect.m"                        % opens the inspector windows
            "+patworks/+validation/methodPerformanceApp.m"]  % uifigure app (study tables from any method)
        FigureRenderers = [ ...
            "+patworks/+report/Report.m"                 % lays out report pages on an invisible figure for PDF export
            "+patworks/+validation/plotMethodPerformance.m"  % plot function; writeMethodPerformanceReport exports it
            "+patworks/+validation/plotSpectralPrecision.m"  % plot function; writeSpectralPrecisionReport exports it
            "+patworks/+validation/plotChallenge.m"      % plot function of challengeModel
            "+patworks/+internal/+learn/newFigure.m"]    % figure helper of the Learn Live Scripts
        % minimal_calls.json entries the runtime check does not call: GUIs
        % and drawing code draw by design.
        RuntimeSkippedPrefixes = ["patworks.inspector." "patworks.app." ...
            "patworks.plotting." "patworks.plot."]
        RuntimeSkippedEntries = ["patworks.inspect" "patworks.validation.methodPerformanceApp" ...
            "patworks.validation.plotChallenge"]
        % Calls that render figures on purpose: the report.* calls build a
        % report, draw its figures with patworks.plot, export them as PNG
        % and close them again (unless KeepFigures=true);
        % writeSpectralPrecisionReport exports plotSpectralPrecision as PNG
        % and closes it.
        RuntimeFigureRenderers = ["patworks.report.calibration" "patworks.report.classification" ...
            "patworks.validation.writeSpectralPrecisionReport"]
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
            files = testCase.scannedFiles(testCase.FullyExemptNamespaces);
            problems = testCase.violations("patworks\.(inspector|app)\.", files);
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
                testCase.scannedFiles(testCase.FullyExemptNamespaces));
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
            files = testCase.scannedFiles(testCase.FullyExemptNamespaces);
            testCase.verifyTrue(any(startsWith(files, "+patworks/+plotting/")), ...
                "+patworks/+plotting/ is not scanned by rules 1 and 4.");
            testCase.verifyFalse(any(startsWith(files, testCase.FullyExemptNamespaces)));
        end

        function nonGuiCallsCreateNoFigure(testCase)
            ctx = testSupport.optionContractContext();
            [counter, before] = testCase.trapFigures();
            % The trap must see a figure that is closed again at once and,
            % when no figure is current, one made implicitly by line().
            delete(figure);
            testCase.assertEqual(counter('n'), 1, "The figure trap does not see figure creation.");
            if isempty(get(groot, 'CurrentFigure'))
                line([0 1], [0 1]);
                testCase.assertEqual(counter('n'), 2, "The figure trap does not see implicit figures.");
            end
            GuiIndependenceTest.closeNewFigures(before);
            calls = GuiIndependenceTest.minimalCalls();
            checked = 0;
            problems = strings(0, 1);
            for k = 1:numel(calls)
                call = calls(k);
                if startsWith(call.Entry, testCase.RuntimeSkippedPrefixes) || ...
                        ismember(call.Entry, [testCase.RuntimeSkippedEntries testCase.RuntimeFigureRenderers])
                    continue
                end
                counter('n') = 0;
                GuiIndependenceTest.callEntry(call, ctx);
                checked = checked + 1;
                if counter('n') > 0
                    problems(end+1, 1) = call.Entry + " created " + counter('n') + " figure(s)"; %#ok<AGROW>
                end
                GuiIndependenceTest.closeNewFigures(before);
            end
            testCase.verifyGreaterThan(checked, 50, "Too few minimal calls were checked.");
            testCase.verifyEmpty(problems, "Non-GUI calls create figures (add an entry to " + ...
                "RuntimeFigureRenderers only if it renders figures on purpose):" + newline + ...
                strjoin(problems, newline));
        end

        function runtimeFigureRenderersStillRenderFigures(testCase)
            ctx = testSupport.optionContractContext();
            [counter, before] = testCase.trapFigures();
            calls = GuiIndependenceTest.minimalCalls();
            for entry = testCase.RuntimeFigureRenderers
                call = calls([calls.Entry] == entry);
                testCase.assertNumElements(call, 1, entry + " is not in minimal_calls.json.");
                counter('n') = 0;
                GuiIndependenceTest.callEntry(call, ctx);
                testCase.verifyGreaterThan(counter('n'), 0, ...
                    entry + " creates no figure; remove it from RuntimeFigureRenderers.");
                figures = findall(groot, 'Type', 'figure');
                testCase.verifyEmpty(figures(~ismember(figures, before)), ...
                    entry + " leaves figures open.");
                GuiIndependenceTest.closeNewFigures(before);
            end
        end

        function inspectorNamesStillForward(testCase)
            % The old names are one-line forwarders, so this cannot find a
            % numeric difference; it fails only if a forwarder is removed
            % or stops passing its inputs and outputs through.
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

        function inspectorNamesRaiseTheDiagnosticsErrors(testCase)
            [model, X] = GuiIndependenceTest.regressionData();
            testCase.verifyError(@() patworks.inspector.latentDiagnostics(model, X, Components=99), ...
                'patworks:diagnostics:InvalidComponent');
            testCase.verifyError(@() patworks.diagnostics.latentDiagnostics(model, X, Components=99), ...
                'patworks:diagnostics:InvalidComponent');
        end
    end

    methods
        function files = scannedFiles(testCase, exempt)
            arguments
                testCase
                exempt (1,:) string = testCase.GuiNamespaces
            end
            listing = dir(fullfile(testCase.Root, '+patworks', '**', '*.m'));
            files = strings(numel(listing), 1);
            for k = 1:numel(listing)
                full = string(fullfile(listing(k).folder, listing(k).name));
                files(k) = replace(extractAfter(full, strlength(testCase.Root) + 1), "\", "/");
            end
            files = files(~startsWith(files, exempt) & ...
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

        function [counter, before] = trapFigures(testCase)
            % Count every figure created from now until the test ends.
            visibility = get(groot, 'DefaultFigureVisible');
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
            state = rng;
            testCase.addTeardown(@() rng(state));
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() GuiIndependenceTest.closeNewFigures(before));
            counter = containers.Map('KeyType', 'char', 'ValueType', 'double');
            counter('n') = 0;
            previous = get(groot, 'DefaultFigureCreateFcn');
            set(groot, 'DefaultFigureCreateFcn', @(~, ~) GuiIndependenceTest.countFigure(counter));
            testCase.addTeardown(@() GuiIndependenceTest.restoreCreateFcn(previous));
        end
    end

    methods (Static)
        function pattern = figurePattern()
            pattern = "(?<![\w.'""])(figure\s*(\(|;|$)|gcf(?![\w'""])|gca(?![\w'""]))";
        end

        function countFigure(counter)
            counter('n') = counter('n') + 1;
        end

        function restoreCreateFcn(previous)
            if isempty(previous)
                set(groot, 'DefaultFigureCreateFcn', 'remove');
            else
                set(groot, 'DefaultFigureCreateFcn', previous);
            end
        end

        function closeNewFigures(before)
            figures = findall(groot, 'Type', 'figure');
            delete(figures(~ismember(figures, before)));
        end

        function calls = minimalCalls()
            % Entries of tests/fixtures/minimal_calls.json with real inputs.
            root = fileparts(fileparts(mfilename('fullpath')));
            data = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', 'minimal_calls.json')));
            entries = data.entries;
            if isstruct(entries)
                entries = num2cell(entries);
            end
            calls = struct('Entry', {}, 'Args', {}, 'Extra', {});
            for k = 1:numel(entries)
                item = entries{k};
                if logical(item.dummy)
                    continue
                end
                calls(end+1) = struct('Entry', string(item.name), ... %#ok<AGROW>
                    'Args', {GuiIndependenceTest.asStrings(item.args)}, ...
                    'Extra', {GuiIndependenceTest.asStrings(item.extra)});
            end
        end

        function callEntry(call, ctx)
            % Call one minimal_calls.json entry as OptionContractTest does.
            % Errors are ignored: OptionContractTest.minimalCallRuns reports
            % them; this test only watches for figures.
            args = cell(1, numel(call.Args));
            for k = 1:numel(call.Args)
                make = str2func("@(ctx) " + call.Args(k));
                args{k} = make(ctx);
            end
            extra = cell(1, 0);
            for k = 1:2:numel(call.Extra)
                make = str2func("@(ctx) " + call.Extra(k + 1));
                extra = [extra, {char(call.Extra(k)), make(ctx)}]; %#ok<AGROW>
            end
            % Class methods (patworks.regression.PLS.predict) are called by
            % name and dispatch on the object passed first.
            parts = split(call.Entry, ".");
            target = char(call.Entry);
            if numel(parts) >= 3 && exist(char(strjoin(parts(1:end - 1), ".")), 'class') == 8
                target = char(parts(end));
            end
            try
                [~] = feval(target, args{:}, extra{:});
            catch
                % Reported by OptionContractTest.minimalCallRuns.
            end
        end

        function values = asStrings(value)
            if isempty(value)
                values = strings(1, 0);
            else
                values = reshape(string(value), 1, []);
            end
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

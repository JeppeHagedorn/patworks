classdef AppRestoreTest < matlab.unittest.TestCase
    %AppRestoreTest - Reopening a window with Restore= gives the view and result it had
    %   Every window hands back result().Restore with its decisions, view
    %   settings and computed results (CV runs, selection runs, PCA fits
    %   and maps, schemes, fitted steps): reopened on the same inputs, the
    %   result is identical and nothing is computed again. On other inputs
    %   only the decisions are kept.

    properties
        Folder
    end

    methods (TestMethodSetup)
        function makeFolder(testCase)
            testCase.Folder = testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function modelReopensAsItWasWithoutRunningCVAgain(testCase)
            data = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.Model, data);
            app.setGrid(1, 4);
            app.runCrossValidation();
            app.setValue(3);
            app.residualsAgainst("sample");
            app.highlightSample(45);
            r = app.result();
            curve = app.Curve;
            testCase.verifyEqual(r.Restore.Window, "patworks.app.Model");
            % A plain value: it goes through a MAT file.
            restore = testCase.roundTrip(r.Restore);

            counter = containers.Map({'runs'}, {0});
            again = testCase.open(@patworks.app.Model, data, Restore=restore);
            again.ProgressFcn = @(~, ~, ~) bump(counter);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Value, 3);
            testCase.verifyEqual(again.Grid, 1:4);
            testCase.verifyEqual(again.ResidualAxis, "sample");
            testCase.verifyEqual(again.Highlighted, 45);
            testCase.verifyEqual(string(again.Axes.Residuals.XLabel.String), "Sample (row of the data)");
            % The curve and the CV of the chosen value are there without a run.
            testCase.verifyTrue(isequal(again.Curve, curve));
            testCase.verifyEqual(counter('runs'), 0);
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            testCase.verifyNotEmpty(again.result().CV);
            testCase.verifyFalse(again.IsDirty);
            % Running again finds every value cross-validated: nothing runs.
            again.runCrossValidation();
            testCase.verifyEqual(counter('runs'), 0);

            % Other inputs (a recipe): the decisions, not the CV runs.
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            other = testCase.open(@patworks.app.Model, data, Recipe=recipe, Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Value, 3);
            testCase.verifyEqual(other.Grid, 1:4);
            testCase.verifyEmpty(other.Curve);
            testCase.verifyEmpty(other.result().CV);
        end

        function classificationReopensAsItWas(testCase)
            d = patworks.datasets.load("iris");
            app = testCase.open(@patworks.app.Classification, d);
            app.setGrid(1, 3);
            app.runCrossValidation();
            app.setValue(2);
            app.setErrorMetric("accuracy");
            app.setClassPair("versicolor", "virginica");
            app.highlightSample(7);
            r = app.result();
            curve = app.Curve;
            restore = testCase.roundTrip(r.Restore);

            again = testCase.open(@patworks.app.Classification, d, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Value, 2);
            testCase.verifyEqual(again.ErrorMetric, "accuracy");
            testCase.verifyEqual(again.ClassPair, ["versicolor" "virginica"]);
            testCase.verifyEqual(again.Highlighted, 7);
            testCase.verifyTrue(isequal(again.Curve, curve));
            testCase.verifyEqual(decisions(again.result()), decisions(r));
        end

        function aRestoreMustComeFromTheSameWindow(testCase)
            d = patworks.datasets.load("iris");
            app = testCase.open(@patworks.app.Classification, d);
            restore = app.result().Restore;
            testCase.verifyError(@() patworks.app.Model(Restore=restore, Visible="off"), ...
                'patworks:app:RestoreWindow');
            testCase.verifyError(@() patworks.app.Classification(d, Restore=struct('State', 1), ...
                Visible="off"), 'patworks:app:RestoreFormat');
            newer = restore;
            newer.FormatVersion = 99;
            testCase.verifyError(@() patworks.app.Classification(d, Restore=newer, Visible="off"), ...
                'patworks:app:RestoreFormat');
            % A state that does not fit: the usual start, and the status bar says so.
            broken = restore;
            broken.State.Model = "nope";
            fallback = testCase.open(@patworks.app.Classification, d, Restore=broken);
            testCase.verifyEqual(fallback.Restored, "no");
            testCase.verifyEqual(fallback.ModelName, "PLSDA");
            testCase.verifySubstring(fallback.Status, "Not reopened as it was");
        end

        function everyWindowHandsBackItsRestore(testCase)
            % Every window's result() carries Restore, and reopening with it
            % on the same inputs reuses what it computed (state+cache).
            beer = patworks.datasets.load("beer");
            cal = beer.role("calibration");
            windows = { ...
                @patworks.app.Data, {beer}, @(w) w.cutRange(1100, 1200); ...
                @patworks.app.Preprocessing, {cal}, @(w) w.addStep("SNV"); ...
                @patworks.app.CVScheme, {beer}, @(w) w.setMethod("kfold"); ...
                @patworks.app.Explore, {beer}, @(w) w.selectSamples([2 5]); ...
                @patworks.app.VariableSelection, {cal}, @(w) w.setThreshold(0.6)};
            for k = 1:size(windows, 1)
                [make, inputs, change] = windows{k, :};
                app = testCase.open(make, inputs{:});
                change(app);
                r = app.result();
                name = func2str(make);
                testCase.verifyTrue(isfield(r, 'Restore'), name);
                testCase.verifyEqual(r.Restore.Window, string(func2str(make)), name);
                restore = testCase.roundTrip(r.Restore);
                again = testCase.open(make, inputs{:}, Restore=restore);
                testCase.verifyEqual(again.Restored, "state+cache", name);
                testCase.verifyTrue(isequaln(again.restorePoint().State, r.Restore.State), name);   % NaN: no guide
                testCase.verifyEqual(decisions(again.result()), decisions(r), name);
                testCase.verifyFalse(again.IsDirty, name);
            end
        end

        function dataReopensItsViewAndTakesANewCuration(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.Data, d);
            app.cutRange(1880, 2250);
            app.selectSpectra(3);
            app.excludeSelected("failed scan");
            app.setView("snv");
            app.sortSamples("atypical");
            app.setGuide(0.5);
            r = app.result();
            restore = testCase.roundTrip(r.Restore);

            again = testCase.open(@patworks.app.Data, d, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.View, "snv");
            testCase.verifyEqual(again.SortOrder, "atypical");
            testCase.verifyEqual(again.Guide, 0.5);
            testCase.verifyEqual(again.Curation, r.Curation);
            testCase.verifyEqual(again.result().Data, r.Data);

            % A Curation given with the Restore (the Workbench's review of
            % flags) replaces its curation; the view stays.
            proposal = r.Curation.excludeRows(d, 7, Reason="flagged");
            reviewed = testCase.open(@patworks.app.Data, d, Curation=proposal, Restore=restore);
            testCase.verifyEqual(reviewed.Curation, proposal);
            testCase.verifyEqual(reviewed.View, "snv");
            testCase.verifyEmpty(reviewed.Selected);
        end

        function dataTakesAnEmptyCurationAndRanksAgainUnderAnother(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.Data, d);
            app.selectSpectra(3);
            app.excludeSelected("failed scan");
            app.sortSamples("atypical");
            r = app.result();
            restore = testCase.roundTrip(r.Restore);
            testCase.verifyNotEmpty(restore.Fields.Order);

            % An explicit empty Curation replaces the Restore's exclusions.
            clean = testCase.open(@patworks.app.Data, d, Curation=patworks.Curation(), Restore=restore);
            testCase.verifyEqual(clean.Curation, patworks.Curation());
            testCase.verifyEqual(clean.SortOrder, "atypical");
            % Ranked again under the curation now (not the restored order).
            fresh = testCase.open(@patworks.app.Data, d);
            fresh.sortSamples("atypical");
            testCase.verifyEqual(listOrder(clean), listOrder(fresh));

            % The same curation: the restored order is used.
            same = testCase.open(@patworks.app.Data, d, Restore=restore);
            testCase.verifyEqual(listOrder(same), listOrder(app));
        end

        function cvSchemeKeepsTheHeldSchemeOnlyForTheSameInputs(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.CVScheme, d);
            app.holdForCompare();
            restore = testCase.roundTrip(app.result().Restore);
            other = testCase.open(@patworks.app.CVScheme, d.role("calibration").rows(1:30), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEmpty(other.Held);
            same = testCase.open(@patworks.app.CVScheme, d, Restore=restore);
            testCase.verifyEqual(same.Held, app.Held);
        end

        function preprocessingReopensWithItsFittedSteps(testCase)
            cal = patworks.datasets.load("beer").role("calibration");
            app = testCase.open(@patworks.app.Preprocessing, cal, Steps=["SNV" "SavGol"]);
            app.setOption(2, "Window", 21);
            app.colorBy("value");
            app.selectStep(1);
            app.previewSelected(true);
            app.highlightSpectrum(4);
            r = app.result();
            restore = testCase.roundTrip(r.Restore);
            testCase.verifyNotEmpty(restore.Fields.Cache);   % small: the fitted steps are kept

            again = testCase.open(@patworks.app.Preprocessing, cal, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual([again.Steps.Name], ["SNV" "SavGol"]);
            testCase.verifyEqual(again.ColorBy, "value");
            testCase.verifyTrue(again.PreviewSelected);
            testCase.verifyEqual(again.Highlighted, 4);
            testCase.verifyEqual(again.processed(), app.processed());
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            % Other data: the recipe, fitted again on it.
            other = testCase.open(@patworks.app.Preprocessing, cal.rows(1:30), Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual([other.Steps.Name], ["SNV" "SavGol"]);
            testCase.verifySize(other.processed(), [30, cal.NumVariables]);
        end

        function cvSchemeReopensWithTheHeldScheme(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.CVScheme, d);
            app.holdForCompare();
            app.setMethod("kfold");
            app.setOption("NumFolds", 4);
            app.sortRows("y");
            r = app.result();
            restore = testCase.roundTrip(r.Restore);

            again = testCase.open(@patworks.app.CVScheme, d, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Method, "kfold");
            testCase.verifyEqual(again.Settings.NumFolds, 4);
            testCase.verifyEqual(again.SortBy, "y");
            testCase.verifyEqual(again.Held, app.Held);
            testCase.verifyEqual(again.result().Splits, r.Splits);
            testCase.verifyEqual(again.result().Scheme, r.Scheme);
        end

        function variableSelectionReopensWithoutRunningAgain(testCase)
            cal = patworks.datasets.load("beer").role("calibration");
            app = testCase.open(@patworks.app.VariableSelection, cal, Selector="CovSel");
            app.run();
            app.setThreshold(0.4);
            app.acceptAsSelector();
            r = app.result();
            runs = app.Runs;
            restore = testCase.roundTrip(r.Restore);

            again = testCase.open(@patworks.app.VariableSelection, cal, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyTrue(again.ShowAll);   % CovSel is under "More"
            % The run is the one kept (its duration too): it did not run again.
            testCase.verifyEqual(again.Runs, runs);
            testCase.verifyEqual(again.Decision, "selector");
            testCase.verifyEqual(decisions(again.result()), decisions(r));
            again.CancelAtFold = 1;   % a run now would be cancelled
            again.run();
            testCase.verifySubstring(again.Status, "already has these settings");

            % Other folds: the decisions, run again on them.
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="contiguous", NumFolds=4);
            other = testCase.open(@patworks.app.VariableSelection, cal, Splits=splits, Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(height(other.Runs), 1);
            testCase.verifyNotEqual(other.Runs.Seconds, runs.Seconds);
        end

        function exploreReopensWithItsMapAndView(testCase)
            d = patworks.datasets.load("beer");
            app = testCase.open(@patworks.app.Explore, d, Method="umap");
            app.setOption("MaxIterations", 30);
            app.compute();
            app.showComponents([1 3]);
            app.colorBy("y");
            app.showLower("variance");
            app.selectSamples([4 45]);
            r = app.result();
            restore = testCase.roundTrip(r.Restore);

            again = testCase.open(@patworks.app.Explore, d, Restore=restore);
            testCase.verifyEqual(again.Restored, "state+cache");
            testCase.verifyEqual(again.Method, "umap");
            testCase.verifyEqual(again.Components, [1 3]);
            testCase.verifyEqual(again.ColorBy, app.ColorBy);
            testCase.verifyEqual(again.LowerView, "variance");
            testCase.verifyEqual(again.Selection, [4; 45]);
            % The map is there without Compute.
            testCase.verifyEqual(again.Plots.Map.Prompt, "");
            testCase.verifyEqual(decisions(again.result()), decisions(r));

            % Another curation: the decisions; the map waits for Compute.
            curation = excludeRange(patworks.Curation(), 1880, 2250);
            other = testCase.open(@patworks.app.Explore, d, Curation=curation, Restore=restore);
            testCase.verifyEqual(other.Restored, "state");
            testCase.verifyEqual(other.Method, "umap");
            testCase.verifyNotEqual(other.Plots.Map.Prompt, "");
        end
    end

    methods (Access = private)
        function app = open(testCase, make, varargin)
            app = make(varargin{:}, Visible="off");
            testCase.addTeardown(@() deleteIfValid(app));
        end

        function value = roundTrip(testCase, restore)
            file = fullfile(testCase.Folder, "restore.mat");
            save(file, "restore");
            loaded = load(file, "restore");
            value = loaded.restore;
        end
    end
end

function value = decisions(r)
    value = rmfield(r, 'Restore');
end

function order = listOrder(app)
    % The sample list's order (the rows of the list items).
    list = findall(app.Figure, 'Tag', 'SampleList');
    order = list.ItemsData;
end

function deleteIfValid(app)
    if isvalid(app)
        delete(app);
    end
end

function bump(counter)
    counter('runs') = counter('runs') + 1;
end

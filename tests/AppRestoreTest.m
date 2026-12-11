classdef AppRestoreTest < matlab.unittest.TestCase
    %AppRestoreTest - Reopening a window with Restore= gives the view and result it had
    %   Model and Classification keep their settings, view and every CV
    %   run in result().Restore: reopened on the same inputs, the result is
    %   identical and no cross-validation runs again. On other inputs only
    %   the decisions are kept. Every window accepts Restore=.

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
            testCase.verifyTrue(isequal(decisions(again.result()), decisions(r)));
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
            testCase.verifyTrue(isequal(decisions(again.result()), decisions(r)));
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

        function everyWindowTakesItsRestorePoint(testCase)
            % Every window accepts Restore= and reopens with the decisions
            % of restorePoint (the windows that do not hand it back in
            % result() yet).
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
                point = app.restorePoint();
                again = testCase.open(make, inputs{:}, Restore=point);
                name = func2str(make);
                testCase.verifyEqual(again.Restored, "state", name);
                testCase.verifyTrue(isequaln(again.restorePoint().State, point.State), name);   % NaN: no guide
            end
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

function deleteIfValid(app)
    if isvalid(app)
        delete(app);
    end
end

function bump(counter)
    counter('runs') = counter('runs') + 1;
end

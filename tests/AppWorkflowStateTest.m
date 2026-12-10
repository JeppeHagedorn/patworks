classdef AppWorkflowStateTest < matlab.unittest.TestCase
    %AppWorkflowStateTest - The graphics-free state of an app workflow
    %   patworks.app.WorkflowState records what the windows hand back, one
    %   stage at a time, derives Data from the untouched original, tracks
    %   stale stages by stamps (also when several windows are open at
    %   once) and writes one script whose eval gives every stored stage
    %   again (isequal). The fitted values it stores are made here by
    %   independent public calls, never by the state.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function startsWithTheOriginalAndEmptyStages(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            testCase.verifyEqual(ws.DataName, "d");
            testCase.verifyEqual(ws.Original, d);
            testCase.verifyEqual(ws.Data, d);
            testCase.verifyEqual(ws.Calibration, d.role("calibration"));
            testCase.verifyEqual(ws.Task, "regression");
            cal = d.role("calibration");
            testCase.verifyEqual(responses(ws), cal.Y(:, 1));
            testCase.verifyEqual(status(ws, "data"), "done");
            for stage = ["explore" "splits" "recipe" "selection" "model"]
                testCase.verifyEqual(status(ws, stage), "empty", stage);
                testCase.verifyFalse(isStale(ws, stage), stage);
            end
            table_ = overview(ws);
            testCase.verifyEqual(table_.Stage, ws.StageNames.');
            testCase.verifyEmpty(staleStages(ws));
            testCase.verifyEmpty(modelRecipe(ws));
            % An expression gets the default name; DataName= overrides.
            unnamed = patworks.app.WorkflowState(d.rows(1:10));
            testCase.verifyEqual(unnamed.DataName, "data");
            named = patworks.app.WorkflowState(d, DataName="beer");
            testCase.verifyEqual(named.DataName, "beer");
        end

        function dataIsTheCurationAppliedToTheOriginal(testCase)
            d = patworks.datasets.load("beer");
            curation = patworks.Curation().excludeSamples(d.SampleID(2), Reason="air") ...
                .excludeRange(1880, 2250);
            ws = patworks.app.WorkflowState(d);
            ws = setCuration(ws, curation);
            testCase.verifyEqual(ws.Curation, curation);
            testCase.verifyEqual(ws.Data, curation.apply(d));
            testCase.verifyEqual(ws.Original, d, 'The original is kept as given.');
            % A Data result for other data is refused, the right one accepted.
            testCase.verifyError(@() accept(ws, "Data", struct('Curation', curation, ...
                'Original', d.rows(1:20))), 'patworks:app:OtherData');
            back = accept(ws, "Data", struct('Data', d, 'Curation', patworks.Curation(), ...
                'Original', d, 'SuggestedFirstStep', []));
            testCase.verifyEqual(back.Data, d);
            cleared = clearStage(ws, "data");
            testCase.verifyEqual(cleared.Curation, patworks.Curation());
        end

        function curationMakesOnlyItsDependentsStale(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            testCase.verifyEqual([status(ws, "splits"), status(ws, "recipe")], ["done" "done"]);

            % Excluding a scan changes the rows: splits stale, recipe not.
            rowsCut = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(3)));
            testCase.verifyTrue(isStale(rowsCut, "splits"));
            testCase.verifyFalse(isStale(rowsCut, "recipe"));
            testCase.verifyEqual(staleStages(rowsCut), "splits");
            % Cutting a range changes the columns: recipe stale, splits not.
            columnsCut = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            testCase.verifyFalse(isStale(columnsCut, "splits"));
            testCase.verifyTrue(isStale(columnsCut, "recipe"));
            % A reason alone changes neither.
            excluded = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(3), Reason="a"));
            reworded = setCuration(excluded, excluded.Curation.excludeSamples(d.SampleID(3), Reason="b"));
            testCase.verifyEqual(reworded.Stamps, excluded.Stamps);
            % Nothing is recomputed: the stale splits keep their value until set again.
            testCase.verifyEqual(rowsCut.Splits, ws.Splits);
            fresh = useDefaultSplits(rowsCut);
            testCase.verifyFalse(isStale(fresh, "splits"));
            testCase.verifyEqual(numel(fresh.Splits(1).TrainIndices) + numel(fresh.Splits(1).TestIndices), ...
                fresh.Calibration.NumSamples);
        end

        function staleSpreadsDownstreamAndSettingAgainClearsIt(testCase)
            [ws, parts] = regressionWorkflow();
            testCase.verifyEmpty(staleStages(ws));
            testCase.verifyEqual(modelRecipe(ws), patworks.Pipeline([parts.recipe.Steps, {parts.selector}]));
            % A new recipe: selection and model are stale, splits are not.
            other = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
            testCase.verifyEqual(staleStages(other), ["selection" "model"]);
            % The same recipe again changes nothing.
            same = setRecipe(ws, parts.recipe);
            testCase.verifyEmpty(staleStages(same));
            testCase.verifyEqual(same.Stamps.recipe, ws.Stamps.recipe);
            % A stale upstream stage makes everything after it stale.
            cut = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            testCase.verifyEqual(staleStages(cut), ["recipe" "selection" "model"]);
            % Clearing the selection: the model that used it is stale.
            cleared = clearStage(ws, "selection");
            testCase.verifyEqual(status(cleared, "selection"), "empty");
            testCase.verifyTrue(isStale(cleared, "model"));
            % Another response or task makes the model stale.
            testCase.verifyFalse(isStale(setTask(ws, "regression", Response=1), "model"));
            testCase.verifyTrue(isStale(setTask(ws, "classification"), "model"));
        end

        function severalWindowsOpenAtOnceUseInputStamps(testCase)
            % The Workbench takes the input stamps when a window opens and
            % passes them back when its result is accepted.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            recipeTicket = inputStamps(ws, "recipe");
            modelTicket = inputStamps(ws, "model");
            testCase.verifyEqual(sort(string(fieldnames(modelTicket))).', ...
                sort(["rows" "columns" "task" "splits" "recipe" "selection"]));

            % While both windows are open, Data cuts a range and is accepted first.
            ws = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            ws = accept(ws, "Preprocessing", struct('Recipe', recipe, 'Fitted', [], ...
                'Processed', [], 'Test', []), InputStamps=recipeTicket);
            testCase.verifyEqual(ws.Recipe, recipe);
            testCase.verifyTrue(isStale(ws, "recipe"), ...
                'The recipe was chosen on the uncut spectra: stale as soon as it is accepted.');

            % The model window was opened before the recipe: its result is
            % stored as it is (other splits are not an error then), and stale.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            ws = setModel(ws, model, InputStamps=modelTicket);
            testCase.verifyEqual(ws.Model, model);
            testCase.verifyTrue(isStale(ws, "model"));
            % The same result accepted with the current stamps is current.
            ws = setRecipe(ws, recipe);
            testCase.verifyFalse(isStale(ws, "recipe"));
            ws = setModel(ws, model, InputStamps=inputStamps(ws, "model"));
            testCase.verifyFalse(isStale(ws, "model"));
            % A ticket for another stage is refused.
            testCase.verifyError(@() setRecipe(ws, recipe, InputStamps=modelTicket), ...
                'patworks:app:InputStamps');
        end

        function windowResultsGoToTheirStages(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            splits = patworks.modelSelection.makeSplits(n, Method="contiguous", NumFolds=4);
            % CVScheme returns the bare split struct (or, later, a struct with Splits and Scheme).
            bare = accept(ws, "CVScheme", splits);
            testCase.verifyEqual(bare.Splits, splits);
            testCase.verifyEmpty(bare.SplitsScheme);
            scheme = struct('Method', "contiguous", 'NumFolds', 4);
            wrapped = accept(ws, "CVScheme", struct('Splits', splits, 'Scheme', scheme));
            testCase.verifyEqual(wrapped.SplitsScheme, scheme);

            % VariableSelection: the last step of its Recipe is the selection.
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                SupportModel=patworks.regression.PLS(NumComponents=2));
            vs = struct('Data', [], 'Splits', splits, 'Preprocessing', recipe, 'Runs', [], ...
                'Threshold', 0.5, 'Selected', 1, 'Regions', [], 'Decision', "selector", ...
                'Recipe', patworks.Pipeline([recipe.Steps, {selector}]), 'Ranges', zeros(0, 2));
            chosen = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(chosen.Selection.Kind, "selector");
            testCase.verifyEqual(chosen.Selection.Step, selector);
            vs.Decision = "ranges";
            vs.Ranges = [500 900; 1100 1300];
            vs.Recipe = patworks.Pipeline([recipe.Steps, ...
                {patworks.preprocessing.IndexSelector(Features=[1 2 3])}]);
            ranged = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(ranged.Selection.Ranges, [500 900; 1100 1300]);
            vs.Decision = "dismissed";
            dismissed = accept(wrapped, "VariableSelection", vs);
            testCase.verifyEqual(dismissed.Selection.Kind, "none");
            testCase.verifyEqual(status(dismissed, "selection"), "done");

            % Explore is kept as it is; nothing depends on it.
            explored = accept(ws, "Explore", struct('Model', [], 'Selection', "S1"));
            testCase.verifyEqual(explored.Explore.Selection, "S1");
            testCase.verifyEqual(status(explored, "explore"), "done");

            % Model and Classification set the task; test results are recorded.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            r = struct('Model', model, 'Fitted', [], 'CV', [], 'Curve', [], 'Test', [1; 2]);
            modelled = accept(bare, "Model", r);
            testCase.verifyEqual(modelled.Task, "regression");
            testCase.verifyGreaterThan(modelled.TestSeenAt, 0);
            testCase.verifySubstring(generateCode(modelled), "after results on the test rows were seen");

            testCase.verifyError(@() accept(ws, "Plot", struct()), 'patworks:app:UnknownWindow');
            testCase.verifyError(@() accept(ws, "Model", struct('Model', model)), 'patworks:app:ResultShape');
            testCase.verifyError(@() status(ws, "tuning"), 'patworks:app:UnknownStage');
            testCase.verifyError(@() setRecipe(ws, 3), 'patworks:app:Recipe');
        end

        function splitsAreCheckedAgainstTheCalibrationRows(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            testCase.verifyError(@() setSplits(ws, patworks.modelSelection.makeSplits(n + 5, ...
                Method="venetian", NumFolds=5)), 'patworks:app:SplitsRows');
            splits = patworks.modelSelection.makeSplits(n, Method="kfold", NumFolds=4, Seed=7);
            testCase.verifyError(@() setSplits(ws, splits, Scheme=struct('Method', "kfold", ...
                'NumFolds', 4)), 'patworks:app:SplitsScheme');
            testCase.verifyError(@() setSplits(ws, struct('a', 1)), 'patworks:app:Splits');
            ok = setSplits(ws, splits, Scheme=struct('Method', "kfold", 'NumFolds', 4, 'Seed', 7));
            testCase.verifyEqual(ok.Splits, splits);
            % A CV needs the workflow's splits and must use them.
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            cal = ws.Calibration;
            cv = patworks.modelSelection.crossValidate(model, cal, responses(ws), Splits=splits, NJobs=1);
            testCase.verifyError(@() setModel(ws, model, CV=cv), 'patworks:app:NoSplits');
            other = useDefaultSplits(ws);
            testCase.verifyError(@() setModel(other, model, CV=cv), 'patworks:app:CVSplits');
            withCV = setModel(ok, model, CV=cv);
            testCase.verifyEqual(withCV.CV, cv);
        end

        function scriptReproducesARegressionWorkflow(testCase)
            [ws, parts] = regressionWorkflow();
            code = generateCode(ws);
            testCase.verifySubstring(code, "recipe = patworks.Pipeline({");
            testCase.verifySubstring(code, "model = patworks.Pipeline([recipe.Steps, {selector}, {");
            testCase.verifySubstring(code, "Seed=2300");
            got = runScript(code, parts.d);
            testCase.verifyEqual(got.curated, ws.Data);
            testCase.verifyEqual(got.cal, ws.Calibration);
            testCase.verifyEqual(got.y, responses(ws));
            testCase.verifyEqual(got.splits, ws.Splits);
            testCase.verifyEqual(got.recipe, ws.Recipe);
            testCase.verifyEqual(got.selector, ws.Selection.Step);
            testCase.verifyEqual(got.model, ws.Model);
            testCase.verifyTrue(isequal(got.fitted, ws.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, ws.CV), 'cv');
            testCase.verifyEqual(got.d, parts.d, 'The script leaves the original as it was.');
        end

        function scriptReproducesAClassificationWorkflow(testCase)
            iris = patworks.datasets.load("iris");
            d = iris.rows(1:3:150);
            ws = patworks.app.WorkflowState(d, Task="classification");
            ws = useDefaultSplits(ws);
            testCase.verifyTrue(isfield(ws.SplitsScheme, 'Labels'), 'Stratified by class.');
            recipe = patworks.Pipeline({patworks.preprocessing.StandardScaler()});
            ws = setRecipe(ws, recipe);
            model = patworks.Pipeline([recipe.Steps, {patworks.classification.PLSDA(NumComponents=2)}]);
            cal = ws.Calibration;
            y = responses(ws);
            fitted = fit(model, cal, y);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="balancedAccuracy", NJobs=1);
            ws = setModel(ws, model, Fitted=fitted, CV=cv);
            code = generateCode(ws);
            testCase.verifySubstring(code, "y = string(cal.classLabels());");
            testCase.verifySubstring(code, "Labels=y");
            got = runScript(code, d);
            testCase.verifyEqual(got.splits, ws.Splits);
            testCase.verifyEqual(got.model, ws.Model);
            testCase.verifyTrue(isequal(got.fitted, ws.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, ws.CV), 'cv');
        end

        function scriptWritesSplitsAsGivenAndRandomSeeds(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            n = ws.Calibration.NumSamples;
            random = patworks.modelSelection.makeSplits(n, Method="kfold", NumFolds=4);
            seeded = setSplits(ws, random, Scheme=struct('Method', "kfold", 'NumFolds', 4));
            code = generateCode(seeded);
            testCase.verifySubstring(code, "Method=""kfold"", NumFolds=4, Seed=2300");
            seededRun = runScript(code, d);
            testCase.verifyEqual(seededRun.splits, random);
            given = setSplits(ws, random);
            givenRun = runScript(generateCode(given), d);
            testCase.verifyEqual(givenRun.splits, random);
            % A data name the script assigns is copied to a free name first.
            asCal = patworks.app.WorkflowState(d, DataName="cal");
            asCal = setSplits(asCal, random);
            code = generateCode(asCal);
            testCase.verifySubstring(code, "calData = cal;");
            testCase.verifyEqual(runScriptOnCal(code, d), random);
        end

        function staleStagesAreWrittenAsComments(testCase)
            [ws, parts] = regressionWorkflow();
            cut = setCuration(ws, patworks.Curation().excludeRange(1880, 2250));
            code = generateCode(cut);
            testCase.verifySubstring(code, "% STALE: the recipe stage");
            testCase.verifySubstring(code, "% STALE: the model stage");
            got = runScript(code, parts.d);
            testCase.verifyEqual(got.curated, cut.Data);
            testCase.verifyEqual(got.splits, cut.Splits, 'The splits are current.');
            testCase.verifyEmpty(got.model, 'A stale stage is not run.');
        end

        function objectsWithoutAConstructorCallAreAnError(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = setSplits(ws, patworks.modelSelection.makeSplits(ws.Calibration.NumSamples, ...
                Method="venetian", NumFolds=5));
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                ModelFactory=@() patworks.regression.PLS(NumComponents=2));
            ws = setSelection(ws, "selector", selector);
            testCase.verifyError(@() generateCode(ws), 'patworks:app:NoCode');
        end

        function savesAndLoadsAsAMatFile(testCase)
            [ws, ~] = regressionWorkflow();
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fixture.Folder;
            file = fullfile(folder, "workflow.mat");
            save(ws, file);
            loaded = patworks.app.WorkflowState.load(file);
            testCase.verifyClass(loaded, 'patworks.app.WorkflowState');
            testCase.verifyEqual(loaded.Stamps, ws.Stamps);
            testCase.verifyEqual(loaded.Inputs, ws.Inputs);
            testCase.verifyEqual(loaded.Model, ws.Model);
            testCase.verifyEqual(generateCode(loaded), generateCode(ws));
            other = fullfile(folder, "other.mat");
            x = 1; %#ok<NASGU> saved by name
            save(other, 'x');
            testCase.verifyError(@() patworks.app.WorkflowState.load(other), 'patworks:app:WorkflowFile');
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function modelWindowResultIsReproducedByTheScript(testCase)
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            ws = useDefaultSplits(ws);
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            ticket = inputStamps(ws, "model");
            app = patworks.app.Model(d, Recipe=modelRecipe(ws), Splits=ws.Splits, Visible="off");
            testCase.addTeardown(@() close(app));
            setGrid(app, 1, 4);
            runCrossValidation(app);
            setValue(app, 3);
            r = result(app);
            ws = accept(ws, "Model", r, InputStamps=ticket);
            testCase.verifyFalse(isStale(ws, "model"));
            testCase.verifyGreaterThan(ws.TestSeenAt, 0, 'Beer has test rows; the window predicted them.');
            got = runScript(generateCode(ws), d);
            testCase.verifyEqual(got.model, r.Model);
            testCase.verifyTrue(isequal(got.fitted, r.Fitted), 'fitted');
            testCase.verifyTrue(isequal(got.cv, r.CV), 'cv');
        end
    end
end

function [ws, parts] = regressionWorkflow()
    % Beer with one scan excluded, default splits, a recipe, a selector
    % and a PLS model, fitted and cross-validated by plain API calls.
    d = patworks.datasets.load("beer");
    ws = patworks.app.WorkflowState(d);
    ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air spectrum"));
    ws = useDefaultSplits(ws);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1)});
    ws = setRecipe(ws, recipe);
    selector = patworks.featureSelection.FoldPLSSelector(Method="vip", Threshold=1, ...
        SupportModel=patworks.regression.PLS(NumComponents=3));
    ws = setSelection(ws, "selector", selector);
    model = patworks.Pipeline([recipe.Steps, {selector, patworks.regression.PLS(NumComponents=3)}]);
    cal = ws.Calibration;
    y = responses(ws);
    fitted = fit(model, cal, y);
    cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
        Scoring="rmse", NJobs=1);
    ws = setModel(ws, model, Fitted=fitted, CV=cv);
    parts = struct('d', d, 'recipe', recipe, 'selector', selector, 'model', model);
end

function out = runScript(code, d)
    % Run a generated script with the original data in d; return what it defines.
    [curated, cal, y, splits, recipe, selector, model, fitted, cv] = deal([]);
    eval(code);
    out = struct();
    out.curated = curated;
    out.cal = cal;
    out.y = y;
    out.splits = splits;
    out.recipe = recipe;
    out.selector = selector;
    out.model = model;
    out.fitted = fitted;
    out.cv = cv;
    out.d = d;
end

function splits = runScriptOnCal(code, cal) %#ok<INUSD> read by the code
    % Run a script whose data is named cal; return its splits.
    splits = [];
    eval(code);
end

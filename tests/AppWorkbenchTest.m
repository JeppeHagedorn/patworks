classdef AppWorkbenchTest < matlab.unittest.TestCase
    %AppWorkbenchTest - The workbench opens the stage windows and records their hand-offs
    %   patworks.app.Workbench drives patworks.app.WorkflowState through
    %   the app windows: each window is opened on the current state, a
    %   commit in it is accepted (undoably) with the stamps taken when it
    %   opened, a stage changed upstream while its window was open is
    %   stale on acceptance, a stage is never opened twice, and closing
    %   the workbench closes its windows. The windows are driven here by
    %   their public methods, as a click would. The assembled script is
    %   evaluated and compared with every stored result (isequal, isequaln
    %   where a CV result can hold NaN).

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function needsSpectralDataOrAWorkflow(testCase)
            testCase.verifyError(@() patworks.app.Workbench(magic(4), Visible="off"), ...
                'patworks:app:WorkbenchData');
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d);
            testCase.verifyError(@() patworks.app.Workbench(d, Workflow=ws, Visible="off"), ...
                'patworks:app:Workflow');
            testCase.verifyError(@() patworks.app.Workbench(Workflow=3, Visible="off"), ...
                'patworks:app:Workflow');
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function regressionChainIsReproducedByTheScript(testCase)
            % Data -> Explore -> CV scheme -> Preprocessing -> Variable
            % selection -> Model, every window opened by the workbench.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            testCase.verifyEqual(wb.Workflow.DataName, "d");
            status = overview(wb).Status;
            testCase.verifyEqual(status.', repmat("not started", 1, 8));
            testCase.verifyError(@() open(wb, "diagnostics"), 'patworks:app:NoModel');

            app = open(wb, "data");
            app.cutRange(1880, 2250);
            app.selectSpectra(2);
            app.excludeSelected("air spectrum");
            commit(app);
            rData = result(app);
            testCase.verifyEqual(wb.Workflow.Curation, rData.Curation);
            testCase.verifyEqual(wb.Workflow.Data, rData.Data);

            app = open(wb, "explore");
            app.selectSamples([3 7]);
            commit(app);
            rExplore = result(app);

            app = open(wb, "splits");
            commit(app);
            rSplits = result(app);

            app = open(wb, "recipe");
            app.addStep("SNV");
            commit(app);
            rRecipe = result(app);

            app = open(wb, "selection");
            app.run();
            app.acceptAsSelector();
            commit(app);
            rSelection = result(app);

            app = open(wb, "model");
            testCase.verifyClass(app, 'patworks.app.Model');
            setGrid(app, 1, 4);
            runCrossValidation(app);
            setValue(app, 3);
            commit(app);
            rModel = result(app);

            % Diagnostics and Validation look at the fitted model.
            app = open(wb, "diagnostics");
            testCase.verifyClass(app, 'patworks.app.Diagnostics');
            flag(app, 3, "check the cuvette");
            commit(app);
            rDiagnostics = result(app);
            testCase.verifyEqual(height(rDiagnostics.Flags), 1);
            testCase.verifyEqual(wb.Proposal.ExcludedSamples.SampleID, string(rDiagnostics.Flags.SampleID), ...
                'The flags alone become the proposal (not the air spectrum excluded before).');
            testCase.verifyEqual(wb.Proposal.ExcludedSamples.Occurrence, double(rDiagnostics.Flags.Occurrence));
            testCase.verifyEqual(wb.Workflow.Curation, rData.Curation, 'Nothing is applied.');
            app = open(wb, "validation");
            testCase.verifyClass(app, 'patworks.app.Validation');
            testCase.verifyEqual(lower(app.TestSeen), "test", ...
                'The model was chosen after its test predictions were seen.');
            commit(app);
            rValidation = result(app);

            ws = wb.Workflow;
            testCase.verifyTrue(isequaln(ws, result(wb)), 'result is the workflow');
            testCase.verifyEmpty(staleStages(ws));
            testCase.verifyTrue(isequaln(ws.Diagnostics, rmfield(rDiagnostics, 'Restore')));
            testCase.verifyTrue(isequaln(ws.Validation, rmfield(rValidation, 'Restore')));
            table_ = overview(wb);
            testCase.verifyEqual(table_.Status.', repmat("done", 1, 8));
            testCase.verifyEqual(table_.Window.', ["Data" "Explore" "CVScheme" "Preprocessing" ...
                "VariableSelection" "Model" "Diagnostics" "Validation"], 'Every window stays open: several at once.');
            testCase.verifyEqual(wb.OpenStages, ["data" "explore" "splits" "recipe" "selection" "model" ...
                "diagnostics" "validation"]);
            testCase.verifySubstring(wb.Script, "% Diagnostics (patworks.app.Diagnostics)");
            testCase.verifySubstring(wb.Script, "% Validation (patworks.app.Validation)");

            % Review flags: Data opens with the proposal merged, keyed on the original.
            close(window(wb, "data"));
            review = reviewFlags(wb);
            testCase.verifyEqual(review.Curation.keepRows(d), rDiagnostics.Curation.keepRows(d));
            testCase.verifyEqual(nnz(~review.Curation.keepRows(d)), 2, 'The air spectrum and the flagged scan.');
            testCase.verifySubstring(wb.Status, "1 flagged scan(s)", 'The flags are counted, not the curation.');
            close(review);
            testCase.verifySubstring(table_.Summary(4), "SNV");
            % Beer has test rows and the Model window predicted them.
            testCase.verifySubstring(wb.Script, "after results on the test rows were seen");
            testCase.verifyEqual(wb.Script, generateCode(wb));

            got = runScript(generateCode(wb), d);
            testCase.verifyEqual(got.curated, ws.Data);
            testCase.verifyEqual(got.curated, rData.Data);
            testCase.verifyEqual(got.cal, ws.Calibration);
            testCase.verifyEqual(got.y, responses(ws));
            testCase.verifyEqual(got.pca, rExplore.PCA);
            testCase.verifyTrue(isequaln(got.pcaFitted, rExplore.Fitted), 'pcaFitted');
            testCase.verifyTrue(isequaln(got.t2, rExplore.T2), 't2');
            testCase.verifyTrue(isequaln(got.q, rExplore.Q), 'q');
            testCase.verifyEqual(got.exploreSamples, rExplore.Samples);
            testCase.verifyEqual(got.splits, rSplits.Splits);
            testCase.verifyEqual(got.recipe, rRecipe.Recipe);
            testCase.verifyEqual(got.selector, rSelection.Selection.Step);
            testCase.verifyEqual(got.model, rModel.Model);
            testCase.verifyTrue(isequaln(got.fitted, rModel.Fitted), 'fitted');
            testCase.verifyTrue(isequaln(got.cv, rModel.CV), 'cv');
            testCase.verifyEqual(got.d, d, 'The script leaves the original as it was.');
        end

        function classificationChainIsReproducedByTheScript(testCase)
            % Data -> CV scheme -> Preprocessing -> Classification; the
            % stages between are shown as skipped.
            iris = patworks.datasets.load("iris");
            d = iris.rows(1:3:150);
            wb = testCase.openWorkbench(d, Task="classification");

            app = open(wb, "data");
            app.selectSpectra(4);
            app.excludeSelected("odd scan");
            commit(app);

            app = open(wb, "splits");
            commit(app);
            rSplits = result(app);

            app = open(wb, "recipe");
            app.addStep("MeanCenter");
            commit(app);
            rRecipe = result(app);

            app = open(wb, "model");
            testCase.verifyClass(app, 'patworks.app.Classification', 'The task picks the window.');
            app.setGrid(1, 3);
            app.runCrossValidation();
            commit(app);
            rModel = result(app);

            app = open(wb, "diagnostics");
            commit(app);
            app = open(wb, "validation");
            commit(app);
            rValidation = result(app);
            testCase.verifyTrue(istable(rValidation.ClassReports), 'A classifier: per-class reports.');

            ws = wb.Workflow;
            testCase.verifyEqual(ws.Task, "classification");
            testCase.verifyEmpty(staleStages(ws));
            status = overview(wb).Status;
            testCase.verifyEqual(status([2 5]).', ["skipped" "skipped"]);
            testCase.verifyEqual(status([1 3 4 6 7 8]).', repmat("done", 1, 6));

            got = runScript(generateCode(wb), d);
            testCase.verifyEqual(got.curated, ws.Data);
            testCase.verifyEqual(got.y, responses(ws));
            testCase.verifyEqual(got.splits, rSplits.Splits);
            testCase.verifyEqual(got.recipe, rRecipe.Recipe);
            testCase.verifyEqual(got.model, rModel.Model);
            testCase.verifyTrue(isequaln(got.fitted, rModel.Fitted), 'fitted');
            testCase.verifyTrue(isequaln(got.cv, rModel.CV), 'cv');
        end

        function modelWithoutASplitsStageRecordsTheSplitsItUsed(testCase)
            % The window showed and used its default design: it becomes the
            % splits stage, so the script makes the same CV.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "model", Window="Model");
            setGrid(app, 1, 3);
            runCrossValidation(app);
            setValue(app, 2);
            commit(app);
            r = result(app);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Splits, r.Splits);
            testCase.verifyEmpty(staleStages(ws));
            got = runScript(generateCode(wb), d);
            testCase.verifyEqual(got.splits, r.Splits);
            testCase.verifyEqual(got.model, r.Model);
            testCase.verifyTrue(isequaln(got.fitted, r.Fitted), 'fitted');
            testCase.verifyTrue(isequaln(got.cv, r.CV), 'cv');
        end

        function exploreLimitsAtAnotherConfidenceAreInTheScript(testCase)
            % Explore at 99 %: the script fits t2 and q at 99 % too; at the
            % default 95 % it writes no Confidence (as before).
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "explore");
            commit(app);
            testCase.verifyFalse(contains(generateCode(wb), "Confidence"));
            app.setConfidence(0.99);
            commit(app);
            r = result(app);
            script = generateCode(wb);
            testCase.verifySubstring(script, "HotellingT2(pcaFitted, Confidence=0.99)");
            testCase.verifySubstring(script, "QResiduals(pcaFitted, Confidence=0.99)");
            got = runScript(script, d);
            testCase.verifyTrue(isequaln(got.pcaFitted, r.Fitted), 'pcaFitted');
            testCase.verifyTrue(isequaln(got.t2, r.T2), 't2');
            testCase.verifyTrue(isequaln(got.q, r.Q), 'q');
            testCase.verifyEqual(got.t2.Confidence, 0.99);
        end

        function upstreamChangeWhileAWindowIsOpenMakesItsResultStale(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            pre = open(wb, "recipe");
            pre.addStep("SNV");
            % While Preprocessing is open, Data cuts a range and hands back.
            data = open(wb, "data");
            data.cutRange(1880, 2250);
            commit(data);
            commit(pre);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Recipe, result(pre).Recipe, 'The result is stored as it is.');
            testCase.verifyTrue(isStale(ws, "recipe"), 'It was chosen on the uncut spectra.');
            testCase.verifyEqual(overview(wb).Status(4), "stale");
            testCase.verifySubstring(wb.Status, "stale");
            testCase.verifySubstring(wb.Script, "% STALE: the recipe stage");
            % Nothing is rerun: reopening the stage and handing back makes it current.
            close(pre);
            testCase.verifyEqual(wb.OpenStages, "data");
            again = open(wb, "recipe");
            testCase.verifyNotSameHandle(again, pre);
            commit(again);
            testCase.verifySubstring(strjoin(summary(wb).Details{1}, " | "), "1 cut: 1880–2250 nm");
            testCase.verifyFalse(isStale(wb.Workflow, "recipe"));
            testCase.verifyEqual(overview(wb).Status(4), "done");
        end

        function splitsOfOtherRowsAreNotAdopted(testCase)
            % No CV scheme was chosen, and the calibration rows change
            % while Model is open: its result is stored stale, and its
            % splits (over the rows of before) do not become the splits
            % stage. The reopened window makes its design on the rows of now.
            d = patworks.datasets.load("beer");   % calibration rows 1:40, one scan each
            wb = testCase.openWorkbench(d);
            data = open(wb, "data");
            data.selectSpectra(2);
            data.excludeSelected("air spectrum");
            commit(data);
            app = open(wb, "model", Window="Model");
            data.includeSamples(d.SampleID(2));
            commit(data);
            setGrid(app, 1, 3);
            runCrossValidation(app);
            setValue(app, 2);
            testCase.assertEqual(testedRows(result(app).Splits), (1:39).', 'Opened on 39 rows.');
            commit(app);
            ws = wb.Workflow;
            testCase.verifyEmpty(ws.Splits, 'A design of 39 rows is no design of the 40 rows.');
            testCase.verifyEqual(status(ws, "splits"), "empty");
            testCase.verifyEqual(ws.Model, result(app).Model, 'The result is stored as it is.');
            testCase.verifyTrue(isStale(ws, "model"));
            testCase.verifySubstring(wb.Status, "stale");
            testCase.verifyFalse(app.IsDirty, 'It was handed back.');
            close(app);
            again = open(wb, "model", Window="Model");
            testCase.verifyEqual(testedRows(result(again).Splits), (1:40).');
            runCrossValidation(again);
            setValue(again, 2);
            commit(again);
            ws = wb.Workflow;
            testCase.verifyFalse(isStale(ws, "model"));
            testCase.verifyEqual(ws.Splits, result(again).Splits);
            testCase.verifyEqual(testedRows(ws.Splits), (1:40).');

            % Fewer rows now: stored stale too, not refused.
            wb = testCase.openWorkbench(d);
            app = open(wb, "model", Window="Model");
            data = open(wb, "data");
            data.selectSpectra(2);
            data.excludeSelected("air spectrum");
            commit(data);
            setGrid(app, 1, 3);
            runCrossValidation(app);
            setValue(app, 2);
            commit(app);
            testCase.verifyFalse(contains(app.Status, "Not handed back"));
            testCase.verifyFalse(app.IsDirty);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Model, result(app).Model);
            testCase.verifyTrue(isStale(ws, "model"));
            testCase.verifyEqual(status(ws, "splits"), "empty");
        end

        function handOffsAndClearsAreUndoable(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "splits");
            commit(app);
            splits = wb.Workflow.Splits;
            testCase.verifyNotEmpty(splits);
            testCase.verifyTrue(wb.CanUndo);
            undo(wb);
            testCase.verifyEmpty(wb.Workflow.Splits);
            testCase.verifyEqual(overview(wb).Status(3), "not started");
            redo(wb);
            testCase.verifyEqual(wb.Workflow.Splits, splits);
            clearStage(wb, "splits");
            testCase.verifyEmpty(wb.Workflow.Splits);
            undo(wb);
            testCase.verifyEqual(wb.Workflow.Splits, splits);
            testCase.verifyEqual(overview(wb).Status(3), "done");
        end

        function aStageIsNeverOpenedTwice(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            first = open(wb, "recipe");
            second = open(wb, "Preprocessing");
            testCase.verifySameHandle(second, first);
            testCase.verifySubstring(wb.Status, "already open");
            model = open(wb, "model", Window="Model");
            other = open(wb, "model", Window="Classification");
            testCase.verifySameHandle(other, model, 'One window per stage, whichever is asked.');
            testCase.verifyEqual(wb.OpenStages, ["recipe" "model"]);
            testCase.verifySameHandle(window(wb, "recipe"), first);
            testCase.verifyEmpty(window(wb, "data"));
            testCase.verifyError(@() open(wb, "diagnostics"), 'patworks:app:NoModel');
            testCase.verifyError(@() open(wb, "tuning"), 'patworks:app:UnknownStage');
            testCase.verifyError(@() open(wb, "recipe", Window="Model"), 'patworks:app:UnknownWindow');
            % A window closed by itself is forgotten.
            close(first);
            testCase.verifyEqual(wb.OpenStages, "model");
        end

        function closingTheWorkbenchClosesItsWindows(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            pre = open(wb, "recipe");
            pre.addStep("SNV");
            cv = open(wb, "splits");
            testCase.verifyEqual(dirtyWindows(wb), "Preprocessing", ...
                'Closing with the button asks about this one.');
            close(wb);
            testCase.verifyTrue(wb.IsClosed);
            testCase.verifyTrue(pre.IsClosed);
            testCase.verifyTrue(cv.IsClosed);
            testCase.verifyEmpty(wb.OpenStages);
            testCase.verifyError(@() commit(pre), 'patworks:app:Closed');
            % delete closes them too.
            other = testCase.openWorkbench(d);
            explore = open(other, "explore");
            delete(other);
            testCase.verifyTrue(explore.IsClosed);
        end

        function reviewFlagsOpensDataWithTheProposalMerged(testCase)
            % Two replicate scans per SampleID. Data has excluded the first
            % scan of S1; the proposal names the second scan of S1 and the
            % first of S3, keyed over the original data as Curation keys
            % them (in the curated data S1's second scan is its first row).
            d = replicateBeer();
            wb = testCase.openWorkbench(d);
            testCase.verifyError(@() reviewFlags(wb), 'patworks:app:NoProposal');
            app = open(wb, "data");
            app.selectSpectra(1);
            app.excludeSelected("air spectrum");
            commit(app);
            close(app);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Curation.ExcludedSamples.Occurrence, 1);
            testCase.verifyEqual(string(ws.Data.SampleID(1)), "S1", 'S1 scan 2 is the first curated row.');

            proposal = patworks.Curation().excludeRows(d, [2 5], Reason=["Q/Qlim 2.3"; "Cook's 0.41"]);
            testCase.verifyEqual(proposal.ExcludedSamples.SampleID, ["S1"; "S3"]);
            testCase.verifyEqual(proposal.ExcludedSamples.Occurrence, [2; 1]);
            % Expected: the same scans excluded on the original, independently.
            expected = ws.Curation.excludeRows(d, 2, Reason="Q/Qlim 2.3") ...
                .excludeRows(d, 5, Reason="Cook's 0.41");
            review = reviewFlags(wb, proposal);
            testCase.verifyClass(review, 'patworks.app.Data');
            testCase.verifyEqual(review.Curation, expected);
            testCase.verifyEqual(wb.Workflow.Curation, ws.Curation, 'Nothing changes until Data hands back.');
            commit(review);
            testCase.verifyEqual(wb.Workflow.Curation, expected);
            kept = expected.keepRows(d);
            testCase.verifyEqual(find(~kept).', [1 2 5]);
            testCase.verifyEqual(wb.Workflow.Data, d.rows(kept));
            % With Data open, it is brought to the front instead.
            testCase.verifySameHandle(reviewFlags(wb, proposal), review);
            close(review);
            % A scan excluded already keeps its reason.
            again = reviewFlags(wb, patworks.Curation().excludeRows(d, 2, Reason="other"));
            testCase.verifyEqual(again.Curation, expected);
            close(again);
            other = patworks.Curation().excludeSamples("no such sample");
            testCase.verifyError(@() reviewFlags(wb, other), 'patworks:app:Proposal');
        end

        function modelWindowsNameScansAsTheCurationDoes(testCase)
            % S1 has two scans; Data excludes the first. In the curated
            % rows the second is S1's only row, yet every window names it
            % scan 2, as patworks.Curation does.
            d = replicateBeer();
            curation = patworks.Curation().excludeRows(d, 1, Reason="air spectrum");
            curated = curation.apply(d);
            testCase.verifyEqual(string(curated.SampleID(1)), "S1");
            app = patworks.app.Model(curated, Curation=curation, Visible="off");
            testCase.addTeardown(@() close(app));
            app.highlightSample(1);
            testCase.verifySubstring(app.Status, "S1 · row 1 · scan 2");
            plain = patworks.app.Model(curated, Visible="off");
            testCase.addTeardown(@() close(plain));
            plain.highlightSample(1);
            testCase.verifyFalse(contains(plain.Status, "scan"), 'Without the curation: one scan of S1.');
            testCase.verifyEqual(result(app).Model, result(plain).Model, 'The curation only names scans.');
            testCase.verifyEqual(generateCode(app), generateCode(plain));

            iris = patworks.datasets.load("iris");
            ids = "S" + string(ceil((1:iris.NumSamples).' / 2));
            flowers = patworks.SpectralData(iris.X, Axis=iris.Axis, Samples=iris.Samples, SampleIDs=ids, ...
                ClassColumn=iris.ClassColumn);
            flowerCuration = patworks.Curation().excludeRows(flowers, 1);
            classified = patworks.app.Classification(flowerCuration.apply(flowers), Curation=flowerCuration, ...
                Visible="off");
            testCase.addTeardown(@() close(classified));
            classified.highlightSample(1);
            testCase.verifySubstring(classified.Status, "S1 · row 1 · scan 2");

            % The Workbench passes the curation to Model and Classification.
            wb = testCase.openWorkbench(d);
            data = open(wb, "data");
            data.selectSpectra(1);
            data.excludeSelected("air spectrum");
            commit(data);
            model = open(wb, "model", Window="Model");
            model.highlightSample(1);
            testCase.verifySubstring(model.Status, "S1 · row 1 · scan 2");
        end

        function savesAndOpensWorkflows(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "recipe");
            app.addStep("SNV");
            commit(app);
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "workflow.mat");
            save(wb, file);
            testCase.verifyError(@() load(wb, file), 'patworks:app:WindowsOpen');
            close(app);

            reopened = patworks.app.Workbench(Workflow=patworks.app.WorkflowState.load(file), Visible="off");
            testCase.addTeardown(@() deleteIfValid(reopened));
            testCase.verifyEqual(reopened.Workflow.Recipe, wb.Workflow.Recipe);
            testCase.verifyEqual(reopened.Script, wb.Script);

            clearStage(wb, "recipe");
            load(wb, file);
            testCase.verifyEqual(wb.Workflow.Recipe, reopened.Workflow.Recipe);
            undo(wb);
            testCase.verifyEmpty(wb.Workflow.Recipe, 'Opening a workflow is undoable.');
        end

        function undoThenANewHandOffMakesAnOpenWindowStale(testCase)
            % Accept M2, open Validation on it, undo, accept M3: the
            % Validation window shows M2's statistics, so its hand-off is
            % stale (a stamp from the undone branch is never reused).
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "splits");
            commit(app);
            close(app);
            model = open(wb, "model", Window="Model");
            setGrid(model, 1, 4);
            runCrossValidation(model);
            setValue(model, 2);
            commit(model);                         % M2
            validation = open(wb, "validation");   % its statistics are M2's
            undo(wb);                              % M2 taken back
            testCase.verifyEmpty(wb.Workflow.Model);
            setValue(model, 3);
            commit(model);                         % M3, from the window still open
            testCase.verifyFalse(isStale(wb.Workflow, "model"));
            commit(validation);
            ws = wb.Workflow;
            testCase.verifyTrue(isStale(ws, "validation"), 'Its statistics are of M2, not of M3.');
            testCase.verifyEqual(overview(wb).Status(8), "stale");
            testCase.verifySubstring(wb.Script, "% STALE: the validation stage");
            % Undoing a hand-off loses no record that the test rows were
            % seen: the Model window showed them, so M3 is marked.
            testCase.verifySubstring(overview(wb).Summary(6), "chosen after the test rows were seen");
            testCase.verifySubstring(wb.Script, "after results on the test rows were seen");
        end

        function secondHandOffFromTheSameWindowIsCurrent(testCase)
            % The first hand-off set the splits stage from the window's
            % design; the window's ticket takes them, so its next hand-off
            % is current although nothing changed upstream.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "model", Window="Model");
            setGrid(app, 1, 3);
            runCrossValidation(app);
            setValue(app, 2);
            commit(app);
            testCase.verifyFalse(isStale(wb.Workflow, "model"));
            setValue(app, 3);
            commit(app);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Model, result(app).Model);
            testCase.verifyFalse(isStale(ws, "model"), 'Nothing changed while it was open.');
            testCase.verifyFalse(contains(wb.Script, "STALE"));
            testCase.verifyFalse(contains(wb.Status, "stale"));
        end

        function proposalIsTheFlagsAndNotOfferedWhenStale(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            data = open(wb, "data");
            data.selectSpectra(2);
            data.excludeSelected("air spectrum");
            commit(data);
            close(data);
            model = open(wb, "model", Window="Model");
            setGrid(model, 1, 3);
            runCrossValidation(model);
            setValue(model, 3);
            commit(model);
            diagnostics = open(wb, "diagnostics");
            flag(diagnostics, [3 5], "check the cuvette");
            commit(diagnostics);
            flags = result(diagnostics).Flags;
            proposal = wb.Proposal;
            testCase.verifyEqual(height(proposal.ExcludedSamples), 2, 'Only the two flags.');
            testCase.verifyEqual(proposal.ExcludedSamples.SampleID, string(flags.SampleID));
            testCase.verifyEqual(proposal.ExcludedSamples.Occurrence, double(flags.Occurrence));
            testCase.verifyEqual(proposal.ExcludedSamples.Reason, string(flags.Reason));
            testCase.verifyFalse(ismember(string(d.SampleID(2)), proposal.ExcludedSamples.SampleID));
            testCase.verifySubstring(overview(wb).Summary(7), "2 scan(s) flagged");
            review = reviewFlags(wb);
            testCase.verifySubstring(wb.Status, "2 flagged scan(s)");
            testCase.verifyEqual(nnz(~review.Curation.keepRows(d)), 3, 'The curation and the two flags.');
            close(review);

            % The air spectrum is taken back in Data: Diagnostics is stale
            % and its flags are not offered (nor the scan excluded again).
            data = open(wb, "data");
            data.includeSamples(d.SampleID(2));
            commit(data);
            close(data);
            testCase.verifyTrue(isStale(wb.Workflow, "diagnostics"));
            testCase.verifyEmpty(wb.Proposal);
            testCase.verifyError(@() reviewFlags(wb), 'patworks:app:StaleProposal');

            % A proposal given to reviewFlags is kept until Data hands back.
            mine = patworks.Curation().excludeRows(d, 4, Reason="mine");
            review = reviewFlags(wb, mine);
            testCase.verifyEqual(wb.Proposal, mine);
            kept = review.Curation.keepRows(d);
            testCase.verifyTrue(kept(2), 'The scan taken back stays in.');
            testCase.verifyFalse(kept(4));
            commit(review);
            testCase.verifyEmpty(wb.Proposal, 'Reviewed: Data handed back.');
        end

        function refusedHandOffKeepsTheWindowDirty(testCase)
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            pre = open(wb, "recipe");
            pre.addStep("SNV");
            testCase.verifyTrue(pre.IsDirty);
            % A result the workflow cannot store (not a Preprocessing result).
            notify(pre, 'Committed', patworks.app.internal.CommittedData(struct('Nothing', 1)));
            testCase.verifyTrue(pre.IsDirty, 'Nothing was stored: still not handed back.');
            testCase.verifySubstring(pre.Status, "Not handed back");
            testCase.verifySubstring(wb.Status, "Not applied");
            testCase.verifyEmpty(wb.Workflow.Recipe);
            testCase.verifyEqual(dirtyWindows(wb), "Preprocessing", 'Closing asks about it.');
            commit(pre);
            testCase.verifyFalse(pre.IsDirty);
            testCase.verifySubstring(pre.Status, "Handed back");
            testCase.verifyEqual(wb.Workflow.Recipe, result(pre).Recipe);
        end

        function closeAllStillAsksAboutTheWorkbench(testCase)
            % "Close all" in the prompt about stage windows closes them and
            % then runs the workbench's own close request, which asks about
            % its hand-offs not used yet (a visible window asks).
            d = patworks.datasets.load("beer");
            try
                wb = patworks.app.Workbench(d, Visible="on");
            catch problem
                testCase.assumeFail("No visible window here: " + string(problem.message));
            end
            testCase.addTeardown(@() deleteIfValid(wb));
            splits = open(wb, "splits");
            commit(splits);                        % the workbench holds a hand-off not used
            testCase.verifyTrue(wb.IsDirty);
            pre = open(wb, "recipe");
            pre.addStep("SNV");                    % a window with changes not handed back
            onCascadeAnswer(wb, 1);                % "Close all"
            testCase.verifyTrue(pre.IsClosed);
            testCase.verifyTrue(splits.IsClosed);
            testCase.verifyFalse(wb.IsClosed, 'The workbench asks about its own changes first.');
            onCascadeAnswer(wb, 2);                % "Cancel" changes nothing
            testCase.verifyFalse(wb.IsClosed);
        end

        function stageKeysWorkInTheScript(testCase)
            % The script is read-only: clicking into it does not take the
            % stage keys away.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            script = findobj(wb.Figure, 'Tag', 'Script');
            try
                wb.Figure.CurrentObject = script;
            catch problem
                testCase.assumeFail("CurrentObject cannot be set here: " + string(problem.message));
            end
            testCase.assumeEqual(wb.Figure.CurrentObject, script);
            wb.Figure.WindowKeyPressFcn(wb.Figure, struct('Key', '4', 'Modifier', {{}}));
            testCase.verifySubstring(wb.Status, "Stage Preprocessing");
            wb.Figure.WindowKeyPressFcn(wb.Figure, struct('Key', 'downarrow', 'Modifier', {{}}));
            testCase.verifySubstring(wb.Status, "Stage Variable selection");
            % Enter, Space and Delete stay the script's: no stage window
            % opens and nothing is cleared while reading the script.
            for name = ["return" "space" "delete" "backspace"]
                wb.Figure.WindowKeyPressFcn(wb.Figure, struct('Key', char(name), 'Modifier', {{}}));
                testCase.verifyEmpty(wb.OpenStages, name);
                testCase.verifySubstring(wb.Status, "Stage Variable selection", name);
            end
        end

        function opensEmptyAndImportsAFile(testCase)
            % No data: every stage waits for Import; importData reads the
            % file, and the script reads it again.
            wb = patworks.app.Workbench(Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            testCase.verifyEmpty(wb.Workflow);
            testCase.verifyEqual(unique(overview(wb).Status), "not available yet");
            testCase.verifyError(@() open(wb, "data"), 'patworks:app:NoData');
            testCase.verifyError(@() save(wb, "unused.mat"), 'patworks:app:NoData');
            testCase.verifySubstring(generateCode(wb), "% No data yet");
            testCase.verifySubstring(strjoin(summary(wb).Details{1}), "Import");

            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "mini.csv");
            ids = "s" + string((1:12).');
            X = (1:12).' / 10 + sin((1:6) / 2);
            writetable([table(ids, (1:12).' / 4, VariableNames=["SampleID" "Fat"]), ...
                array2table(X, VariableNames=string(1100:2:1110))], file);
            importData(wb, file, ResponseColumns="auto");
            ws = wb.Workflow;
            testCase.verifyEqual(ws.DataName, "mini");
            testCase.verifyEqual(ws.Original, patworks.io.readTable(file, ResponseColumns="Fat"));
            testCase.verifyEqual(ws.Original.X, X, 'AbsTol', 1e-12);
            testCase.verifyEqual(ws.Original.Y, (1:12).' / 4, 'AbsTol', 1e-12);
            testCase.verifyEqual(overview(wb).Status(1), "not started");
            code = generateCode(wb);
            testCase.verifySubstring(code, "mini = patworks.io.readTable(");
            [mini, curated] = deal([]);
            eval(code);
            testCase.verifyEqual(mini, ws.Original);
            testCase.verifyEqual(curated, ws.Data);
            testCase.verifySubstring(strjoin(summary(wb).Details{1}, " | "), "Read from mini.csv");
            undo(wb);
            testCase.verifyEmpty(wb.Workflow, 'Undo takes the import back.');
            redo(wb);
            testCase.verifyEqual(wb.Workflow, ws);
        end

        function hiddenWindowNeverOpensADialog(testCase)
            % A file dialog or prompt would wait for an answer forever in
            % a hidden window (tests, guide examples): the buttons say why
            % in the status bar instead, and the close button closes.
            wb = patworks.app.Workbench(patworks.datasets.load("beer"), Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            for tag = ["ImportData" "SaveWorkflow" "LoadWorkflow" "PredictNewData"]
                button = findall(wb.Figure, 'Tag', tag);
                button.ButtonPushedFcn(button, []);
                testCase.verifySubstring(wb.Status, "opens a dialog only in a visible window", tag);
            end
            app = open(wb, "recipe");
            app.addStep("SNV");                    % changes not handed back
            wb.Figure.CloseRequestFcn(wb.Figure, []);
            testCase.verifyTrue(wb.IsClosed, 'Closed without a prompt.');
            testCase.verifyTrue(app.IsClosed);
        end

        function summaryShowsStageOutputsAndStaleness(testCase)
            % The Summary reads what the stages hold: the curation, the
            % splits, the recipe, the model with the chosen value and the
            % RMSEC of the curve the window handed back and the RMSECV of
            % its CV; a stale stage is marked (coral) and nothing is refitted.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d, DataName="beer");
            ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air spectrum"));
            ws = useDefaultSplits(ws);
            recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
            ws = setRecipe(ws, recipe);
            model = patworks.Pipeline([recipe.Steps, {patworks.regression.PLS(NumComponents=2)}]);
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            curve = table([1; 2; 3], [0.9; cv.Score; 0.7], [0.8; 0.456; 0.3], ...
                'VariableNames', {'NumComponents', 'RMSECV', 'RMSEC'});
            ws = accept(ws, "Model", struct('Model', model, 'Fitted', fit(model, cal, y), 'CV', cv, ...
                'Splits', ws.Splits, 'Curve', curve));
            testCase.verifyEqual(ws.ModelCurve, curve);

            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            testCase.verifyEqual(wb.View, "summary");
            table_ = summary(wb);
            details = @(stage) strjoin(table_.Details{table_.Stage == stage}, " | ");
            testCase.verifySubstring(details("data"), "59 of 60 spectra");
            testCase.verifySubstring(details("data"), "1 excluded: " + d.SampleID(2) + " (air spectrum)");
            testCase.verifySubstring(details("splits"), "venetian");
            testCase.verifySubstring(details("recipe"), "SNV");
            testCase.verifySubstring(details("model"), "PLS · NumComponents = 2");
            testCase.verifySubstring(details("model"), "RMSEC 0.456");
            testCase.verifySubstring(details("model"), "RMSECV " + sprintf('%.4g', cv.Score));
            % RPDCV of the stored CV pairs, its denominator named.
            rpdcv = std(cv.PooledTruth) / cv.Score;
            testCase.verifySubstring(details("model"), "RPDCV " + sprintf('%.4g', rpdcv) + " | RPD = SD/RMSE");
            testCase.verifyEqual(table_.Status(table_.Stage == "model"), "done");
            % The plots are drawn from the stored curve and CV when shown.
            showView(wb, "script");
            testCase.verifyEqual(wb.View, "script");
            showView(wb, "summary");
            curveAxes = findall(wb.Figure, 'Tag', 'SummaryCurve');
            testCase.verifyNotEmpty(curveAxes);
            testCase.verifyEqual(curveAxes.Title.String, 'Cross-validation');
            % The key figures on top; the plots beside the stages' text.
            figures = string(findall(wb.Figure, 'Tag', 'SummaryKeyFigures').Text);
            testCase.verifySubstring(figures, "PLS · 2 LV");
            testCase.verifySubstring(figures, "RMSECV <b>" + sprintf('%.4g', cv.Score));
            plots = findall(wb.Figure, 'Tag', 'SummaryPlots');
            text = findall(wb.Figure, 'Tag', 'SummaryText');
            testCase.verifyEqual(plots.Layout.Row, text.Layout.Row);
            testCase.verifyEqual(plots.Layout.Column, 2);

            stale = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
            wb2 = patworks.app.Workbench(Workflow=stale, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb2));
            table_ = summary(wb2);
            testCase.verifyEqual(table_.Status(table_.Stage == "model"), "stale");
            modelLines = table_.Details{table_.Stage == "model"};
            testCase.verifyEqual(modelLines(end), "stale: its inputs changed, reopen it to update");
            testCase.verifySubstring(strjoin(modelLines, " | "), "RMSECV", 'The stale values are still shown.');
            html = string(findall(wb2.Figure, 'Tag', 'SummaryText').Text);
            testCase.verifySubstring(html, "color:#E15759");
            figures = findall(wb2.Figure, 'Tag', 'SummaryKeyFigures');
            testCase.verifySubstring(string(figures.Text), "stale");
            testCase.verifyEqual(figures.FontColor, patworks.app.internal.AppTheme.Error, AbsTol=1e-6);
            showView(wb2, "script");
            showView(wb2, "summary");
            testCase.verifySubstring(string(findall(wb2.Figure, 'Tag', 'SummaryCurve').Title.String), "(stale)");
            testCase.verifyEqual(wb2.Workflow, stale, 'Nothing is refitted.');
        end

        function summaryCurveFollowsASecondHandOff(testCase)
            % Model hands back the same model with a longer curve: the model
            % stage keeps its stamp (nothing downstream goes stale), and the
            % Summary draws the new curve; undo brings the short one back.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            app = open(wb, "model", Window="Model");
            setGrid(app, 1, 3);
            runCrossValidation(app);
            setValue(app, 2);
            commit(app);
            showView(wb, "summary");
            testCase.assertEqual(height(wb.Workflow.ModelCurve), 3);
            testCase.verifyEqual(longestLine(wb, 'SummaryCurve'), 3);
            stamp = wb.Workflow.Stamps.model;
            setGrid(app, 1, 8);
            runCrossValidation(app);
            setValue(app, 2);
            commit(app);
            testCase.assertEqual(wb.Workflow.Stamps.model, stamp, 'The same model, fit and CV.');
            testCase.assertEqual(height(wb.Workflow.ModelCurve), 8);
            testCase.verifyEqual(longestLine(wb, 'SummaryCurve'), 8);
            undo(wb);
            testCase.assertEqual(height(wb.Workflow.ModelCurve), 3);
            testCase.verifyEqual(longestLine(wb, 'SummaryCurve'), 3);
        end

        function summaryPlotsFollowTheTaskOfAnOpenedWorkflow(testCase)
            % A stale model stage keeps its stamp and status when only the
            % task is changed (setTask) and the saved workflow is opened:
            % the regression plot of the CV predictions is not kept.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            curve = table([1; 2; 3], [0.9; cv.Score; 0.7], 'VariableNames', {'NumComponents', 'RMSECV'});
            ws = accept(ws, "Model", struct('Model', model, 'Fitted', fit(model, cal, y), 'CV', cv, ...
                'Splits', ws.Splits, 'Curve', curve));
            ws = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()}));
            other = setTask(ws, "classification");
            testCase.assertEqual(other.Stamps.model, ws.Stamps.model);
            testCase.assertEqual(status(other, "model"), "stale");
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "classification.mat");
            save(other, file);
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            showView(wb, "script");
            showView(wb, "summary");
            parity = findall(wb.Figure, 'Tag', 'SummaryParity');
            testCase.assertNotEmpty(findall(parity, 'Type', 'scatter'));
            % The axes name the response with its unit.
            label = wb.Workflow.Original.responseLabel(wb.Workflow.Response);
            testCase.verifyEqual(string(parity.XLabel.String), "Reference " + label);
            testCase.verifyEqual(string(parity.YLabel.String), "Predicted " + label);
            load(wb, file);
            testCase.assertEqual(wb.Workflow.Task, "classification");
            testCase.verifyEmpty(findall(parity, 'Type', 'scatter'));
            % The note in the empty plot has its size in pixels on every system.
            note = findall(parity, 'Tag', 'SummaryNote');
            testCase.assertNumElements(note, 1);
            testCase.verifyEqual(string(note.FontUnits), "pixels");
            testCase.verifyEqual(note.FontSize, patworks.app.internal.AppTheme.FontSize, AbsTol=0.01);
            undo(wb);
            testCase.verifyNotEmpty(findall(parity, 'Type', 'scatter'));
        end

        function summaryShowsTheRatiosOfTheValidationStage(testCase)
            % The Validation statistics give RPDC, RPDCV and RPDP with the
            % reference SD; statistics stored before RPD existed show none.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d, DataName="beer"));
            model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=2)});
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            window = patworks.app.Validation(ws.Fitted, ws.Data, CV=ws.CV, Visible="off");
            testCase.addTeardown(@() deleteIfValid(window));
            r = result(window);
            stats = r.Statistics;
            now = patworks.app.Workbench(Workflow=accept(ws, "Validation", r), Visible="off");
            testCase.addTeardown(@() deleteIfValid(now));
            expected = strjoin(["RPDC " "RPDCV " "RPDP "] + compose("%.4g", stats.RPD.'), " · ") + " | RPD = SD/RMSE";
            table_ = summary(now);
            testCase.verifySubstring(strjoin(table_.Details{table_.Stage == "model"}, " | "), expected);
            html = string(findall(now.Figure, 'Tag', 'SummaryText').Text);
            testCase.verifySubstring(html, "RPD (SD/RMSE)</th>");
            % The mean residual of the fit, rounding noise, is shown as 0.
            testCase.verifyLessThan(abs(stats.Bias(1)), 1e-12 * max(d.Y(:, 1)));
            testCase.verifySubstring(html, ">" + sprintf('%.4g', stats.RMSE(1)) + ...
                "</td><td style=""padding-right:12px"">0</td>");
            testCase.verifySubstring(html, "RPDP " + sprintf('%.4g', std(d.role("test").Y(:, 1)) / stats.RMSE(3)));

            r.Statistics = removevars(stats, {'ReferenceSD', 'RPD'});
            old = patworks.app.Workbench(Workflow=accept(ws, "Validation", r), Visible="off");
            testCase.addTeardown(@() deleteIfValid(old));
            table_ = summary(old);
            text = strjoin(table_.Details{table_.Stage == "model"}, " | ");
            testCase.verifySubstring(text, "RMSEP");
            testCase.verifySubstring(text, "RPDCV ");
            testCase.verifyFalse(contains(text, "RPDP"));
            testCase.verifyFalse(contains(string(findall(old.Figure, 'Tag', 'SummaryText').Text), "Ref SD"));
        end

        function theComponentsOfAPCRAreCalledPC(testCase)
            % As in Compare and Diagnostics; other models have LV.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d, DataName="beer"));
            pcr = patworks.Pipeline({patworks.regression.PCR(NumComponents=3)});
            ws = setModel(ws, pcr, Fitted=fit(pcr, ws.Calibration, responses(ws)));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            table_ = overview(wb);
            testCase.verifyTrue(startsWith(table_.Summary(table_.Stage == "model"), "PCR 3 PC"));
            showView(wb, "summary");
            testCase.verifySubstring(string(findall(wb.Figure, 'Tag', 'SummaryKeyFigures').Text), "PCR · 3 PC");
        end

        function compareSetsTheRecipeAndTheModelInOneStep(testCase)
            % Compare on the model row: its candidate sets the recipe and
            % the model (current: made with the recipe it set) in one
            % undoable step; its Restore is kept with the model stage.
            d = patworks.datasets.load("beer");
            wb = testCase.openWorkbench(d);
            button = findall(wb.Figure, 'Tag', 'Open_model_3');
            testCase.verifyEqual(string(button.Text), "Compare");
            testCase.verifyEqual(string(button.Enable), "on");
            app = open(wb, "model", Window="Compare");
            testCase.verifyClass(app, 'patworks.app.Compare');
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectCandidate("SNV", "PLS");
            r = result(app);
            commit(app);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Recipe, r.Recipe);
            testCase.verifyEqual(ws.Model, r.Model);
            testCase.verifyTrue(isequaln(ws.Fitted, r.Fitted));
            testCase.verifyTrue(isequaln(ws.CV, r.CV));
            testCase.verifyEqual(ws.ModelCurve, r.Curve);
            testCase.verifyEqual(ws.status("recipe"), "done");
            testCase.verifyEqual(ws.status("model"), "done", 'Made with the recipe it set: current.');
            testCase.verifyEqual(string(ws.Restores.model.Window), "patworks.app.Compare");
            testCase.verifyEmpty(ws.Restores.recipe);
            testCase.verifySubstring(strjoin(summary(wb).Details{summary(wb).Stage == "model"}, " | "), "RMSECV");
            testCase.verifySubstring(string(findall(wb.Figure, 'Tag', 'SummaryKeyFigures').Text), "RMSECV");

            got = runScript(generateCode(wb), d);
            testCase.verifyEqual(got.recipe, r.Recipe);
            testCase.verifyEqual(got.model, r.Model);
            testCase.verifyTrue(isequaln(got.fitted, r.Fitted), 'fitted');
            testCase.verifyTrue(isequaln(got.cv, r.CV), 'cv');

            undo(wb);
            testCase.verifyEqual(wb.Workflow.status("model"), "empty", 'One undo takes both stages back.');
            testCase.verifyEqual(wb.Workflow.status("recipe"), "empty");
            redo(wb);
            testCase.verifyEqual(wb.Workflow, ws);
            close(app);
            again = open(wb, "model", Window="Compare");
            testCase.verifyEqual(again.Restored, "state+cache", 'Compare reopens from the model stage.');
            testCase.verifyTrue(isequaln(again.Leaderboard, r.Leaderboard), 'Nothing is run again.');
            close(again);
            model = open(wb, "model", Window="Model");
            testCase.verifyEqual(model.Restored, "no", 'The Model window does not take a Compare Restore.');
            close(model);
            recipe = open(wb, "recipe");
            testCase.verifyEqual(result(recipe).Recipe, r.Recipe);
            close(recipe);
        end

        function compareIsOffWithASelectorOrForClassification(testCase)
            % Compare puts each recipe straight before the model: off, with
            % the reason in its tooltip, when the workflow holds a
            % selector, and for a classification task.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            ws = setSelection(ws, "none", []);
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            button = findall(wb.Figure, 'Tag', 'Open_model_3');
            testCase.verifyEqual(string(button.Enable), "on", 'A decision against a selection keeps it on.');
            ws = setSelection(ws, "selector", patworks.preprocessing.RangeSelector(Start=1200, End=2200));
            wb2 = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb2));
            button = findall(wb2.Figure, 'Tag', 'Open_model_3');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "Variable selection");
            testCase.verifyError(@() open(wb2, "model", Window="Compare"), 'patworks:app:NotAvailable');
            testCase.verifyEqual(string(findall(wb2.Figure, 'Tag', 'Open_model_1').Enable), "on");

            iris = patworks.datasets.load("iris");
            wb3 = testCase.openWorkbench(iris.rows(1:3:150), Task="classification");
            button = findall(wb3.Figure, 'Tag', 'Open_model_3');
            testCase.verifyEqual(string(button.Enable), "off");
            testCase.verifySubstring(string(button.Tooltip), "classification");
            testCase.verifyError(@() open(wb3, "model", Window="Compare"), 'patworks:app:NotAvailable');
        end

        function predictAppliesTheWorkflowModelToNewData(testCase)
            % Predict new data: the fitted model of the model stage with
            % its calibration rows and CV; nothing is stored in the
            % workflow, and closing the workbench closes Predict.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [calFile, newFile] = deal(fullfile(folder, "cal.csv"), fullfile(folder, "new.csv"));
            axisValues = 1100:4:1196;
            writeSpectra(calFile, 30, axisValues, 1);
            writeSpectra(newFile, 8, axisValues, 2);
            ws = patworks.app.WorkflowState.fromFile(calFile, ResponseColumns="auto");
            ws = useDefaultSplits(ws);
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            noModel = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(noModel));
            predictButton = findall(noModel.Figure, 'Tag', 'PredictNewData');
            testCase.verifyEqual(string(predictButton.Enable), "off");
            testCase.verifySubstring(string(predictButton.Tooltip), "Model stage");
            testCase.verifyError(@() openPredict(noModel, newFile), 'patworks:app:NoModel');

            ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            testCase.verifyEqual(string(findall(wb.Figure, 'Tag', 'PredictNewData').Enable), "on");
            app = openPredict(wb, newFile);
            testCase.verifyClass(app, 'patworks.app.Predict');
            newData = patworks.io.readTable(newFile, ResponseColumns="Fat");
            expected = patworks.app.Predict(ws.Fitted, newData, Calibration=cal, Response=1, CV=cv, ...
                Reference=newData.Y(:, 1), Visible="off");
            testCase.addTeardown(@() close(expected));
            testCase.verifyTrue(isequaln(rmfield(result(app), 'Restore'), rmfield(result(expected), 'Restore')));
            testCase.verifyError(@() openPredict(wb, newData), 'patworks:app:WindowsOpen');
            commit(app);
            testCase.verifyEqual(wb.Workflow, ws, 'Nothing is stored in the workflow.');
            testCase.verifySubstring(wb.Status, "not stored in the workflow");
            stale = patworks.app.Workbench(Workflow=setRecipe(ws, patworks.Pipeline({patworks.preprocessing.SNV()})), ...
                Visible="off");
            testCase.addTeardown(@() deleteIfValid(stale));
            testCase.verifyError(@() openPredict(stale, newData), 'patworks:app:NotAvailable');
            testCase.verifyEqual(string(findall(stale.Figure, 'Tag', 'PredictNewData').Enable), "off");
            close(wb);
            testCase.verifyTrue(app.IsClosed, 'Closing the workbench closes Predict.');
        end

        function predictCutsTheCuratedRangesAndMatchesResponsesByName(testCase)
            % The model was fitted on the curated columns: Predict gets the
            % new spectra without the ranges cut in the Data stage. The
            % reference is the response of the modelled name only; another
            % named column (a temperature) is no reference.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [calFile, newFile, otherFile] = deal(fullfile(folder, "cal.csv"), ...
                fullfile(folder, "new.csv"), fullfile(folder, "other.csv"));
            axisValues = 1100:4:1196;
            writeSpectra(calFile, 30, axisValues, 1);
            writeSpectra(newFile, 8, axisValues, 2);
            writeSpectra(otherFile, 8, axisValues, 3, "Temperature");
            ws = patworks.app.WorkflowState.fromFile(calFile, ResponseColumns="auto");
            ws = setCuration(ws, patworks.Curation().excludeRange(1150, 1170));
            ws = useDefaultSplits(ws);
            cal = ws.Calibration;
            testCase.assertLessThan(cal.NumVariables, numel(axisValues), 'A range is cut.');
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            y = responses(ws);
            ws = setModel(ws, model, Fitted=fit(model, cal, y));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));

            newData = patworks.io.readTable(newFile, ResponseColumns="Fat");
            curated = newData.select(':', ws.Curation.keepColumns(newData.Axis));
            expected = patworks.app.Predict(ws.Fitted, curated, Calibration=cal, Response=1, ...
                Reference=curated.Y(:, 1), Visible="off");
            testCase.addTeardown(@() close(expected));
            for given = {newFile, newData, curated, newData.X}
                app = openPredict(wb, given{1});
                got = rmfield(result(app), 'Restore');
                want = rmfield(result(expected), 'Restore');
                if isnumeric(given{1})
                    % A matrix has no SampleIDs and no references.
                    testCase.verifyEqual(got.Predictions.Predicted, want.Predictions.Predicted, ...
                        'AbsTol', 1e-10);
                else
                    testCase.verifyTrue(isequaln(got, want), class(given{1}));
                end
                close(app);
            end

            app = openPredict(wb, otherFile);
            testCase.verifyFalse(ismember('Reference', result(app).Predictions.Properties.VariableNames), ...
                'Temperature is not the reference of Fat.');
            testCase.verifySubstring(wb.Status, "no response named Fat");
            close(app);
        end

        function predictClosesWhenTheModelChanges(testCase)
            % Predict applies the model the stage held when it opened: it
            % closes when that model is cleared, and its hand-off is not
            % among the windows the close button asks about.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d.role("calibration")));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = openPredict(wb, d.role("test"));
            setConfidence(app, 0.99);
            testCase.verifyTrue(app.IsDirty);
            testCase.verifyEmpty(dirtyWindows(wb), 'Handing Predict back stores nothing.');
            open(wb, "recipe");
            testCase.verifyFalse(app.IsClosed, 'Opening a stage window keeps Predict open.');
            clearStage(wb, "model");
            testCase.verifyTrue(app.IsClosed, 'The model it applies is gone.');
            testCase.verifySubstring(wb.Status, "Closed Predict");
            undo(wb);
            app = openPredict(wb, d.role("test"));
            clearStage(wb, "splits");
            testCase.verifyTrue(app.IsClosed, 'A stale model closes Predict too.');
        end

        function predictOpensForOneResponseOfSeveral(testCase)
            % The workbench gives Predict every response of the calibration
            % rows; a model of one of them is checked against that one.
            beer = patworks.datasets.load("beer");
            y = beer.Y(:, 1);
            d = patworks.SpectralData(beer.X, Axis=beer.Axis, AxisUnits=beer.AxisUnits, ...
                Y=[sqrt(abs(y)) + 0.01 * (1:beer.NumSamples).', y], Samples=beer.Samples);
            ws = setTask(patworks.app.WorkflowState(d), "regression", Response=2);
            ws = useDefaultSplits(ws);
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            test = d.role("test");
            app = openPredict(wb, test);
            testCase.verifyClass(app, 'patworks.app.Predict');
            expected = patworks.app.Predict(ws.Fitted, test, Calibration=ws.Calibration.response(2), ...
                Response=1, Reference=test.Y(:, 2), Visible="off");
            testCase.addTeardown(@() deleteIfValid(expected));
            got = rmfield(result(app), 'Restore');
            testCase.verifyTrue(isfinite(got.Limits.T2));
            testCase.verifyTrue(isequaln(got, rmfield(result(expected), 'Restore')));
        end

        function handOffThatClosesPredictKeepsTheWindowList(testCase)
            % Predict was opened first; the hand-off of a stage window
            % makes the model stale and closes Predict, so the list of open
            % windows gets shorter while the hand-off is taken.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d.role("calibration"));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            fitted = fit(model, ws.Calibration, responses(ws));
            wb = patworks.app.Workbench(Workflow=setModel(useDefaultSplits(ws), model, Fitted=fitted), Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = openPredict(wb, d.role("test"));
            pre = open(wb, "recipe");
            testCase.addTeardown(@() deleteIfValid(pre));
            addStep(pre, "SNV");
            commit(pre);
            testCase.verifyTrue(app.IsClosed);
            testCase.verifySubstring(wb.Status, "Closed Predict");
            testCase.verifyEqual(wb.OpenStages, "recipe");
            testCase.verifySameHandle(window(wb, "recipe"), pre);
            testCase.verifyEqual(height(overview(wb)), 8);
            close(wb);
            testCase.verifyTrue(wb.IsClosed);
            testCase.verifyTrue(pre.IsClosed);

            % The window that handed back gets its new ticket (the splits it
            % set), so its next hand-off is current.
            wb = patworks.app.Workbench(Workflow=setModel(ws, model, Fitted=fitted), Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = openPredict(wb, d.role("test"));
            modelWindow = open(wb, "model", Window="Model");
            testCase.addTeardown(@() deleteIfValid(modelWindow));
            setGrid(modelWindow, 1, 3);
            runCrossValidation(modelWindow);
            setValue(modelWindow, 2);
            commit(modelWindow);
            testCase.verifyTrue(app.IsClosed);
            testCase.verifyFalse(isStale(wb.Workflow, "model"));
            setValue(modelWindow, 3);
            commit(modelWindow);
            testCase.verifyEqual(wb.Workflow.Model, result(modelWindow).Model);
            testCase.verifyFalse(isStale(wb.Workflow, "model"), 'Nothing changed while it was open.');
            testCase.verifyEqual(wb.OpenStages, "model");
        end

        function handOffAfterUndoAcrossAnImportIsRefused(testCase)
            % Undo can take back the import a window was opened on: its
            % hand-off is refused with a reason, not a MATLAB error.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, "cal.csv");
            writeSpectra(file, 20, 1100:4:1196, 1);
            wb = patworks.app.Workbench(Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            importData(wb, file, ResponseColumns="auto");
            app = open(wb, "data");
            undo(wb);
            testCase.verifyEmpty(wb.Workflow);
            commit(app);
            testCase.verifySubstring(app.Status, "Not handed back");
            testCase.verifySubstring(wb.Status, "no data yet");
            redo(wb);
            commit(app);
            testCase.verifyFalse(app.IsDirty, 'Back on its workflow: handed back.');
            close(app);

            wb2 = testCase.openWorkbench(patworks.datasets.load("beer"));
            importData(wb2, file, ResponseColumns="auto");
            app = open(wb2, "recipe");
            app.addStep("SNV");
            undo(wb2);
            commit(app);
            testCase.verifySubstring(app.Status, "Not handed back");
            testCase.verifySubstring(wb2.Status, "opened on another workflow");
            testCase.verifyEmpty(wb2.Workflow.Recipe);
            close(app);
        end

        function compareKeepsADecisionAgainstASelection(testCase)
            % Compare stays on with a decision against a selection; the
            % decision holds for the recipe Compare sets, so neither it
            % nor the model goes stale.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            ws = setSelection(ws, "none", []);
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = open(wb, "model", Window="Compare");
            app.setGrid("PLS", 1, 3);
            app.runCrossValidation();
            app.selectCandidate("SNV", "PLS");
            r = result(app);
            commit(app);
            ws = wb.Workflow;
            testCase.verifyEqual(ws.Recipe, r.Recipe);
            testCase.verifyEqual(ws.Selection.Kind, "none");
            testCase.verifyEqual(ws.status("selection"), "done");
            testCase.verifyEqual(ws.status("model"), "done");
            testCase.verifyEmpty(ws.staleStages());
            testCase.verifySubstring(wb.Status, "Accepted Compare");
            testCase.verifyTrue(~contains(wb.Status, "stale"), wb.Status);
            testCase.verifyEqual(string(findall(wb.Figure, 'Tag', 'PredictNewData').Enable), "on");
            undo(wb);
            testCase.verifyEqual(wb.Workflow.status("model"), "empty", 'One undo takes it back.');
            testCase.verifyEqual(wb.Workflow.status("selection"), "done");
            close(app);
        end

        function summaryNamesTheModelWindowsOfTheTask(testCase)
            iris = patworks.datasets.load("iris");
            wb = testCase.openWorkbench(iris.rows(1:3:150), Task="classification");
            text = string(findall(wb.Figure, 'Tag', 'SummaryKeyFigures').Text);
            testCase.verifySubstring(text, "Classification");
            testCase.verifyTrue(~contains(text, "Compare"), 'Compare is off for classification.');
            wb2 = testCase.openWorkbench(patworks.datasets.load("beer"));
            testCase.verifySubstring(string(findall(wb2.Figure, 'Tag', 'SummaryKeyFigures').Text), "Compare");
        end

        function summaryPlotsWaitForAnExportToEnd(testCase)
            % As timersWaitForAnExportToEnd in AppPreprocessingTest: saveas
            % below is a stand-in that only pauses.
            timers = @() timerfindall('Tag', 'PATworksWorkbenchPlots');
            before = numel(timers());
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, ws.Calibration, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1);
            ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, y), CV=cv);
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            if numel(timers()) > before    % else MATLAB drew them while it opened
                testCase.verifyGreaterThan(saveas(@() numel(timers())), before, ...
                    'The plots wait for the export.');
            end
            waited = tic;
            while numel(timers()) > before && toc(waited) < 20
                pause(0.05);
            end
            testCase.verifyEqual(numel(timers()), before, 'They are drawn after it.');
            close(wb);
        end

        function closingDeletesEveryTimerAndListener(testCase)
            % The workbench's one-shot Summary-plot timer and the
            % navigation and idle timers of every window (the workbench,
            % a stage window, Predict) are deleted on close, by close(wb)
            % and by the close button; a hidden workbench never blocks.
            tags = ["PATworksWorkbenchPlots" "PATworksAppNavigation" "PATworksAppIdle"];
            count = @() arrayfun(@(t) numel(timerfindall('Tag', char(t))), tags);
            before = count();
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            cal = ws.Calibration;
            y = responses(ws);
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
            ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            for how = ["close" "button"]
                wb = patworks.app.Workbench(Workflow=ws, Visible="off");
                testCase.addTeardown(@() deleteIfValid(wb));
                stage = open(wb, "recipe");
                app = openPredict(wb, d.role("test"));
                if how == "close"
                    close(wb);
                else
                    wb.Figure.CloseRequestFcn(wb.Figure, []);
                end
                testCase.verifyTrue(wb.IsClosed, how);
                testCase.verifyTrue(stage.IsClosed && app.IsClosed, how);
                testCase.verifyEqual(count(), before, how + ": no timer is left behind.");
                testCase.verifyEmpty(wb.OpenStages, how);
            end
        end

        function diagnosticsRefitsTheWorkflowModel(testCase)
            % HuberPLS is not in the app catalogue: Diagnostics can
            % cross-validate it only with the workflow's model as Model=.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.HuberPLS(NumComponents=3)});
            cal = ws.Calibration;
            y = responses(ws);
            ws = setModel(ws, model, Fitted=fit(model, cal, y));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = open(wb, "diagnostics");
            runCrossValidation(app);
            cv = result(app).CV;
            expected = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1);
            testCase.verifyEqual(cv.OutOfFoldPredictions, expected.OutOfFoldPredictions, 'AbsTol', 1e-12);
            testCase.verifyEqual(cv.Score, expected.Score, 'AbsTol', 1e-12);
        end

        function nestedModelIsSummarizedAndDiagnosedAsTheFlatOne(testCase)
            % A model of nested Pipelines: the Summary names its PLS, and
            % Diagnostics opens with the steps before it as its recipe.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            cal = ws.Calibration;
            y = responses(ws);
            snv = patworks.preprocessing.SNV();
            center = patworks.preprocessing.MeanCenter();
            pls = patworks.regression.PLS(NumComponents=3);
            flat = patworks.Pipeline({snv, center, pls});
            for model = {patworks.Pipeline({snv, patworks.Pipeline({center, pls})}), ...
                    patworks.Pipeline({patworks.Pipeline({snv, center}), pls})}
                wb = patworks.app.Workbench(Workflow=setModel(ws, model{1}, Fitted=fit(model{1}, cal, y)), ...
                    Visible="off");
                testCase.addTeardown(@() deleteIfValid(wb));
                stages = summary(wb);
                testCase.verifySubstring(strjoin(stages.Details{stages.Stage == "model"}, " | "), ...
                    "PLS · NumComponents = 3");
                testCase.verifySubstring(string(findall(wb.Figure, 'Tag', 'SummaryKeyFigures').Text), "PLS · 3 LV");
                app = open(wb, "diagnostics");
                T = patworks.diagnostics.sampleDiagnostics(fit(flat, cal, y), d, NJobs=1);
                shown = result(app).Table;
                testCase.verifyEqual(shown.T2, T.T2, AbsTol=1e-9);
                testCase.verifyEqual(shown.Q, T.Q, AbsTol=1e-9);
            end
        end

        function validationNamesScansAsTheCurationDoes(testCase)
            % S1 has two scans; Data excludes the first. Validation names
            % the second "scan 2", as Model and patworks.Curation do.
            d = replicateBeer();
            wb = testCase.openWorkbench(d);
            data = open(wb, "data");
            data.selectSpectra(1);
            data.excludeSelected("air spectrum");
            commit(data);
            model = open(wb, "model", Window="Model");
            setGrid(model, 1, 3);
            runCrossValidation(model);
            setValue(model, 2);
            commit(model);
            validation = open(wb, "validation");
            validation.highlightSample(1);
            testCase.verifySubstring(validation.Status, "S1 · row 1 · scan 2");
            % Curation= only names the scans: the result is the same without it.
            plain = patworks.app.Validation(wb.Workflow.Fitted, wb.Workflow.Data, Visible="off");
            testCase.addTeardown(@() close(plain));
            named = patworks.app.Validation(wb.Workflow.Fitted, wb.Workflow.Data, ...
                Curation=wb.Workflow.Curation, Visible="off");
            testCase.addTeardown(@() close(named));
            testCase.verifyTrue(isequaln(rmfield(result(named), 'Restore'), rmfield(result(plain), 'Restore')));
            testCase.verifyEqual(generateCode(named), generateCode(plain));
        end

        function undoToTheOpeningStateIsClean(testCase)
            % The Diagnostics stage holds NaN (Cook's distance of the rows
            % the model was not fitted on): undo back to the workflow that
            % was handed back still leaves nothing to hand back.
            d = patworks.datasets.load("beer");
            ws = useDefaultSplits(patworks.app.WorkflowState(d));
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=3)});
            ws = setModel(ws, model, Fitted=fit(model, ws.Calibration, responses(ws)));
            wb = patworks.app.Workbench(Workflow=ws, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
            app = open(wb, "diagnostics");
            commit(app);
            close(app);
            held = wb.Workflow;
            testCase.assertTrue(any(isnan(held.Diagnostics.Table.CooksDistance)));
            testCase.assertFalse(isequal(held, wb.Workflow), 'NaN: only isequaln finds it equal to itself.');
            testCase.verifyTrue(wb.IsDirty, 'Diagnostics was stored since the workbench opened.');
            commit(wb);
            testCase.verifyFalse(wb.IsDirty);
            pre = open(wb, "recipe");
            testCase.addTeardown(@() deleteIfValid(pre));
            addStep(pre, "SNV");
            commit(pre);
            testCase.verifyTrue(wb.IsDirty);
            undo(wb);
            testCase.verifyTrue(isequaln(wb.Workflow, held));
            testCase.verifyFalse(wb.IsDirty, 'Back at the workflow that was handed back.');
        end
    end

    methods (Access = private)
        function wb = openWorkbench(testCase, d, varargin)
            wb = patworks.app.Workbench(d, varargin{:}, Visible="off");
            testCase.addTeardown(@() deleteIfValid(wb));
        end
    end
end

function d = replicateBeer()
    % Beer with two scans per SampleID: S1, S1, S2, S2, ...
    beer = patworks.datasets.load("beer");
    n = beer.NumSamples;
    ids = "S" + string(ceil((1:n).' / 2));
    d = patworks.SpectralData(beer.X, Axis=beer.Axis, Y=beer.Y, Samples=beer.Samples, SampleIDs=ids);
end

function rows = testedRows(splits)
    % The validation rows of all splits, sorted.
    tested = cellfun(@(v) reshape(double(v), [], 1), {splits.TestIndices}, 'UniformOutput', false);
    rows = sort(vertcat(tested{:}));
end

function count = longestLine(wb, tag)
    % Points of the longest line in the Summary plot TAG.
    lines = findall(findall(wb.Figure, 'Tag', tag), 'Type', 'line');
    count = max([0; arrayfun(@(h) numel(h.XData), lines(:))]);
end

function writeSpectra(file, n, axisValues, seed, responseName)
    % A tidy table: SampleID, Fat (or RESPONSENAME) and one column per
    % axis value, the response linear in two smooth bands plus noise.
    arguments
        file
        n
        axisValues
        seed
        responseName (1,1) string = "Fat"
    end
    stream = RandStream('mt19937ar', 'Seed', seed);
    a = rand(stream, n, 1);
    b = rand(stream, n, 1);
    t = (axisValues - axisValues(1)) / (axisValues(end) - axisValues(1));
    X = a * exp(-((t - 0.3) / 0.1) .^ 2) + b * exp(-((t - 0.7) / 0.15) .^ 2) + ...
        0.01 * randn(stream, n, numel(axisValues));
    fat = 2 * a + b + 0.01 * randn(stream, n, 1);
    ids = "s" + seed + "_" + string((1:n).');
    writetable([table(ids, fat, VariableNames=["SampleID" responseName]), ...
        array2table(X, VariableNames=string(axisValues))], file);
end

function value = saveas(read)
    % Stands in for an export: long enough for every timer to fire.
    pause(0.6);
    value = read();
end

function deleteIfValid(wb)
    if isvalid(wb)
        delete(wb);
    end
end

function out = runScript(code, d)
    % Run an assembled script with the original data in d; return what it defines.
    [curated, cal, y, splits, recipe, selector, model, fitted, cv, pca, pcaFitted, t2, q, ...
        exploreSamples] = deal([]);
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
    out.pca = pca;
    out.pcaFitted = pcaFitted;
    out.t2 = t2;
    out.q = q;
    out.exploreSamples = exploreSamples;
    out.d = d;
end

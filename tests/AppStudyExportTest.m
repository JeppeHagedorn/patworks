classdef AppStudyExportTest < matlab.unittest.TestCase
    %AppStudyExportTest - A workflow exported as a study folder and replayed verified
    %   exportStudy(WS, FOLDER) of patworks.app.WorkflowState writes the
    %   script, the data (or only its fingerprints), the stage values,
    %   tables and a manifest; patworks.app.replayStudy(FOLDER) runs the
    %   script again and checks the data, splits, reference predictions,
    %   CV score and files against the manifest. The workflows are made
    %   with the public setters and independent public calls (no
    %   graphics); expected values are computed here or are the NumPy
    %   constants of AppWorkflowStateTest. Design note: docs/design/
    %   WORKBENCH_EXPORT.md.
    %
    %   See also AppWorkflowStateTest

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function exportedStudyReplaysItsPredictionsAndScore(testCase)
            [ws, d] = regressionStudy();
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(ws, fullfile(tmp, "study"));
            testCase.verifyTrue(isfolder(folder));
            [~, leaf] = fileparts(folder);
            testCase.verifyEqual(leaf, "study", 'The absolute path of the new folder is returned.');
            for file = ["manifest.json" "study.m" "study.mat" "data/original.mat" "data/rows.csv" ...
                    "data/axis.csv" "tables/cv_predictions.csv" "tables/cv_folds.csv"]
                testCase.verifyTrue(isfile(fullfile(folder, file)), file);
            end
            script = strjoin(reshape(readlines(fullfile(folder, "study.m"), Encoding="UTF-8"), 1, []), newline);
            testCase.verifySubstring(script, generateCode(ws), 'The script is generateCode(WS) after a header.');

            m = readManifest(folder);
            testCase.verifyEqual(string(m.Format), "patworks-study");
            testCase.verifyEqual(string(m.PATworks), patworks.version);
            testCase.verifyEqual(string(m.MATLAB.Release), "R" + string(version('-release')));
            testCase.verifyEqual(string(m.DataName), "d");
            testCase.verifyEqual(string(m.Data.Mode), "copy");
            testCase.verifyEqual(m.Data.NumSamples, d.NumSamples);
            testCase.verifyEqual(m.Data.NumVariables, d.NumVariables);
            testCase.verifyEqual(string(m.Data.AxisUnits), d.AxisUnits);
            testCase.verifyEqual(strlength(string(m.Data.Hashes.X)), 64);
            testCase.verifyEqual(string(m.Curation.ExcludedSamples.Reason), "air spectrum");
            testCase.verifyEqual(string(m.Curation.ExcludedSamples.SampleID), string(d.SampleID(2)));
            stages = m.Stages;
            testCase.verifyEqual(string({stages.Stage}), ws.StageNames);
            for stage = ["data" "splits" "recipe" "model"]
                entry = stages(string({stages.Stage}) == stage);
                testCase.verifyEqual(string(entry.Status), "done", stage);
                testCase.verifyEqual(string(entry.InScript), "run", stage);
                testCase.verifyTrue(entry.Exported, stage);
            end
            % Split memberships, in order, as calibration-row numbers.
            folds = m.Splits.Folds;
            testCase.verifyEqual(numel(folds), numel(ws.Splits));
            for k = 1:numel(folds)
                testCase.verifyEqual(folds(k).Train(:), double(ws.Splits(k).TrainIndices(:)), "fold " + k);
                testCase.verifyEqual(folds(k).Validation(:), double(ws.Splits(k).TestIndices(:)), "fold " + k);
            end
            testCase.verifyEqual(m.Seeds.CV, ws.CV.Seed);
            % The reference: five calibration rows spread over the set.
            cal = ws.Calibration;
            rows = unique(round(linspace(1, cal.NumSamples, 5)));
            testCase.verifyEqual(m.Reference.Rows(:).', rows);
            expected = predict(ws.Fitted, cal.rows(rows));
            testCase.verifyEqual(m.Reference.Predictions(:), expected(:), "recorded reference", AbsTol=1e-9);
            testCase.verifyEqual(m.CV.Score, ws.CV.Score, "recorded RMSECV", AbsTol=1e-10);

            r = patworks.app.replayStudy(folder);
            testCase.verifyEqual(r.Predictions(:), expected(:), "replayed reference", AbsTol=1e-10);
            testCase.verifyTrue(isequal(r.Variables.fitted, ws.Fitted), 'fitted');
            testCase.verifyEqual(r.Variables.splits, ws.Splits);
            testCase.verifyEqual(r.Score, ws.CV.Score, "replayed RMSECV", AbsTol=1e-12);
            testCase.verifyEqual(r.Variables.cv.FoldScores, ws.CV.FoldScores, "fold scores", AbsTol=1e-12);
            testCase.verifyEqual(unique(r.Checks.Status), "passed");
            testCase.verifyTrue(all(ismember(["spectra" "axis" "responses" "script" "splits" "prediction" ...
                "score" "files"], r.Checks.Check)));
            % The stored values are those of WS.
            stored = load(fullfile(folder, "study.mat"));
            testCase.verifyEqual(stored.model, ws.Model);
            testCase.verifyEqual(stored.curation, ws.Curation);
            testCase.verifyTrue(isequal(stored.cv, ws.CV), 'cv');
            copy = load(fullfile(folder, "data", "original.mat"));
            testCase.verifyEqual(copy.d, d);
        end

        function relocatedStudyReplays(testCase)
            [ws, ~] = regressionStudy();
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(ws, fullfile(tmp, "first", "study"));
            moved = fullfile(tmp, "elsewhere", "moved study");
            mkdir(fileparts(moved));
            copyfile(folder, moved);
            rmdir(fullfile(tmp, "first"), "s");
            r = patworks.app.replayStudy(moved);
            testCase.verifyEqual(r.Score, ws.CV.Score, "replayed RMSECV after the move", AbsTol=1e-12);
            testCase.verifyEqual(unique(r.Checks.Status), "passed");
        end

        function changedRowAxisSplitOrResponseIsNamed(testCase)
            [ws, d] = regressionStudy();
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(ws, fullfile(tmp, "study"));
            before = snapshot(folder);

            % 1. One source row of the bundled copy changed.
            trial = trialCopy(folder, fullfile(tmp, "row"));
            X = d.X;
            X(3, :) = X(3, :) + 0.01;
            d = d.withX(X); %#ok<NASGU> saved by name
            save(fullfile(trial, "data", "original.mat"), "d");
            d = ws.Original;
            caught = errorOf(@() patworks.app.replayStudy(trial));
            testCase.assertNotEmpty(caught, 'A changed source row must be refused.');
            testCase.verifyEqual(string(caught.identifier), "patworks:app:StudySourceRows");
            testCase.verifySubstring(caught.message, "row 3 (SampleID");
            testCase.verifySubstring(caught.message, "export a new study");

            % 2. One wavelength changed.
            wavelengths = d.Axis;
            wavelengths(10) = wavelengths(10) + 0.5;
            shifted = d.withX(d.X, wavelengths);
            caught = errorOf(@() patworks.app.replayStudy(folder, 'Data', shifted));
            testCase.assertNotEmpty(caught, 'A changed axis value must be refused.');
            testCase.verifyEqual(string(caught.identifier), "patworks:app:StudyAxis");
            testCase.verifySubstring(caught.message, "axis value 10");

            % 3. One split membership changed in the record: the first
            % validation row of fold 1 moved to training.
            trial = trialCopy(folder, fullfile(tmp, "split"));
            m = readManifest(trial);
            moved = m.Splits.Folds(1).Validation(1);
            m.Splits.Folds(1).Train = [m.Splits.Folds(1).Train(:); moved];
            m.Splits.Folds(1).Validation = m.Splits.Folds(1).Validation(2:end);
            writelines(string(jsonencode(m, PrettyPrint=true)), fullfile(trial, "manifest.json"), Encoding="UTF-8");
            caught = errorOf(@() patworks.app.replayStudy(trial));
            testCase.assertNotEmpty(caught, 'A changed split membership must be refused.');
            testCase.verifyEqual(string(caught.identifier), "patworks:app:StudySplits");
            testCase.verifySubstring(caught.message, "Fold 1, training rows");
            testCase.verifySubstring(caught.message, "Restore the study folder");

            % 4. One response changed.
            Y = d.Y;
            Y(5, 1) = Y(5, 1) + 1;
            other = patworks.SpectralData(d.X, Axis=d.Axis, AxisName=d.AxisName, AxisUnits=d.AxisUnits, ...
                Y=Y, ResponseNames=d.ResponseNames, ResponseUnits=d.ResponseUnits, Samples=d.Samples, ...
                Name=d.Name, Info=d.Info, Provenance=d.Provenance);
            caught = errorOf(@() patworks.app.replayStudy(folder, 'Data', other));
            testCase.assertNotEmpty(caught, 'A changed response must be refused.');
            testCase.verifyEqual(string(caught.identifier), "patworks:app:StudyResponse");
            testCase.verifySubstring(caught.message, "row 5 (SampleID");

            % The study is as it was and still replays.
            testCase.verifyEqual(snapshot(folder), before, 'A failed replay writes nothing.');
            r = patworks.app.replayStudy(folder);
            testCase.verifyEqual(unique(r.Checks.Status), "passed");
        end

        function referencedDataKeepsOnlyFingerprints(testCase)
            [ws, d] = regressionStudy();
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            source = fullfile(tmp, "beer-source.mat");
            save(source, "d");
            folder = exportStudy(ws, fullfile(tmp, "study"), CopyData=false, Sources=source);
            testCase.verifyFalse(isfile(fullfile(folder, "data", "original.mat")), 'No copy of the data.');
            listed = whos('-file', fullfile(folder, "study.mat"));
            testCase.verifyFalse(any(strcmp({listed.class}, 'patworks.SpectralData')));
            m = readManifest(folder);
            testCase.verifyEqual(string(m.Data.Mode), "reference");
            testCase.verifyEqual(string(m.Data.Sources.Location), string(source));
            testCase.verifyEqual(string(m.Data.Sources.SHA256), patworks.internal.handoffFileHash(source));
            testCase.verifySubstring(strjoin(reshape(string(m.Omitted), 1, []), newline), "CopyData=false");
            script = strjoin(reshape(readlines(fullfile(folder, "study.m"), Encoding="UTF-8"), 1, []), newline);
            testCase.verifySubstring(script, "patworks:app:StudyNeedsData");

            testCase.verifyError(@() patworks.app.replayStudy(folder), 'patworks:app:StudyNeedsData');
            r = patworks.app.replayStudy(folder, Data=d);
            testCase.verifyEqual(r.Score, ws.CV.Score, "replayed RMSECV on the given data", AbsTol=1e-12);
            testCase.verifyEqual(r.Checks.Status(r.Checks.Check == "source 1"), "passed");
            % The source file changed since export: a warning, the
            % fingerprints decide.
            extra = 1; %#ok<NASGU> saved by name
            save(source, "d", "extra");
            testCase.verifyWarning(@() patworks.app.replayStudy(folder, 'Data', d), ...
                'patworks:app:StudySourceChanged');
            missing = fullfile(tmp, "none.mat");
            testCase.verifyError(@() exportStudy(ws, fullfile(tmp, "other"), 'Sources', missing), ...
                'patworks:app:StudySource');
        end

        function staleModelIsMarkedAndNotReplayedAsCurrent(testCase)
            [ws, ~] = regressionStudy();
            cut = setCuration(ws, ws.Curation.excludeRange(1880, 2250));
            testCase.assertTrue(isStale(cut, "model"));
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(cut, fullfile(tmp, "study"));
            m = readManifest(folder);
            stages = m.Stages;
            model = stages(string({stages.Stage}) == "model");
            testCase.verifyEqual(string(model.Status), "stale");
            testCase.verifyEqual(string(model.InScript), "comments");
            testCase.verifyFalse(model.Exported);
            splits = stages(string({stages.Stage}) == "splits");
            testCase.verifyEqual(string(splits.Status), "done", 'A range cut keeps the splits current.');
            testCase.verifyEmpty(m.Reference, 'No reference prediction from a stale model.');
            testCase.verifyEmpty(m.CV);
            testCase.verifySubstring(strjoin(reshape(string(m.Omitted), 1, []), newline), "stale stage(s) recipe, model");
            listed = whos('-file', fullfile(folder, "study.mat"));
            testCase.verifyFalse(any(ismember({listed.name}, {'model', 'fitted', 'cv', 'recipe'})));
            script = strjoin(reshape(readlines(fullfile(folder, "study.m"), Encoding="UTF-8"), 1, []), newline);
            testCase.verifySubstring(script, "% STALE: the model stage");

            r = patworks.app.replayStudy(folder);
            testCase.verifyEmpty(r.Variables.model, 'A stale stage is not run.');
            testCase.verifyEqual(r.Checks.Status(r.Checks.Check == "prediction"), "skipped");
            testCase.verifyEqual(r.Checks.Status(r.Checks.Check == "score"), "skipped");
            testCase.verifyEqual(r.Checks.Status(r.Checks.Check == "splits"), "passed");
            testCase.verifyTrue(isnan(r.Score));
        end

        function existingStudyIsNeverOverwritten(testCase)
            [ws, ~] = regressionStudy();
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(ws, fullfile(tmp, "study"));
            before = snapshot(folder);
            changed = setRecipe(ws, patworks.Pipeline({patworks.preprocessing.MSC()}));
            testCase.verifyError(@() exportStudy(changed, folder), 'patworks:app:StudyExists');
            testCase.verifyEqual(snapshot(folder), before, 'The earlier study is kept as it was.');
            % A folder with anything in it, and a file, are refused too.
            occupied = fullfile(tmp, "occupied");
            mkdir(occupied);
            writelines("notes", fullfile(occupied, "notes.txt"));
            testCase.verifyError(@() exportStudy(ws, occupied), 'patworks:app:StudyExists');
            testCase.verifyEqual(setdiff(string({dir(occupied).name}), [".", ".."]), "notes.txt");
            testCase.verifyError(@() exportStudy(ws, fullfile(occupied, "notes.txt")), 'patworks:app:StudyExists');
            % An empty folder is used.
            empty = fullfile(tmp, "empty");
            mkdir(empty);
            exportStudy(ws, empty);
            testCase.verifyTrue(isfile(fullfile(empty, "manifest.json")));
            % An export that fails leaves no folder and no temporary folder.
            unwritable = useDefaultSplits(patworks.app.WorkflowState(ws.Original, DataName="d"));
            selector = patworks.featureSelection.FoldPLSSelector(Method="vip", ...
                ModelFactory=@() patworks.regression.PLS('NumComponents', 2));
            unwritable = setSelection(unwritable, "selector", selector);
            testCase.verifyError(@() exportStudy(unwritable, fullfile(tmp, "failed")), 'patworks:app:NoCode');
            testCase.verifyFalse(isfolder(fullfile(tmp, "failed")));
            names = string({dir(tmp).name});
            testCase.verifyEqual(sort(names(~ismember(names, [".", ".."]))), ...
                sort(["empty" "occupied" "study"]), 'No partial bundle is left behind.');
            % A folder without a manifest is not a study.
            testCase.verifyError(@() patworks.app.replayStudy(occupied), 'patworks:app:StudyNotFound');
        end

        function weightedCVStudyReplaysItsWeightedScore(testCase)
            % Beer calibration (40 rows), five venetian folds, 2-component
            % PLS, weights 1..40 in calibration order. Weighted RMSECV
            % 2.30857889437, unweighted 2.54645981451 (NumPy, as in
            % AppWorkflowStateTest); the replayed score is also computed
            % here from the replayed predictions and the weights.
            d = patworks.datasets.load("beer");
            ws = patworks.app.WorkflowState(d, DataName="d");
            cal = ws.Calibration;
            y = responses(ws);
            model = patworks.Pipeline({patworks.regression.PLS(NumComponents=2)});
            splits = patworks.modelSelection.makeSplits(40, Method="venetian", NumFolds=5);
            ws = setSplits(ws, splits, Scheme=struct('Method', "venetian", 'NumFolds', 5));
            w = (1:40).';
            cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, ...
                Scoring="rmse", NJobs=1, SampleWeights=w);
            ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            folder = exportStudy(ws, fullfile(tmp, "weighted"));
            m = readManifest(folder);
            testCase.verifyEqual(m.CV.Options.SampleWeights(:), w, 'The resolved weights are recorded.');
            testCase.verifyEqual(m.CV.Score, 2.30857889437, "recorded weighted RMSECV", AbsTol=1e-9);

            r = patworks.app.replayStudy(folder);
            rows = r.Variables.cv.PooledSampleIndices;
            residual = r.Variables.cv.PooledPredictions - y(rows);
            weighted = sqrt(sum(w(rows) .* residual.^2) / sum(w(rows)));
            testCase.verifyEqual(r.Score, weighted, "replayed score from predictions and weights", AbsTol=1e-12);
            testCase.verifyEqual(weighted, 2.30857889437, "weighted RMSECV (NumPy)", AbsTol=1e-9);
            testCase.verifyEqual(sqrt(mean(residual.^2)), 2.54645981451, "unweighted RMSECV (NumPy)", AbsTol=1e-9);
            predictions = readtable(fullfile(folder, "tables", "cv_predictions.csv"));
            testCase.verifyEqual(predictions.Weight, w(rows), 'The weight of every held-out appearance.');
            testCase.verifyEqual(predictions.CalibrationRow, double(rows(:)));
        end
    end
end

function [ws, d] = regressionStudy()
    % Beer with one scan excluded (with a reason), the default splits, an
    % SNV recipe and a 3-component PLS fitted and cross-validated by plain
    % API calls.
    d = patworks.datasets.load("beer");
    ws = patworks.app.WorkflowState(d, DataName="d");
    ws = setCuration(ws, patworks.Curation().excludeSamples(d.SampleID(2), Reason="air spectrum"));
    ws = useDefaultSplits(ws);
    recipe = patworks.Pipeline({patworks.preprocessing.SNV()});
    ws = setRecipe(ws, recipe);
    model = patworks.Pipeline([recipe.Steps, {patworks.regression.PLS(NumComponents=3)}]);
    cal = ws.Calibration;
    y = responses(ws);
    cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, Scoring="rmse", NJobs=1);
    ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
end

function m = readManifest(folder)
    m = jsondecode(char(strjoin(reshape(readlines(fullfile(folder, "manifest.json"), Encoding="UTF-8"), 1, []), newline)));
end

function trial = trialCopy(folder, trial)
    % A copy of the study to tamper with; the study itself stays as it is.
    copyfile(folder, trial);
end

function contents = snapshot(folder)
    % Every file of a folder (relative path and bytes).
    listing = dir(fullfile(folder, "**", "*"));
    listing = listing(~[listing.isdir]);
    contents = struct('Path', {}, 'Bytes', {});
    for k = 1:numel(listing)
        file = string(fullfile(listing(k).folder, listing(k).name));
        descriptor = fopen(file, 'r');
        bytes = fread(descriptor, Inf, '*uint8');
        fclose(descriptor);
        contents(end+1) = struct('Path', extractAfter(file, strlength(string(folder))), ... %#ok<AGROW>
            'Bytes', bytes);
    end
end

function caught = errorOf(action)
    % The exception ACTION throws ([] when it throws none).
    caught = [];
    try
        action();
    catch caught
    end
end

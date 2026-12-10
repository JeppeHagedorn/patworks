classdef SkillTrialScriptsTest < matlab.unittest.TestCase
    %SkillTrialScriptsTest - Scripts a small model wrote from the usage skill run and deliver
    %   tests/fixtures/skillTrials holds one script per task of tasks.json,
    %   each written by a small language model that could read only
    %   skills/patworks-matlab (tools/runSkillTrial.py). The scripts are
    %   stored as text and are never edited by hand: when one fails, the
    %   skill text is corrected and the script regenerated. Each script
    %   runs here in an empty folder with invisible figures, and the test
    %   checks what the task asked for: the files exist, the numbers are
    %   finite, the saved model was fitted on calibration rows only and
    %   the reported test error is the one the saved model gives.
    %
    %   See also SkillExamplesTest, testSupport.markdownBlocks

    properties (TestParameter)
        Task = SkillTrialScriptsTest.taskNames()
    end

    properties
        Root
    end

    methods (TestClassSetup)
        function setupPath(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            oldPath = path;
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState));
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
        end
    end

    methods (Test, TestTags = {'Graphics', 'SkillTrial'})
        function scriptRunsAndDelivers(testCase, Task)
            source = fullfile(testCase.Root, "tests", "fixtures", "skillTrials", Task + ".txt");
            testCase.assertTrue(isfile(source), "No generated script for task " + Task);
            if any(Task == ["importCsv" "importToReport"])
                writeMoistureFile("my_spectra.csv");
            elseif Task == "joinLabResults"
                writeSpectraAndLabFiles("spectra.csv", "lab_results.xlsx");
            end
            script = fullfile(pwd, "trial_" + Task + ".m");
            copyfile(source, script);
            if ismember(Task, SkillTrialScriptsTest.probeNames())
                % A probe asks for something the skill only points to. Its
                % outcome is printed, never asserted.
                try
                    [~, printed] = runTrialScript(char(script));
                    fprintf("PROBE %s ran. Output:\n%s\n", Task, printed);
                catch problem
                    fprintf("PROBE %s stopped: %s [%s]\n", Task, problem.message, problem.identifier);
                end
                return
            end
            try
                [variables, printed] = runTrialScript(char(script));
            catch problem
                testCase.assertFail(sprintf("The script of task %s stopped: %s [%s]", ...
                    Task, problem.message, problem.identifier));
            end
            testCase.log(1, printed);
            switch string(Task)
                case "plotRaw", check_plotRaw(testCase, variables);
                case "importCsv", check_importCsv(testCase, variables);
                case "comparePreprocessing", check_comparePreprocessing(testCase, variables);
                case "calibrate", check_calibrate(testCase, variables);
                case "chooseComponents", check_chooseComponents(testCase, variables);
                case "flagOutliers", check_flagOutliers(testCase, variables);
                case "handover", check_handover(testCase, variables);
                case "batches", check_batches(testCase, variables);
                case "explorePca", check_explorePca(testCase, variables);
                case "screen", check_screen(testCase, variables);
                case "classify", check_classify(testCase, variables);
                case "importToReport", check_importToReport(testCase, variables);
                case "joinLabResults", check_joinLabResults(testCase, variables);
                case "compareInstruments", check_compareInstruments(testCase, variables);
                case "releaseDecision", check_releaseDecision(testCase, variables);
                case "predictUnassayed", check_predictUnassayed(testCase, variables);
                case "transferProbe", check_transferProbe(testCase, variables);
                case "appsHeadless", check_appsHeadless(testCase, variables);
                otherwise, testCase.assertFail("No check for task " + Task);
            end
        end
    end

    methods (Test)
        function trialReadStaysSmallAndInsideTheSkill(testCase)
            % What the small model read when it wrote the stored scripts
            % (recorded by tools/runSkillTrial.py). A task that needs most
            % of the skill is a sign that the router or a module has grown.
            folder = fullfile(testCase.Root, "tests", "fixtures", "skillTrials");
            trial = jsondecode(fileread(fullfile(folder, "trial.json")));
            tasks = SkillTrialScriptsTest.taskNames();
            read = zeros(1, numel(tasks));
            for k = 1:numel(tasks)
                testCase.assertTrue(isfield(trial.results, tasks{k}), "No trial record for " + tasks{k});
                record = trial.results.(tasks{k});
                testCase.verifyTrue(record.wroteScript, tasks{k} + ": no script was written.");
                testCase.verifyEmpty(record.readOutsideSkill, tasks{k} + ": read files outside the skill.");
                read(k) = record.skillCharactersRead;
            end
            fprintf("Skill characters read per task: median %d, largest %d\n", median(read), max(read));
            testCase.verifyLessThanOrEqual(median(read), 16000);
            testCase.verifyLessThanOrEqual(max(read), 32000);
        end
    end

    methods (Static)
        function names = taskNames()
            file = fullfile(fileparts(mfilename('fullpath')), 'fixtures', 'skillTrials', 'tasks.json');
            plan = jsondecode(fileread(file));
            tasks = taskList(plan);
            names = cellfun(@(t) t.id, tasks, UniformOutput=false);
        end

        function names = probeNames()
            file = fullfile(fileparts(mfilename('fullpath')), 'fixtures', 'skillTrials', 'tasks.json');
            tasks = taskList(jsondecode(fileread(file)));
            isProbe = cellfun(@(t) isfield(t, 'probe') && isequal(t.probe, true), tasks);
            names = string(cellfun(@(t) t.id, tasks(isProbe), UniformOutput=false));
        end
    end
end

% ----- one check per task -------------------------------------------------

function check_plotRaw(testCase, ~)
    verifyFigure(testCase, "raw_spectra.png");
end

function check_importCsv(testCase, variables)
    verifyFigure(testCase, "spectra_by_batch.png");
    data = firstOfClass(variables, 'patworks.SpectralData');
    testCase.assertNotEmpty(data, "The script made no SpectralData.");
    testCase.verifyEqual(data.NumSamples, 80);
    testCase.verifyEqual(data.NumVariables, 700);
end

function check_comparePreprocessing(testCase, ~)
    verifyFigure(testCase, "after_snv.png");
    verifyFigure(testCase, "after_msc.png");
    verifyFigure(testCase, "after_derivative.png");
    testCase.assertTrue(isfile("preprocessing_comparison.csv"));
    comparison = readtable("preprocessing_comparison.csv", TextType="string");
    testCase.verifyEqual(height(comparison), 3);
    numeric = comparison{:, vartype("numeric")};
    testCase.assertNotEmpty(numeric, "The comparison has no numeric column.");
    errors = numeric(:, 1);
    % Extract spans about 4.2 to 18.8 % Plato; a 4-LV model is well below 2.
    testCase.verifyTrue(all(isfinite(errors) & errors > 0 & errors < 2));
end

function check_calibrate(testCase, ~)
    verifyFigure(testCase, "predicted.png");
    saved = loadResults(testCase, "calibration_results.mat");
    data = patworks.datasets.load("beer");
    cal = data.role("calibration");
    test = data.role("test");
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), cal.NumSamples, "The model was not fitted on the 40 calibration beers.");
    reference = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=4)}), cal);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsep$"), ...
        patworks.metrics.rmse(test.Y, predict(reference, test)), RelTol=1e-8);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsec$"), ...
        patworks.metrics.rmse(cal.Y, predict(reference, cal)), RelTol=1e-8);
    rmsecv = findNumber(testCase, saved, "^rmsecv$");
    testCase.verifyTrue(isfinite(rmsecv) && rmsecv > 0 && rmsecv < 2);
end

function check_chooseComponents(testCase, ~)
    verifyFigure(testCase, "cv_curve.png");
    saved = loadResults(testCase, "component_selection.mat");
    data = patworks.datasets.load("tablets");
    cal = data.role("calibration");
    test = data.role("test").where("Instrument", 1);
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), cal.NumSamples);
    numComponents = findNumber(testCase, saved, "comp|lv|latent");
    testCase.verifyTrue(numComponents >= 1 && numComponents <= 12 && numComponents == round(numComponents));
    testCase.verifyEqual(size(finalStep(model).XScores, 2), numComponents);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsep$"), ...
        patworks.metrics.rmse(test.Y, predict(model, test)), RelTol=1e-8);
    rmsecv = findNumber(testCase, saved, "^rmsecv$");
    testCase.verifyTrue(isfinite(rmsecv) && rmsecv > 0 && rmsecv < 20);
end

function check_flagOutliers(testCase, ~)
    verifyFigure(testCase, "outlier_map.png");
    testCase.assertTrue(isfile("flagged_samples.csv"));
    flagged = readtable("flagged_samples.csv", TextType="string", Delimiter=",");
    data = patworks.datasets.load("beer");
    model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=4)}), data.role("calibration"));
    map = patworks.plot.outlierMap(model, data, Visible="off");
    expected = sort(map.Data.SampleID(map.Data.Quadrant ~= "regular"));
    testCase.assertTrue(ismember("SampleID", flagged.Properties.VariableNames), ...
        "The table of flagged samples has no SampleID column.");
    testCase.verifyEqual(sort(string(flagged.SampleID)), expected);
end

function check_handover(testCase, ~)
    testCase.assertTrue(isfolder("handover"));
    testCase.verifyNotEmpty(dir(fullfile("handover", "*.html")), "No HTML report in handover/.");
    files = dir(fullfile("handover", "*.mat"));
    testCase.assertNotEmpty(files, "No MAT file in handover/.");
    saved = load(fullfile(files(1).folder, files(1).name));
    data = patworks.datasets.load("beer");
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), 40);
    predicted = predict(model, data.role("test"));
    testCase.verifyTrue(all(isfinite(predicted)));
    testCase.verifyLessThan(patworks.metrics.rmse(data.role("test").Y, predicted), 2);
end

function check_batches(testCase, ~)
    saved = loadResults(testCase, "glucose_results.mat");
    data = patworks.datasets.load("glucose");
    isTest = data.Samples.Batch == 5;
    test = data.rows(isTest);
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), nnz(~isTest), "Run 5 took part in fitting.");
    numComponents = findNumber(testCase, saved, "comp|lv|latent");
    testCase.verifyTrue(numComponents >= 1 && numComponents <= 10);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsep$"), ...
        patworks.metrics.rmse(test.Y, predict(model, test)), RelTol=1e-8);
    rmsecv = findNumber(testCase, saved, "^rmsecv$");
    testCase.verifyTrue(isfinite(rmsecv) && rmsecv > 0);
end

function check_explorePca(testCase, ~)
    verifyFigure(testCase, "pca_scores.png");
    verifyFigure(testCase, "pca_loadings.png");
end

function check_screen(testCase, ~)
    verifyFigure(testCase, "screening.png");
    saved = loadResults(testCase, "screening_results.mat");
    data = patworks.datasets.load("beer");
    test = data.role("test");
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), 40);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsep$"), ...
        patworks.metrics.rmse(test.Y, predict(model, test)), RelTol=1e-8);
    rmsecv = findNumber(testCase, saved, "^rmsecv$");
    testCase.verifyTrue(isfinite(rmsecv) && rmsecv > 0 && rmsecv < 2);
end

function check_classify(testCase, ~)
    verifyFigure(testCase, "confusion.png");
    saved = loadResults(testCase, "classification_results.mat");
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), 105, "The classifier was not fitted on 70 % of the 150 flowers.");
    accuracy = findNumber(testCase, saved, "acc");
    testCase.verifyTrue(accuracy >= 0.6 && accuracy <= 1);
end

function check_importToReport(testCase, ~)
    testCase.verifyTrue(isfile("moisture_report.html"), "No moisture_report.html.");
    saved = loadResults(testCase, "moisture_results.mat");
    model = findModel(testCase, saved);
    rows = calibrationRows(model);
    testCase.verifyTrue(rows >= 50 && rows <= 70, sprintf( ...
        "The model was fitted on %d of 80 samples; about 60 were expected with a 25 %% test set.", rows));
    rmsep = findNumber(testCase, saved, "^rmsep$");
    rmsecv = findNumber(testCase, saved, "^rmsecv$");
    testCase.verifyTrue(isfinite(rmsep) && rmsep > 0 && rmsep < 1);
    testCase.verifyTrue(isfinite(rmsecv) && rmsecv > 0 && rmsecv < 1);
end

function check_joinLabResults(testCase, ~)
    verifyFigure(testCase, "spectra_by_moisture.png");
    saved = loadResults(testCase, "joined_data.mat");
    testCase.assertTrue(isfield(saved, 'data') && isa(saved.data, 'patworks.SpectralData'), ...
        "joined_data.mat holds no SpectralData named data.");
    data = saved.data;
    lab = readtable("lab_results.xlsx", TextType="string");
    testCase.verifyEqual(data.NumSamples, height(lab), "Only the assayed samples should remain.");
    testCase.assertEqual(data.NumResponses, 1);
    % Every spectrum carries the moisture of its own SampleID.
    [found, row] = ismember(string(data.SampleID), lab.SampleID);
    testCase.assertTrue(all(found));
    testCase.verifyEqual(data.Y, lab.Moisture(row), AbsTol=1e-10);
    corn = patworks.datasets.load("corn").where("Instrument", "m5");
    position = str2double(extractAfter(string(data.SampleID), 1));
    testCase.verifyEqual(data.X, corn.X(position, :), ...
        "A spectrum does not belong to its SampleID.", AbsTol=1e-6);
end

function check_compareInstruments(testCase, ~)
    verifyFigure(testCase, "instrument_means.png");
    saved = loadResults(testCase, "instrument_comparison.mat");
    model = findModel(testCase, saved);
    testCase.verifyEqual(calibrationRows(model), 60, "The model should be fitted on 60 m5 samples.");
    same = findNumber(testCase, saved, "^rmsep_m5$");
    other = findNumber(testCase, saved, "^rmsep_mp6$");
    testCase.verifyTrue(isfinite(same) && same > 0 && same < 1);
    testCase.verifyTrue(isfinite(other) && other > same, ...
        "The error on mp6 should exceed the error on m5 for an m5 model.");
end

function check_releaseDecision(testCase, ~)
    saved = loadResults(testCase, "release_decision.mat");
    data = patworks.datasets.load("beer");
    cal = data.role("calibration");
    test = data.role("test");
    model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=4)}), cal);
    predicted = predict(model, test);
    rmsep = patworks.metrics.rmse(test.Y, predicted);
    bias = mean(predicted - test.Y);
    detector = fit(patworks.outliers.QResiduals(model), cal);
    numAboveQ = nnz(predictResiduals(detector, test) > detector.CriticalValue);
    testCase.verifyEqual(findNumber(testCase, saved, "^rmsep$"), rmsep, RelTol=1e-8);
    testCase.verifyEqual(abs(findNumber(testCase, saved, "^bias$")), abs(bias), AbsTol=1e-8);
    testCase.verifyEqual(findNumber(testCase, saved, "^numAboveQ$"), numAboveQ);
    testCase.verifyEqual(logical(findNumber(testCase, saved, "^release$")), ...
        rmsep <= 0.5 && abs(bias) <= 0.2 && numAboveQ == 0);
end

function check_predictUnassayed(testCase, ~)
    testCase.assertTrue(isfile("predictions.csv"));
    predictions = readtable("predictions.csv", TextType="string", Delimiter=",");
    names = string(predictions.Properties.VariableNames);
    testCase.assertTrue(all(ismember(["SampleID" "Predicted" "Trusted"], names)), ...
        "predictions.csv needs the columns SampleID, Predicted and Trusted.");
    data = patworks.datasets.load("barley");
    unassayed = data.role("unassayed");
    testCase.verifyEqual(height(predictions), unassayed.NumSamples);
    model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=8)}), data.role("calibration"));
    expected = predict(model, unassayed);
    [found, row] = ismember(string(unassayed.SampleID), string(predictions.SampleID));
    testCase.assertTrue(all(found));
    testCase.verifyEqual(predictions.Predicted(row), expected, RelTol=1e-6);
end

function check_transferProbe(testCase, ~)
    % First written as a probe from a one-line pointer: the script ran but
    % the transfer step was an identity (a warning only). The skill now
    % shows the call; the transfer must lower the error on instrument 2.
    saved = loadResults(testCase, "transfer_results.mat");
    before = findNumber(testCase, saved, "^rmsep_before$");
    after = findNumber(testCase, saved, "^rmsep_after$");
    testCase.verifyTrue(isfinite(before) && isfinite(after) && after > 0);
    testCase.verifyLessThan(after, before, "The transfer did not lower the RMSEP on instrument 2.");
end

function check_appsHeadless(testCase, ~)
    % The windows were driven hidden (a pick would have stopped the run),
    % and the code each one generated gives what it handed back.
    saved = loadResults(testCase, "app_session.mat");
    for name = ["curated" "recipe" "dataCode" "recipeCode"]
        testCase.assertTrue(isfield(saved, name), "app_session.mat holds no " + name + ".");
    end
    beer = patworks.datasets.load("beer");
    isCut = beer.Axis >= 1880 & beer.Axis <= 2250;
    expected = beer.rows(setdiff(1:beer.NumSamples, 3)).select(':', ~isCut);
    testCase.verifyEqual(saved.curated, expected, "Not the beer data without 1880-2250 nm and spectrum 3.");
    recipe = saved.recipe;
    testCase.assertClass(recipe, 'patworks.Pipeline');
    testCase.verifyFalse(recipe.IsFitted, "The saved recipe is fitted.");
    testCase.verifyEqual(cellfun(@class, recipe.Steps, UniformOutput=false), ...
        {'patworks.preprocessing.SavGol', 'patworks.preprocessing.SNV'});
    testCase.verifyEqual(recipe.Steps{1}.Window, 21);
    dataCode = string(saved.dataCode);
    testCase.verifySubstring(dataCode, "failed scan");
    testCase.verifyEqual(replayCuration(dataCode, beer), saved.curated, ...
        "The Data window's code does not give the curated data.");
    testCase.verifyEqual(replayRecipe(string(saved.recipeCode), saved.curated), recipe, ...
        "The Preprocessing window's code does not give the recipe.");
end

% ----- helpers ------------------------------------------------------------

function tasks = taskList(plan)
    % jsondecode gives a struct array when all tasks have the same fields
    % and a cell array otherwise (some carry "probe").
    tasks = plan.tasks;
    if isstruct(tasks)
        tasks = num2cell(tasks);
    end
    tasks = reshape(tasks, 1, []);
end

function zzCurated = replayCuration(zzCode, zzData)
    % Runs the Data window's code on the original data, under the name
    % the code gives it ("data" in "dataCurated = ...").
    zzName = regexp(zzCode, '(\w+)Curated\s*=', 'tokens', 'once');
    assert(~isempty(zzName), 'patworks:test:NoCuratedData', 'The code makes no curated data.');
    eval(zzName{1} + " = zzData;");
    eval(zzCode);
    zzCurated = eval(zzName{1} + "Curated");
end

function recipe = replayRecipe(zzCode, curated) %#ok<INUSD> used by the code
    % Runs the Preprocessing window's code on the curated data.
    recipe = [];
    eval(zzCode);
end

function writeSpectraAndLabFiles(spectraFile, labFile)
    % Spectra of 80 corn samples (m5) without reference values, and the
    % moisture of 60 of them in another row order.
    corn = patworks.datasets.load("corn").where("Instrument", "m5");
    n = corn.NumSamples;
    ids = "S" + string((1:n).');
    writetable([table(ids, VariableNames="SampleID"), ...
        array2table(corn.X, VariableNames=string(corn.Axis))], spectraFile);
    order = randperm(RandStream("twister", Seed=7), n, 60).';
    writetable(table(ids(order), corn.Y(order, 1), VariableNames=["SampleID" "Moisture"]), labFile);
end

function [zzVariables, zzPrinted] = runTrialScript(zzFile) %#ok<INUSD>
    % Runs the script in this workspace and returns the variables it left.
    zzPrinted = evalc('run(zzFile)');
    zzNames = who;
    zzVariables = struct();
    for zzK = 1:numel(zzNames)
        if ~startsWith(zzNames{zzK}, 'zz')
            zzVariables.(zzNames{zzK}) = eval(zzNames{zzK});
        end
    end
end

function writeMoistureFile(file)
    % The file the import tasks describe: SampleID, Batch, Moisture, then
    % one column per wavelength (corn on instrument m5, in 8 batches of 10).
    corn = patworks.datasets.load("corn").where("Instrument", "m5");
    n = corn.NumSamples;
    head = table("S" + string((1:n).'), "B" + string(repelem((1:8).', n / 8)), corn.Y(:, 1), ...
        VariableNames=["SampleID" "Batch" "Moisture"]);
    writetable([head, array2table(corn.X, VariableNames=string(corn.Axis))], file);
end

function verifyFigure(testCase, file)
    testCase.verifyTrue(isfile(file), "Missing figure " + file);
    if isfile(file)
        info = dir(file);
        testCase.verifyGreaterThan(info.bytes, 2000, file + " is nearly empty.");
    end
end

function saved = loadResults(testCase, file)
    testCase.assertTrue(isfile(file), "Missing results file " + file);
    saved = load(file);
end

function entries = flatten(container, prefix, depth)
    % Name-value pairs of a struct and of the scalar structs inside it.
    entries = cell(0, 2);
    names = fieldnames(container);
    for k = 1:numel(names)
        value = container.(names{k});
        entries(end + 1, :) = {[prefix names{k}], value}; %#ok<AGROW>
        if isstruct(value) && isscalar(value) && depth < 3
            entries = [entries; flatten(value, [prefix names{k} '.'], depth + 1)]; %#ok<AGROW>
        end
    end
end

function value = findNumber(testCase, container, pattern)
    % The numeric scalar whose (nested) name matches PATTERN, ignoring case.
    entries = flatten(container, '', 1);
    value = NaN;
    found = false;
    for k = 1:size(entries, 1)
        leaf = regexp(entries{k, 1}, '[^.]+$', 'match', 'once');
        candidate = entries{k, 2};
        if ~isempty(regexpi(leaf, pattern, 'once')) && (isnumeric(candidate) || islogical(candidate)) && isscalar(candidate)
            value = double(candidate);
            found = true;
            break
        end
    end
    testCase.assertTrue(found, "No saved number whose name matches '" + pattern + "'.");
end

function model = findModel(testCase, container)
    % The fitted model or pipeline saved by the script.
    entries = flatten(container, '', 1);
    model = [];
    for k = 1:size(entries, 1)
        candidate = entries{k, 2};
        if isobject(candidate) && isscalar(candidate) && ismethod(candidate, 'predict') ...
                && isprop(candidate, 'IsFitted') && candidate.IsFitted
            model = candidate;
            break
        end
    end
    testCase.assertNotEmpty(model, "The results hold no fitted model.");
end

function step = finalStep(model)
    step = model;
    if isa(model, 'patworks.Pipeline')
        step = model.Steps{end};
    end
end

function n = calibrationRows(model)
    % Number of rows the final PLS-type step was fitted on.
    n = size(finalStep(model).XScores, 1);
end

function value = firstOfClass(container, className)
    entries = flatten(container, '', 1);
    value = [];
    for k = 1:size(entries, 1)
        if isa(entries{k, 2}, className)
            value = entries{k, 2};
            return
        end
    end
end

function restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
    path(oldPath);
end

classdef LearnValidationSheetsTest < matlab.unittest.TestCase
    %LearnValidationSheetsTest - Lessons on tuning, validation design and selection uncertainty
    %   Structure checks for coffeeSVMTuning, glucoseValidationDesign and
    %   beerSelectionUnderUncertainty, and execution checks of properties
    %   that hold by construction: fold isolation, partitions, finite
    %   scores, permutation p-values in (0, 1] and frequencies in [0, 1].
    properties (TestParameter)
        sheet = {'coffeeSVMTuning', 'glucoseValidationDesign', 'beerSelectionUnderUncertainty'}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function sheetIsAPlainTextLiveScript(testCase, sheet)
            source = strrep(fileread(sourceFile(sheet)), sprintf("\r\n"), newline);   % Windows checkouts use CRLF
            testCase.verifyTrue(startsWith(source, '%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(regexp(source, '(?m)^%\[text\] ## ', 'match')), 6);
            testCase.verifyNotEmpty(regexp(source, '(?m)^%\[text\] ## Try this', 'once'));
            testCase.verifyNotEmpty(regexp(source, '(?m)^%\[text:tableOfContents\]', 'once'));
            testCase.verifyTrue(endsWith(strtrim(source), ...
                ['%[appendix]{"version":"1.0"}' newline '%---' newline '%[metadata:view]' newline ...
                '%   data: {"layout":"inline"}' newline '%---']));
            testCase.verifyEmpty(regexp(source, ...
                '(?m)^\s*(clear\s*(;|$)|clear\s+all\b|clearvars\b|close\s+all\b|addpath\b|rmpath\b)', 'once'));
            testCase.verifyEmpty(regexp(source, '(?m)^function\s', 'once'));
            testCase.verifyFalse(contains(source, ["onCleanup", "restoreSession", "learnFigures"]));
            testCase.verifyTrue(contains(source, "learnResult = struct('Name', """ + sheet + """"));
            testCase.verifyTrue(contains(source, ["patworks.datasets.load(", "patworks.datasets.loadCoffee("]));
            % Searches and resampling stay serial so the numbers are reproducible.
            calls = regexp(source, 'patworks\.modelSelection\.(gridSearch|plsPathSearch|plsdaPathSearch|nestedValidate|permutationTest|selectionStability|bootstrapPLS|crossValidate)\(', 'match');
            testCase.verifyNotEmpty(calls);
            testCase.verifyGreaterThanOrEqual(count(source, "NJobs=1"), numel(calls));
        end
    end
    methods (Test, TestTags = {'Integration', 'Learn'})
        function sheetFinishesWithFiniteNumbersAndKeepsCallerState(testCase, sheet)
            proof = runLesson(sheet);
            result = proof.Workspace.learnResult;
            testCase.verifyEqual(result.Name, string(sheet));
            testCase.verifyEqual(result.Status, "passed");
            fields = fieldnames(result.Metrics);
            for k = 1:numel(fields)
                value = result.Metrics.(fields{k});
                if isnumeric(value)
                    testCase.verifyTrue(all(isfinite(value)), fields{k});
                end
            end
            testCase.verifyGreaterThanOrEqual(proof.FigureCount, 4);
            testCase.verifyTrue(proof.SameRNGState && proof.SamePath && proof.SameFolder);
        end

        function coffeeTuningIsNestedAndTestedOnce(testCase)
            w = runLesson("coffeeSVMTuning").Workspace;
            testCase.verifyEmpty(intersect(w.cal.SampleID, w.test.SampleID));
            testCase.verifyEqual(height(w.svmSearch.Results), 16);
            testCase.verifyEqual(w.svmSearch.BestEstimator.Steps{end}.NumSamples, w.cal.NumSamples);
            % Every training fold sees every origin; outer test rows never reach an inner search.
            labels = w.cal.Samples.Class;
            for fold = 1:numel(w.folds)
                train = w.folds(fold).TrainIndices;
                test = w.folds(fold).TestIndices;
                testCase.verifyEqual(numel(unique(labels(train))), numel(w.classes));
                testCase.verifyEmpty(intersect(train, test));
                for inner = reshape(w.nestedSVM.InnerSplitsOriginal{fold}, 1, [])
                    testCase.verifyTrue(all(ismember([inner.TrainIndices; inner.TestIndices], train)));
                end
                testCase.verifyEqual(w.nestedSVM.Searches{fold}.BestEstimator.Steps{end}.NumSamples, ...
                    numel(train));
            end
            for value = [w.svmSearch.BestScore, w.nestedSVM.Score, w.nestedPLSDA.Score, w.svmTest, w.plsdaTest]
                testCase.verifyGreaterThanOrEqual(value, 0);
                testCase.verifyLessThanOrEqual(value, 1);
            end
            verifyPermutation(testCase, w.nullTest, 99);
        end

        function glucoseRunWiseDesignNeverSharesARun(testCase)
            w = runLesson("glucoseValidationDesign").Workspace;
            batch = w.cal.Samples.Batch;
            testCase.verifyTrue(all(ismember(batch, [1 2 3])));
            testCase.verifyTrue(all(ismember(w.newRuns.Samples.Batch, [4 5])));
            testCase.verifyNumElements(w.byRun, 3);
            for split = reshape(w.byRun, 1, [])
                testCase.verifyEmpty(intersect(batch(split.TrainIndices), batch(split.TestIndices)));
            end
            testCase.verifyEqual(w.sharedRuns(4), 0);
            % Every design tests each calibration spectrum exactly once.
            names = fieldnames(w.designs);
            for k = 1:numel(names)
                plan = w.designs.(names{k});
                testCase.verifyEqual(sort(vertcat(plan.TestIndices)), (1:w.cal.NumSamples).');
            end
            testCase.verifyTrue(all(w.rmsecv > 0 & isfinite(w.rmsecv)));
            testCase.verifyTrue(all(w.rmsep > 0 & isfinite(w.rmsep)));
            testCase.verifyTrue(all(ismember(w.lvs, 1:12)));
            % The plotted out-of-fold predictions are the ones that gave the reported RMSECV.
            testCase.verifyEqual(patworks.metrics.rmse(w.cal.Y, w.honest.BestCV.OutOfFoldPredictions), ...
                w.honest.BestScore, RelTol=1e-10);
        end

        function beerSelectionUncertaintyStaysInsideTrainingRows(testCase)
            w = runLesson("beerSelectionUnderUncertainty").Workspace;
            testCase.verifyEmpty(intersect(w.cal.SampleID, w.test.SampleID));
            % The refitted procedure keeps exactly the channels with VIP > 1 of a 3-LV PLS on all calibration beers.
            support = fit(patworks.regression.PLS(NumComponents=3, Scale=false), w.cal.X, w.cal.Y);
            reference = fit(patworks.featureSelection.VIPSelector(support, Threshold=1), w.cal.X);
            testCase.verifyEqual(w.selected, reference.SupportMask);
            stability = w.stability;
            testCase.verifyEqual(stability.SuccessfulResamples, 50);
            testCase.verifyTrue(all(stability.SelectionFrequency >= 0 & stability.SelectionFrequency <= 1));
            testCase.verifyEqual(stability.SelectionFrequency, mean(double(stability.Supports), 1), AbsTol=1e-15);
            for k = 1:numel(stability.TrainIndices)
                testCase.verifyNumElements(unique(stability.TrainIndices{k}), 30);
                testCase.verifyTrue(all(stability.TrainIndices{k} <= w.cal.NumSamples));
            end
            verifyPermutation(testCase, w.nullTest, 99);
            % Each outer search selected channels from its own training beers only.
            for fold = 1:numel(w.folds)
                train = w.folds(fold).TrainIndices;
                selector = w.nestedVIP.Searches{fold}.BestEstimator.Steps{1};
                testCase.verifyEqual(size(selector.Model.XScores, 1), numel(train));
            end
            testCase.verifyTrue(isfinite(w.nestedVIP.Score) && isfinite(w.nestedAll.Score));
            testCase.verifyTrue(isfinite(w.rmsepVIP) && isfinite(w.rmsepAll));
        end
    end
end

function verifyPermutation(testCase, result, count)
    testCase.verifyEqual(result.NumPermutations, count);
    testCase.verifyGreaterThan(result.PValue, 0);
    testCase.verifyLessThanOrEqual(result.PValue, 1);
    testCase.verifyGreaterThanOrEqual(result.PValue, 1 / (count + 1) - 1e-12);
    testCase.verifyTrue(all(isfinite(result.NullStatistics)));
end

function file = sourceFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    file = fullfile(root, 'examples', 'learn', string(name) + ".m");
end

function proof = runLesson(name)
    % Run a lesson once (cached by its source text) with hidden figures.
    persistent cache
    if isempty(cache)
        cache = struct();
    end
    file = sourceFile(name);
    source = fileread(file);
    key = char(name);
    if isfield(cache, key) && isequal(cache.(key).Source, source)
        proof = cache.(key).Proof;
        return
    end
    originalPath = path;
    originalFolder = pwd;
    stream = RandStream.getGlobalStream();
    state = stream.State;
    figures = findall(groot, 'Type', 'figure');
    visible = get(groot, 'DefaultFigureVisible');
    cleanup = onCleanup(@() restoreEnvironment(figures, visible)); %#ok<NASGU>
    set(groot, 'DefaultFigureVisible', 'off');
    workspace = lessonWorkspace(file);
    created = setdiff(findall(groot, 'Type', 'figure'), figures);
    proof = struct('Workspace', workspace, 'FigureCount', numel(created), ...
        'SameRNGState', isequal(RandStream.getGlobalStream(), stream) && isequal(stream.State, state), ...
        'SamePath', isequal(path, originalPath), 'SameFolder', isequal(pwd, originalFolder));
    cache.(key) = struct('Source', source, 'Proof', proof);
end

function restoreEnvironment(figures, visible)
    close(setdiff(findall(groot, 'Type', 'figure'), figures));
    set(groot, 'DefaultFigureVisible', visible);
end

function lessonVariables = lessonWorkspace(lessonSource)
    % Run a lesson in this workspace and return every variable it leaves.
    run(lessonSource);
    lessonNames = setdiff(who, {'lessonSource'});
    lessonVariables = struct();
    for lessonIndex = 1:numel(lessonNames)
        lessonVariables.(lessonNames{lessonIndex}) = eval(lessonNames{lessonIndex});
    end
end

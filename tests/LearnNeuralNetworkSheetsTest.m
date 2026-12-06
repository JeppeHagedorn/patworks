classdef LearnNeuralNetworkSheetsTest < matlab.unittest.TestCase
    %LearnNeuralNetworkSheetsTest - Lesson on networks and kernel models behind a compression step
    %   Structure checks for tabletsNeuralNetworks, and execution checks of
    %   what holds by construction: every model is cross-validated on the
    %   same partition of the calibration tablets, the reported scores are
    %   those of the stored out-of-fold predictions, the search's seed
    %   reproduces the search's score, the networks behind a compression
    %   step see scores and the convolutional network sees spectra, and
    %   the test tablets are predicted with models fitted on calibration
    %   tablets only. Which model predicts best is not asserted.
    properties (Constant)
        Sheet = "tabletsNeuralNetworks"
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function sheetIsAPlainTextLiveScript(testCase)
            sheet = testCase.Sheet;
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
            testCase.verifyTrue(contains(source, 'patworks.datasets.load("tablets")'));
            for call = ["patworks.regression.MLP(", "patworks.regression.CNN1D(", ...
                    "patworks.regression.SVR(", "patworks.decomposition.PCA(", ...
                    "patworks.decomposition.Autoencoder(", "patworks.modelSelection.gridSearch(", ...
                    "patworks.plot.tuning(", "TrainingHistory"]
                testCase.verifyTrue(contains(source, call), "The sheet does not use " + call);
            end
            % The lesson runs in base MATLAB and never seeds the global stream.
            networks = regexp(source, 'patworks\.(regression|classification|decomposition)\.(MLP|CNN1D|Autoencoder|ConvAutoencoder)\(', 'match');
            testCase.verifyGreaterThanOrEqual(count(source, 'Backend="native"'), numel(networks));
            testCase.verifyEmpty(regexp(source, '(?m)^\s*rng\s*[\(\s]', 'once'));
            % Searches and resampling stay serial so the numbers are reproducible.
            calls = regexp(source, 'patworks\.modelSelection\.(gridSearch|plsPathSearch|plsdaPathSearch|nestedValidate|permutationTest|selectionStability|bootstrapPLS|crossValidate)\(', 'match');
            testCase.verifyNotEmpty(calls);
            testCase.verifyGreaterThanOrEqual(count(source, "NJobs=1"), numel(calls));
        end
    end
    methods (Test, TestTags = {'Integration', 'Learn'})
        function sheetFinishesWithFiniteNumbersAndKeepsCallerState(testCase)
            proof = runLesson(testCase.Sheet);
            result = proof.Workspace.learnResult;
            testCase.verifyEqual(result.Name, testCase.Sheet);
            testCase.verifyEqual(result.Status, "passed");
            fields = fieldnames(result.Metrics);
            for k = 1:numel(fields)
                value = result.Metrics.(fields{k});
                if isnumeric(value)
                    testCase.verifyTrue(all(isfinite(value)), fields{k});
                end
            end
            testCase.verifyGreaterThanOrEqual(proof.FigureCount, 5);
            testCase.verifyTrue(proof.SameRNGState && proof.SamePath && proof.SameFolder);
        end

        function everyModelIsValidatedOnTheSameFolds(testCase)
            proof = runLesson(testCase.Sheet);
            w = proof.Workspace;
            numCal = w.cal.NumSamples;
            testCase.verifyEqual(numCal, 195);
            testCase.verifyEqual(w.test.NumSamples, 460);
            testCase.verifyTrue(all(w.test.Samples.Instrument == 1));
            testCase.verifyTrue(all(lower(string(w.test.Samples.Role)) == "test"));
            testCase.verifyTrue(all(lower(string(w.cal.Samples.Role)) == "calibration"));
            % The folds partition the calibration tablets.
            testCase.verifyNumElements(w.folds, 4);
            testCase.verifyEqual(sort(vertcat(w.folds.TestIndices)), (1:numCal).');
            for fold = 1:numel(w.folds)
                testCase.verifyEmpty(intersect(w.folds(fold).TrainIndices, w.folds(fold).TestIndices));
            end
            % Each reported RMSECV is the RMSE of the stored out-of-fold predictions.
            runs = {w.plsCV, w.firstCV, w.tuned.BestCV, w.svrCV, w.leakyCV, w.cnnCV};
            for k = 1:numel(runs)
                cv = runs{k};
                testCase.verifySize(cv.OutOfFoldPredictions, [numCal 1]);
                testCase.verifyEqual(patworks.metrics.rmse(w.cal.Y, cv.OutOfFoldPredictions), ...
                    cv.Score, RelTol=1e-10);
                for fold = 1:numel(w.folds)
                    testCase.verifyEqual(cv.TestIndices{fold}(:), w.folds(fold).TestIndices(:));
                end
            end
            % crossValidate and the component search agree on the chosen PLS model.
            testCase.verifyEqual(w.plsCV.Score, w.plsSearch.BestScore, RelTol=1e-8);
            testCase.verifyEqual(w.numLVs, w.plsSearch.BestNumComponents);
            % The same deterministic pipeline on the same folds gives the same score.
            testCase.verifyEqual(w.compressionRMSECV(1), w.svrCV.Score, RelTol=1e-10);
            testCase.verifySize(w.compressionRMSECV, [3 1]);
            testCase.verifyTrue(all(w.compressionRMSECV > 0));
        end

        function searchTunesTheCompressionWithTheNetwork(testCase)
            proof = runLesson(testCase.Sheet);
            w = proof.Workspace;
            tuned = w.tuned;
            testCase.verifyEqual(height(tuned.Results), numel(w.candidates));
            testCase.verifyTrue(all(tuned.Results.Status == "passed"));
            testCase.verifyEqual(tuned.BestScore, min(tuned.Results.SelectionScore), AbsTol=1e-12);
            testCase.verifyEqual(tuned.Scoring, "rmse");
            testCase.verifyTrue(ismember(w.numScores, [w.candidates.NumScores]));
            testCase.verifyTrue(ismember(w.numUnits, [w.candidates.HiddenUnits]));
            testCase.verifyTrue(ismember(w.numLVs, [w.candidates.NumScores]));
            % The refitted pipeline compresses all calibration tablets to the chosen number of scores.
            steps = tuned.BestEstimator.Steps;
            testCase.verifyClass(steps{2}, 'patworks.regression.PLS');
            testCase.verifyClass(steps{3}, 'patworks.regression.MLP');
            testCase.verifyEqual(steps{2}.NumComponents, w.numScores);
            testCase.verifySize(steps{2}.XScores, [w.cal.NumSamples w.numScores]);
            testCase.verifyEqual(steps{3}.NumFeaturesIn, w.numScores);
            testCase.verifyEqual(steps{3}.HiddenLayerSizes, w.numUnits);
            testCase.verifySize(w.allScores, [w.cal.NumSamples w.numScores]);
            % The seed of the search reproduces the search (same folds, same settings).
            testCase.verifyEqual(w.seeds(1), 11);
            testCase.verifyEqual(w.seedRMSECV(1), tuned.BestScore, RelTol=1e-8);
            testCase.verifySize(w.seedRMSECV, [numel(w.seeds) 1]);
            testCase.verifyTrue(all(w.seedRMSECV > 0));
            % Training history of the kept network.
            net = w.mlpStep;
            testCase.verifyEqual(w.lossTable.Epoch, (1:net.NumEpochsTrained).');
            testCase.verifyGreaterThanOrEqual(net.BestEpoch, 1);
            testCase.verifyLessThanOrEqual(net.BestEpoch, net.NumEpochsTrained);
            testCase.verifyLessThanOrEqual(net.NumEpochsTrained, 150);
            testCase.verifyTrue(ismember(net.TerminationReason, ["max-epochs", "early-stopping"]));
            testCase.verifyEqual(net.BackendUsed, "native");
            % Early stopping held out some, not most, of the calibration tablets.
            testCase.verifyNumElements(net.ValidationRows, w.cal.NumSamples);
            testCase.verifyGreaterThan(nnz(net.ValidationRows), 0);
            testCase.verifyLessThan(nnz(net.ValidationRows), w.cal.NumSamples / 4);
        end

        function testTabletsArePredictedByCalibrationModelsOnly(testCase)
            proof = runLesson(testCase.Sheet);
            w = proof.Workspace;
            numModels = numel(w.finalModels);
            testCase.verifyEqual(numModels, 4);
            testCase.verifySize(w.testPredictions, [w.test.NumSamples numModels]);
            testCase.verifyEqual(w.rmsep, sqrt(mean((w.testPredictions - w.test.Y).^2, 1)).', RelTol=1e-12);
            testCase.verifyEqual(w.testPredictions(:, 1), predict(w.plsSearch.BestEstimator, w.test), ...
                AbsTol=1e-10);
            testCase.verifyEqual(w.testPredictions(:, 2), predict(w.tuned.BestEstimator, w.test), ...
                AbsTol=1e-10);
            testCase.verifySize(w.pAgainstPLS, [numModels - 1 1]);
            testCase.verifyTrue(all(w.pAgainstPLS > 0 & w.pAgainstPLS <= 1));
            % Scores reach the network and the kernel model; spectra reach the CNN.
            numVariables = w.cal.NumVariables;
            mlpPipe = w.finalModels{2};
            svrPipe = w.finalModels{3};
            cnnPipe = w.finalModels{4};
            testCase.verifyEqual(mlpPipe.NumFeaturesIn, numVariables);
            testCase.verifyEqual(mlpPipe.Steps{end}.NumFeaturesIn, w.numScores);
            testCase.verifyEqual(svrPipe.Steps{end}.NumFeaturesIn, w.numScores);
            testCase.verifyEqual(svrPipe.Steps{end}.NumSamples, w.cal.NumSamples);
            testCase.verifyClass(cnnPipe.Steps{end}, 'patworks.regression.CNN1D');
            testCase.verifyEqual(cnnPipe.Steps{end}.NumFeaturesIn, numVariables);
            metrics = w.learnResult.Metrics;
            testCase.verifyEqual(metrics.RMSEP, w.rmsep);
            testCase.verifyEqual(metrics.MLPRMSECV, w.tuned.BestScore);
            testCase.verifyEqual(metrics.LeakyRMSECV, w.leakyCV.Score);
        end
    end
end

function file = sourceFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    file = fullfile(root, 'examples', 'learn', string(name) + ".m");
end

function proof = runLesson(name)
    % Run the lesson once (cached by its source text) with hidden figures.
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
    % Run the lesson in this workspace and return every variable it leaves.
    run(lessonSource);
    lessonNames = setdiff(who, {'lessonSource'});
    lessonVariables = struct();
    for lessonIndex = 1:numel(lessonNames)
        lessonVariables.(lessonNames{lessonIndex}) = eval(lessonNames{lessonIndex});
    end
end

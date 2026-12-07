classdef ScreenPLSDATest < matlab.unittest.TestCase
    %ScreenPLSDATest - screenPLSDA matches cross-validated PLSDA pipelines and ranks by balanced error

    methods (TestClassSetup)
        function setupPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldVis, oldFigs, oldStream, oldState));
        end
    end

    methods (Test)
        function everyModelMatchesItsCrossValidatedPipeline(testCase)
            [X, labels, splits] = classSpectra(36, 40, 5);
            stages = struct();
            stages.Smoothing = {[], patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1)};
            stages.Scatter = {[], patworks.preprocessing.SNV(), patworks.preprocessing.MSC()};
            stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
            res = patworks.modelSelection.screenPLSDA(stages, 1:4, X, labels, Splits=splits, NJobs=1);

            testCase.verifyEqual(res.Task, "classification");
            testCase.verifyEqual(res.ScoreColumn, "BalancedErrorCV");
            testCase.verifyEqual(res.Classes, unique(labels));
            testCase.verifyEqual(res.NumPipelines, 12);
            testCase.verifyEqual(res.NumModels, 48);
            vars = string(res.Models.Properties.VariableNames);
            testCase.verifyEqual(vars(1:5), ["ModelID", "PipelineID", "Smoothing", "Scatter", "Scaling"]);
            testCase.verifyTrue(all(ismember(["ErrorRateCal", "ErrorRateCV", "BalancedErrorCV", ...
                "AccuracyCV", "BalancedAccuracyCV", "RMSEC", "RMSECV", "Ratio"], vars)));
            testCase.verifyTrue(contains(res.Summary, "nestedValidate"));
            testCase.verifyEqual(res.Models.BalancedErrorCV, 1 - res.Models.BalancedAccuracyCV, AbsTol=1e-15);

            % Each screened model is the Pipeline({steps, PLSDA}) it rebuilds:
            % same held-out classes, error rates and balanced accuracy.
            for id = [1, 6, 15, 22, 31, 40, 48]
                row = res.Models(id, :);
                pipe = patworks.modelSelection.reconstructScreenedPipeline(res, id);
                testCase.verifyClass(pipe.Steps{end}, 'patworks.classification.PLSDA');
                testCase.verifyEqual(pipe.Steps{end}.NumComponents, row.NumComponents);
                cv = patworks.modelSelection.crossValidate(pipe, X, labels, Splits=splits, ...
                    Scoring="balancedAccuracy", Aggregation="pooled", NJobs=1);
                testCase.verifyEqual(row.BalancedAccuracyCV, cv.PooledScore, AbsTol=1e-12);
                predicted = cv.OutOfFoldPredictions;
                testCase.verifyEqual(row.ErrorRateCV, mean(predicted ~= labels), AbsTol=1e-12);
                fitted = fit(pipe, X, labels);
                testCase.verifyEqual(row.ErrorRateCal, mean(predict(fitted, X) ~= labels), AbsTol=1e-12);
            end

            % The elite pool keeps the held-out classes as labels.
            first = res.ElitePool.ModelID(1);
            cv = patworks.modelSelection.crossValidate( ...
                patworks.modelSelection.reconstructScreenedPipeline(res, first), X, labels, ...
                Splits=splits, Scoring="balancedAccuracy", NJobs=1);
            testCase.verifyEqual(res.ElitePool.OutOfFoldPredictions{1}, cv.OutOfFoldPredictions);

            % BestEstimator is the refitted top-ranked pipeline.
            best = fit(patworks.modelSelection.reconstructScreenedPipeline(res), X, labels);
            testCase.verifyEqual(predict(res.BestEstimator, X), predict(best, X));
        end

        function sweetSpotAndChooseFollowTheBalancedError(testCase)
            [X, labels, splits] = classSpectra(36, 40, 7);
            stages = struct();
            stages.Scatter = {[], patworks.preprocessing.SNV()};
            stages.Scaling = {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()};
            res = patworks.modelSelection.screenPLSDA(stages, 1:5, X, labels, Splits=splits, ...
                ErrorTolerance=0.05, MaxRatio=2, NJobs=1);
            m = res.Models;
            passed = m.Status == "passed";
            minError = min(m.BalancedErrorCV(passed));
            testCase.verifyEqual(res.Thresholds.MinError, minError);
            testCase.verifyEqual(res.Thresholds.ErrorLimit, minError + 0.05, AbsTol=1e-15);
            testCase.verifyEqual(res.Thresholds.ScoreLimit, res.Thresholds.ErrorLimit);
            testCase.verifyEqual(m.BalancedErrorCV(res.MinErrorModelID), minError);
            sweet = passed & m.BalancedErrorCV <= minError + 0.05 + 1e-12 & m.Ratio <= 2;
            if any(sweet)
                testCase.verifyEqual(m.InSweetSpot, sweet);
            end
            inSweet = m(m.InSweetSpot, :);
            testCase.verifyEqual(m.NumComponents(res.BestModelID), min(inSweet.NumComponents));
            testCase.verifyEqual(m.Rank(res.BestModelID), 1);
            testCase.verifyEqual(res.BestScore, m.BalancedErrorCV(res.BestModelID));

            lowest = patworks.modelSelection.screenPLSDA(stages, 1:5, X, labels, Splits=splits, ...
                ErrorTolerance=0.05, MaxRatio=2, Choose="lowest-error", NJobs=1);
            testCase.verifyEqual(lowest.Models.BalancedErrorCV(lowest.BestModelID), ...
                min(lowest.Models.BalancedErrorCV(lowest.Models.InSweetSpot)));

            % "1se": one standard error of the fold balanced errors of the
            % lowest-error model, from crossValidate's fold scores.
            se = patworks.modelSelection.screenPLSDA(stages, 1:5, X, labels, Splits=splits, ...
                ErrorTolerance="1se", NJobs=1);
            testCase.verifyEqual(se.Thresholds.Rule, "1se");
            cv = patworks.modelSelection.crossValidate( ...
                patworks.modelSelection.reconstructScreenedPipeline(se, se.MinErrorModelID), X, labels, ...
                Splits=splits, Scoring="balancedAccuracy", NJobs=1);
            expected = std(cv.FoldScores) / sqrt(numel(cv.FoldScores));
            testCase.verifyEqual(se.Thresholds.ErrorStandardError, expected, AbsTol=1e-12);
            testCase.verifyEqual(se.Thresholds.ErrorLimit, se.Thresholds.MinError + expected, AbsTol=1e-12);
        end

        function labelsComeFromSpectralDataAndDefaultFoldsAreStratified(testCase)
            [X, labels] = classSpectra(30, 30, 9);
            data = patworks.SpectralData(X, Samples=table(labels, 'VariableNames', "Class"));
            stages = struct('Scatter', {{[], patworks.preprocessing.SNV()}});
            res = patworks.modelSelection.screenPLSDA(stages, 1:3, data, NJobs=1);
            testCase.verifyEqual(res.Classes, unique(labels));
            for f = 1:numel(res.Splits)
                trainClasses = unique(labels(res.Splits(f).TrainIndices));
                testCase.verifyEqual(trainClasses, unique(labels));
            end
            fromMatrix = patworks.modelSelection.screenPLSDA(stages, 1:3, X, labels, ...
                Splits=res.Splits, NJobs=1);
            testCase.verifyEqual(fromMatrix.Models.BalancedErrorCV, res.Models.BalancedErrorCV, AbsTol=0);
        end

        function plotsShowTheBalancedError(testCase)
            [X, labels, splits] = classSpectra(30, 30, 11);
            stages = struct('Scatter', {{[], patworks.preprocessing.SNV()}});
            res = patworks.modelSelection.screenPLSDA(stages, 1:3, X, labels, Splits=splits, NJobs=1);
            h = patworks.plot.screening(res, ColorBy="Scatter", Visible="off");
            passed = res.Models(res.Models.Status == "passed", :);
            testCase.verifyEqual(h.Data.Score, passed.BalancedErrorCV);
            testCase.verifyEqual(h.Info.ScoreName, "BalancedErrorCV");
            testCase.verifyEqual(h.Info.ScoreLimit, res.Thresholds.ErrorLimit);
            path = patworks.plot.searchPath(res, Visible="off");
            testCase.verifyEqual(path.Info.Kind, "screenPLSDA");
            testCase.verifyEqual(path.Info.StageNames, ["Scatter", "Latent variables"]);
            testCase.verifyError(@() patworks.inspector.ScreeningInspector(res, X, []), ...
                'patworks:inspector:ClassificationScreen');
        end

        function invalidInputsAreRejected(testCase)
            [X, labels, splits] = classSpectra(24, 20, 13);
            stages = struct('Scatter', {{[], patworks.preprocessing.SNV()}});
            testCase.verifyError(@() patworks.modelSelection.screenPLSDA(stages, 1:2, X, ...
                repmat("A", 24, 1), Splits=splits, NJobs=1), 'patworks:modelSelection:TooFewClasses');
            testCase.verifyError(@() patworks.modelSelection.screenPLSDA(stages, 1:2, X, labels, ...
                Splits=splits, ErrorTolerance=-1, NJobs=1), 'patworks:modelSelection:InvalidErrorTolerance');
            testCase.verifyError(@() patworks.modelSelection.screenPLSDA(stages, 1:2, X, ...
                [labels(1:end-1); missing], Splits=splits, NJobs=1), ...
                'patworks:modelSelection:InvalidClassLabels');
            % Folds in class order leave a class out of a training set.
            blocked = patworks.modelSelection.makeSplits(24, Method="contiguous", NumFolds=3);
            [~, order] = sort(labels);
            testCase.verifyError(@() patworks.modelSelection.screenPLSDA(stages, 1:2, X(order, :), ...
                labels(order), Splits=blocked, ErrorAction="error", NJobs=1), ...
                'patworks:modelSelection:MissingTrainingClass');
        end
    end
end

function [X, labels, splits] = classSpectra(nSamples, nFeatures, seed)
    % Three classes that differ in one band, under multiplicative scatter.
    stream = RandStream('mt19937ar', 'Seed', seed);
    axis = linspace(1100, 1900, nFeatures);
    names = ["A"; "B"; "C"];
    labels = names(mod((0:nSamples - 1).', 3) + 1);
    centres = [1300, 1500, 1700];
    [~, classIndex] = ismember(labels, names);
    band = exp(-((axis - centres(classIndex).') / 60).^2);
    base = exp(-((axis - 1450) / 300).^2);
    gain = 0.8 + 0.4 * rand(stream, nSamples, 1);
    X = gain .* (1 + 0.25 * band + 0.05 * base) + 0.03 * randn(stream, nSamples, nFeatures);
    splits = patworks.modelSelection.makeSplits(nSamples, Method="stratified", Labels=labels, ...
        NumFolds=4, Seed=seed);
end

function restoreSession(oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
end

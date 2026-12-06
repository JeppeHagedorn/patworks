classdef CompressionPipelineTest < matlab.unittest.TestCase
    %CompressionPipelineTest - Nonlinear models behind PCA, PLS and PLS-DA scores
    %   Every combination of a compression step (PCA, whitened PCA, PLS for
    %   responses, PLS-DA for class labels) and a nonlinear final model in
    %   a patworks.Pipeline: fit, predict, score, class probabilities and
    %   decision values, matrix and SpectralData input, metadata, joint
    %   tuning with gridSearch, save/load and the global random stream.
    %   The data are synthetic spectra of rank two plus noise with a known
    %   response, so three results have a known answer: scores plus a
    %   kernel model learn an even function that linear PLS cannot, a
    %   supervised step finds a low-variance direction that PCA misses,
    %   and cross-validation refits the compression in every fold (checked
    %   against a hand computation of one PLS component and k-NN, and
    %   against the leaking variant that compresses all rows first).

    properties (TestParameter)
        compression = {'pca', 'pcaWhiten', 'pls'}
        regressor = {'mlp', 'svr', 'lssvm', 'gp', 'knn', 'forest', 'boosting', 'kernelpls'}
        classCompression = {'pca', 'pcaWhiten', 'plsda'}
        classifier = {'mlp', 'svmda', 'knn', 'lda', 'forest', 'boosting'}
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function regressorFitsBehindCompression(testCase, compression, regressor)
            [X, y, Xnew, ynew] = regressionData();
            template = patworks.Pipeline({compressionStep(compression, 3), regressionModel(regressor)});
            fitted = fit(template, X, y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            prediction = predict(fitted, Xnew);
            testCase.verifySize(prediction, [size(Xnew, 1), 1]);
            testCase.verifyTrue(isnumeric(prediction) && all(isfinite(prediction)));
            quality = score(fitted, Xnew, ynew);
            testCase.verifyEqual(double(quality), rSquared(ynew, double(prediction)), AbsTol=1e-10);

            % The pipeline is its two fitted steps: scores, then the model.
            fittedCompression = fitted.Steps{1};
            fittedModel = fitted.Steps{2};
            newScores = transform(fittedCompression, Xnew);
            testCase.verifySize(newScores, [size(Xnew, 1), 3]);
            testCase.verifyEqual(predict(fittedModel, newScores), prediction, AbsTol=1e-12);

            % Fitting the two steps by hand gives the same model.
            [calibrationScores, handCompression] = fitTransform(compressionStep(compression, 3), X, y);
            handModel = fit(regressionModel(regressor), calibrationScores, y);
            testCase.verifyEqual(predict(handModel, transform(handCompression, Xnew)), prediction, ...
                AbsTol=1e-10);

            % SpectralData carries the responses and the axis.
            calibration = patworks.SpectralData(X, Y=y, Axis=spectralAxis(X), AxisUnits="nm");
            unknowns = patworks.SpectralData(Xnew, Y=ynew, Axis=spectralAxis(X), AxisUnits="nm");
            fromData = fit(template, calibration);
            testCase.verifyEqual(predict(fromData, unknowns), prediction, AbsTol=1e-10);
            testCase.verifyEqual(score(fromData, unknowns), quality, AbsTol=1e-10);
        end

        function classifierFitsBehindCompression(testCase, classCompression, classifier)
            [X, labels, Xnew, labelsNew] = classData();
            m = size(Xnew, 1);
            template = patworks.Pipeline({compressionStep(classCompression, 2), classModel(classifier)});
            fitted = fit(template, X, labels);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            predicted = predict(fitted, Xnew);
            testCase.verifySize(predicted, [m, 1]);
            testCase.verifyClass(predicted, 'string');
            testCase.verifyTrue(all(ismember(predicted, ["centre"; "left"; "right"])));
            accuracy = score(fitted, Xnew, labelsNew);
            testCase.verifyEqual(accuracy, mean(predicted == labelsNew), AbsTol=1e-12);

            fittedCompression = fitted.Steps{1};
            fittedModel = fitted.Steps{2};
            newScores = transform(fittedCompression, Xnew);
            testCase.verifySize(newScores, [m, 2]);
            testCase.verifyEqual(predict(fittedModel, newScores), predicted);

            % Class probabilities reach the caller through the pipeline.
            probabilities = predictProba(fitted, Xnew);
            testCase.verifySize(probabilities, [m, 3]);
            testCase.verifyEqual(sum(probabilities, 2), ones(m, 1), AbsTol=1e-10);
            testCase.verifyGreaterThanOrEqual(min(probabilities, [], 'all'), 0);
            testCase.verifyEqual(probabilities, predictProba(fittedModel, newScores), AbsTol=1e-12);

            % SpectralData supplies the labels from its class column.
            calibration = patworks.SpectralData(X, Axis=spectralAxis(X), ...
                Samples=table(labels, 'VariableNames', {'Class'}));
            unknowns = patworks.SpectralData(Xnew, Axis=spectralAxis(X), ...
                Samples=table(labelsNew, 'VariableNames', {'Class'}));
            fromData = fit(template, calibration);
            testCase.verifyEqual(predict(fromData, unknowns), predicted);
            testCase.verifyEqual(predictProba(fromData, unknowns), probabilities, AbsTol=1e-10);
            testCase.verifyEqual(score(fromData, unknowns), accuracy, AbsTol=1e-12);
        end

        function scoresAndKernelModelLearnWhatLinearPLSCannot(testCase)
            % y = t1 + 2*t2^2: the second term is even in t2, so no linear
            % model of the spectra predicts it; two scores and a kernel do.
            [X, y, Xnew, ynew] = regressionData();
            linear = fit(patworks.regression.PLS(NumComponents=2), X, y);
            testCase.verifyLessThan(score(linear, Xnew, ynew), 0.75);
            names = {'pca', 'pcaWhiten', 'pls'};
            for k = 1:numel(names)
                nonlinear = fit(patworks.Pipeline({compressionStep(names{k}, 2), ...
                    patworks.regression.LSSVM()}), X, y);
                testCase.verifyGreaterThan(score(nonlinear, Xnew, ynew), 0.85, names{k});
            end
        end

        function neighboursInScoreSpaceSeparateNonlinearClasses(testCase)
            % A disc around the origin and the two sides outside it.
            [X, labels, Xnew, labelsNew] = classData();
            fitted = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.classification.KNN(NumNeighbors=3)}), X, labels);
            testCase.verifyGreaterThan(score(fitted, Xnew, labelsNew), 0.6);
        end

        function supervisedCompressionFindsTheLowVarianceDirection(testCase)
            % The response lives in a direction with about 1 % of the X
            % variance; the large direction is orthogonal to [1 y] on the
            % calibration rows. One PLS score keeps the response, one PCA
            % score keeps the large direction.
            [X, y, Xnew, ynew] = hiddenData();
            neighbours = patworks.regression.KNN(NumNeighbors=3);
            supervised = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=1), neighbours}), X, y);
            unsupervised = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=1), neighbours}), X, y);
            testCase.verifyGreaterThan(score(supervised, Xnew, ynew), 0.9);
            testCase.verifyLessThan(score(unsupervised, Xnew, ynew), 0.5);
        end

        function whiteningEqualsScalingTheScores(testCase)
            % Two PCA scores hold the response, but the first has about
            % 100 times the variance of the second: Euclidean neighbours on
            % raw scores follow the first, on whitened scores both.
            [X, y, Xnew, ynew] = hiddenData();
            n = size(X, 1);
            raw = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.regression.KNN(NumNeighbors=3)}), X, y);
            whitened = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2, Whiten=true), ...
                patworks.regression.KNN(NumNeighbors=3)}), X, y);
            scaled = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.regression.KNN(NumNeighbors=3, Scale=true)}), X, y);
            testCase.verifyGreaterThan(score(whitened, Xnew, ynew), 0.7);
            testCase.verifyGreaterThan(score(whitened, Xnew, ynew), score(raw, Xnew, ynew) + 0.1);
            % Whitening in the step and Scale=true in the model are the same thing.
            testCase.verifyEqual(predict(scaled, Xnew), predict(whitened, Xnew), AbsTol=1e-10);

            % Whitened scores by their definition (up to the sign of a component).
            centre = mean(X, 1);
            [~, singular, directions] = svd(X - centre, 'econ');
            sizes = diag(singular);
            expected = ((X - centre) * directions(:, 1:2)) ./ (sizes(1:2).' / sqrt(n - 1));
            whitenedStep = whitened.Steps{1};
            actual = transform(whitenedStep, X);
            testCase.verifyEqual(abs(actual), abs(expected), AbsTol=1e-10);
            testCase.verifyEqual(var(actual, 0, 1), [1 1], AbsTol=1e-10);

            % A model that autoscales its inputs does not see the difference.
            plainKernel = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.regression.LSSVM()}), X, y);
            whitenedKernel = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2, Whiten=true), ...
                patworks.regression.LSSVM()}), X, y);
            testCase.verifyEqual(predict(whitenedKernel, Xnew), predict(plainKernel, Xnew), AbsTol=1e-8);
        end

        function crossValidationRefitsTheCompressionInEveryFold(testCase)
            % Out-of-fold predictions of PLS(1) -> 3-NN against a hand
            % computation: weight = X'y of the centred training rows, scores,
            % mean response of the three nearest training scores. Compressing
            % all rows first (the leak) gives clearly different numbers on
            % these data, where the weight depends on the rows it is fitted on.
            [X, y] = hiddenData();
            n = size(X, 1);
            folds = repmat((1:4).', n / 4, 1);
            template = patworks.Pipeline({patworks.regression.PLS(NumComponents=1), ...
                patworks.regression.KNN(NumNeighbors=3)});
            cv = patworks.modelSelection.crossValidate(template, X, y, FoldIDs=folds, ...
                NJobs=1, ReturnModels=true);
            honest = zeros(n, 1);
            leaky = zeros(n, 1);
            [allScores, ~] = onePLSScore(X, y, X);
            for fold = 1:4
                heldOut = folds == fold;
                training = ~heldOut;
                [trainingScores, heldOutScores] = onePLSScore(X(training, :), y(training), X(heldOut, :));
                honest(heldOut) = nearestMean(trainingScores, y(training), heldOutScores, 3);
                leaky(heldOut) = nearestMean(allScores(training), y(training), allScores(heldOut), 3);
            end
            testCase.verifyEqual(cv.OutOfFoldPredictions, honest, AbsTol=1e-10);
            testCase.verifyEqual(cv.Score, rootMeanSquare(y - honest), AbsTol=1e-10);
            testCase.verifyGreaterThan(max(abs(cv.OutOfFoldPredictions - leaky)), 0.3);
            testCase.verifyGreaterThan(cv.Score, 2 * rootMeanSquare(y - leaky));

            % Each fold's compression saw its training rows only.
            pcaTemplate = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.regression.KNN(NumNeighbors=3)});
            pcaCV = patworks.modelSelection.crossValidate(pcaTemplate, X, y, FoldIDs=folds, ...
                NJobs=1, ReturnModels=true);
            for fold = 1:4
                training = cv.TrainIndices{fold};
                foldModel = cv.FittedModels{fold};
                plsStep = foldModel.Steps{1};
                testCase.verifySize(plsStep.XScores, [numel(training), 1]);
                testCase.verifyEqual(plsStep.XMean, mean(X(training, :), 1), AbsTol=1e-12);
                training = pcaCV.TrainIndices{fold};
                foldModel = pcaCV.FittedModels{fold};
                pcaStep = foldModel.Steps{1};
                testCase.verifyEqual(pcaStep.NumSamples, numel(training));
                testCase.verifyEqual(pcaStep.Mean, mean(X(training, :), 1), AbsTol=1e-12);
            end
        end

        function gridSearchTunesComponentsAndModelTogether(testCase)
            % One score cannot carry y = t1 + 2*t2^2, so every candidate
            % with two components beats every candidate with one.
            [X, y] = regressionData();
            folds = repmat((1:4).', size(X, 1) / 4, 1);
            candidates = patworks.modelSelection.parameterGrid(struct('NumComponents', [1 2], 'Gamma', [1 100]));
            factory = @(p) patworks.Pipeline({patworks.regression.PLS(NumComponents=p.NumComponents), ...
                patworks.regression.LSSVM(Gamma=p.Gamma)});
            result = patworks.modelSelection.gridSearch(factory, candidates, X, y, FoldIDs=folds, ...
                NJobs=1, ErrorAction='error');
            testCase.verifyEqual(height(result.Results), 4);
            testCase.verifyTrue(all(result.Results.Status == "passed"));
            selection = result.Results.SelectionScore;
            testCase.verifyTrue(all(isfinite(selection)));
            testCase.verifyEqual(result.BestScore, min(selection));
            testCase.verifyEqual(result.BestParameters.NumComponents, 2);
            components = arrayfun(@(p) p.NumComponents, candidates(:));
            testCase.verifyLessThan(max(selection(components == 2)), min(selection(components == 1)));
            bestCV = result.BestCV;
            testCase.verifyEqual(result.BestScore, rootMeanSquare(y - bestCV.OutOfFoldPredictions), ...
                AbsTol=1e-12);
            best = result.BestEstimator;
            bestStep = best.Steps{1};
            testCase.verifyTrue(best.IsFitted);
            testCase.verifyEqual(bestStep.NumComponents, 2);
            testCase.verifySize(bestStep.XScores, [size(X, 1), 2]);

            % The same search from SpectralData.
            calibration = patworks.SpectralData(X, Y=y, Axis=spectralAxis(X), AxisUnits="nm");
            fromData = patworks.modelSelection.gridSearch(factory, candidates, calibration, FoldIDs=folds, ...
                NJobs=1, ErrorAction='error');
            testCase.verifyEqual(fromData.Results.SelectionScore, selection, AbsTol=1e-12);
        end

        function gridSearchWithNetworkIsReproducible(testCase)
            [X, y] = regressionData();
            folds = repmat((1:4).', size(X, 1) / 4, 1);
            candidates = patworks.modelSelection.parameterGrid(struct('NumComponents', [2 3], 'HiddenUnits', [3 6]));
            factory = @(p) patworks.Pipeline({patworks.decomposition.PCA(NumComponents=p.NumComponents), ...
                patworks.regression.MLP(HiddenLayerSizes=p.HiddenUnits, Activation="tanh", ...
                LearningRate=0.01, MaxEpochs=20, ValidationFraction=0, Backend="native")});
            runOne = patworks.modelSelection.gridSearch(factory, candidates, X, y, FoldIDs=folds, ...
                NJobs=1, ErrorAction='error');
            runTwo = patworks.modelSelection.gridSearch(factory, candidates, X, y, FoldIDs=folds, ...
                NJobs=1, ErrorAction='error');
            testCase.verifyTrue(all(runOne.Results.Status == "passed"));
            testCase.verifyTrue(all(isfinite(runOne.Results.SelectionScore)));
            testCase.verifyEqual(runTwo.Results.SelectionScore, runOne.Results.SelectionScore);
            testCase.verifyEqual(runTwo.BestIndex, runOne.BestIndex);
            bestCV = runOne.BestCV;
            testCase.verifyEqual(runOne.BestScore, rootMeanSquare(y - bestCV.OutOfFoldPredictions), ...
                AbsTol=1e-12);
            testCase.verifyEqual(predict(runTwo.BestEstimator, X), predict(runOne.BestEstimator, X));
        end

        function gridSearchTunesClassCompressionAndClassifier(testCase)
            [X, labels] = classData();
            folds = repmat((1:4).', size(X, 1) / 4, 1);
            candidates = patworks.modelSelection.parameterGrid(struct('NumComponents', [1 2], 'BoxConstraint', [1 10]));
            factory = @(p) patworks.Pipeline({patworks.classification.PLSDA(NumComponents=p.NumComponents), ...
                patworks.classification.SVMDA(Kernel="rbf", BoxConstraint=p.BoxConstraint, NJobs=1)});
            result = patworks.modelSelection.gridSearch(factory, candidates, X, labels, FoldIDs=folds, ...
                NJobs=1, ErrorAction='error');
            testCase.verifyTrue(all(result.Results.Status == "passed"));
            testCase.verifyEqual(string(result.Scoring), "accuracy");
            testCase.verifyEqual(string(result.Direction), "maximize");
            testCase.verifyEqual(result.BestScore, max(result.Results.SelectionScore));
            bestCV = result.BestCV;
            testCase.verifyEqual(result.BestScore, ...
                mean(string(bestCV.OutOfFoldPredictions) == labels), AbsTol=1e-12);

            % crossValidate takes the labels from a SpectralData class column.
            template = factory(result.BestParameters);
            calibration = patworks.SpectralData(X, Axis=spectralAxis(X), ...
                Samples=table(labels, 'VariableNames', {'Class'}));
            fromMatrix = patworks.modelSelection.crossValidate(template, X, labels, FoldIDs=folds, NJobs=1);
            fromData = patworks.modelSelection.crossValidate(template, calibration, FoldIDs=folds, NJobs=1);
            testCase.verifyEqual(string(fromData.OutOfFoldPredictions), string(fromMatrix.OutOfFoldPredictions));
            testCase.verifyEqual(fromMatrix.Score, result.BestScore, AbsTol=1e-12);
        end

        function severalResponsesPassThroughThePLSStep(testCase)
            [X, y, Xnew] = regressionData();
            Y = [y, 10 - 3 * y + X(:, 5)];
            models = {patworks.regression.MLP(HiddenLayerSizes=4, MaxEpochs=10, ValidationFraction=0, Backend="native"), ...
                patworks.regression.KNN(NumNeighbors=3), patworks.regression.SVR(NJobs=1), ...
                patworks.regression.LSSVM(), patworks.regression.GaussianProcess(NumRestarts=0), ...
                patworks.regression.KernelPLS(NumComponents=2)};
            for k = 1:numel(models)
                fitted = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2), models{k}}), X, Y);
                prediction = predict(fitted, Xnew);
                label = class(models{k});
                testCase.verifySize(prediction, [size(Xnew, 1), 2], label);
                testCase.verifyTrue(all(isfinite(prediction), 'all'), label);
                plsStep = fitted.Steps{1};
                testCase.verifyEqual(plsStep.NumResponses, 2, label);
            end
            % Tree ensembles fit one response at a time and say so.
            forest = patworks.Pipeline({patworks.regression.PLS(NumComponents=2), ...
                patworks.regression.RandomForest(NumTrees=5, NJobs=1)});
            boosting = patworks.Pipeline({patworks.regression.PLS(NumComponents=2), ...
                patworks.regression.GradientBoosting(NumTrees=5)});
            testCase.verifyError(@() fit(forest, X, Y), 'patworks:regression:MultipleResponses');
            testCase.verifyError(@() fit(boosting, X, Y), 'patworks:regression:MultipleResponses');
        end

        function compressionReplacesTheAxisByComponentNames(testCase)
            [X, y] = regressionData();
            [Xc, labels] = classData();
            calibration = patworks.SpectralData(X, Y=y, Axis=spectralAxis(X), AxisUnits="nm");
            classes = patworks.SpectralData(Xc, Axis=spectralAxis(Xc), AxisUnits="nm", ...
                Samples=table(labels, 'VariableNames', {'Class'}));
            pipelines = {patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3), patworks.regression.KNN(NumNeighbors=3)}), ...
                patworks.Pipeline({patworks.regression.PLS(NumComponents=3), patworks.regression.KNN(NumNeighbors=3)}), ...
                patworks.Pipeline({patworks.classification.PLSDA(NumComponents=3), patworks.classification.KNN(NumNeighbors=3)})};
            inputs = {calibration, calibration, classes};
            prefixes = ["pca", "plsregression", "plsda"];
            for k = 1:numel(pipelines)
                data = inputs{k};
                fitted = fit(pipelines{k}, data);
                [scores, metadata] = transformThrough(fitted, data, 1);
                testCase.verifyTrue(isnumeric(scores), prefixes(k));
                testCase.verifySize(scores, [data.NumSamples, 3], prefixes(k));
                testCase.verifyFalse(isfield(metadata, 'XAxis'), prefixes(k));
                testCase.verifyEqual(metadata.FeatureNames, prefixes(k) + string(0:2));
                % Scores do not follow the spectral axis: a matrix comes back.
                step = fitted.Steps{1};
                testCase.verifyTrue(isnumeric(transform(step, data)), prefixes(k));
            end
        end

        function pipelineForwardsDecisionValuesAndDiagnostics(testCase)
            [X, labels, Xnew, labelsNew] = classData();
            models = {patworks.classification.SVMDA(Kernel="rbf", NJobs=1), ...
                patworks.classification.DiscriminantAnalysis(), ...
                patworks.classification.GradientBoosting(NumTrees=10)};
            for k = 1:numel(models)
                fitted = fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2), models{k}}), X, labels);
                step = fitted.Steps{1};
                model = fitted.Steps{2};
                decision = decisionFunction(fitted, Xnew);
                testCase.verifyEqual(size(decision, 1), size(Xnew, 1), class(models{k}));
                testCase.verifyEqual(decision, decisionFunction(model, transform(step, Xnew)), AbsTol=1e-12);
            end
            % A model without the method is named in the error.
            neighbours = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.classification.KNN(NumNeighbors=3)}), X, labels);
            testCase.verifyError(@() decisionFunction(neighbours, Xnew), 'patworks:pipeline:NoPredictor');
            [Xr, yr] = regressionData();
            regressionPipe = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.regression.KNN(NumNeighbors=3)}), Xr, yr);
            testCase.verifyError(@() predictProba(regressionPipe, Xr), 'patworks:pipeline:NoPredictor');
            % The final model's own errors pass through, and SVMDA diagnostics
            % work behind a step that hands on metadata.
            machine = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), ...
                patworks.classification.SVMDA(Kernel="rbf", NJobs=1)}), X, labels);
            testCase.verifyError(@() predictProba(machine, Xnew), 'patworks:classification:NoProbabilityModel');
            evidence = diagnostics(machine, Xnew);
            testCase.verifyEqual(evidence.Scores, decisionFunction(machine, Xnew));
            withLabels = diagnostics(machine, Xnew, labelsNew);
            testCase.verifyEqual(withLabels.Scores, evidence.Scores);
        end

        function fittedPipelinesSurviveSaveAndLoad(testCase)
            [X, y, Xnew] = regressionData();
            [Xc, labels, XcNew] = classData();
            smallNetwork = patworks.regression.MLP(HiddenLayerSizes=4, MaxEpochs=10, Backend="native");
            pipelines = { ...
                fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3, Whiten=true), smallNetwork}), X, y), ...
                fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2), patworks.regression.SVR(NJobs=1)}), X, y), ...
                fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2), patworks.regression.GaussianProcess(NumRestarts=0)}), X, y), ...
                fit(patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2), classModel('svmda')}), Xc, labels), ...
                fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=2), classModel('mlp')}), Xc, labels)};
            inputs = {Xnew, Xnew, Xnew, XcNew, XcNew};
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            for k = 1:numel(pipelines)
                model = pipelines{k};
                file = fullfile(fixture.Folder, sprintf('pipeline%d.mat', k));
                save(file, 'model');
                loaded = load(file);
                restored = loaded.model;
                testCase.verifyEqual(predict(restored, inputs{k}), predict(model, inputs{k}));
            end
            classPipeline = pipelines{4};
            file = fullfile(fixture.Folder, 'pipeline4.mat');
            loaded = load(file);
            testCase.verifyEqual(predictProba(loaded.model, XcNew), predictProba(classPipeline, XcNew));
        end

        function globalRandomStreamIsLeftAlone(testCase)
            stream = RandStream.getGlobalStream();
            before = stream.State;
            [X, y] = regressionData();
            folds = repmat((1:4).', size(X, 1) / 4, 1);
            template = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.MLP(HiddenLayerSizes=4, MaxEpochs=5, Backend="native")});
            fitted = fit(template, X, y);
            [~] = predict(fitted, X);
            [~] = patworks.modelSelection.crossValidate(template, X, y, FoldIDs=folds, NJobs=1);
            testCase.verifyTrue(isequal(RandStream.getGlobalStream(), stream));
            testCase.verifyEqual(stream.State, before);
        end

        function convolutionalModelsSayWhyScoresDoNotFit(testCase)
            % Four scores are too few positions for the default network, and
            % scores have no axis order for a convolution in the first place.
            [X, y] = regressionData();
            [Xc, labels] = classData();
            regressionNet = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=4), ...
                patworks.regression.CNN1D(MaxEpochs=2, Backend="native")});
            classNet = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=4), ...
                patworks.classification.CNN1D(MaxEpochs=2, Backend="native")});
            autoencoder = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=4), ...
                patworks.decomposition.ConvAutoencoder(MaxEpochs=2, Backend="native")});
            testCase.verifyError(@() fit(regressionNet, X, y), 'patworks:regression:Architecture');
            testCase.verifyError(@() fit(classNet, Xc, labels), 'patworks:classification:Architecture');
            testCase.verifyError(@() fit(autoencoder, X), 'patworks:decomposition:Architecture');
            testCase.verifySubstring(messageOf(@() fit(regressionNet, X, y)), 'PCA or PLS scores');
            testCase.verifySubstring(messageOf(@() fit(regressionNet, X, y)), 'pca0');
            testCase.verifySubstring(messageOf(@() fit(classNet, Xc, labels)), 'PCA or PLS scores');
            testCase.verifySubstring(messageOf(@() fit(autoencoder, X)), 'PCA or PLS scores');
            % Four plain columns get the architecture message without the note.
            bare = patworks.regression.CNN1D(MaxEpochs=2, Backend="native");
            testCase.verifyError(@() fit(bare, X(:, 1:4), y), 'patworks:regression:Architecture');
            bareText = messageOf(@() fit(bare, X(:, 1:4), y));
            testCase.verifyFalse(contains(bareText, 'PCA or PLS scores'));
        end

        function compressionStepsRejectTheWrongKindOfResponse(testCase)
            [X, y] = regressionData();
            [Xc, labels] = classData();
            % PLS regresses numbers; class labels need PLSDA as the step.
            onLabels = patworks.Pipeline({patworks.regression.PLS(NumComponents=2), ...
                patworks.classification.KNN(NumNeighbors=3)});
            testCase.verifyError(@() fit(onLabels, Xc, labels), 'patworks:regression:InvalidResponses');
            testCase.verifySubstring(messageOf(@() fit(onLabels, Xc, labels)), 'PLSDA');
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=2), Xc, labels), ...
                'patworks:regression:InvalidResponses');
            % PLSDA needs discrete labels; a continuous response is refused.
            onNumbers = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=2), ...
                patworks.regression.KNN(NumNeighbors=3)});
            testCase.verifyError(@() fit(onNumbers, X, y), 'patworks:classification:InvalidLabels');
        end
    end
end

function step = compressionStep(name, numScores)
    switch name
        case 'pca'
            step = patworks.decomposition.PCA(NumComponents=numScores);
        case 'pcaWhiten'
            step = patworks.decomposition.PCA(NumComponents=numScores, Whiten=true);
        case 'pls'
            step = patworks.regression.PLS(NumComponents=numScores);
        otherwise
            step = patworks.classification.PLSDA(NumComponents=numScores);
    end
end

function model = regressionModel(name)
    % Small settings: these tests check the plumbing, not the accuracy.
    switch name
        case 'mlp'
            model = patworks.regression.MLP(HiddenLayerSizes=4, MaxEpochs=15, ...
                ValidationFraction=0, Backend="native");
        case 'svr'
            model = patworks.regression.SVR(NJobs=1);
        case 'lssvm'
            model = patworks.regression.LSSVM();
        case 'gp'
            model = patworks.regression.GaussianProcess(NumRestarts=0);
        case 'knn'
            model = patworks.regression.KNN(NumNeighbors=3);
        case 'forest'
            model = patworks.regression.RandomForest(NumTrees=10, NJobs=1);
        case 'boosting'
            model = patworks.regression.GradientBoosting(NumTrees=10);
        otherwise
            model = patworks.regression.KernelPLS(NumComponents=2);
    end
end

function model = classModel(name)
    switch name
        case 'mlp'
            model = patworks.classification.MLP(HiddenLayerSizes=4, MaxEpochs=15, ...
                ValidationFraction=0, Backend="native");
        case 'svmda'
            model = patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1);
        case 'knn'
            model = patworks.classification.KNN(NumNeighbors=3);
        case 'lda'
            model = patworks.classification.DiscriminantAnalysis();
        case 'forest'
            model = patworks.classification.RandomForest(NumTrees=10, NJobs=1);
        otherwise
            model = patworks.classification.GradientBoosting(NumTrees=10);
    end
end

function shapes = bandProfiles(p)
    % Two orthogonal band shapes on p channels.
    position = (1:p) / (p + 1);
    shapes = [sin(pi * position); sin(2 * pi * position)];
end

function axisValues = spectralAxis(X)
    axisValues = linspace(1100, 2300, size(X, 2));
end

function [X, y, Xnew, ynew] = regressionData()
    % Spectra of rank two plus noise. The response is linear in the first
    % latent variable and even (quadratic) in the second.
    stream = RandStream('mt19937ar', 'Seed', 4101);
    n = 48;
    m = 24;
    p = 24;
    latent = 2 * rand(stream, n + m, 2) - 1;
    noise = 0.02 * (rand(stream, n + m, p) - 0.5);
    spectra = latent * bandProfiles(p) + noise;
    response = latent(:, 1) + 2 * latent(:, 2).^2 + 0.02 * (rand(stream, n + m, 1) - 0.5);
    X = spectra(1:n, :);
    y = response(1:n);
    Xnew = spectra(n + 1:end, :);
    ynew = response(n + 1:end);
end

function [X, y, Xnew, ynew] = hiddenData()
    % The response is a smooth function of the second latent variable. The
    % first has ten times its size and is made exactly orthogonal to [1 y]
    % on the calibration rows, so it carries no linear trace of y there.
    stream = RandStream('mt19937ar', 'Seed', 4102);
    n = 48;
    m = 24;
    p = 24;
    latent = 2 * rand(stream, n + m, 2) - 1;
    noise = 0.01 * (rand(stream, n + m, p) - 0.5);
    response = latent(:, 2) + 0.5 * latent(:, 2).^2;
    large = latent(:, 1);
    basis = [ones(n, 1), response(1:n)];
    large(1:n) = large(1:n) - basis * (basis \ large(1:n));
    shapes = bandProfiles(p);
    spectra = 10 * large * shapes(1, :) + latent(:, 2) * shapes(2, :) + noise;
    X = spectra(1:n, :);
    y = response(1:n);
    Xnew = spectra(n + 1:end, :);
    ynew = response(n + 1:end);
end

function [X, labels, Xnew, labelsNew] = classData()
    % Three classes from a nonlinear rule on the two latent variables: a
    % disc around the origin, and the left and right sides outside it.
    stream = RandStream('mt19937ar', 'Seed', 4103);
    n = 60;
    m = 30;
    p = 24;
    latent = 2 * rand(stream, n + m, 2) - 1;
    noise = 0.02 * (rand(stream, n + m, p) - 0.5);
    spectra = latent * bandProfiles(p) + noise;
    names = repmat("right", n + m, 1);
    names(latent(:, 1) < 0) = "left";
    names(sum(latent.^2, 2) < 0.4) = "centre";
    X = spectra(1:n, :);
    labels = names(1:n);
    Xnew = spectra(n + 1:end, :);
    labelsNew = names(n + 1:end);
end

function [trainingScores, newScores] = onePLSScore(Xtraining, ytraining, Xapply)
    % First PLS component by its definition: the weight is the covariance
    % of the centred spectra with the centred response, scaled to length one.
    centre = mean(Xtraining, 1);
    weight = (Xtraining - centre).' * (ytraining - mean(ytraining));
    weight = weight / norm(weight);
    trainingScores = (Xtraining - centre) * weight;
    newScores = (Xapply - centre) * weight;
end

function prediction = nearestMean(trainingScores, ytraining, newScores, k)
    % Mean response of the k training rows nearest in score space.
    numNew = size(newScores, 1);
    prediction = zeros(numNew, 1);
    for row = 1:numNew
        distance = sqrt(sum((trainingScores - newScores(row, :)).^2, 2));
        [~, nearest] = sort(distance);
        prediction(row) = mean(ytraining(nearest(1:k)));
    end
end

function value = rootMeanSquare(residual)
    value = sqrt(mean(residual.^2));
end

function value = rSquared(y, prediction)
    value = 1 - sum((y - prediction).^2) / sum((y - mean(y)).^2);
end

function errorText = messageOf(action)
    % Message of the error ACTION raises ('' when it raises none).
    errorText = '';
    try
        action();
    catch problem
        errorText = problem.message;
    end
end

classdef PCAImputerTest < matlab.unittest.TestCase
    %PCAImputerTest - Filling gaps from a PCA model inside a Pipeline
    %   The fills are compared with a projector and a least-squares
    %   regression written out here from the definitions (iterative PCA,
    %   Walczak & Massart 2001; trimmed score regression, Arteaga & Ferrer
    %   2002). The other tests cover fold isolation, the convergence record
    %   of crossValidate, its enforcement by gridSearch, and what refuses
    %   the step.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function calibrationGapsTakeTheValuesOfTheIteration(testCase)
            [X, y] = gappedData();
            gaps = isnan(X);
            means = repmat(mean(X, 1, 'omitnan'), size(X, 1), 1);
            expected = X;
            expected(gaps) = means(gaps);
            centered = expected - mean(expected, 1);
            [~, ~, V] = svd(centered, 'econ');
            rebuilt = centered * (V(:, 1:2) * V(:, 1:2).') + mean(expected, 1);
            expected(gaps) = rebuilt(gaps);

            testCase.allowNonconvergence();
            step = patworks.preprocessing.PCAImputer(MaxIterations=1, Tolerance=1e-14);
            [filled, fitted] = fitTransform(step, X, y);
            testCase.verifyEqual(filled(gaps), expected(gaps), AbsTol=1e-12);
            testCase.verifyEqual(filled(~gaps), X(~gaps));
            testCase.verifyFalse(step.IsFitted);
            testCase.verifyFalse(fitted.Converged);
            % A Pipeline fits its next step to these values. Transforming
            % the calibration rows again would give others.
            again = transform(fitted, X);
            testCase.verifyGreaterThan(norm(again(gaps) - filled(gaps)), 1e-5);
            model = fit(patworks.Pipeline({step, patworks.regression.PLS()}), X, y);
            testCase.verifyEqual(model.Steps{2}.XMean, mean(expected, 1), AbsTol=1e-12);
        end

        function newRowsAreFilledByTrimmedScoreRegression(testCase)
            [~, ~, X] = gappedData();
            fitted = fit(patworks.preprocessing.PCAImputer(NumComponents=2), X);
            center = mean(X, 1);
            centered = X - center;
            [~, ~, V] = svd(centered, 'econ');
            V = V(:, 1:2);
            seen = true(1, size(X, 2));
            seen([2 4 5]) = false;
            query = 1.15 * X(1:4, :) + 0.01;
            query(:, ~seen) = NaN;
            % Regress the calibration scores on their observable part.
            coefficients = (centered(:, seen) * V(seen, :)) \ (centered * V);
            scores = (query(:, seen) - center(seen)) * V(seen, :) * coefficients;
            filled = transform(fitted, query);
            testCase.verifyEqual(filled(:, ~seen), ...
                scores * V(~seen, :).' + center(~seen), AbsTol=1e-11);
            testCase.verifyEqual(filled(:, seen), query(:, seen));
            % A row is filled on its own; complete rows pass unchanged.
            testCase.verifyEqual(transform(fitted, query(3, :)), filled(3, :), AbsTol=1e-11);
            testCase.verifyEqual(transform(fitted, X), X);
            testCase.verifyTrue(fitted.Converged);
            testCase.verifyEqual(fitTransform(fitted, X), X);
        end

        function heldOutRowsDoNotChangeTheFit(testCase)
            [X, y] = gappedData();
            folds = threeFolds(X);
            before = patworks.modelSelection.crossValidate(imputedPLS(500), X, y, ...
                FoldIDs=folds, NJobs=1, ReturnModels=true);
            X(folds == 1, :) = 100 + X(folds == 1, :);
            y(folds == 1) = -y(folds == 1);
            after = patworks.modelSelection.crossValidate(imputedPLS(500), X, y, ...
                FoldIDs=folds, NJobs=1, ReturnModels=true);
            first = before.FittedModels{1}.Steps;
            second = after.FittedModels{1}.Steps;
            testCase.verifyEqual(second{1}.PCAModel.ImputedValues, first{1}.PCAModel.ImputedValues);
            testCase.verifyEqual(second{1}.PCAModel.Mean, first{1}.PCAModel.Mean);
            testCase.verifyEqual(second{2}.Coef, first{2}.Coef);
        end

        function crossValidationRecordsEveryFold(testCase)
            [X, y] = gappedData();
            folds = threeFolds(X);
            cv = patworks.modelSelection.crossValidate(imputedPLS(500), X, y, FoldIDs=folds, NJobs=1);
            testCase.verifyEqual(cv.EMConverged, true(3, 1));
            testCase.assertNumElements(cv.EMConvergence, 3);
            capped = testCase.verifyWarning(@() patworks.modelSelection.crossValidate( ...
                imputedPLS(1), X, y, FoldIDs=folds, NJobs=1), 'patworks:missing:NotConverged');
            testCase.verifyEqual(capped.EMConverged, false(3, 1));
            testCase.verifyEqual([capped.EMConvergence.Fold], 1:3);
            testCase.verifyEqual([capped.EMConvergence.NumIterations], [1 1 1]);
            testCase.verifyEqual(unique([capped.EMConvergence.Model]), "patworks.preprocessing.PCAImputer");
            testCase.verifyEqual(unique([capped.EMConvergence.Location]), "Pipeline step 1");
        end

        function gridSearchRejectsACandidateThatDidNotConverge(testCase)
            [X, y] = gappedData();
            grid = struct('MaxIterations', {1, 500});
            result = patworks.modelSelection.gridSearch(@(p) imputedPLS(p.MaxIterations), ...
                grid, X, y, FoldIDs=threeFolds(X), NJobs=1, Refit=false);
            testCase.verifyEqual(result.Results.Status, ["failed"; "passed"]);
            testCase.verifyEqual(result.Results.ErrorIdentifier(1), ...
                "patworks:modelSelection:EMNotConverged");
            testCase.verifyEqual(result.BestIndex, 2);
        end

        function spectralDataKeepsItsAxis(testCase)
            [X, y] = gappedData();
            axis = 900 + (1:size(X, 2));
            data = patworks.SpectralData(X, Y=y, Axis=axis, AxisUnits="nm");
            [filled, fitted] = fitTransform(patworks.preprocessing.PCAImputer(), data);
            testCase.verifyEqual(filled.Axis, axis);
            testCase.verifyEqual(filled.X, fitTransform(patworks.preprocessing.PCAImputer(), X));
            query = transform(fitted, data);
            testCase.verifyEqual(query.Axis, axis);
            testCase.verifyEqual(query.X, transform(fitted, X));
        end

        function settingsAreReadableProperties(testCase)
            % Pipeline.summary and the diagrams read the options back.
            step = patworks.preprocessing.PCAImputer(NumComponents=3, MaxIterations=40, Tolerance=1e-5);
            testCase.verifyEqual([step.NumComponents, step.MaxIterations, step.Tolerance], [3 40 1e-5]);
            testCase.verifyFalse(step.Converged);
            recipe = patworks.Pipeline({step, patworks.preprocessing.SNV()});
            report = summary(recipe);
            testCase.verifySubstring(report.Settings(1), "NumComponents 3");
            testCase.verifyEqual(report.Learned(1), "not fitted");
            fitted = fit(recipe, gappedData());
            report = summary(fitted);
            testCase.verifySubstring(report.Settings(1), "NumComponents 3");
            testCase.verifyEqual(report.Learned(1), "PCA model, 3 PC");
            % The app windows write it as code.
            workflow = setRecipe(patworks.app.WorkflowState(patworks.datasets.load("beer")), recipe);
            testCase.verifySubstring(generateCode(workflow), "PCAImputer(NumComponents=3, ");
        end

        function dataThatCannotBeImputedAreRejected(testCase)
            [X, ~, full] = gappedData();
            step = patworks.preprocessing.PCAImputer();
            emptyRow = X;
            emptyRow(1, :) = NaN;
            testCase.verifyError(@() fit(step, emptyRow), 'patworks:missing:AllVariablesMissing');
            emptyColumn = X;
            emptyColumn(:, 1) = NaN;
            testCase.verifyError(@() fit(step, emptyColumn), 'patworks:missing:AllSamplesMissing');
            full(2, 2) = NaN;
            fullRank = patworks.preprocessing.PCAImputer(NumComponents=size(full, 2));
            testCase.verifyError(@() fit(fullRank, full), 'patworks:missing:TooManyComponents');
            fitted = fit(step, full);
            testCase.verifyError(@() transform(fitted, emptyRow), 'patworks:missing:AllVariablesMissing');
            testCase.verifyError(@() transform(fitted, X(:, 1:3)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() transform(step, X), 'patworks:estimator:NotFitted');
        end

        function exportAndImputedCrossValidateRefuseTheStep(testCase)
            [X, y] = gappedData();
            model = fit(imputedPLS(500), X, y);
            folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            file = fullfile(folder, "model.py");
            testCase.verifyError(@() patworks.io.exportModel(model, file), 'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(file));
            testCase.verifyError(@() patworks.modelSelection.imputedCrossValidate( ...
                patworks.regression.PLS(), X, y, FoldIDs=threeFolds(X), ...
                Imputer=patworks.preprocessing.PCAImputer()), 'patworks:modelSelection:InvalidImputer');
        end
    end

    methods (Access = private)
        function allowNonconvergence(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:missing:NotConverged'));
        end
    end
end

function model = imputedPLS(maxIterations)
    model = patworks.Pipeline({ ...
        patworks.preprocessing.PCAImputer(NumComponents=2, MaxIterations=maxIterations), ...
        patworks.regression.PLS(NumComponents=2)});
end

function folds = threeFolds(X)
    folds = mod((0:size(X, 1) - 1).', 3) + 1;
end

function [X, y, full] = gappedData()
    % Two factors plus noise; two of nine variables have gaps.
    stream = RandStream("mt19937ar", "Seed", 81014);
    full = randn(stream, 36, 2) * randn(stream, 2, 9) + 0.1 * randn(stream, 36, 9);
    y = full(:, 3) - 0.25 * full(:, 5);
    X = full;
    X(1:4:end, 3) = NaN;
    X(4:5:end, 6) = NaN;
end

classdef MissingDataFitTest < matlab.unittest.TestCase
    %MissingDataFitTest - Fitting PCA, PLS, PLSDA, PARAFAC and Tucker with missing X
    %   Covers MissingX="em" (iterative imputation with the model itself;
    %   Walczak & Massart 2001, Tomasi & Bro 2005): exact recovery of gaps
    %   in noise-free data of exact rank, bit-identity with the default path
    %   on complete data, fold safety in crossValidate and Pipeline, error
    %   identifiers and convergence reporting, and (section h) held-out
    %   masked cells that expose a non-converged PLS imputation fold, which
    %   crossValidate reports and gridSearch rejects.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        % ---- (a) EM-PCA recovers exact low-rank data
        function emPcaRecoversExactLowRankData(testCase)
            [X, ~, ~, loadings] = lowRankData(0);
            gaps = mcarMask(size(X), 0.1, 7);
            gapped = X;
            gapped(gaps) = NaN;
            model = fit(patworks.decomposition.PCA(NumComponents=3, MissingX="em", ...
                Tolerance=1e-13, MaxIterations=20000), gapped);
            testCase.verifyEqual(model.MissingIndices, find(gaps));
            testCase.verifyEqual(model.NumMissing, nnz(gaps));
            testCase.verifyEqual(model.MissingFraction, nnz(gaps) / numel(gaps), AbsTol=1e-15);
            testCase.verifyEqual(model.ImputedValues, X(gaps), AbsTol=1e-6);
            testCase.verifyLessThan(subspace(model.XLoadings, loadings), 1e-6);
            reference = fit(patworks.decomposition.PCA(NumComponents=3), X);
            testCase.verifyEqual(model.Mean, reference.Mean, AbsTol=1e-6);
            testCase.verifyEqual(model.ExplainedVariance, reference.ExplainedVariance, RelTol=1e-6);
            testCase.verifyNotEmpty(model.CovarianceFactor);
        end

        % ---- (b) complete data: MissingX="em" is the default model exactly
        function emOnCompleteDataIsBitIdentical(testCase)
            [X, Xnew, y] = lowRankData(0.05);
            pcaDefault = fit(patworks.decomposition.PCA(NumComponents=3), X);
            pcaEm = fit(patworks.decomposition.PCA(NumComponents=3, MissingX="em"), X);
            testCase.verifyEqual(pcaEm.Components, pcaDefault.Components);
            testCase.verifyEqual(pcaEm.XScores, pcaDefault.XScores);
            testCase.verifyEqual(pcaEm.Mean, pcaDefault.Mean);
            testCase.verifyEqual(pcaEm.ExplainedVariance, pcaDefault.ExplainedVariance);
            testCase.verifyEqual(transform(pcaEm, Xnew), transform(pcaDefault, Xnew));
            testCase.verifyEqual(pcaEm.NumIterations, 0);
            testCase.verifyEqual(pcaEm.TerminationReason, "complete-data");
            testCase.verifyEqual(pcaDefault.TerminationReason, "complete-data");

            plsDefault = fit(patworks.regression.PLS(NumComponents=3), X, y);
            plsEm = fit(patworks.regression.PLS(NumComponents=3, MissingX="em"), X, y);
            testCase.verifyEqual(plsEm.Coef, plsDefault.Coef);
            testCase.verifyEqual(plsEm.Intercept, plsDefault.Intercept);
            testCase.verifyEqual(plsEm.XScores, plsDefault.XScores);
            testCase.verifyEqual(predict(plsEm, Xnew), predict(plsDefault, Xnew));
            testCase.verifyEqual(plsEm.NumMissing, 0);
            testCase.verifyEmpty(plsEm.ImputedValues);

            tensor = trilinearTensor();
            parafacDefault = fit(patworks.multiway.PARAFAC(NumComponents=3), tensor);
            parafacEm = fit(patworks.multiway.PARAFAC(NumComponents=3, MissingX="em"), tensor);
            testCase.verifyEqual(parafacEm.Factors, parafacDefault.Factors);
            testCase.verifyEqual(parafacEm.ObjectiveHistory, parafacDefault.ObjectiveHistory);
            tuckerDefault = fit(patworks.multiway.Tucker(Ranks=[3 3 3]), tensor);
            tuckerEm = fit(patworks.multiway.Tucker(Ranks=[3 3 3], MissingX="em"), tensor);
            testCase.verifyEqual(tuckerEm.Core, tuckerDefault.Core);
            testCase.verifyEqual(tuckerEm.TrainingScores, tuckerDefault.TrainingScores);
        end

        % ---- (c) EM-PLS on exact low-rank data predicts like the complete model
        function emPlsMatchesTheCompleteDataModel(testCase)
            [X, Xnew, y] = lowRankData(0);
            gaps = mcarMask(size(X), 0.1, 11);
            gapped = X;
            gapped(gaps) = NaN;
            model = fit(patworks.regression.PLS(NumComponents=3, MissingX="em", ...
                Tolerance=1e-13, MaxIterations=20000), gapped, y);
            reference = fit(patworks.regression.PLS(NumComponents=3), X, y);
            testCase.verifyEqual(predict(model, Xnew), predict(reference, Xnew), AbsTol=1e-6);
            testCase.verifyEqual(model.ImputedValues, X(gaps), AbsTol=1e-5);
            % Gapped rows default to TSR, the same as asking for it.
            testGaps = Xnew;
            testGaps(1, [2 5]) = NaN;
            testCase.verifyEqual(predict(model, testGaps), ...
                predict(model, testGaps, MissingX="tsr"));
            testCase.verifyEqual(predict(model, testGaps), predict(reference, Xnew), AbsTol=1e-6);
        end

        function emPlsMapsIndicesThroughOmittedResponses(testCase)
            [X, ~, y] = lowRankData(0.05);
            y([4 9]) = NaN;
            gapped = X;
            gapped(2, 3) = NaN;
            gapped(10, [1 6]) = NaN;
            model = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", ...
                MissingY="omit"), gapped, y);
            testCase.verifyEqual(model.NumOmittedRows, 2);
            testCase.verifyEqual(model.MissingIndices, find(isnan(gapped)));
            testCase.verifyEqual(numel(model.ImputedValues), 3);
        end

        function emPlsdaFitsAndPredictsWithGaps(testCase)
            [X, Xnew] = lowRankData(0.05);
            labels = 1 + (X(:, 1) > median(X(:, 1)));
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 5)) = NaN;
            model = fit(patworks.classification.PLSDA(NumComponents=3, MissingX="em"), ...
                gapped, labels);
            testCase.verifyTrue(all(isfinite(model.Centroids), 'all'));
            testGaps = Xnew;
            testGaps(2, 4:6) = NaN;
            testCase.verifyEqual(predict(model, testGaps), predict(model, testGaps, MissingX="tsr"));
            complete = [1 3 4 5 6];
            predicted = predict(model, testGaps);
            testCase.verifyEqual(predicted(complete), predict(model, Xnew(complete, :)));
        end

        % ---- (d) crossValidate keeps the imputation inside the training folds
        function crossValidateImputesInsideTrainingFolds(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            pls = patworks.regression.PLS(NumComponents=3, MissingX="em", MaxIterations=5000);
            template = patworks.Pipeline({pls});
            cv = patworks.modelSelection.crossValidate(template, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1, ReturnModels=true);
            expected = zeros(size(y));
            for fold = 1:4
                trainRows = folds ~= fold;
                fitted = fit(pls, gapped(trainRows, :), y(trainRows));
                expected(~trainRows) = predict(fitted, gapped(~trainRows, :));
                testCase.verifyEqual(cv.FittedModels{fold}.Steps{1}.NumMissing, ...
                    nnz(isnan(gapped(trainRows, :))));
            end
            testCase.verifyEqual(cv.OutOfFoldPredictions, expected, AbsTol=1e-12);
            testCase.verifyTrue(all(isfinite(cv.OutOfFoldPredictions)));
            testCase.verifyEqual(cv.Score, sqrt(mean((y - expected).^2)), AbsTol=1e-12);
            % A bare model works the same way.
            bare = patworks.modelSelection.crossValidate(pls, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            testCase.verifyEqual(bare.OutOfFoldPredictions, expected, AbsTol=1e-12);
        end

        function testRowsDoNotChangeTheTrainingImputation(testCase)
            % Changing the observed values of the test rows of a fold leaves
            % the predictions of the other test rows unchanged.
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 3) + 1;
            pls = patworks.regression.PLS(NumComponents=2, MissingX="em", MaxIterations=5000);
            base = patworks.modelSelection.crossValidate(pls, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            changed = gapped;
            row = find(folds == 1, 1);
            changed(row, :) = changed(row, :) + 100;
            moved = patworks.modelSelection.crossValidate(pls, changed, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            others = folds == 1;
            others(row) = false;
            testCase.verifyEqual(moved.OutOfFoldPredictions(others), ...
                base.OutOfFoldPredictions(others), AbsTol=1e-12);
        end

        function pipelineStartingWithAnImputerAcceptsNaN(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 9)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 3) + 1;
            pipe = patworks.Pipeline({patworks.preprocessing.FittedImputer(), ...
                patworks.regression.PLS(NumComponents=2)});
            cv = patworks.modelSelection.crossValidate(pipe, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            expected = zeros(size(y));
            for fold = 1:3
                trainRows = folds ~= fold;
                fitted = fit(pipe, gapped(trainRows, :), y(trainRows));
                expected(~trainRows) = predict(fitted, gapped(~trainRows, :));
            end
            testCase.verifyEqual(cv.OutOfFoldPredictions, expected, AbsTol=1e-12);
        end

        function crossValidateStillRejectsNaNForOtherModels(testCase)
            [X, ~, y] = lowRankData(0.05);
            X(3, 4) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 3) + 1;
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=2), X, y, FoldIDs=folds, NJobs=1), ...
                'MATLAB:validators:mustBeFinite');
            pipe = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2, MissingX="em")});
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                pipe, X, y, FoldIDs=folds, NJobs=1), 'MATLAB:validators:mustBeFinite');
        end

        % ---- (e) PARAFAC and Tucker with missing cells
        function emParafacRecoversExactTrilinearTensor(testCase)
            tensor = trilinearTensor();
            gaps = mcarMask(size(tensor), 0.1, 13);
            gapped = tensor;
            gapped(gaps) = NaN;
            model = fit(patworks.multiway.PARAFAC(NumComponents=3, MissingX="em", ...
                MaxIterations=20000, Tolerance=1e-12), gapped);
            testCase.verifyEqual(model.MissingIndices, find(gaps));
            testCase.verifyEqual(model.NumMissing, nnz(gaps));
            testCase.verifyEqual(model.ImputedValues, tensor(gaps), AbsTol=1e-6);
            rebuilt = reconstruct(model);
            testCase.verifyEqual(rebuilt, tensor, AbsTol=1e-6);
        end

        function emParafacEstimatesVariablesMissingInEverySample(testCase)
            tensor = trilinearTensor();
            gapped = tensor;
            gapped(:, 2, 3) = NaN;          % one cell missing in every sample
            gapped(1, 5:6, 7) = NaN;
            model = fit(patworks.multiway.PARAFAC(NumComponents=3, MissingX="em", ...
                MaxIterations=20000, Tolerance=1e-12), gapped);
            testCase.verifyEqual(model.ImputedValues, tensor(isnan(gapped)), AbsTol=1e-5);
        end

        function emTuckerImprovesOnTheMeanFill(testCase)
            tensor = trilinearTensor();
            gaps = mcarMask(size(tensor), 0.1, 17);
            gapped = tensor;
            gapped(gaps) = NaN;
            model = fit(patworks.multiway.Tucker(Ranks=[3 3 3], Center=false, ...
                MissingX="em", MaxIterations=2000, Tolerance=1e-12), gapped);
            unfolded = reshape(gapped, size(gapped, 1), []);
            means = mean(unfolded, 1, 'omitnan');
            meanFill = repmat(means, size(gapped, 1), 1);
            meanFill = reshape(meanFill, size(gapped));
            initialError = norm(meanFill(gaps) - tensor(gaps));
            finalError = norm(model.ImputedValues - tensor(gaps));
            testCase.verifyLessThan(finalError, 1e-2 * initialError);
            testCase.verifyEqual(model.NumMissing, nnz(gaps));
        end

        % ---- (f) errors
        function defaultFitStillRejectsNaN(testCase)
            [X, ~, y] = lowRankData(0.05);
            X(2, 3) = NaN;
            testCase.verifyError(@() fit(patworks.decomposition.PCA(NumComponents=2), X), ...
                'MATLAB:validators:mustBeFinite');
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=2), X, y), ...
                'MATLAB:validators:mustBeFinite');
            tensor = trilinearTensor();
            tensor(1, 1, 1) = NaN;
            testCase.verifyError(@() fit(patworks.multiway.PARAFAC(NumComponents=2), tensor), ...
                'patworks:multiway:TensorShape');
        end

        function allMissingRowOrColumnIsAnError(testCase)
            [X, ~, y] = lowRankData(0.05);
            column = X;
            column(:, 4) = NaN;
            testCase.verifyError(@() fit(patworks.decomposition.PCA(NumComponents=2, ...
                MissingX="em"), column), 'patworks:missing:AllSamplesMissing');
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=2, ...
                MissingX="em"), column, y), 'patworks:missing:AllSamplesMissing');
            row = X;
            row(5, :) = NaN;
            testCase.verifyError(@() fit(patworks.decomposition.PCA(NumComponents=2, ...
                MissingX="em"), row), 'patworks:missing:AllVariablesMissing');
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=2, ...
                MissingX="em"), row, y), 'patworks:missing:AllVariablesMissing');
            tensor = trilinearTensor();
            tensor(2, :, :) = NaN;
            testCase.verifyError(@() fit(patworks.multiway.PARAFAC(NumComponents=2, ...
                MissingX="em"), tensor), 'patworks:missing:AllVariablesMissing');
        end

        function allComponentsCannotImpute(testCase)
            [X, ~, y] = lowRankData(0.05);
            X(2, 3) = NaN;
            testCase.verifyError(@() fit(patworks.decomposition.PCA(MissingX="em"), X), ...
                'patworks:missing:TooManyComponents');
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=12, ...
                MissingX="em"), X, y), 'patworks:missing:TooManyComponents');
        end

        % ---- (g) convergence reporting
        function convergenceIsReported(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 21)) = NaN;
            model = fit(patworks.decomposition.PCA(NumComponents=3, MissingX="em", ...
                MaxIterations=5000), gapped);
            testCase.verifyEqual(model.TerminationReason, "relative-change");
            testCase.verifyGreaterThan(model.NumIterations, 1);
            testCase.verifyLessThan(model.NumIterations, 5000);
            testCase.verifyTrue(model.Converged);
            testCase.verifyLessThanOrEqual(model.LastRelativeChange, model.Tolerance);
            testCase.verifyEqual(model.MaxAbsImputed, max(abs(model.ImputedValues)));
            observed = gapped(:, any(isnan(gapped), 1));
            testCase.verifyEqual(model.MaxAbsObserved, max(abs(observed(~isnan(observed)))));
            limited = testCase.verifyWarning(@() fit(patworks.regression.PLS(NumComponents=3, ...
                MissingX="em", MaxIterations=2), gapped, y), 'patworks:missing:NotConverged');
            testCase.verifyEqual(limited.NumIterations, 2);
            testCase.verifyEqual(limited.TerminationReason, "maximum-iterations");
            testCase.verifyFalse(limited.Converged);
            testCase.verifyGreaterThan(limited.LastRelativeChange, limited.Tolerance);
            complete = fit(patworks.regression.PLS(NumComponents=3, MissingX="em"), X, y);
            testCase.verifyTrue(complete.Converged);
            testCase.verifyEqual([complete.LastRelativeChange, complete.MaxAbsImputed, ...
                complete.MaxAbsObserved], [0 0 0]);
            tensor = trilinearTensor(0.05);
            tensor(1, 2, 3) = NaN;
            short = fit(patworks.multiway.PARAFAC(NumComponents=3, MissingX="em", ...
                MaxIterations=3), tensor);
            testCase.verifyEqual(short.NumIterations, 3);
            testCase.verifyFalse(short.Converged);
            testCase.verifyEqual(short.TerminationReason, "maximum-iterations");
            testCase.verifyEqual(numel(short.ObjectiveHistory), 4);
        end

        % ---- (h) held-out masked cells and model selection
        % The noisy fixture of crossValidateImputesInsideTrainingFolds (mask
        % seed 3; 4 folds with 3 LVs, 3 folds with 2 LVs) has PLS folds whose
        % imputation stops at MaxIterations. The CV-equivalence tests above
        % pass on them because a manual loop stops at the same cap; these
        % tests judge the imputation against the true hidden cells instead.
        function heldOutMaskedCellsExposeNonconvergedFolds(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            quiet = warning('off', 'patworks:missing:NotConverged');
            testCase.addTeardown(@() warning(quiet));
            designs = {3, 4, [1 2]; 2, 3, 2};   % LVs, folds, non-converged folds
            for d = 1:size(designs, 1)
                [components, foldCount, failing] = designs{d, :};
                folds = mod((1:size(X, 1)).' - 1, foldCount) + 1;
                hiddenErrors = zeros(foldCount, 1);
                for fold = 1:foldCount
                    trainRows = folds ~= fold;
                    truth = X(trainRows, :);
                    model = fit(patworks.regression.PLS(NumComponents=components, ...
                        MissingX="em"), gapped(trainRows, :), y(trainRows));
                    hiddenError = sqrt(mean((model.ImputedValues - truth(model.MissingIndices)).^2));
                    hiddenErrors(fold) = hiddenError;
                    label = sprintf('%d LVs, fold %d of %d', components, fold, foldCount);
                    if ismember(fold, failing)
                        testCase.verifyFalse(model.Converged, label);
                        testCase.verifyEqual(model.TerminationReason, "maximum-iterations", label);
                        testCase.verifyEqual(model.NumIterations, model.MaxIterations, label);
                        testCase.verifyGreaterThan(model.LastRelativeChange, model.Tolerance, label);
                    else
                        testCase.verifyTrue(model.Converged, label);
                        testCase.verifyEqual(model.TerminationReason, "relative-change", label);
                        testCase.verifyLessThan(model.MaxAbsImputed, 1.5 * model.MaxAbsObserved, label);
                    end
                end
                % Every non-converged fold recovers its hidden cells worse
                % than every converged fold of the same design.
                converged = setdiff(1:foldCount, failing);
                testCase.verifyGreaterThan(min(hiddenErrors(failing)), ...
                    max(hiddenErrors(converged)), sprintf('%d LVs', components));
            end
            % The worst fold imputes far outside the observed scale.
            trainRows = mod((1:size(X, 1)).' - 1, 4) + 1 ~= 2;
            worst = fit(patworks.regression.PLS(NumComponents=3, MissingX="em"), ...
                gapped(trainRows, :), y(trainRows));
            testCase.verifyGreaterThan(worst.MaxAbsImputed, 1.5 * worst.MaxAbsObserved);
            testCase.verifyGreaterThan(worst.MaxAbsImputed, 1.5 * max(abs(X(trainRows, :)), [], 'all'));
        end

        function crossValidateRecordsEmConvergencePerFold(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            pls = patworks.regression.PLS(NumComponents=3, MissingX="em");
            cv = testCase.verifyWarning(@() patworks.modelSelection.crossValidate(pls, ...
                gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1, ReturnModels=true), ...
                'patworks:missing:NotConverged');
            testCase.verifyEqual(cv.EMConverged, [false; false; true; true]);
            testCase.verifyTrue(isfinite(cv.Score));   % plain CV reports, never errors
            report = cv.EMConvergence;
            testCase.verifySize(report, [4 1]);
            testCase.verifyEqual([report.Fold].', (1:4).');
            testCase.verifyEqual([report.Stage].', ones(4, 1));
            for fold = 1:4
                fitted = cv.FittedModels{fold};
                testCase.verifyEqual(report(fold).Converged, fitted.Converged);
                testCase.verifyEqual(report(fold).NumIterations, fitted.NumIterations);
                testCase.verifyEqual(report(fold).LastRelativeChange, fitted.LastRelativeChange);
                testCase.verifyEqual(report(fold).MaxAbsImputed, max(abs(fitted.ImputedValues)));
                testCase.verifyEqual(report(fold).MaxAbsObserved, fitted.MaxAbsObserved);
                testCase.verifyEqual(report(fold).Model, "patworks.regression.PLS");
            end
            % Every MissingX="em" stage of a Pipeline is listed, the final
            % estimator included (here it sees complete scores).
            pipe = patworks.Pipeline({patworks.decomposition.PCA(NumComponents=3, MissingX="em"), ...
                patworks.regression.PLS(NumComponents=2, MissingX="em")});
            staged = testCase.verifyWarningFree(@() patworks.modelSelection.crossValidate( ...
                pipe, gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1));
            testCase.verifyEqual(staged.EMConverged, true(4, 1));
            testCase.verifySize(staged.EMConvergence, [8 1]);
            testCase.verifyEqual([staged.EMConvergence.Stage], repmat([1 2], 1, 4));
            second = staged.EMConvergence([staged.EMConvergence.Stage] == 2);
            testCase.verifyEqual([second.NumIterations], zeros(1, 4));
            testCase.verifyEqual(unique([second.TerminationReason]), "complete-data");
            first = staged.EMConvergence([staged.EMConvergence.Stage] == 1);
            testCase.verifyEqual(unique([first.TerminationReason]), "relative-change");
            testCase.verifyEqual(first(1).Location, "Pipeline step 1");
            testCase.verifyEqual(first(1).Model, "patworks.decomposition.PCA");
            testCase.verifyEqual(report(1).Location, "");   % a bare model
            % Models without MissingX="em" have no rows.
            plain = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=2), ...
                X, y, FoldIDs=folds, NJobs=1);
            testCase.verifyEqual(plain.EMConverged, true(4, 1));
            testCase.verifyEmpty(plain.EMConvergence);
        end

        function nonconvergenceWarningStatesTheDiagnostics(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            trainRows = folds ~= 2;
            id = 'patworks:missing:NotConverged';
            state = warning('query', id);
            testCase.addTeardown(@() warning(state));
            warning('error', id);   % raise the warning as an error to read its text
            pls = patworks.regression.PLS(NumComponents=3, MissingX="em");
            problem = caughtError(@() fit(pls, gapped(trainRows, :), y(trainRows)));
            testCase.assertNotEmpty(problem);
            testCase.verifyEqual(problem.identifier, id);
            plainFit = string(problem.message);
            warning('off', id);
            model = fit(pls, gapped(trainRows, :), y(trainRows));
            warning('error', id);
            for expected = ["MissingX=""em"" imputation of patworks.regression.PLS (3 components)", ...
                    "MaxIterations=500", "last relative update of " + sprintf('%.3g', model.LastRelativeChange), ...
                    "Largest imputed |value| " + sprintf('%.4g', model.MaxAbsImputed), ...
                    "largest observed |value| of the variables with gaps " + sprintf('%.4g', model.MaxAbsObserved), ...
                    "patworks:modelSelection:EMNotConverged"]
                testCase.verifySubstring(plainFit, expected);
            end
            testCase.verifySubstring(plainFit, "unless AllowNonconvergedEM=true");
            testCase.verifyFalse(contains(plainFit, "raise MaxIterations"));
            testCase.verifyFalse(contains(plainFit, " in cross-validation fold"));
            problem = caughtError(@() patworks.modelSelection.crossValidate(pls, ...
                gapped, y, FoldIDs=folds, NJobs=1));
            testCase.assertNotEmpty(problem);
            testCase.verifyEqual(problem.identifier, id);
            testCase.verifySubstring(string(problem.message), "in cross-validation fold 1 of 4");
            % Inside a Pipeline the step is named once, without a second bracket.
            problem = caughtError(@() patworks.modelSelection.crossValidate( ...
                patworks.Pipeline({pls}), gapped, y, FoldIDs=folds, NJobs=1));
            testCase.assertNotEmpty(problem);
            testCase.verifySubstring(string(problem.message), ...
                "of patworks.regression.PLS (3 components, Pipeline step 1) in cross-validation fold 1 of 4");
            % A search that fails such candidates asks crossValidate not to
            % warn (on parallel workers too); convergence is still recorded.
            warning('on', id);
            options = struct('FoldIDs', folds, 'Splits', [], 'Groups', [], ...
                'Scoring', "auto", 'Aggregation', "auto", 'SampleWeights', [], ...
                'Metadata', struct(), 'SampleMetadata', struct(), 'ReturnModels', false, ...
                'ReturnIndices', true, 'NJobs', 1, 'Seed', 2300, 'ReissueEMWarnings', false);
            silent = testCase.verifyWarningFree(@() ...
                patworks.modelSelection.internal.crossValidateCore(pls, gapped, y, options));
            testCase.verifyEqual(silent.EMConverged, [false; false; true; true]);
        end

        function gridSearchRejectsNonconvergedEmCandidates(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            candidates = struct('Imputation', {"em", "mean"});
            factory = @(p) emOrMeanPipeline(p.Imputation, 3);
            result = testCase.verifyWarningFree(@() patworks.modelSelection.gridSearch( ...
                factory, candidates, gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1));
            rows = result.Results;
            testCase.verifyEqual(rows.Status, ["failed"; "passed"]);
            testCase.verifyEqual(rows.ErrorIdentifier(1), "patworks:modelSelection:EMNotConverged");
            testCase.verifySubstring(rows.ErrorMessage(1), "folds 1, 2 of 4");
            testCase.verifySubstring(rows.ErrorMessage(1), "AllowNonconvergedEM");
            testCase.verifyEqual(rows.Rank, [Inf; 1]);
            testCase.verifyTrue(isnan(rows.SelectionScore(1)));
            testCase.verifyEqual(result.BestIndex, 2);
            reference = patworks.modelSelection.crossValidate(factory(candidates(2)), gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            testCase.verifyEqual(result.BestScore, reference.Score, AbsTol=1e-12);
            % ErrorAction="error" stops the search with the same identifier.
            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, candidates, ...
                gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1, ErrorAction="error"), ...
                'patworks:modelSelection:EMNotConverged');
            % randomSearch passes the rule on.
            drawn = patworks.modelSelection.randomSearch(factory, candidates, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1, NumCandidates=2, Refit=false);
            failed = drawn.CandidateIndices(drawn.Results.Status == "failed");
            testCase.verifyEqual(failed, 1);
        end

        function allowNonconvergedEmRanksTheCandidate(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            candidates = struct('Imputation', {"em", "mean"});
            factory = @(p) emOrMeanPipeline(p.Imputation, 3);
            result = testCase.verifyWarning(@() patworks.modelSelection.gridSearch( ...
                factory, candidates, gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1, ...
                Refit=false, AllowNonconvergedEM=true), 'patworks:missing:NotConverged');
            testCase.verifyEqual(result.Results.Status, ["passed"; "passed"]);
            quiet = warning('off', 'patworks:missing:NotConverged');
            testCase.addTeardown(@() warning(quiet));
            reference = patworks.modelSelection.crossValidate(factory(candidates(1)), gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            testCase.verifyEqual(result.Results.SelectionScore(1), reference.Score, AbsTol=1e-12);
            testCase.verifyEqual(sort(result.Results.Rank), [1; 2]);
        end

        function convergedEmCandidatesAreUnaffected(testCase)
            % PCA imputation converges on every fold of the same fixture, so
            % the rule changes nothing for it.
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            candidates = struct('NumComponents', {2, 3});
            factory = @(p) patworks.Pipeline({patworks.decomposition.PCA( ...
                NumComponents=p.NumComponents, MissingX="em"), patworks.regression.MLR()});
            strict = testCase.verifyWarningFree(@() patworks.modelSelection.gridSearch( ...
                factory, candidates, gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1));
            relaxed = patworks.modelSelection.gridSearch(factory, candidates, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1, AllowNonconvergedEM=true);
            testCase.verifyEqual(strict.Results.Status, ["passed"; "passed"]);
            testCase.verifyEqual(strict.Results.SelectionScore, relaxed.Results.SelectionScore);
            testCase.verifyEqual(strict.BestIndex, relaxed.BestIndex);
            testCase.verifyTrue(all(strict.BestCV.EMConverged));
            for k = 1:2
                cv = patworks.modelSelection.crossValidate(factory(candidates(k)), gapped, y, ...
                    FoldIDs=folds, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(strict.Results.SelectionScore(k), cv.Score, AbsTol=1e-12);
            end
            % Complete data and models without MissingX="em" pass as before.
            plain = patworks.modelSelection.gridSearch(@(p) patworks.regression.PLS( ...
                NumComponents=p.NumComponents), candidates, X, y, FoldIDs=folds, NJobs=1);
            testCase.verifyEqual(plain.Results.Status, ["passed"; "passed"]);
        end

        function gappedSearchChecksEveryCandidateOnItsOwn(testCase)
            % Whether gaps are accepted is decided per candidate, not from
            % the first one: a plain PLS first in the grid fails alone.
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            candidates = struct('Imputation', {"plain", "em", "mean"});
            factory = @(p) emOrMeanPipeline(p.Imputation, 3);
            result = patworks.modelSelection.gridSearch(factory, candidates, gapped, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            testCase.verifyEqual(result.Results.Status, ["failed"; "failed"; "passed"]);
            testCase.verifyEqual(result.Results.ErrorIdentifier, ...
                ["MATLAB:validators:mustBeFinite"; "patworks:modelSelection:EMNotConverged"; ""]);
            testCase.verifyEqual(result.BestIndex, 3);
            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, candidates, ...
                gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1, ErrorAction="error"), ...
                'MATLAB:validators:mustBeFinite');
            % Every candidate plain: the search fails with the first reason.
            plain = @(p) patworks.regression.PLS(NumComponents=p.NumComponents);
            components = struct('NumComponents', {2, 3});
            problem = caughtError(@() patworks.modelSelection.gridSearch(plain, components, ...
                gapped, y, FoldIDs=folds, NJobs=1));
            testCase.assertNotEmpty(problem);
            testCase.verifyEqual(problem.identifier, 'patworks:modelSelection:NoSuccessfulCandidates');
            testCase.verifySubstring(string(problem.message), "MATLAB:validators:mustBeFinite");
            testCase.verifyError(@() patworks.modelSelection.gridSearch(plain, components, ...
                gapped, y, FoldIDs=folds, NJobs=1, ErrorAction="error"), ...
                'MATLAB:validators:mustBeFinite');
            % randomSearch: the outcome does not depend on the draw order.
            for seed = [1 7 2300]
                drawn = patworks.modelSelection.randomSearch(factory, candidates, gapped, y, ...
                    FoldIDs=folds, Scoring="rmse", NJobs=1, NumCandidates=3, Seed=seed, ...
                    Refit=false);
                status = strings(3, 1);
                status(drawn.CandidateIndices) = drawn.Results.Status;
                testCase.verifyEqual(status, ["failed"; "failed"; "passed"], sprintf('Seed %d', seed));
                testCase.verifyEqual(drawn.BestOriginalIndex, 3, sprintf('Seed %d', seed));
            end
        end

        function gappedGridMixingSharedPathAndEmCandidates(testCase)
            % PLS candidates that would share a component path on complete
            % data ("plain" and "mean" at several counts) mixed with EM
            % candidates: with NaN in X the shared route declines, so the
            % search equals the one-candidate-at-a-time search, the plain
            % candidates fail on the gaps, the non-converged EM candidate is
            % rejected, and on complete X the plain paths are shared while
            % the same EM rule still applies.
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 3)) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            candidates = struct('Imputation', {"plain", "plain", "em", "mean", "mean", "em"}, ...
                'NumComponents', {2, 3, 3, 2, 3, 1});
            factory = @(p) emOrMeanPipeline(p.Imputation, p.NumComponents);
            dispatch = @patworks.modelSelection.internal.componentPathDispatch;
            testCase.addTeardown(@() dispatch("enable", true));
            routes = cell(1, 2);
            flags = [true false];
            for k = 1:2
                dispatch("enable", flags(k));
                dispatch("reset");
                routes{k} = testCase.verifyWarningFree(@() patworks.modelSelection.gridSearch( ...
                    factory, candidates, gapped, y, FoldIDs=folds, Scoring="rmse", ...
                    NJobs=1, Refit=false));
                testCase.verifyEqual(dispatch("saved"), 0);
            end
            for name = ["Status", "ErrorIdentifier", "ErrorMessage", "Rank", "SelectionScore"]
                testCase.verifyEqual(routes{1}.Results.(name), routes{2}.Results.(name), name);
            end
            testCase.verifyEqual(routes{1}.BestIndex, routes{2}.BestIndex);
            testCase.verifyEqual(sort(fieldnames(routes{1}.BestCV)), sort(fieldnames(routes{2}.BestCV)));
            rows = routes{1}.Results;
            testCase.verifyEqual(rows.Status(1:5), ["failed"; "failed"; "failed"; "passed"; "passed"]);
            testCase.verifyEqual(rows.ErrorIdentifier(1:3), ["MATLAB:validators:mustBeFinite"; ...
                "MATLAB:validators:mustBeFinite"; "patworks:modelSelection:EMNotConverged"]);
            for k = find(rows.Status == "passed").'
                quiet = warning('off', 'patworks:missing:NotConverged');
                reference = patworks.modelSelection.crossValidate(factory(candidates(k)), ...
                    gapped, y, FoldIDs=folds, Scoring="rmse", NJobs=1);
                warning(quiet);
                testCase.verifyEqual(rows.SelectionScore(k), reference.Score, AbsTol=1e-12);
                if candidates(k).Imputation == "em"
                    testCase.verifyTrue(all(reference.EMConverged), "only converged EM passes");
                end
            end
            % Complete X: the plain and mean paths are shared, the EM
            % candidates keep their own fits and converge (nothing to impute).
            dispatch("enable", true);
            dispatch("reset");
            complete = patworks.modelSelection.gridSearch(factory, candidates, X, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1, Refit=false);
            testCase.verifyGreaterThan(dispatch("saved"), 0);
            dispatch("enable", false);
            alone = patworks.modelSelection.gridSearch(factory, candidates, X, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1, Refit=false);
            testCase.verifyEqual(complete.Results.Status, repmat("passed", 6, 1));
            testCase.verifyEqual(complete.Results.Rank, alone.Results.Rank);
            testCase.verifyEqual(complete.Results.SelectionScore, alone.Results.SelectionScore, ...
                RelTol=1e-12, AbsTol=1e-12);
            testCase.verifyEqual(complete.BestCV.EMConverged, alone.BestCV.EMConverged);
            testCase.verifyEqual(numel(complete.BestCV.EMConvergence), numel(alone.BestCV.EMConvergence));
        end

        function modelsSavedBeforeEmDiagnosticsLoadHonestly(testCase)
            % A model saved by PATworks 1.1.0 loads the new stored fields with
            % their defaults (withoutEMDiagnostics gives that state):
            % Converged and MaxAbsImputed are derived from what was stored
            % then, the other two diagnostics read NaN.
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 21)) = NaN;
            converged = fit(patworks.decomposition.PCA(NumComponents=3, MissingX="em", ...
                MaxIterations=5000), gapped);
            quiet = warning('off', 'patworks:missing:NotConverged');
            testCase.addTeardown(@() warning(quiet));
            stopped = fit(patworks.regression.PLS(NumComponents=3, MissingX="em", ...
                MaxIterations=2), gapped, y);
            complete = fit(patworks.classification.PLSDA(NumComponents=2, MissingX="em"), ...
                X, 1 + (X(:, 1) > median(X(:, 1))));
            models = {converged, stopped, complete};
            expected = [true, false, true];
            for k = 1:3
                model = models{k};
                legacy = withoutEMDiagnostics(model);
                testCase.verifyEqual(legacy.Converged, expected(k));
                testCase.verifyEqual(legacy.Converged, model.Converged);
                testCase.verifyEqual(legacy.MaxAbsImputed, model.MaxAbsImputed);
                if model.NumMissing > 0
                    testCase.verifyTrue(isnan(legacy.LastRelativeChange));
                    testCase.verifyTrue(isnan(legacy.MaxAbsObserved));
                    testCase.verifyGreaterThan(model.MaxAbsObserved, 0);
                else
                    testCase.verifyEqual([legacy.LastRelativeChange, legacy.MaxAbsObserved], [0 0]);
                end
                report = patworks.internal.emConvergenceReport(legacy);
                testCase.verifyEqual(report.Converged, expected(k));
                testCase.verifyEqual(transform(legacy, X), transform(model, X));
            end
            testCase.verifyTrue(contains(string(patworks.internal.emNotConvergedMessage( ...
                patworks.internal.emConvergenceReport(withoutEMDiagnostics(stopped)), "")), "NaN"));
            % Unfitted models are not converged and report nothing imputed.
            unfitted = patworks.regression.PLS(MissingX="em");
            testCase.verifyFalse(unfitted.Converged);
            testCase.verifyEqual([unfitted.LastRelativeChange, unfitted.MaxAbsImputed, ...
                unfitted.MaxAbsObserved], [0 0 0]);
            testCase.verifyFalse(patworks.decomposition.PCA().Converged);
            % A save/load round trip of a current model keeps every value.
            temporary = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            file = fullfile(temporary.Folder, 'models.mat');
            save(file, 'converged', 'stopped', 'complete');
            loaded = load(file);
            for name = ["converged", "stopped", "complete"]
                before = models{find(["converged", "stopped", "complete"] == name)};
                after = loaded.(name);
                testCase.verifyEqual(after.Converged, before.Converged, name);
                testCase.verifyEqual(after.LastRelativeChange, before.LastRelativeChange, name);
                testCase.verifyEqual(after.MaxAbsImputed, before.MaxAbsImputed, name);
                testCase.verifyEqual(after.MaxAbsObserved, before.MaxAbsObserved, name);
            end
        end

        function emModelDiagnosticsUseObservedVariables(testCase)
            [X, ~, y] = lowRankData(0.05);
            gapped = X;
            gapped(mcarMask(size(X), 0.1, 2)) = NaN;
            model = fit(patworks.regression.PLS(NumComponents=3, MissingX="em", ...
                MaxIterations=5000), gapped, y);
            data = diagnostics(model, gapped, y);
            reference = diagnostics(model, gapped, y, MissingX="tsr");
            testCase.verifyEqual(data.QResiduals, reference.QResiduals);
            testCase.verifyTrue(all(isfinite(data.QResiduals)));
        end
    end
end

function problem = caughtError(action)
    % The error ACTION raises, or [] when it returns normally
    problem = [];
    try
        action();
    catch problem
    end
end

function model = emOrMeanPipeline(imputation, components)
    % PLS imputing its own gaps ("em"), after a column-mean imputer ("mean"),
    % or without either ("plain": cannot fit with gaps)
    if imputation == "em"
        model = patworks.Pipeline({patworks.regression.PLS(NumComponents=components, ...
            MissingX="em")});
    elseif imputation == "plain"
        model = patworks.Pipeline({patworks.regression.PLS(NumComponents=components)});
    else
        model = patworks.Pipeline({patworks.preprocessing.FittedImputer(), ...
            patworks.regression.PLS(NumComponents=components)});
    end
end

function [X, Xnew, y, loadings] = lowRankData(noise)
    % Calibration and new data of rank 3 plus optional noise, with an offset.
    stream = RandStream('mt19937ar', 'Seed', 42);
    p = 12;
    loadings = randn(stream, p, 3);
    offset = 10 + randn(stream, 1, p);
    scales = [5 3 2];
    T = randn(stream, 30, 3) .* scales;
    Tnew = randn(stream, 6, 3) .* scales;
    X = T * loadings.' + offset + noise * randn(stream, 30, p);
    Xnew = Tnew * loadings.' + offset + noise * randn(stream, 6, p);
    y = T * [1; -0.5; 0.25] + noise * randn(stream, 30, 1);
end

function gaps = mcarMask(sizes, fraction, seed)
    % Missing completely at random; every sample keeps an observed entry and,
    % for matrices, every variable too.
    stream = RandStream('mt19937ar', 'Seed', seed);
    gaps = rand(stream, sizes) < fraction;
    rows = reshape(gaps, sizes(1), []);
    rows(all(rows, 2), 1) = false;
    rows(1, all(rows, 1)) = false;
    gaps = reshape(rows, sizes);
end

function tensor = trilinearTensor(noise)
    % Rank-3 trilinear array, 8 samples x 10 x 9, exact unless NOISE > 0
    if nargin < 1
        noise = 0;
    end
    stream = RandStream('mt19937ar', 'Seed', 5);
    A = 1 + rand(stream, 8, 3);
    B = rand(stream, 10, 3);
    C = rand(stream, 9, 3);
    kr = zeros(10 * 9, 3);
    for r = 1:3
        kr(:, r) = kron(C(:, r), B(:, r));
    end
    tensor = reshape(A * kr.', 8, 10, 9) + noise * randn(stream, 8, 10, 9);
end

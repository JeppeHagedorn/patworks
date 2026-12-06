classdef MissingDataTest < matlab.unittest.TestCase
    %MissingDataTest - Missing predictors at prediction, interpolation imputer, missing responses
    %   Covers MissingX="tsr"/"pmp" for PCA, PLS and PLSDA (trimmed score
    %   regression and projection to the model plane), the
    %   FittedImputer(Strategy="interpolate") step and PLS MissingY="omit"
    %   including crossValidate. Exactness is checked on noise-free data of
    %   exact rank A, where both estimators must recover the complete-data
    %   scores (Nelson et al. 1996; Arteaga & Ferrer 2002).

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        % ---- MissingX: no missing values -> identical to the default path
        function pcaCompleteRowsAreBitIdentical(testCase)
            [X, Xnew] = lowRankData(0.05);
            model = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), X);
            reference = transform(model, Xnew);
            testCase.verifyEqual(transform(model, Xnew, MissingX="tsr"), reference);
            testCase.verifyEqual(transform(model, Xnew, MissingX="pmp"), reference);
            testCase.verifyEqual(transformLatent(model, Xnew, MissingX="tsr"), ...
                transformLatent(model, Xnew));
            % Complete rows of a mixed input keep the default result exactly.
            mixed = Xnew;
            mixed(2, [3 7]) = NaN;
            scores = transform(model, mixed, MissingX="tsr");
            complete = true(size(Xnew, 1), 1);
            complete(2) = false;
            testCase.verifyEqual(scores(complete, :), reference(complete, :));
        end

        function plsCompleteRowsAreBitIdentical(testCase)
            [X, Xnew, y] = lowRankData(0.05);
            model = fit(patworks.regression.PLS(NumComponents=3, StoreCovariance=true), X, y);
            for method = ["tsr" "pmp"]
                testCase.verifyEqual(predict(model, Xnew, MissingX=method), predict(model, Xnew));
                testCase.verifyEqual(transform(model, Xnew, MissingX=method), transform(model, Xnew));
                testCase.verifyEqual(predictAllComponents(model, Xnew, MissingX=method), ...
                    predictAllComponents(model, Xnew));
                withOption = diagnostics(model, Xnew, MissingX=method);
                reference = diagnostics(model, Xnew);
                testCase.verifyEqual(withOption.QResiduals, reference.QResiduals);
            end
            mixed = Xnew;
            mixed(1, 2:4) = NaN;
            prediction = predict(model, mixed, MissingX="pmp");
            reference = predict(model, Xnew);
            testCase.verifyEqual(prediction(2:end), reference(2:end));
        end

        % ---- MissingX: exact recovery on noise-free rank-A data
        function pcaTsrAndPmpRecoverExactLowRankScores(testCase)
            [X, Xnew] = lowRankData(0);
            model = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), X);
            reference = transform(model, Xnew);
            gapped = withGaps(Xnew);
            testCase.verifyEqual(transform(model, gapped, MissingX="tsr"), reference, AbsTol=1e-10);
            testCase.verifyEqual(transform(model, gapped, MissingX="pmp"), reference, AbsTol=1e-10);
        end

        function pcaDiagnosticsUseObservedVariablesOnly(testCase)
            [X, Xnew] = lowRankData(0);
            model = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), X);
            gapped = withGaps(Xnew);
            data = diagnostics(model, gapped, MissingX="tsr");
            % The model rebuilds the missing entries of exact rank-3 data.
            testCase.verifyEqual(data.Reconstruction, Xnew, AbsTol=1e-9);
            testCase.verifyEqual(data.QResiduals, zeros(size(Xnew, 1), 1), AbsTol=1e-14);
            testCase.verifyTrue(all(isnan(data.Residuals(isnan(gapped)))));
            complete = diagnostics(model, Xnew);
            testCase.verifyEqual(data.HotellingT2, complete.HotellingT2, RelTol=1e-9);
            % Q of a gapped noisy row sums only the observed residuals.
            [Xn, XnewN] = lowRankData(0.05);
            noisy = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), Xn);
            row = XnewN(1, :);
            row(4:6) = NaN;
            check = diagnostics(noisy, row, MissingX="pmp");
            residual = row - check.Reconstruction;
            testCase.verifyEqual(check.QResiduals, sum(residual(~isnan(row)).^2), RelTol=1e-12);
        end

        function plsTsrAndPmpRecoverExactLowRankScores(testCase)
            [X, Xnew, y] = lowRankData(0);
            model = fit(patworks.regression.PLS(NumComponents=3, StoreCovariance=true), X, y);
            reference = transform(model, Xnew);
            expected = predict(model, Xnew);
            gapped = withGaps(Xnew);
            for method = ["tsr" "pmp"]
                testCase.verifyEqual(transform(model, gapped, MissingX=method), reference, AbsTol=1e-10);
                testCase.verifyEqual(predict(model, gapped, MissingX=method), expected, AbsTol=1e-10);
                allCounts = predictAllComponents(model, gapped, MissingX=method);
                testCase.verifyEqual(reshape(allCounts(3, :, :), [], 1), expected, AbsTol=1e-10);
            end
        end

        function plsTsrDiffersFromPmpWithNoise(testCase)
            % Both estimators are sensible on noisy data but not identical.
            [X, Xnew, y] = lowRankData(0.2);
            model = fit(patworks.regression.PLS(NumComponents=3, StoreCovariance=true), X, y);
            gapped = withGaps(Xnew);
            tsr = predict(model, gapped, MissingX="tsr");
            pmp = predict(model, gapped, MissingX="pmp");
            testCase.verifyTrue(all(isfinite([tsr; pmp])));
            testCase.verifyGreaterThan(max(abs(tsr - pmp)), 0);
        end

        function plsdaPredictsRowsWithGaps(testCase)
            [X, Xnew] = lowRankData(0.05);
            labels = 1 + (X(:, 1) > median(X(:, 1)));
            model = fit(patworks.classification.PLSDA(NumComponents=3), X, labels);
            gapped = withGaps(Xnew);
            predicted = predict(model, gapped, MissingX="pmp");
            testCase.verifyEqual(numel(predicted), size(Xnew, 1));
            testCase.verifyEqual(predict(model, Xnew, MissingX="pmp"), predict(model, Xnew));
            testCase.verifyError(@() predict(model, gapped), 'MATLAB:validators:mustBeFinite');
        end

        % ---- MissingX: errors
        function defaultMissingXStillErrors(testCase)
            [X, Xnew, y] = lowRankData(0.05);
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=3), X);
            plsModel = fit(patworks.regression.PLS(NumComponents=3), X, y);
            gapped = withGaps(Xnew);
            testCase.verifyError(@() transform(pcaModel, gapped), 'MATLAB:validators:mustBeFinite');
            testCase.verifyError(@() predict(plsModel, gapped), 'MATLAB:validators:mustBeFinite');
            testCase.verifyError(@() transform(plsModel, gapped), 'MATLAB:validators:mustBeFinite');
        end

        function tsrNeedsTheStoredCovariance(testCase)
            [X, Xnew, y] = lowRankData(0.05);
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=3), X);
            plsModel = fit(patworks.regression.PLS(NumComponents=3), X, y);
            testCase.verifyEmpty(plsModel.CovarianceFactor);
            gapped = withGaps(Xnew);
            testCase.verifyError(@() transform(pcaModel, gapped, MissingX="tsr"), ...
                'patworks:missing:CovarianceNotStored');
            testCase.verifyError(@() predict(plsModel, gapped, MissingX="tsr"), ...
                'patworks:missing:CovarianceNotStored');
        end

        function covarianceFactorReproducesTheCalibrationCovariance(testCase)
            [X, ~, y] = lowRankData(0.05);
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=2, StoreCovariance=true), X);
            F = pcaModel.CovarianceFactor;
            testCase.verifyEqual(F * F.', cov(X), AbsTol=1e-10);
            plsModel = fit(patworks.regression.PLS(NumComponents=2, Scale=true, StoreCovariance=true), X, y);
            F = plsModel.CovarianceFactor;
            testCase.verifyEqual(F * F.', corrcoef(X), AbsTol=1e-10);
        end

        function allMissingRowIsAnError(testCase)
            [X, Xnew, y] = lowRankData(0.05);
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), X);
            plsModel = fit(patworks.regression.PLS(NumComponents=3), X, y);
            Xnew(2, :) = NaN;
            testCase.verifyError(@() transform(pcaModel, Xnew, MissingX="tsr"), ...
                'patworks:missing:AllVariablesMissing');
            testCase.verifyError(@() predict(plsModel, Xnew, MissingX="pmp"), ...
                'patworks:missing:AllVariablesMissing');
        end

        function tooFewObservedVariablesWarns(testCase)
            [X, Xnew] = lowRankData(0.05);
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=3), X);
            row = NaN(1, size(Xnew, 2));
            row([1 5]) = Xnew(1, [1 5]);   % two observed variables, three scores
            testCase.verifyWarning(@() transform(pcaModel, row, MissingX="pmp"), ...
                'patworks:missing:IllConditioned');
        end

        % ---- Interpolation imputer
        function interpolationRecoversALinearRow(testCase)
            positions = [400 410 425 450 480 500 530 545];
            row = 2 * positions + 1;
            gapped = row;
            gapped([2 4 5 7]) = NaN;
            imputer = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), gapped);
            filled = transform(imputer, gapped, Metadata=struct('XAxis', positions));
            testCase.verifyEqual(filled, row, AbsTol=1e-10);
            testCase.verifyEmpty(imputer.Statistics);
            % Index axis and a decreasing axis give the same linear fill.
            uniform = 3 * (1:6) - 2;
            gappedUniform = uniform;
            gappedUniform([3 4]) = NaN;
            testCase.verifyEqual(transform(imputer.fit(gappedUniform), gappedUniform), ...
                uniform, AbsTol=1e-12);
            descending = fliplr(positions);
            backwards = fliplr(gapped);
            testCase.verifyEqual(transform(imputer, backwards, Metadata=struct('XAxis', descending)), ...
                fliplr(row), AbsTol=1e-10);
        end

        function interpolationUsesNearestValueAtTheEnds(testCase)
            gapped = [NaN NaN 3 4 NaN 8 NaN];
            imputer = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), gapped);
            testCase.verifyEqual(transform(imputer, gapped), [3 3 3 4 6 8 8], AbsTol=1e-12);
            testCase.verifyEqual(transform(imputer, [NaN 5 NaN NaN NaN NaN NaN]), repmat(5, 1, 7));
        end

        function interpolationLearnsNothingFromCalibration(testCase)
            calibration = [1 NaN 3; 100 200 300];
            other = [7 8 9; -1 -2 -3];
            row = [10 NaN 30];
            a = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), calibration);
            b = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), other);
            testCase.verifyEqual(transform(a, row), transform(b, row));
            testCase.verifyEqual(transform(a, row), [10 20 30]);
        end

        function interpolationOfAnEmptyRowNeedsAFallback(testCase)
            imputer = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate"), [1 2 3]);
            testCase.verifyError(@() transform(imputer, [NaN NaN NaN]), ...
                'patworks:preprocessing:AllMissingRow');
            fallback = fit(patworks.preprocessing.FittedImputer(Strategy="interpolate", ...
                AllMissing="constant", FillValue=-1), [1 2 3]);
            testCase.verifyEqual(transform(fallback, [NaN NaN NaN]), [-1 -1 -1]);
        end

        % ---- MissingY
        function missingResponsesErrorByDefault(testCase)
            [X, ~, y] = lowRankData(0.05);
            y([3 8]) = NaN;
            testCase.verifyError(@() fit(patworks.regression.PLS(NumComponents=2), X, y), ...
                'MATLAB:validators:mustBeFinite');
        end

        function omitEqualsFittingOnCompleteRows(testCase)
            [X, ~, y] = lowRankData(0.05);
            y([3 8]) = NaN;
            keep = ~isnan(y);
            omitted = fit(patworks.regression.PLS(NumComponents=2, MissingY="omit"), X, y);
            reference = fit(patworks.regression.PLS(NumComponents=2), X(keep, :), y(keep));
            testCase.verifyEqual(omitted.NumOmittedRows, 2);
            testCase.verifyEqual(reference.NumOmittedRows, 0);
            testCase.verifyEqual(omitted.Coef, reference.Coef, AbsTol=1e-12);
            testCase.verifyEqual(omitted.Intercept, reference.Intercept, AbsTol=1e-12);
            testCase.verifyEqual(predict(omitted, X), predict(reference, X), AbsTol=1e-12);
        end

        function omitDropsRowsWithAnyMissingResponse(testCase)
            [X, ~, y] = lowRankData(0.05);
            Y = [y, 2 * y + X(:, 1)];
            Y(3, 1) = NaN;
            Y(9, 2) = NaN;
            keep = ~any(isnan(Y), 2);
            omitted = fit(patworks.regression.PLS(NumComponents=2, MissingY="omit"), X, Y);
            reference = fit(patworks.regression.PLS(NumComponents=2), X(keep, :), Y(keep, :));
            testCase.verifyEqual(omitted.NumOmittedRows, 2);
            testCase.verifyEqual(omitted.Coef, reference.Coef, AbsTol=1e-12);
            allMissing = NaN(size(y));
            testCase.verifyError(@() fit(patworks.regression.PLS(MissingY="omit"), X, allMissing), ...
                'patworks:regression:TooFewSamples');
        end

        function crossValidateWorksWithOmittedResponses(testCase)
            [X, ~, y] = lowRankData(0.05);
            y([2 9 15]) = NaN;
            folds = mod((1:size(X, 1)).' - 1, 4) + 1;
            template = patworks.regression.PLS(NumComponents=2, MissingY="omit");
            cv = patworks.modelSelection.crossValidate(template, X, y, ...
                FoldIDs=folds, Scoring="rmse", NJobs=1);
            expected = zeros(size(y));
            for fold = 1:4
                trainRows = folds ~= fold & ~isnan(y);
                model = fit(patworks.regression.PLS(NumComponents=2), X(trainRows, :), y(trainRows));
                expected(folds == fold) = predict(model, X(folds == fold, :));
            end
            testCase.verifyEqual(cv.OutOfFoldPredictions, expected, AbsTol=1e-12);
            testCase.verifyTrue(all(isfinite(cv.OutOfFoldPredictions)));
            known = ~isnan(y);
            rmsecv = sqrt(mean((y(known) - expected(known)).^2));
            testCase.verifyEqual(cv.Score, rmsecv, AbsTol=1e-12);
            % Without MissingY="omit" crossValidate still refuses NaN responses.
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=2), X, y, FoldIDs=folds, NJobs=1), ...
                'MATLAB:validators:mustBeFinite');
        end
    end
end

function [X, Xnew, y] = lowRankData(noise)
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

function gapped = withGaps(X)
    % Different missing patterns per row; rows 3 and 6 stay complete.
    gapped = X;
    gapped(1, [2 5]) = NaN;
    gapped(2, 9:11) = NaN;
    gapped(4, [1 12]) = NaN;
    gapped(5, [2 5]) = NaN;
end

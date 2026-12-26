classdef Audit121SelectionLabelsTest < matlab.unittest.TestCase
    %Audit121SelectionLabelsTest - Text labels given as a cellstr to the model screens
    %   A cell array as a value of struct() builds one element per cell, so
    %   a cellstr of group labels must be stored as one field value. The
    %   folds and the PLS error are checked against closed forms, the rest
    %   against the same call with string labels.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function screenPLSKeepsCellGroupsInOneResult(testCase)
            % Eight batches of three rows; the default folds send batch b to
            % fold mod(b-1, 5) + 1. PLS with as many components as variables
            % is least squares with an intercept, which gives RMSECV.
            n = 24;
            t = (1:n).';
            X = [sin(0.9*t), cos(1.7*t), sin(2.3*t + 1)];
            y = X*[1; -2; 0.5] + 4 + 0.3*sin(5.1*t);
            batch = repelem((1:8).', 3);
            names = {'lot-H'; 'lot-B'; 'lot-F'; 'lot-A'; 'lot-G'; 'lot-C'; 'lot-E'; 'lot-D'};
            groups = names(batch);
            stages = {{[]}, {[], patworks.preprocessing.MeanCenter()}};

            result = patworks.modelSelection.screenPLS(stages, [1 3], X, y, ...
                Groups=groups, NJobs=1);

            testCase.assertTrue(isstruct(result) && isscalar(result));
            testCase.verifyEqual(result.Groups, groups);
            folds = mod(batch - 1, 5) + 1;
            verifyFolds(testCase, result.Splits, folds);

            models = result.Models;
            testCase.assertEqual(height(models), 4);
            testCase.verifyTrue(all(models.Status == "passed"));
            full = models(models.NumComponents == 3, :);
            testCase.verifyEqual(full.RMSECV, repmat(leastSquaresRMSECV(X, y, folds), 2, 1), ...
                RelTol=1e-9);

            other = patworks.modelSelection.screenPLS(stages, [1 3], X, y, ...
                Groups=string(groups), NJobs=1);
            verifySameScreen(testCase, result, other, X);
        end

        function screenPLSDAKeepsCellGroupsInOneResult(testCase)
            % Twelve specimens of two scans, given as a row; the classes are
            % a cellstr too.
            n = 24;
            stream = RandStream('mt19937ar', 'Seed', 41);
            specimen = repelem((1:12).', 2);
            classIndex = mod(specimen - 1, 3) + 1;
            classNames = {'low'; 'mid'; 'top'};
            labels = classNames(classIndex);
            centres = [3; 6; 9];
            X = 1 + exp(-((1:12) - centres(classIndex)).^2/4) + 0.1*randn(stream, n, 12);
            specimenNames = cellstr("S" + (12:-1:1).');
            groups = specimenNames(specimen);
            stages = {{[], patworks.preprocessing.SNV()}};

            result = patworks.modelSelection.screenPLSDA(stages, 1:2, X, labels, ...
                Groups=groups.', NJobs=1);

            testCase.assertTrue(isstruct(result) && isscalar(result));
            testCase.verifyEqual(result.Groups, groups);
            testCase.verifyEqual(result.Classes, ["low"; "mid"; "top"]);
            verifyFolds(testCase, result.Splits, mod(specimen - 1, 5) + 1);
            testCase.assertEqual(height(result.Models), 4);
            testCase.verifyTrue(all(result.Models.Status == "passed"));

            other = patworks.modelSelection.screenPLSDA(stages, 1:2, X, labels, ...
                Groups=string(groups), NJobs=1);
            verifySameScreen(testCase, result, other, X);
        end
    end
end

function verifyFolds(testCase, splits, folds)
    % One split per fold number, with exactly the rows of that fold held out.
    testCase.assertNumElements(splits, max(folds));
    for k = 1:max(folds)
        testCase.verifyEqual(splits(k).TestIndices, find(folds == k));
        testCase.verifyEqual(splits(k).TrainIndices, find(folds ~= k));
    end
end

function verifySameScreen(testCase, actual, expected, X)
    % Same table, choice and refitted model as the run with string labels.
    testCase.verifyEqual(actual.Models, expected.Models);
    testCase.verifyEqual(actual.BestModelID, expected.BestModelID);
    testCase.verifyEqual(actual.BestScore, expected.BestScore);
    testCase.verifyEqual(actual.Summary, expected.Summary);
    testCase.verifyEqual(predict(actual.BestEstimator, X), predict(expected.BestEstimator, X));
end

function value = leastSquaresRMSECV(X, y, folds)
    % Pooled held-out RMSE of least squares with an intercept.
    residual = zeros(size(y));
    for k = 1:max(folds)
        test = folds == k;
        train = ~test;
        coefficients = [ones(nnz(train), 1), X(train, :)]\y(train);
        residual(test) = [ones(nnz(test), 1), X(test, :)]*coefficients - y(test);
    end
    value = sqrt(mean(residual.^2));
end

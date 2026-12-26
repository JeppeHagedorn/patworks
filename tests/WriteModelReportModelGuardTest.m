classdef WriteModelReportModelGuardTest < matlab.unittest.TestCase
    %WriteModelReportModelGuardTest - writeModelReport rejects non-PLS models up front
    %   Any model other than continuous PLS (alone or ending a Pipeline)
    %   raises patworks:validation:InvalidModel naming the class, before
    %   any folder is created. A rotated PLS is such a model: it keeps the
    %   predictions of its PLS but not the scaling the report documents.

    methods (Test)
        function nonPLSModelsAreRejectedBeforeWriting(testCase)
            [X, y] = regressionData();
            labels = categorical(["a"; "b"]);
            pls = fit(patworks.regression.PLS(NumComponents=2), X, y);
            chain = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=2)}), X, y);
            models = {
                fit(patworks.regression.PCR(NumComponents=2), X, y)
                fit(patworks.regression.MLR(), X(:, 1:2), y)
                fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), patworks.regression.PCR(NumComponents=2)}), X, y)
                fit(patworks.decomposition.PCA(NumComponents=2), X)
                fit(patworks.classification.PLSDA(NumComponents=2), X, labels(1 + mod((1:30).', 2)))
                fit(patworks.regression.LSSVM(), X, y)
                patworks.decomposition.orthomax(pls)
                patworks.decomposition.orthomax(chain)
                struct('IsFitted', true)
                42};
            root = string(tempname);
            testCase.addTeardown(@() removeIfPresent(root));
            for k = 1:numel(models)
                folder = root + "_" + k;
                inputs = {models{k}, X, y};
                if k == 2
                    inputs = {models{k}, X(:, 1:2), y};
                end
                testCase.verifyError(@() patworks.validation.writeModelReport(inputs{:}, ...
                    OutputFolder=folder), 'patworks:validation:InvalidModel', sprintf('model %d', k));
                testCase.verifyFalse(isfolder(folder), sprintf('model %d left a folder', k));
            end
        end

        function messageNamesTheClass(testCase)
            [X, y] = regressionData();
            pcr = fit(patworks.regression.PCR(NumComponents=2), X, y);
            try
                patworks.validation.writeModelReport(pcr, X, y, OutputFolder=tempname);
                testCase.verifyFail('No error was raised.');
            catch problem
                testCase.verifyEqual(string(problem.identifier), "patworks:validation:InvalidModel");
                testCase.verifySubstring(problem.message, 'patworks.regression.PCR');
            end
        end

        function rotatedPLSNamesTheClass(testCase)
            % The report reads XMean, YMean, XStd and YStd of the PLS, which a
            % RotatedPredictor does not have: before, an unrelated error.
            [X, y] = regressionData();
            rotated = patworks.decomposition.orthomax(fit(patworks.regression.PLS(NumComponents=2), X, y));
            testCase.assertClass(rotated, 'patworks.decomposition.RotatedPredictor');
            try
                patworks.validation.writeModelReport(rotated, X, y, OutputFolder=tempname);
                testCase.verifyFail('No error was raised.');
            catch problem
                testCase.verifyEqual(string(problem.identifier), "patworks:validation:InvalidModel");
                testCase.verifySubstring(problem.message, 'patworks.decomposition.RotatedPredictor');
            end
        end

        function unfittedPLSIsNotFitted(testCase)
            [X, y] = regressionData();
            testCase.verifyError(@() patworks.validation.writeModelReport( ...
                patworks.regression.PLS(NumComponents=2), X, y, OutputFolder=tempname), ...
                'patworks:estimator:NotFitted');
        end
    end
end

function [X, y] = regressionData()
    t = linspace(-1, 1, 30).';
    X = [t t.^2 sin(2*t) cos(3*t) exp(.4*t)];
    y = 2*t - .1*t.^2 + .6*sin(2*t);
end

function removeIfPresent(root)
    for k = 1:10
        folder = root + "_" + k;
        if isfolder(folder)
            rmdir(folder, 's');
        end
    end
end

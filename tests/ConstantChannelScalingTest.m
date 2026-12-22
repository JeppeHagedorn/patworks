classdef ConstantChannelScalingTest < matlab.unittest.TestCase
    %ConstantChannelScalingTest - Autoscaling leaves constant channels alone
    %   A channel that repeats one decimal value has a sample SD of about
    %   eps times the value, not 0, because its mean is rounded. Dividing by
    %   that SD gave the channel unit size and a new sample that differs
    %   there by 1e-6 a coordinate of about 1e10. Expected values come from
    %   the same data without those channels and from closed forms. Many
    %   different values are used because whether one mean is inexact depends
    %   on the summation order.

    properties (TestParameter)
        estimator = struct( ...
            'SVR', @() patworks.regression.SVR(Scale=true, Tolerance=1e-8), ...
            'LSSVM', @() patworks.regression.LSSVM(Scale=true), ...
            'KernelPLS', @() patworks.regression.KernelPLS(Scale=true), ...
            'LocallyWeightedPLS', @() patworks.regression.LocallyWeightedPLS( ...
                Scale=true, DistanceSpace="x", NumNeighbors=15, NJobs=1), ...
            'KNN', @() patworks.regression.KNN(Scale=true), ...
            'PCR', @() patworks.regression.PCR(NumComponents=2, Scale=true))
        algorithm = {1, 2, "simpls", "dspls"}
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function columnSDSeparatesConstantFromVaryingColumns(testCase)
            n = 7;
            dead = deadChannels(n);
            % SD of the values 1..7 is sqrt(28/6); 1e-12 of it on an offset
            % of 0 and a relative variation of 1e-9 are genuine variation.
            ramp = (1:n).';
            [sd, constant] = patworks.internal.columnSD([dead, zeros(n, 1), ...
                ramp, 1e-12*ramp, 1 + 1e-9*ramp]);
            p = size(dead, 2) + 1;
            testCase.verifyEqual(constant, [true(1, p), false(1, 3)]);
            testCase.verifyEqual(sd(1:p), ones(1, p));
            testCase.verifyEqual(sd(p + 1:end), sqrt(28/6)*[1 1e-12 1e-9], RelTol=1e-6);
            testCase.verifyEqual(patworks.internal.columnSD([0.1 5]), [1 1]);
        end

        function regressionIgnoresConstantChannels(testCase, estimator)
            [X, y, Xnew] = trainingData();
            dead = deadChannels(size(X, 1));
            reference = fit(estimator(), X, y);
            model = fit(estimator(), [X, dead], y);
            testCase.verifyEqual(model.XScale(size(X, 2) + 1:end), ones(1, size(dead, 2)));
            moved = dead(1:size(Xnew, 1), :) + 1e-9;
            testCase.verifyEqual(model.predict([Xnew, moved]), ...
                reference.predict(Xnew), AbsTol=1e-6);
        end

        function leastSquaresModelsDoNotCountConstantChannels(testCase)
            % Centring with the rounded mean left columns of about 1e-13,
            % which raised the rank and got coefficients of their own.
            [X, y] = trainingData();
            dead = repmat(37.3:7.1:1100, size(X, 1), 1);
            p = size(X, 2);
            for autoscale = [false true]
                model = fit(patworks.regression.MLR(Scale=autoscale), [X, dead], y);
                testCase.verifyEqual(model.Rank, p);
                expected = [ones(size(X, 1), 1), X] \ y;
                testCase.verifyEqual(model.Coef(1:p), expected(2:end).', AbsTol=1e-10);
                testCase.verifyEqual(model.Coef(p + 1:end), zeros(1, size(dead, 2)), AbsTol=1e-12);
                testCase.verifyEqual(fit(patworks.regression.PCR(NumComponents=2, ...
                    Scale=autoscale), [X, dead], y).Rank, p);
            end
        end

        function preprocessingScalersKeepConstantChannels(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                {'patworks:preprocessing:ConstantFeatures', 'patworks:adaptation:ConstantTarget', ...
                'patworks:adaptation:ConstantSource'}));
            X = trainingData();
            [n, p] = size(X);
            dead = deadChannels(n);
            count = size(dead, 2);
            scalers = {patworks.preprocessing.VastScaler(Scaling="sample-std"), ...
                patworks.preprocessing.VastScaler(Scaling="iqr"), ...
                patworks.preprocessing.VastScaler(Scaling="vast"), ...
                patworks.preprocessing.ParetoScaler(), ...
                patworks.preprocessing.BlockScaler(VariableGroups=[ones(1, p), 2*ones(1, count)]), ...
                patworks.preprocessing.FeatureModeScaler(Scaling="sample-std")};
            for k = 1:numel(scalers)
                fitted = fit(scalers{k}, [X, dead]);
                testCase.verifyEqual(reshape(fitted.Scale(p + 1:end), 1, []), ones(1, count), ...
                    class(scalers{k}));
            end
            % Constant within each group, at another level per group.
            groups = 1 + mod((1:n).', 2);
            grouped = fit(patworks.preprocessing.GroupCenter(PooledScale=true), [X, dead.*groups], [], ...
                Metadata=struct('GroupLabels', groups));
            testCase.verifyEqual(grouped.Scale(p + 1:end), ones(1, count));
            transfer = fit(patworks.adaptation.SpectralSpaceTransform(NumComponents=1, WithStd=true), ...
                [X, dead], [], Metadata=struct('XSource', [1.1*X, 1.7*dead]));
            testCase.verifyEqual(transfer.TargetStd(p + 1:end), ones(1, count));
            testCase.verifyEqual(transfer.SourceStd(p + 1:end), ones(1, count));
        end

        function supportVectorClassifiersIgnoreConstantChannels(testCase)
            [X, y] = trainingData();
            labels = double(y > median(y));
            dead = deadChannels(size(X, 1));
            p = size(X, 2);
            models = {fit(patworks.classification.SVMDA(Kernel="rbf"), [X, dead], labels), ...
                fit(patworks.outliers.OneClassSVM(), [X, dead])};
            for k = 1:numel(models)
                testCase.verifyEqual(models{k}.XScale(p + 1:end), ones(1, size(dead, 2)));
            end
            reference = fit(patworks.classification.SVMDA(Kernel="rbf"), X, labels);
            testCase.verifyEqual(models{1}.predict([X, dead + 1e-9]), reference.predict(X));
        end

        function simcaKeepsComponentsForTheVaryingChannels(testCase)
            X = trainingData();
            dead = deadChannels(size(X, 1));
            model = fit(patworks.classification.SIMCA(Scale=true, NJobs=1), ...
                [X, dead], ones(size(X, 1), 1));
            % With autoscaling the eigenvalues are those of the correlation
            % matrix of the varying channels. The constant channels used to
            % add one of the size of their number.
            Z = (X - mean(X, 1)) ./ std(X, 0, 1);
            expected = sort(eig(Z.'*Z / (size(X, 1) - 1)), 'descend');
            values = model.ClassModels{1}.Eigenvalues;
            testCase.verifyEqual(values(1:size(X, 2)), expected, AbsTol=1e-10);
            testCase.verifyLessThan(max(values(size(X, 2) + 1:end)), 1e-20);
            [~, before] = model.predict([X, dead]);
            [~, after] = model.predict([X, dead + 1e-9]);
            testCase.verifyEqual(after.ReducedQ, before.ReducedQ, AbsTol=1e-8);
            testCase.verifyEqual(after.ReducedT2, before.ReducedT2, AbsTol=1e-8);
        end

        function simcaClassOfIdenticalRowsHasRankZero(testCase)
            X = repmat(0.1, 3, 4);
            for autoscale = [false true]
                model = fit(patworks.classification.SIMCA(Scale=autoscale, NJobs=1), X, ones(3, 1));
                testCase.verifyEqual(model.NumComponentsFitted, 0);
                testCase.verifyEqual(model.ClassModels{1}.TrainingQ, zeros(3, 1));
            end
        end

        function plsKeepsUnitScaleForConstantColumns(testCase, algorithm)
            [X, y] = trainingData();
            dead = deadChannels(size(X, 1));
            alone = fit(patworks.regression.PLS(NumComponents=2, Scale=true, ...
                Algorithm=algorithm), X, y);
            model = fit(patworks.regression.PLS(NumComponents=2, Scale=true, ...
                Algorithm=algorithm), [X, dead], [y, dead(:, end-2:end)]);
            % A constant response has no covariance with X, so the first
            % response is fitted as on its own. Its SD of rounding size used
            % to stop the fit before the first component.
            testCase.verifyEqual(model.XStd(size(X, 2) + 1:end), ones(1, size(dead, 2)));
            testCase.verifyEqual(model.YStd(2:4), ones(1, 3));
            testCase.verifyEqual(model.MaxStableComponents, 2);
            testCase.verifyEqual(model.predict([X, dead]), ...
                [alone.predict(X), dead(:, end-2:end)], AbsTol=1e-9);
        end

        function plsLeavesRoundingColumnsAlone(testCase)
            % The end columns of a mirrored first derivative hold rounding
            % error only. They are not constant, but their SD is below eps.
            [X, y, Xnew] = trainingData();
            noise = 1e-17*cos((1:size(X, 1)).'*(1:3));
            template = patworks.regression.PLS(NumComponents=2, Scale=true);
            model = fit(template, [X, noise], y);
            testCase.verifyEqual(model.XStd(size(X, 2) + 1:end), ones(1, 3));
            reference = fit(template, X, y);
            testCase.verifyEqual(model.predict([Xnew, zeros(size(Xnew, 1), 3)]), ...
                reference.predict(Xnew), AbsTol=1e-10);
        end

        function batchedPLSEnginesGiveConstantColumnsNoWeight(testCase)
            [X, y] = trainingData();
            [n, p] = size(X);
            dead = deadChannels(n);
            Xd = [X, dead];
            train = {(1:2:n).', (2:2:n).'};
            W = zeros(n, 2);
            for f = 1:2
                W(train{f}, f) = 1;
            end
            out = patworks.regression.internal.resamplePLS1(Xd, y, 2, W, ...
                struct('Scale', true, 'Components', 2));
            grams = patworks.regression.internal.FoldGram.fromSplits(Xd, train, flip(train), false);
            B = grams.setResponse(y).solve([], 2, true);
            for f = 1:2
                reference = fit(patworks.regression.PLS(NumComponents=2, Scale=true), ...
                    X(train{f}, :), y(train{f}));
                expected = [reference.Coef.'; zeros(size(dead, 2), 1)];
                testCase.verifyEqual(out.Coef(:, f), expected, AbsTol=1e-10);
                testCase.verifyEqual(B(:, 1, f, 2), expected, AbsTol=1e-10);
            end
        end
    end
end

function [X, y, Xnew] = trainingData()
    % Three smooth, independent channels and a mildly curved response.
    t = (1:24).';
    X = [sin(1.3*t), cos(2.1*t), sin(0.7*t + 1)];
    y = X*[1; -2; 0.5] + 0.2*X(:, 1).^2;
    s = (1:4).' + 0.5;
    Xnew = [sin(1.3*s), cos(2.1*s), sin(0.7*s + 1)];
end

function dead = deadChannels(n)
    dead = repmat([0.1, 0.3, 0.7, 1.1, 3.3, 1000.1:0.1:1001.2], n, 1);
end

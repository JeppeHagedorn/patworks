classdef NeuralNetworkModelsTest < matlab.unittest.TestCase
    %NeuralNetworkModelsTest - MLP, CNN1D and Autoencoder estimators
    %   Learning tasks with known answers (smooth regression, XOR classes,
    %   peak position from spectra, autoencoder novelty), early stopping,
    %   seeding, SpectralData input, save/load and value semantics, all on
    %   the native backend; the Deep Learning Toolbox backend is compared
    %   with it only where that toolbox is available.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function mlpRegressionFitsSmoothFunction(testCase)
            [X, y] = smoothData(1, 350);
            model = fit(patworks.regression.MLP(HiddenLayerSizes=[32 32], Activation="tanh", ...
                LearningRate=0.01, MaxEpochs=300, ValidationFraction=0, Backend="native"), ...
                X(1:150, :), y(1:150));
            testCase.verifyGreaterThan(score(model, X(151:end, :), y(151:end)), 0.95);
            testCase.verifyEqual(model.TerminationReason, "max-epochs");
            testCase.verifyEqual(model.NumEpochsTrained, 300);
            testCase.verifyEqual(model.BackendUsed, "native");
            testCase.verifyEqual(model.TrainingHistory.Properties.VariableNames, ...
                {'Epoch', 'TrainingLoss', 'ValidationLoss', 'LearningRate'});
            testCase.verifyLessThan(model.TrainingHistory.TrainingLoss(end), model.TrainingHistory.TrainingLoss(1));
        end

        function mlpRegressionFitsSeveralResponses(testCase)
            [X, y] = smoothData(2, 200);
            Y = [y, 100 + 10 * X(:, 1)];
            model = fit(patworks.regression.MLP(HiddenLayerSizes=16, Activation="tanh", ...
                LearningRate=0.01, MaxEpochs=200, ValidationFraction=0, Backend="native"), X, Y);
            prediction = predict(model, X);
            testCase.verifySize(prediction, [200 2]);
            testCase.verifyEqual(model.NumResponses, 2);
            testCase.verifyGreaterThan(score(model, X, Y), 0.9);
        end

        function mlpClassifierSeparatesXor(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 3);
            corners = 2 * randi(stream, 2, 200, 2) - 3;
            X = corners + 0.3 * randn(stream, 200, 2);
            labels = repmat("different", 200, 1);
            labels(corners(:, 1) == corners(:, 2)) = "same";
            model = fit(patworks.classification.MLP(HiddenLayerSizes=16, Activation="tanh", ...
                LearningRate=0.01, MaxEpochs=200, ValidationFraction=0, Backend="native"), X, labels);
            testCase.verifyGreaterThan(score(model, X, labels), 0.95);
            testCase.verifyEqual(model.Classes, ["different"; "same"]);
            p = predictProba(model, X);
            testCase.verifySize(p, [200 2]);
            testCase.verifyEqual(sum(p, 2), ones(200, 1), AbsTol=1e-12);
            [~, index] = max(p, [], 2);
            testCase.verifyEqual(predict(model, X), model.Classes(index));
            % a linear classifier (no hidden layer) cannot separate XOR
            logistic = fit(patworks.classification.MLP(HiddenLayerSizes=[], LearningRate=0.01, ...
                MaxEpochs=100, ValidationFraction=0, Backend="native"), X, labels);
            testCase.verifyLessThan(score(logistic, X, labels), 0.8);
        end

        function classWeightsWeightTheLoss(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 4);
            X = [randn(stream, 60, 2); randn(stream, 12, 2) + 1.5];
            labels = [zeros(60, 1); ones(12, 1)];
            balanced = fit(patworks.classification.MLP(HiddenLayerSizes=4, ClassWeights="balanced", ...
                MaxEpochs=20, Backend="native"), X, labels);
            testCase.verifyEqual(balanced.FittedClassWeights, 72 ./ (2 * [60 12]), AbsTol=1e-12);
            testCase.verifyError(@() fit(patworks.classification.MLP(ClassWeights=[1 2 3], ...
                MaxEpochs=2, Backend="native"), X, labels), 'patworks:classification:ClassWeights');
            testCase.verifyError(@() patworks.classification.MLP(ClassWeights="heavy"), ...
                'patworks:classification:ClassWeights');
            % the validation rows are stratified: both classes are held out
            testCase.verifyEqual(sort(labels(balanced.ValidationRows)).', [0 0 0 0 0 0 1]);
        end

        function cnnLearnsPeakPosition(testCase)
            [X, y] = peakSpectra(5, 250);
            model = fit(patworks.regression.CNN1D(ConvFilters=4, KernelSizes=9, PoolSizes=4, ...
                DenseSizes=16, Dropout=0, LearningRate=0.01, MaxEpochs=60, ValidationFraction=0, ...
                Backend="native"), X(1:150, :), y(1:150));
            heldOut = 151:250;
            rmse = sqrt(mean((predict(model, X(heldOut, :)) - y(heldOut)).^2));
            testCase.verifyLessThan(rmse, 0.5 * std(y(heldOut)));   % the mean predictor has rmse ~ std
            testCase.verifyEqual(model.Network.InputShape, [100 1]);
        end

        function cnnClassifierAndArchitectureChecks(testCase)
            [X, position] = peakSpectra(6, 120);
            labels = position > 50;
            model = fit(patworks.classification.CNN1D(ConvFilters=[4 4], KernelSizes=[9 5], ...
                PoolSizes=[2 2], Pooling="average", DenseSizes=8, MaxEpochs=40, LearningRate=0.01, ...
                ValidationFraction=0, Backend="native"), X, labels);
            testCase.verifyGreaterThan(score(model, X, labels), 0.9);
            pooledModel = fit(patworks.classification.CNN1D(ConvFilters=4, GlobalPooling=true, ...
                DenseSizes=[], MaxEpochs=3, Backend="native"), X, labels);
            testCase.verifySize(predictProba(pooledModel, X), [120 2]);
            testCase.verifyError(@() patworks.regression.CNN1D(ConvFilters=[4 4 4], KernelSizes=[3 3]), ...
                'patworks:regression:Architecture');
            testCase.verifyError(@() fit(patworks.regression.CNN1D(ConvFilters=[4 4 4], PoolSizes=8, ...
                MaxEpochs=1, Backend="native"), X, position), 'patworks:regression:Architecture');
            testCase.verifyError(@() fit(patworks.classification.CNN1D(PoolSizes=200, ...
                MaxEpochs=1, Backend="native"), X, labels), 'patworks:classification:Architecture');
        end

        function autoencoderFlagsShiftedSpectra(testCase)
            calibration = bandSpectra(7, 120, 0);
            inside = bandSpectra(8, 50, 0);
            shifted = bandSpectra(9, 50, 0.5);
            model = fit(patworks.decomposition.Autoencoder(EncoderSizes=16, LatentDimension=2, ...
                LearningRate=0.005, MaxEpochs=150, ValidationFraction=0, Backend="native"), calibration);
            codes = transform(model, inside);
            testCase.verifySize(codes, [50 2]);
            testCase.verifyEqual(model.getFeatureNamesOut(), ["latent1" "latent2"]);
            testCase.verifyEqual(model.NumFeaturesOut, 2);
            errorsInside = reconstructionError(model, inside);
            errorsShifted = reconstructionError(model, shifted);
            testCase.verifySize(errorsInside, [50 1]);
            testCase.verifyGreaterThan(mean(errorsShifted), 2 * mean(errorsInside));
            testCase.verifySize(model.CalibrationError, [120 1]);
            reconstructed = reconstruct(model, inside);
            Z = (inside - model.XMean) ./ model.XScale;
            testCase.verifyEqual(mean(((reconstructed - model.XMean) ./ model.XScale - Z).^2, 2), ...
                errorsInside, AbsTol=1e-10);
            denoising = fit(patworks.decomposition.Autoencoder(EncoderSizes=8, DecoderSizes=[], ...
                Denoising=0.1, MaxEpochs=5, Backend="native"), calibration);
            testCase.verifyEqual(denoising.DecoderLayerSizes, zeros(1, 0));
            testCase.verifyEqual(denoising.NumEncoderLayers, 3);
        end

        function autoencoderKeepsSpectralDataTypes(testCase)
            X = bandSpectra(10, 40, 0);
            d = patworks.SpectralData(X, Axis=linspace(1000, 2000, 60));
            model = fit(patworks.decomposition.Autoencoder(EncoderSizes=8, MaxEpochs=5, ...
                Backend="native"), d);
            testCase.verifyTrue(isnumeric(transform(model, d)));
            out = reconstruct(model, d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.X, reconstruct(model, X), AbsTol=1e-12);
            testCase.verifyEqual(transform(model, d), transform(model, X));
        end

        function earlyStoppingRestoresTheBestEpoch(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 11);
            X = randn(stream, 40, 5);
            y = X(:, 1) + 0.5 * randn(stream, 40, 1);
            model = fit(patworks.regression.MLP(HiddenLayerSizes=[64 64], LearningRate=0.01, ...
                MiniBatchSize=8, MaxEpochs=300, WeightDecay=0, ValidationFraction=0.3, Patience=5, ...
                Backend="native"), X, y);
            history = model.TrainingHistory;
            testCase.verifyEqual(model.TerminationReason, "early-stopping");
            [best, bestEpoch] = min(history.ValidationLoss);
            testCase.verifyEqual(model.BestEpoch, bestEpoch);
            testCase.verifyEqual(model.NumEpochsTrained, bestEpoch + 5);
            rows = model.ValidationRows;
            testCase.verifyEqual(nnz(rows), 12);
            % the returned weights are those of the best epoch: their
            % validation loss (standardised responses) is the minimum
            loss = mean(((predict(model, X(rows, :)) - y(rows)) / model.YScale).^2);
            testCase.verifyEqual(loss, best, RelTol=1e-10);
        end

        function sameSeedGivesTheSameModel(testCase)
            [X, y] = smoothData(12, 60);
            template = patworks.regression.MLP(HiddenLayerSizes=8, Dropout=0.2, BatchNorm=true, ...
                MaxEpochs=10, Seed=5, Backend="native");
            first = fit(template, X, y);
            second = fit(template, X, y);
            testCase.verifyEqual(second.Network, first.Network);
            testCase.verifyEqual(second.TrainingHistory, first.TrainingHistory);
            other = fit(patworks.regression.MLP(HiddenLayerSizes=8, Dropout=0.2, BatchNorm=true, ...
                MaxEpochs=10, Seed=6, Backend="native"), X, y);
            testCase.verifyNotEqual(other.Network.Layers{1}.Params.W, first.Network.Layers{1}.Params.W);
        end

        function globalRandomStateIsUntouched(testCase)
            original = rng;
            testCase.addTeardown(@() rng(original));
            rng(7, 'twister');
            before = rng;
            [X, y] = peakSpectra(13, 40);
            [~] = fit(patworks.regression.CNN1D(ConvFilters=2, DenseSizes=4, MaxEpochs=2, Backend="native"), X, y);
            [~] = fit(patworks.decomposition.Autoencoder(MaxEpochs=2, Denoising=0.1, Dropout=0.1, ...
                Backend="native"), X);
            testCase.verifyEqual(rng, before);
        end

        function spectralDataMatchesMatrix(testCase)
            [X, y] = peakSpectra(14, 60);
            d = patworks.SpectralData(X, Y=y);
            template = patworks.regression.CNN1D(ConvFilters=2, DenseSizes=4, MaxEpochs=5, Backend="native");
            fromData = fit(template, d);
            fromMatrix = fit(template, X, y);
            testCase.verifyEqual(predict(fromData, d), predict(fromMatrix, X));
            % A class column must be categorical or string (logical is not read as labels).
            labels = categorical(y > 50, [false true], ["low" "high"]);
            dc = patworks.SpectralData(X, Samples=table(labels, 'VariableNames', {'Class'}));
            classifier = patworks.classification.MLP(HiddenLayerSizes=4, MaxEpochs=5, Backend="native");
            testCase.verifyEqual(predictProba(fit(classifier, dc), dc), ...
                predictProba(fit(classifier, X, labels), X));
        end

        function saveLoadRoundTrip(testCase)
            [X, y] = peakSpectra(15, 50);
            models = {fit(patworks.regression.CNN1D(ConvFilters=2, DenseSizes=4, MaxEpochs=3, Backend="native"), X, y), ...
                fit(patworks.regression.MLP(MaxEpochs=3, Backend="native"), X, y), ...
                fit(patworks.classification.CNN1D(ConvFilters=2, MaxEpochs=3, Backend="native"), X, y > 50), ...
                fit(patworks.decomposition.Autoencoder(MaxEpochs=3, Backend="native"), X)};
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fixture.Folder;
            for k = 1:numel(models)
                model = models{k};
                file = fullfile(folder, sprintf('model%d.mat', k));
                save(file, 'model');
                loaded = load(file);
                if isa(model, 'patworks.Transformer')
                    testCase.verifyEqual(transform(loaded.model, X), transform(model, X));
                else
                    testCase.verifyEqual(predict(loaded.model, X), predict(model, X));
                end
            end
        end

        function valueSemanticsAndInputChecks(testCase)
            [X, y] = smoothData(16, 30);
            template = patworks.regression.MLP(MaxEpochs=2, Backend="native");
            fitted = fit(template, X, y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEmpty(template.TrainingHistory);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() predict(template, X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() predict(fitted, X(:, 1)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() fit(patworks.regression.MLP(ValidationFraction=0.9, ...
                Backend="native"), X(1:3, :), y(1:3)), 'patworks:regression:ValidationFraction');
            testCase.verifyError(@() patworks.regression.MLP(Patience=2.5), 'patworks:regression:Patience');
            testCase.verifyError(@() patworks.regression.MLP(Optimizer="rmsprop"), ...
                'MATLAB:validators:mustBeMember');
            ae = patworks.decomposition.Autoencoder(MaxEpochs=2, Backend="native");
            testCase.verifyError(@() transform(ae, X), 'patworks:estimator:NotFitted');
        end

        function schedulesAndOptimisersTrain(testCase)
            [X, y] = smoothData(17, 80);
            for optimizer = ["adam", "adamw", "sgdm"]
                for schedule = ["constant", "step", "cosine"]
                    model = fit(patworks.regression.MLP(HiddenLayerSizes=8, Optimizer=optimizer, ...
                        LearningRateSchedule=schedule, LearningRateDropPeriod=2, MaxEpochs=6, ...
                        LearningRate=0.01, ValidationFraction=0, Backend="native"), X, y);
                    rates = model.TrainingHistory.LearningRate;
                    switch schedule
                        case "constant"
                            expected = 0.01 * ones(6, 1);
                        case "step"
                            expected = 0.01 * 0.5.^floor((0:5).' / 2);
                        otherwise
                            expected = 0.01 * 0.5 * (1 + cos(pi * (0:5).' / 6));
                    end
                    testCase.verifyEqual(rates, expected, optimizer + " " + schedule, AbsTol=1e-15);
                    testCase.verifyTrue(all(isfinite(predict(model, X))));
                end
            end
            huber = fit(patworks.regression.MLP(Loss="huber", MaxEpochs=5, Backend="native"), X, y);
            testCase.verifyTrue(all(isfinite(predict(huber, X))));
        end

        function backendDltWithoutToolboxIsAClearError(testCase)
            testCase.assumeFalse(patworks.internal.nn.dltAvailable(), ...
                'Deep Learning Toolbox is available; the error cannot occur.');
            [X, y] = smoothData(18, 20);
            testCase.verifyError(@() fit(patworks.regression.MLP(Backend="dlt"), X, y), ...
                'patworks:regression:BackendUnavailable');
            testCase.verifyError(@() fit(patworks.classification.CNN1D(Backend="dlt"), X, y > 0), ...
                'patworks:classification:BackendUnavailable');
            testCase.verifyError(@() fit(patworks.decomposition.Autoencoder(Backend="dlt"), X), ...
                'patworks:decomposition:BackendUnavailable');
            auto = fit(patworks.regression.MLP(MaxEpochs=2), X, y);
            testCase.verifyEqual(auto.BackendUsed, "native");
        end

        function dltBackendMatchesNative(testCase)
            testCase.assumeTrue(patworks.internal.nn.dltAvailable(), ...
                'Deep Learning Toolbox is not installed and licensed.');
            testCase.assumeFalse(canUseGPU(), ...
                'A usable GPU makes the dlt backend nondeterministic; parity is checked on the CPU only.');
            [X, y] = peakSpectra(19, 60);
            options = {'ConvFilters', [4 4], 'KernelSizes', [7 5], 'PoolSizes', [2 2], ...
                'DenseSizes', 8, 'Dropout', 0.2, 'MaxEpochs', 5};
            native = fit(patworks.regression.CNN1D(options{:}, Backend="native"), X, y);
            dlt = fit(patworks.regression.CNN1D(options{:}, Backend="dlt"), X, y);
            testCase.verifyEqual(dlt.BackendUsed, "dlt");
            testCase.verifyEqual(predict(dlt, X), predict(native, X), RelTol=1e-6, AbsTol=1e-6);
            classifierNative = fit(patworks.classification.MLP(HiddenLayerSizes=8, BatchNorm=true, ...
                MaxEpochs=5, Backend="native"), X, y > 50);
            classifierDlt = fit(patworks.classification.MLP(HiddenLayerSizes=8, BatchNorm=true, ...
                MaxEpochs=5, Backend="dlt"), X, y > 50);
            testCase.verifyEqual(predictProba(classifierDlt, X), predictProba(classifierNative, X), AbsTol=1e-6);
        end
    end
end

function [X, y] = smoothData(seed, n)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    X = 4 * rand(stream, n, 2) - 2;
    y = sin(2 * X(:, 1)) + 0.5 * X(:, 2).^2 + 0.05 * randn(stream, n, 1);
end

function [X, position] = peakSpectra(seed, n)
    % One Gaussian band of width 4 at a random position in 20..80 of 100 points.
    stream = RandStream('mrg32k3a', 'Seed', seed);
    position = 20 + 60 * rand(stream, n, 1);
    X = exp(-0.5 * (((1:100) - position) / 4).^2) + 0.02 * randn(stream, n, 100);
end

function X = bandSpectra(seed, n, extra)
    % Two bands of random height; EXTRA adds a third band (a new component).
    stream = RandStream('mrg32k3a', 'Seed', seed);
    positions = linspace(0, 1, 60);
    band = @(centre) exp(-0.5 * ((positions - centre) / 0.05).^2);
    X = (0.5 + rand(stream, n, 1)) .* band(0.3) + (0.5 + rand(stream, n, 1)) .* band(0.7) + ...
        extra * band(0.5) + 0.01 * randn(stream, n, 60);
end

classdef ConvAutoencoderTest < matlab.unittest.TestCase
    %ConvAutoencoderTest - Convolutional autoencoder and its upsampling layers
    %   The resize ("upsample1d") and unflatten layers of the native network
    %   core against hand-computed examples, the transpose identity and
    %   central differences; the gradient of the complete autoencoder loss
    %   with respect to every parameter; and
    %   patworks.decomposition.ConvAutoencoder: output sizes for widths
    %   that are not multiples of the pooling, learning a two-band
    %   structure, seeding, denoising, SpectralData and Pipeline use, and
    %   error identifiers. Expected values are closed forms or come from
    %   the independent numpy port tools/reference_conv_autoencoder.py,
    %   which prints the margins quoted in the test comments.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function upsamplingMatchesHandComputedExamples(testCase)
            % Output position t of M sits at s = (t-0.5)*L/M + 0.5 on the input axis.
            % nearest, 3 -> 6: every value twice.
            [index, weight] = patworks.internal.nn.upsample1dGeometry(3, 6, "nearest");
            testCase.verifyEqual(index(:, 1).', [1 1 2 2 3 3]);
            testCase.verifyEqual(patworks.internal.nn.upsample1dForward([1; 2; 4], index, weight).', ...
                [1 1 2 2 4 4]);
            % nearest, 3 -> 7: s = 0.71 1.14 1.57 2 2.43 2.86 3.29, cells 1 1 2 2 2 3 3.
            index = patworks.internal.nn.upsample1dGeometry(3, 7, "nearest");
            testCase.verifyEqual(index(:, 1).', [1 1 2 2 2 3 3]);
            % linear, 3 -> 6: s = 0.75 1.25 1.75 2.25 2.75 3.25, clamped to [1, 3]:
            % 1, 1+0.25*(2-1), 1+0.75*(2-1), 2+0.25*(4-2), 2+0.75*(4-2), 4.
            [index, weight] = patworks.internal.nn.upsample1dGeometry(3, 6, "linear");
            testCase.verifyEqual(patworks.internal.nn.upsample1dForward([1; 2; 4], index, weight).', ...
                [1 1.25 1.75 2.5 3.5 4], AbsTol=1e-12);
            % linear, 2 -> 5 (not a whole factor): s = 0.7 1.1 1.5 1.9 2.3.
            [index, weight] = patworks.internal.nn.upsample1dGeometry(2, 5, "linear");
            testCase.verifyEqual(index, [1 2; 1 2; 1 2; 1 2; 2 2]);
            testCase.verifyEqual(weight(:, 2).', [0 0.1 0.5 0.9 0], AbsTol=1e-12);
            testCase.verifyEqual(patworks.internal.nn.upsample1dForward([0; 10], index, weight).', ...
                [0 1 5 9 10], AbsTol=1e-12);
            % Channels and samples are resized independently.
            X = cat(3, [1 10; 2 20; 4 40], [0 -1; 0 -2; 0 -4]);
            [index, weight] = patworks.internal.nn.upsample1dGeometry(3, 6, "linear");
            Y = patworks.internal.nn.upsample1dForward(X, index, weight);
            testCase.verifySize(Y, [6 2 2]);
            testCase.verifyEqual(Y(:, :, 1), [1 1.25 1.75 2.5 3.5 4].' .* [1 10], AbsTol=1e-12);
            testCase.verifyEqual(Y(:, :, 2), [1 1.25 1.75 2.5 3.5 4].' .* [0 -1], AbsTol=1e-12);
        end

        function upsamplingKeepsConstantsAndIsSymmetric(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 21);
            for method = ["nearest", "linear"]
                for L = 1:6
                    for M = [1 2 3 5 8 13]
                        label = sprintf('%s %d -> %d', method, L, M);
                        [index, weight] = patworks.internal.nn.upsample1dGeometry(L, M, method);
                        testCase.verifySize(index, [M 2], label);
                        testCase.verifyTrue(all(index >= 1 & index <= L, 'all'), label);
                        testCase.verifyTrue(all(weight >= 0, 'all'), label);
                        testCase.verifyEqual(sum(weight, 2), ones(M, 1), label, AbsTol=1e-12);
                        X = randn(stream, L, 2, 3);
                        Y = patworks.internal.nn.upsample1dForward(X, index, weight);
                        if M == L
                            testCase.verifyEqual(Y, X, label, AbsTol=1e-12);   % same length: identity
                        end
                        if method == "linear"
                            % mirrored input gives the mirrored output
                            mirrored = patworks.internal.nn.upsample1dForward(flip(X, 1), index, weight);
                            testCase.verifyEqual(flip(mirrored, 1), Y, label, AbsTol=1e-12);
                        elseif mod(M, L) == 0
                            testCase.verifyEqual(Y, repelem(X, M / L, 1, 1), label);
                        end
                    end
                end
            end
        end

        function upsamplingBackwardIsTheTranspose(testCase)
            % nearest 2 -> 4: each input collects its two copies.
            [index, weight] = patworks.internal.nn.upsample1dGeometry(2, 4, "nearest");
            testCase.verifyEqual(patworks.internal.nn.upsample1dBackward([1; 2; 3; 4], index, weight, 2), [3; 7]);
            % linear 2 -> 5: weights on input 1 are 1 0.9 0.5 0.1 0, on input 2 the rest.
            [index, weight] = patworks.internal.nn.upsample1dGeometry(2, 5, "linear");
            testCase.verifyEqual(patworks.internal.nn.upsample1dBackward([1; 1; 1; 1; 1], index, weight, 2), ...
                [2.5; 2.5], AbsTol=1e-12);
            testCase.verifyEqual(patworks.internal.nn.upsample1dBackward([1; 0; 2; 0; 0], index, weight, 2), ...
                [2; 1], AbsTol=1e-12);
            % <U*x, r> = <x, U'*r> for any x and r
            stream = RandStream('mrg32k3a', 'Seed', 22);
            for method = ["nearest", "linear"]
                for sizes = [3 3 5 1 6 4; 6 7 13 5 11 4]
                    [index, weight] = patworks.internal.nn.upsample1dGeometry(sizes(1), sizes(2), method);
                    X = randn(stream, sizes(1), 2, 3);
                    R = randn(stream, sizes(2), 2, 3);
                    resized = patworks.internal.nn.upsample1dForward(X, index, weight);
                    collected = patworks.internal.nn.upsample1dBackward(R, index, weight, sizes(1));
                    testCase.verifySize(collected, size(X));
                    testCase.verifyEqual(sum(resized .* R, 'all'), sum(X .* collected, 'all'), ...
                        sprintf('%s %d -> %d', method, sizes(1), sizes(2)), AbsTol=1e-12);
                end
            end
        end

        function unflattenInvertsFlatten(testCase)
            % Rows hold the positions of channel 1, then channel 2.
            stream = RandStream('mrg32k3a', 'Seed', 23);
            specs = {struct('Type', "unflatten", 'Shape', [3 2])};
            [net, problem] = patworks.internal.nn.buildNetwork(specs, 6, stream);
            testCase.assertEqual(string(problem), "");
            testCase.verifyEqual(net.OutputShape, [3 2]);
            Y = patworks.internal.nn.forwardPass(net, [1 2 3 4 5 6; 7 8 9 10 11 12]);
            testCase.verifyEqual(Y(:, :, 1), [1 4; 2 5; 3 6]);
            testCase.verifyEqual(Y(:, :, 2), [7 10; 8 11; 9 12]);
            both = {struct('Type', "unflatten", 'Shape', [3 2]), struct('Type', "flatten")};
            net = patworks.internal.nn.buildNetwork(both, 6, stream);
            X = randn(stream, 4, 6);
            testCase.verifyEqual(patworks.internal.nn.forwardPass(net, X), X);
        end

        function newLayerGradientsMatchCentralDifferences(testCase)
            conv = @(filters, kernelSize) struct('Type', "conv1d", 'NumFilters', filters, ...
                'KernelSize', kernelSize, 'Stride', 1, 'Dilation', 1, 'Padding', "same", 'Init', "glorot");
            dense = @(units) struct('Type', "dense", 'Units', units, 'Init', "glorot");
            resize = @(outputLength, method) struct('Type', "upsample1d", 'OutputLength', outputLength, ...
                'Method', method);
            cases = {
                {resize(7, "linear")}, [3 2], 3
                {resize(6, "nearest")}, [3 2], 3
                {resize(11, "linear"), conv(2, 3)}, [4 2], 3
                {dense(6), struct('Type', "unflatten", 'Shape', [3 2]), resize(7, "linear"), conv(1, 3), ...
                    struct('Type', "flatten"), dense(2)}, 4, 3
                {dense(3), struct('Type', "unflatten", 'Shape', [3 1]), resize(5, "nearest"), ...
                    struct('Type', "flatten")}, 2, 1
                {dense(6), struct('Type', "unflatten", 'Shape', [3 2]), struct('Type', "batchnorm"), ...
                    struct('Type', "activation", 'Function', "tanh"), resize(6, "linear"), ...
                    struct('Type', "flatten")}, 4, 4};
            for k = 1:size(cases, 1)
                ConvAutoencoderTest.verifyGradients(testCase, cases{k, 1}, cases{k, 2}, cases{k, 3}, ...
                    false, sprintf('case %d', k));
            end
        end

        function autoencoderLossGradientsMatchCentralDifferences(testCase)
            % The complete loss mean((f(X) - X).^2) of the network that
            % ConvAutoencoder trains, with respect to a handful of entries
            % of every parameter (weights, biases, batch-normalisation
            % scale and shift). Smooth activations and average pooling keep
            % central differences exact to O(h^2).
            %          p  filters kernels pools upsampling dense latent activation batchNorm dropout
            configs = {13, [3 2], [5 3], 2, "linear", 4, 2, "tanh", false, 0
                13, [3 2], [5 3], 2, "nearest", 4, 2, "tanh", false, 0
                11, [2 3], [3 4], [2 3], "linear", zeros(1, 0), 2, "elu", false, 0
                11, [2 3], [3 4], [2 3], "nearest", 5, 3, "sigmoid", true, 0.3
                9, 2, 3, 1, "linear", 4, 2, "tanh", true, 0
                17, [2 2 2], 3, [2 1 2], "linear", zeros(1, 0), 1, "tanh", false, 0};
            for k = 1:size(configs, 1)
                c = configs(k, :);
                specs = patworks.internal.nn.convAutoencoderSpecs(c{1}, c{2}, c{3}, c{4}, "average", ...
                    c{5}, c{6}, c{7}, c{8}, c{9}, c{10});
                ConvAutoencoderTest.verifyGradients(testCase, specs, [c{1} 1], 5, true, sprintf('config %d', k));
            end
        end

        function reconstructionHasTheInputWidthForAnyWidth(testCase)
            % Engine: pools of 2 and 4 need 8 variables; every width from
            % there on is reconstructed with its own number of variables.
            stream = RandStream('mrg32k3a', 'Seed', 24);
            for p = 8:40
                [specs, numEncoderLayers, axisLengths] = patworks.internal.nn.convAutoencoderSpecs(p, [2 3], ...
                    [5 3], [2 4], "max", "nearest", 3, 2, "relu", true, 0);
                testCase.verifyEqual(axisLengths, [p, floor(p / 2), floor(floor(p / 2) / 4)]);
                [net, problem] = patworks.internal.nn.buildNetwork(specs, [p 1], stream);
                testCase.assertEqual(string(problem), "", sprintf('p = %d', p));
                testCase.verifyEqual(net.OutputShape, p);
                testCase.verifyEqual(net.Layers{numEncoderLayers}.OutputShape, 2);
                testCase.verifySize(patworks.internal.nn.forwardPass(net, randn(stream, 3, p)), [3 p]);
            end
            [~, problem] = patworks.internal.nn.buildNetwork(patworks.internal.nn.convAutoencoderSpecs(7, ...
                [2 3], [5 3], [2 4], "max", "nearest", 3, 2, "relu", true, 0), [7 1], stream);
            testCase.verifyTrue(contains(problem, "pool size"));

            % Estimator: codes n-by-LatentDimension, reconstruction n-by-p.
            widths = [8 9 13 16 27];
            for k = 1:numel(widths)
                p = widths(k);
                X = bandSpectra(30 + k, 6, p);
                upsampling = "linear";
                pooling = "average";
                if mod(k, 2) == 0
                    upsampling = "nearest";
                    pooling = "max";
                end
                model = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=[2 3], KernelSizes=[5 3], ...
                    PoolSizes=[2 4], Pooling=pooling, Upsampling=upsampling, LatentDimension=3, MaxEpochs=1, ...
                    ValidationFraction=0, Backend="native"), X);
                label = sprintf('p = %d', p);
                testCase.verifySize(transform(model, X), [6 3], label);
                testCase.verifySize(reconstruct(model, X), [6 p], label);
                testCase.verifySize(reconstructionError(model, X), [6 1], label);
                testCase.verifySize(model.CalibrationError, [6 1], label);
                testCase.verifyEqual(model.AxisLengths, [p, floor(p / 2), floor(floor(p / 2) / 4)], label);
                testCase.verifyEqual(model.NumFeaturesIn, p, label);
                testCase.verifyEqual(model.NumFeaturesOut, 3, label);
                testCase.verifyEqual(model.getFeatureNamesOut(), ["latent1" "latent2" "latent3"], label);
                testCase.verifyEqual(model.Network.InputShape, [p 1], label);
            end
            % PoolSizes=1 leaves pooling and resizing out; one variable is enough.
            single = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=3, PoolSizes=1, ...
                DenseSizes=3, MaxEpochs=1, ValidationFraction=0, Backend="native"), bandSpectra(40, 6, 5));
            resizes = cellfun(@(layer) any(layer.Type == ["upsample1d", "avgpool1d", "maxpool1d"]), ...
                single.Network.Layers);
            testCase.verifyFalse(any(resizes));
            testCase.verifySize(reconstruct(single, bandSpectra(41, 4, 5)), [4 5]);
        end

        function trainingReducesTheReconstructionError(testCase)
            % Two bands of random height: two latent codes describe the
            % spectra up to the noise. Thresholds: a numpy port of the
            % model (tools/reference_conv_autoencoder.py, 30 seeds) ends
            % between 0.012 and 0.017 of the mean-spectrum error, the last
            % epoch's loss at 0.013-0.018 of the first, and spectra with an
            % extra band at more than 60 times the error of ordinary ones.
            n = 60;
            X = bandSpectra(7, n, 50);
            model = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=[4 4], KernelSizes=5, ...
                PoolSizes=2, LatentDimension=2, LearningRate=0.01, MiniBatchSize=16, MaxEpochs=40, ...
                ValidationFraction=0, Backend="native"), X);
            testCase.verifyEqual(model.TerminationReason, "max-epochs");
            testCase.verifyEqual(model.NumEpochsTrained, 40);
            testCase.verifyEqual(model.BackendUsed, "native");
            testCase.verifyEqual(model.AxisLengths, [50 25 12]);
            % Scaling: centre every variable, divide all by the pooled SD.
            testCase.verifyEqual(model.XMean, mean(X, 1), AbsTol=1e-14);
            testCase.verifyEqual(model.XScale, sqrt(mean(var(X, 0, 1))) * ones(1, 50), RelTol=1e-12);
            % Reconstructing every spectrum by the mean spectrum has the
            % error mean(Z.^2) = (n-1)/n in these units; the model must be
            % far below it, and the loss must have fallen.
            Z = (X - model.XMean) ./ model.XScale;
            testCase.verifyEqual(mean(Z.^2, 'all'), (n - 1) / n, AbsTol=1e-12);
            testCase.verifyLessThan(mean(model.CalibrationError), 0.25 * (n - 1) / n);
            history = model.TrainingHistory;
            testCase.verifyLessThan(history.TrainingLoss(end), 0.25 * history.TrainingLoss(1));
            % The error is the mean squared scaled residual of reconstruct.
            reconstructed = reconstruct(model, X);
            testCase.verifyEqual(mean(((reconstructed - X) ./ model.XScale).^2, 2), ...
                model.CalibrationError, AbsTol=1e-10);
            testCase.verifyEqual(reconstructionError(model, X), model.CalibrationError, AbsTol=1e-12);
            % Decoding the codes is the second half of the same network.
            codes = transform(model, X);
            testCase.verifySize(codes, [n 2]);
            testCase.verifyEqual(inverseTransform(model, codes), reconstructed, AbsTol=1e-10);
            testCase.verifySize(inverseTransform(model, codes(1, :)), [1 50]);
            % A band the calibration spectra do not have is not reconstructed.
            inside = bandSpectra(8, 40, 50);
            unusual = bandSpectra(9, 40, 50, 0.5);
            testCase.verifyGreaterThan(mean(reconstructionError(model, unusual)), ...
                3 * mean(reconstructionError(model, inside)));
        end

        function sameSeedGivesTheSameModelAndLeavesTheGlobalStream(testCase)
            original = rng;
            testCase.addTeardown(@() rng(original));
            rng(7, 'twister');
            before = rng;
            globalStream = RandStream.getGlobalStream();
            globalState = globalStream.State;
            X = bandSpectra(12, 24, 21);
            template = patworks.decomposition.ConvAutoencoder(ConvFilters=[2 2], KernelSizes=3, PoolSizes=2, ...
                DenseSizes=4, Dropout=0.2, BatchNorm=true, Denoising=0.1, MaxEpochs=4, Seed=5, Backend="native");
            untouched = template;
            first = fit(template, X);
            second = fit(template, X);
            testCase.verifyEqual(second.Network, first.Network);
            testCase.verifyEqual(second.TrainingHistory, first.TrainingHistory);
            testCase.verifyEqual(transform(second, X), transform(first, X));
            testCase.verifyEqual(nnz(first.ValidationRows), 2);   % round(0.1*24)
            other = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=[2 2], KernelSizes=3, PoolSizes=2, ...
                DenseSizes=4, Dropout=0.2, BatchNorm=true, Denoising=0.1, MaxEpochs=4, Seed=6, Backend="native"), X);
            testCase.verifyNotEqual(other.Network.Layers{1}.Params.W, first.Network.Layers{1}.Params.W);
            % fit returns a new object; the template stays as it was
            testCase.verifyTrue(isequaln(template, untouched));
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(first.IsFitted);
            testCase.verifyEmpty(template.TrainingHistory);
            testCase.verifyEmpty(template.CalibrationError);
            testCase.verifyEqual(template.NumEncoderLayers, 0);
            testCase.verifyEqual(first.NumSamples, 24);
            testCase.verifyEqual(globalStream.State, globalState);
            testCase.verifyEqual(rng, before);
        end

        function denoisingChangesTheTrainingInputOnly(testCase)
            % One epoch with one mini-batch of all rows: the recorded loss
            % must be mean((f(Z + noise) - Z).^2) at the initial weights,
            % with the documented streams of the training loop (weights
            % substream 1, row order substream 3, noise substream 4 of
            % Seed). The target is the clean spectrum.
            X = bandSpectra(13, 12, 20);
            template = patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=3, PoolSizes=2, ...
                Denoising=0.5, MaxEpochs=1, MiniBatchSize=12, ValidationFraction=0, Seed=11, Backend="native");
            model = fit(template, X);
            Z = (X - model.XMean) ./ model.XScale;
            specs = patworks.internal.nn.convAutoencoderSpecs(20, 2, 3, 2, "average", "linear", ...
                zeros(1, 0), 2, "tanh", false, 0);
            stream = RandStream('mrg32k3a', 'Seed', 11);
            stream.Substream = 1;
            [initial, problem] = patworks.internal.nn.buildNetwork(specs, [20 1], stream);
            testCase.assertEqual(string(problem), "");
            stream = RandStream('mrg32k3a', 'Seed', 11);
            stream.Substream = 3;
            order = randperm(stream, 12);
            stream = RandStream('mrg32k3a', 'Seed', 11);
            stream.Substream = 4;
            noisy = Z(order, :) + 0.5 * randn(stream, 12, 20);
            expected = mean((patworks.internal.nn.forwardPass(initial, noisy, true) - Z(order, :)).^2, 'all');
            recorded = model.TrainingHistory.TrainingLoss;
            testCase.verifyEqual(recorded, expected, RelTol=1e-10);
            % ... and not the loss of a clean input or of a noisy target.
            % (numpy port, 200 seeds: the noisy-target loss differs by 4.7 % or more.)
            cleanInput = mean((patworks.internal.nn.forwardPass(initial, Z(order, :), true) - Z(order, :)).^2, 'all');
            noisyTarget = mean((patworks.internal.nn.forwardPass(initial, noisy, true) - noisy).^2, 'all');
            testCase.verifyGreaterThan(abs(recorded - cleanInput), 1e-8 * expected);
            testCase.verifyGreaterThan(abs(recorded - noisyTarget), 1e-3 * expected);
            % Noise is a training device: scaling is unchanged and
            % transform, reconstruct and the error are noise-free.
            plain = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=3, PoolSizes=2, ...
                MaxEpochs=1, MiniBatchSize=12, ValidationFraction=0, Seed=11, Backend="native"), X);
            testCase.verifyEqual(model.Denoising, 0.5);
            testCase.verifyEqual(model.XMean, plain.XMean);
            testCase.verifyEqual(model.XScale, plain.XScale);
            testCase.verifyEqual(plain.TrainingHistory.TrainingLoss, cleanInput, RelTol=1e-10);
            testCase.verifyEqual(mean(((reconstruct(model, X) - X) ./ model.XScale).^2, 2), ...
                reconstructionError(model, X), AbsTol=1e-10);
        end

        function spectralDataRoundTrip(testCase)
            X = bandSpectra(14, 20, 30);
            d = patworks.SpectralData(X, Axis=linspace(1000, 2000, 30));
            template = patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=5, PoolSizes=3, ...
                MaxEpochs=3, Backend="native");
            fromData = fit(template, d);
            fromMatrix = fit(template, X);
            testCase.verifyEqual(fromData.Network, fromMatrix.Network);
            codes = transform(fromData, d);
            testCase.verifyTrue(isnumeric(codes));
            testCase.verifyEqual(codes, transform(fromMatrix, X));
            out = reconstruct(fromData, d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.Axis, d.Axis);
            testCase.verifyEqual(out.X, reconstruct(fromMatrix, X), AbsTol=1e-12);
            testCase.verifyEqual(reconstructionError(fromData, d), reconstructionError(fromMatrix, X));
            [fitCodes, fitted] = fitTransform(template, d);
            testCase.verifyEqual(fitCodes, codes);
            testCase.verifyEqual(fitted.Network, fromData.Network);
        end

        function worksAsAPipelineStep(testCase)
            X = bandSpectra(15, 30, 24);
            y = X(:, 7) + 2 * X(:, 17);
            encoder = patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=5, PoolSizes=2, ...
                MaxEpochs=5, ValidationFraction=0, Backend="native");
            pipeline = fit(patworks.Pipeline({encoder, patworks.regression.PLS(NumComponents=1)}), X, y);
            [codes, fitted] = fitTransform(encoder, X);
            expected = predict(fit(patworks.regression.PLS(NumComponents=1), codes, y), transform(fitted, X));
            testCase.verifyEqual(predict(pipeline, X), expected, AbsTol=1e-10);
        end

        function invalidInputsRaiseDocumentedIdentifiers(testCase)
            X = bandSpectra(16, 10, 16);
            quick = {'ConvFilters', 2, 'KernelSizes', 3, 'MaxEpochs', 1, 'Backend', "native"};
            testCase.verifyError(@() patworks.decomposition.ConvAutoencoder(ConvFilters=[2 2 2], KernelSizes=[3 3]), ...
                'patworks:decomposition:Architecture');
            testCase.verifyError(@() patworks.decomposition.ConvAutoencoder(ConvFilters=[2 2], PoolSizes=[2 2 2]), ...
                'patworks:decomposition:Architecture');
            testCase.verifyError(@() patworks.decomposition.ConvAutoencoder(Patience=2.5), ...
                'patworks:decomposition:Patience');
            testCase.verifyError(@() patworks.decomposition.ConvAutoencoder(Upsampling="cubic"), ...
                'MATLAB:validators:mustBeMember');
            % fewer variables than prod(PoolSizes) = 8
            few = patworks.decomposition.ConvAutoencoder(ConvFilters=[2 2], KernelSizes=3, PoolSizes=[2 4], ...
                MaxEpochs=1, ValidationFraction=0, Backend="native");
            testCase.verifyError(@() fit(few, X(:, 1:7)), 'patworks:decomposition:Architecture');
            enough = fit(few, X(:, 1:8));
            testCase.verifyEqual(enough.AxisLengths, [8 4 1]);
            testCase.verifyError(@() fit(patworks.decomposition.ConvAutoencoder(quick{:}), X(1, :)), ...
                'patworks:decomposition:TooFewSamples');
            testCase.verifyError(@() fit(patworks.decomposition.ConvAutoencoder(quick{:}, ...
                ValidationFraction=0.9), X(1:3, :)), 'patworks:decomposition:ValidationFraction');
            template = patworks.decomposition.ConvAutoencoder(quick{:}, ValidationFraction=0);
            testCase.verifyError(@() transform(template, X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() reconstruct(template, X), 'patworks:estimator:NotFitted');
            testCase.verifyError(@() inverseTransform(template, [0 0]), 'patworks:estimator:NotFitted');
            model = fit(template, X);
            testCase.verifyError(@() transform(model, X(:, 1:15)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() reconstructionError(model, X(:, 1:15)), 'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() inverseTransform(model, [0 0 0]), 'patworks:decomposition:ScoreSize');
        end

        function divergedTrainingWarns(testCase)
            % Plain gradient steps with an absurd learning rate overflow
            % within a few updates; fit must report it, not fail.
            X = bandSpectra(17, 20, 12);
            template = patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=3, PoolSizes=2, ...
                Optimizer="sgdm", LearningRate=1e30, MiniBatchSize=4, MaxEpochs=5, ValidationFraction=0, ...
                Backend="native");
            model = testCase.verifyWarning(@() fit(template, X), 'patworks:decomposition:Diverged');
            testCase.verifyEqual(model.TerminationReason, "diverged");
            testCase.verifyLessThan(model.NumEpochsTrained, 5);
        end

        function shapeProblemsOfTheNewLayersAreReported(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 1);
            [~, problem] = patworks.internal.nn.buildNetwork( ...
                {struct('Type', "unflatten", 'Shape', [3 2])}, 5, stream);
            testCase.verifyTrue(contains(problem, "needs 6 features"));
            [~, problem] = patworks.internal.nn.buildNetwork( ...
                {struct('Type', "unflatten", 'Shape', [3 2])}, [3 2], stream);
            testCase.verifyTrue(contains(problem, "needs 6 features"));
            [~, problem] = patworks.internal.nn.buildNetwork( ...
                {struct('Type', "upsample1d", 'OutputLength', 4)}, 3, stream);
            testCase.verifyTrue(contains(problem, "axis"));
            % Method defaults to linear interpolation
            net = patworks.internal.nn.buildNetwork({struct('Type', "upsample1d", 'OutputLength', 5)}, [2 1], stream);
            testCase.verifyEqual(net.Layers{1}.Method, "linear");
            testCase.verifyEqual(patworks.internal.nn.forwardPass(net, [0 10]), ...
                reshape([0 1 5 9 10], 5, 1), AbsTol=1e-12);
        end

        function backendDltWithoutToolboxIsAClearError(testCase)
            testCase.assumeFalse(patworks.internal.nn.dltAvailable(), ...
                'Deep Learning Toolbox is available; the error cannot occur.');
            X = bandSpectra(18, 10, 16);
            testCase.verifyError(@() fit(patworks.decomposition.ConvAutoencoder(Backend="dlt"), X), ...
                'patworks:decomposition:BackendUnavailable');
            auto = fit(patworks.decomposition.ConvAutoencoder(ConvFilters=2, KernelSizes=3, MaxEpochs=1), X);
            testCase.verifyEqual(auto.BackendUsed, "native");
        end

        function dltBackendMatchesNative(testCase)
            testCase.assumeTrue(patworks.internal.nn.dltAvailable(), ...
                'Deep Learning Toolbox is not installed and licensed.');
            testCase.assumeFalse(canUseGPU(), ...
                'A usable GPU makes the dlt backend nondeterministic; parity is checked on the CPU only.');
            X = bandSpectra(19, 30, 27);
            options = {'ConvFilters', [3 2], 'KernelSizes', [5 3], 'PoolSizes', [2 3], 'DenseSizes', 4, ...
                'Dropout', 0.2, 'BatchNorm', true, 'MaxEpochs', 4};
            for upsampling = ["linear", "nearest"]
                native = fit(patworks.decomposition.ConvAutoencoder(options{:}, Upsampling=upsampling, ...
                    Backend="native"), X);
                dlt = fit(patworks.decomposition.ConvAutoencoder(options{:}, Upsampling=upsampling, ...
                    Backend="dlt"), X);
                testCase.verifyEqual(dlt.BackendUsed, "dlt");
                testCase.verifyEqual(reconstruct(dlt, X), reconstruct(native, X), upsampling, ...
                    RelTol=1e-6, AbsTol=1e-6);
            end
        end
    end

    methods (Static)
        function verifyGradients(testCase, specs, inputShape, numRows, autoencoder, label)
            % Analytic gradients of a scalar loss against central
            % differences (h = 1e-5, double precision). AUTOENCODER true:
            % the loss is mean((f(X) - X).^2) and up to six randomly chosen
            % entries of every parameter are checked. Otherwise the loss
            % is sum(f(X) .* R) with a fixed random R, and the gradient
            % with respect to every input value is checked as well.
            % A group passes when norm(analytic - numeric) is at most
            % 1e-5*(norm(analytic) + norm(numeric)) + 1e-7*max(1, |loss|);
            % the absolute part covers gradients that are exactly zero
            % (a bias in front of batch normalisation). In the numpy port
            % the differences were below 6e-9 with losses of order 1.
            stream = RandStream('mrg32k3a', 'Seed', 2);
            [net, problem] = patworks.internal.nn.buildNetwork(specs, inputShape, stream);
            testCase.assertEqual(string(problem), "", label);
            list = patworks.internal.nn.parameterList(net);
            for i = 1:numel(list)
                current = net.Layers{list(i).Layer}.Params.(list(i).Name);
                net.Layers{list(i).Layer}.Params.(list(i).Name) = current + 0.3 * randn(stream, size(current));
            end
            X = randn(stream, numRows, prod(inputShape));
            masks = patworks.internal.nn.drawMasks(net, numRows, stream);
            [Y, ~, caches] = patworks.internal.nn.forwardPass(net, X, true, masks);
            if autoencoder
                lossOf = @(output) patworks.internal.nn.lossValue("mse", output, X, [], 1);
            else
                R = randn(stream, size(Y));
                lossOf = @(output) projectionLoss(output, R);
            end
            [loss, dY] = lossOf(Y);
            [dX, grads] = patworks.internal.nn.backwardPass(net, caches, dY);
            objective = @(candidate, inputs) lossOf(patworks.internal.nn.forwardPass(candidate, inputs, true, masks));
            h = 1e-5;
            allowance = 1e-7 * max(1, abs(loss));
            if ~autoencoder
                numeric = zeros(size(X));
                for i = 1:numel(X)
                    up = X;
                    up(i) = up(i) + h;
                    down = X;
                    down(i) = down(i) - h;
                    numeric(i) = (objective(net, up) - objective(net, down)) / (2 * h);
                end
                testCase.verifyLessThanOrEqual(norm(dX(:) - numeric(:)), ...
                    1e-5 * (norm(dX(:)) + norm(numeric(:))) + allowance, label + " input");
                testCase.verifyGreaterThan(norm(dX(:)), 0, label + " input");
            end
            for i = 1:numel(list)
                k = list(i).Layer;
                name = list(i).Name;
                current = net.Layers{k}.Params.(name);
                entries = randperm(stream, numel(current), min(6, numel(current)));
                numeric = zeros(1, numel(entries));
                for e = 1:numel(entries)
                    up = net;
                    up.Layers{k}.Params.(name)(entries(e)) = current(entries(e)) + h;
                    down = net;
                    down.Layers{k}.Params.(name)(entries(e)) = current(entries(e)) - h;
                    numeric(e) = (objective(up, X) - objective(down, X)) / (2 * h);
                end
                whole = grads{k}.(name);
                analytic = reshape(whole(entries), 1, []);
                testCase.verifyLessThanOrEqual(norm(analytic - numeric), ...
                    1e-5 * (norm(analytic) + norm(numeric)) + allowance, ...
                    sprintf('%s layer %d (%s) %s', label, k, net.Layers{k}.Type, name));
            end
        end
    end
end

function [loss, dY] = projectionLoss(Y, R)
    loss = sum(Y .* R, 'all');
    dY = R;
end

function X = bandSpectra(seed, n, p, extra)
    % Two Gaussian bands of random height on p points plus noise; EXTRA
    % adds a third band in the middle (a component the others do not have).
    if nargin < 4
        extra = 0;
    end
    stream = RandStream('mrg32k3a', 'Seed', seed);
    positions = linspace(0, 1, p);
    band = @(centre) exp(-0.5 * ((positions - centre) / 0.05).^2);
    X = (0.5 + rand(stream, n, 1)) .* band(0.3) + (0.5 + rand(stream, n, 1)) .* band(0.7) + ...
        extra * band(0.5) + 0.01 * randn(stream, n, p);
end

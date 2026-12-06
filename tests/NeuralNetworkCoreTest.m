classdef NeuralNetworkCoreTest < matlab.unittest.TestCase
    %NeuralNetworkCoreTest - Layers, losses and optimisers of the native network core
    %   Finite-difference gradient checks of every layer type and loss
    %   (+patworks/+internal/+nn), convolution against a direct loop, batch
    %   normalisation and Adam against their formulas, and reproducible,
    %   global-RNG-free training.

    properties (Constant)
        Tolerance = 1e-6 % Largest relative error of an analytic gradient
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function denseAndActivationGradients(testCase)
            testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError({denseSpec(3)}, 5, 4, true), ...
                testCase.Tolerance);
            for name = ["relu", "leakyrelu", "elu", "tanh", "sigmoid", "linear"]
                specs = {denseSpec(4), struct('Type', "activation", 'Function', name)};
                testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError(specs, 3, 4, true), ...
                    testCase.Tolerance, name);
            end
        end

        function softmaxAndDropoutGradients(testCase)
            testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                {struct('Type', "softmax")}, 4, 4, true), testCase.Tolerance);
            testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                {denseSpec(4), struct('Type', "dropout", 'Rate', 0.5)}, 3, 4, true), testCase.Tolerance);
        end

        function batchNormalisationGradients(testCase)
            for training = [true false]
                testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                    {denseSpec(4), struct('Type', "batchnorm")}, 3, 6, training), testCase.Tolerance);
                testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                    {convSpec(3, 3, 1, 1, "same"), struct('Type', "batchnorm")}, [9 2], 3, training), ...
                    testCase.Tolerance);
            end
        end

        function convolutionGradients(testCase)
            for padding = ["same", "valid"]
                for stride = [1 2]
                    for dilation = [1 2]
                        specs = {convSpec(3, 4, stride, dilation, padding)};
                        testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError(specs, [11 2], 3, true), ...
                            testCase.Tolerance, sprintf('%s stride %d dilation %d', padding, stride, dilation));
                    end
                end
            end
        end

        function poolingFlattenAndGlobalPoolingGradients(testCase)
            cases = {
                {convSpec(2, 3, 1, 1, "same"), struct('Type', "maxpool1d", 'PoolSize', 2)}, [9 1]
                {convSpec(2, 3, 1, 1, "same"), struct('Type', "maxpool1d", 'PoolSize', 3, 'Stride', 2)}, [10 1]
                {struct('Type', "avgpool1d", 'PoolSize', 3, 'Stride', 2)}, [10 2]
                {struct('Type', "globalavgpool1d"), denseSpec(2)}, [7 3]
                {struct('Type', "flatten"), denseSpec(2)}, [7 3]};
            for k = 1:size(cases, 1)
                testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError(cases{k, 1}, cases{k, 2}, 3, true), ...
                    testCase.Tolerance, sprintf('case %d', k));
            end
            % one sample and one filter keep their singleton dimensions right
            testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                {convSpec(2, 3, 1, 1, "same"), struct('Type', "flatten"), denseSpec(2)}, [7 3], 1, true), ...
                testCase.Tolerance);
            testCase.verifyLessThan(NeuralNetworkCoreTest.gradientError( ...
                {convSpec(1, 3, 1, 1, "same"), struct('Type', "flatten"), denseSpec(1)}, [7 1], 2, true), ...
                testCase.Tolerance);
        end

        function lossGradients(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 3);
            weights = rand(stream, 5, 1) + 0.5;
            for kind = ["mse", "huber", "crossentropy"]
                Yhat = 2 * randn(stream, 5, 3);
                if kind == "crossentropy"
                    T = full(sparse((1:5).', randi(stream, 3, 5, 1), 1, 5, 3));
                else
                    T = randn(stream, 5, 3);
                end
                for w = {[], weights}
                    [~, analytic] = patworks.internal.nn.lossValue(kind, Yhat, T, w{1}, 1);
                    finiteDifference = zeros(size(Yhat));
                    h = 1e-6;
                    for i = 1:numel(Yhat)
                        up = Yhat;
                        up(i) = up(i) + h;
                        down = Yhat;
                        down(i) = down(i) - h;
                        finiteDifference(i) = (patworks.internal.nn.lossValue(kind, up, T, w{1}, 1) - ...
                            patworks.internal.nn.lossValue(kind, down, T, w{1}, 1)) / (2 * h);
                    end
                    testCase.verifyLessThan(relativeError(analytic, finiteDifference), testCase.Tolerance, kind);
                end
            end
        end

        function lossValuesMatchDefinitions(testCase)
            Yhat = [0.5 -2; 3 1];
            T = [0 0; 1 1];
            testCase.verifyEqual(patworks.internal.nn.lossValue("mse", Yhat, T, [], 1), ...
                mean((Yhat - T).^2, 'all'), AbsTol=1e-15);
            % Huber with delta 1: r^2/2 inside, |r|-1/2 outside
            r = Yhat - T;
            h = 0.5 * r.^2;
            h(abs(r) > 1) = abs(r(abs(r) > 1)) - 0.5;
            testCase.verifyEqual(patworks.internal.nn.lossValue("huber", Yhat, T, [], 1), ...
                mean(h, 'all'), AbsTol=1e-15);
            onehot = [1 0; 0 1];
            p = exp(Yhat) ./ sum(exp(Yhat), 2);
            testCase.verifyEqual(patworks.internal.nn.lossValue("crossentropy", Yhat, onehot, [2; 1], 1), ...
                -(2 * log(p(1, 1)) + log(p(2, 2))) / 3, AbsTol=1e-14);
        end

        function convolutionMatchesDirectLoop(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 7);
            X = randn(stream, 11, 2, 3);
            W = randn(stream, 4, 2, 3);
            b = randn(stream, 1, 3);
            settings = {"same", 1, 1; "valid", 2, 2; "same", 2, 2; "valid", 1, 1};
            for s = 1:size(settings, 1)
                [padding, stride, dilation] = settings{s, :};
                [outputLength, padLeft, padRight] = patworks.internal.nn.conv1dGeometry(11, 4, stride, dilation, padding);
                Y = patworks.internal.nn.conv1dForward(X, W, b, stride, dilation, padLeft, padRight);
                padded = cat(1, zeros(padLeft, 2, 3), X, zeros(padRight, 2, 3));
                expected = zeros(outputLength, 3, 3);
                for n = 1:3
                    for f = 1:3
                        for t = 1:outputLength
                            total = b(f);
                            for k = 1:4
                                for c = 1:2
                                    total = total + W(k, c, f) * padded((t - 1) * stride + (k - 1) * dilation + 1, c, n);
                                end
                            end
                            expected(t, f, n) = total;
                        end
                    end
                end
                testCase.verifyEqual(Y, expected, sprintf('%s stride %d dilation %d', padding, stride, dilation), AbsTol=1e-12);
            end
            % "same" keeps ceil(L/stride) positions, the odd padding zero on the right
            [outputLength, padLeft, padRight] = patworks.internal.nn.conv1dGeometry(10, 4, 1, 1, "same");
            testCase.verifyEqual([outputLength, padLeft, padRight], [10 1 2]);
        end

        function batchNormInferenceEqualsFormula(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 11);
            [net, problem] = patworks.internal.nn.buildNetwork({struct('Type', "batchnorm")}, 3, stream);
            testCase.assertEqual(problem, "");
            gamma = [0.5 2 -1];
            beta = [1 0 -3];
            mu = [0.1 -2 4];
            variance = [0.25 4 1];
            net.Layers{1}.Params.Gamma = gamma;
            net.Layers{1}.Params.Beta = beta;
            net.Layers{1}.State.Mean = mu;
            net.Layers{1}.State.Variance = variance;
            X = randn(stream, 6, 3);
            expected = gamma .* (X - mu) ./ sqrt(variance + 1e-5) + beta;
            testCase.verifyEqual(patworks.internal.nn.forwardPass(net, X), expected, AbsTol=1e-13);
            % training mode normalises with the batch mean and 1/m variance
            Y = patworks.internal.nn.forwardPass(net, X, true);
            Z = (X - mean(X, 1)) ./ sqrt(var(X, 1, 1) + 1e-5);
            testCase.verifyEqual(Y, gamma .* Z + beta, AbsTol=1e-13);
        end

        function optimisersMatchPublishedUpdates(testCase)
            net = struct('InputShape', 1, 'Layers', {{struct('Type', "dense", 'Params', struct('W', 1))}}, ...
                'OutputShape', 1);
            list = struct('Layer', 1, 'Name', "W", 'Decay', 1);
            grads = {struct('W', 0.5)};
            % Adam, step 1 (Kingma & Ba 2015): m = 0.05, v = 0.00025, bias-corrected
            % mhat = 0.5, vhat = 0.25; w = 1 - 0.1*0.5/(0.5 + 1e-8)
            settings = struct('Optimizer', "adam", 'WeightDecay', 0);
            [updated, state] = patworks.internal.nn.optimizerStep(net, grads, [], list, settings, 0.1);
            testCase.verifyEqual(updated.Layers{1}.Params.W, 1 - 0.1 * 0.5 / (0.5 + 1e-8), AbsTol=1e-15);
            testCase.verifyEqual(state.M{1}, 0.05, AbsTol=1e-15);
            testCase.verifyEqual(state.V{1}, 0.00025, AbsTol=1e-15);
            % step 2 with g = -0.2
            [updated, state] = patworks.internal.nn.optimizerStep(updated, {struct('W', -0.2)}, state, list, settings, 0.1);
            m = 0.9 * 0.05 + 0.1 * -0.2;
            v = 0.999 * 0.00025 + 0.001 * 0.04;
            w = (1 - 0.1 * 0.5 / (0.5 + 1e-8)) - 0.1 * (m / (1 - 0.9^2)) / (sqrt(v / (1 - 0.999^2)) + 1e-8);
            testCase.verifyEqual(updated.Layers{1}.Params.W, w, AbsTol=1e-14);
            testCase.verifyEqual(state.Step, 2);
            % Adam with L2 adds lambda*w to the gradient
            settings.WeightDecay = 0.1;
            updated = patworks.internal.nn.optimizerStep(net, grads, [], list, settings, 0.1);
            g = 0.5 + 0.1;
            testCase.verifyEqual(updated.Layers{1}.Params.W, 1 - 0.1 * g / (g + 1e-8), AbsTol=1e-15);
            % AdamW decays the weight outside the moments (Loshchilov & Hutter 2019)
            settings.Optimizer = "adamw";
            updated = patworks.internal.nn.optimizerStep(net, grads, [], list, settings, 0.1);
            testCase.verifyEqual(updated.Layers{1}.Params.W, 1 - 0.1 * (0.5 / (0.5 + 1e-8) + 0.1 * 1), AbsTol=1e-15);
            % SGD with momentum: m = g + lambda*w, w = w - lr*m; then m = 0.9*m + g
            settings.Optimizer = "sgdm";
            [updated, state] = patworks.internal.nn.optimizerStep(net, grads, [], list, settings, 0.1);
            testCase.verifyEqual(updated.Layers{1}.Params.W, 1 - 0.1 * 0.6, AbsTol=1e-15);
            updated = patworks.internal.nn.optimizerStep(updated, grads, state, list, settings, 0.1);
            testCase.verifyEqual(updated.Layers{1}.Params.W, 0.94 - 0.1 * (0.9 * 0.6 + 0.5 + 0.1 * 0.94), AbsTol=1e-15);
            % biases (Decay = 0) are never decayed
            list.Decay = 0;
            settings.Optimizer = "adamw";
            updated = patworks.internal.nn.optimizerStep(net, grads, [], list, settings, 0.1);
            testCase.verifyEqual(updated.Layers{1}.Params.W, 1 - 0.1 * 0.5 / (0.5 + 1e-8), AbsTol=1e-15);
        end

        function trainingIsSeededAndLeavesGlobalStreamAlone(testCase)
            original = rng;
            testCase.addTeardown(@() rng(original));
            rng(42, 'twister');
            before = rng;
            globalStream = RandStream.getGlobalStream();
            globalState = globalStream.State;
            stream = RandStream('mrg32k3a', 'Seed', 5);
            X = randn(stream, 40, 3);
            T = sin(X(:, 1)) + X(:, 2);
            specs = [patworks.internal.nn.denseBlocks(8, "tanh", true, 0.2), {denseSpec(1)}];
            settings = NeuralNetworkCoreTest.trainingSettings(9);
            validation = false(40, 1);
            validation(1:6) = true;
            first = NeuralNetworkCoreTest.trainOnce(specs, X, T, validation, settings);
            second = NeuralNetworkCoreTest.trainOnce(specs, X, T, validation, settings);
            testCase.verifyEqual(second.Layers, first.Layers);
            settings.Seed = 10;
            other = NeuralNetworkCoreTest.trainOnce(specs, X, T, validation, settings);
            testCase.verifyNotEqual(other.Layers{1}.Params.W, first.Layers{1}.Params.W);
            testCase.verifyEqual(globalStream.State, globalState);
            testCase.verifyEqual(rng, before);
        end

        function fullBatchTrainingIgnoresTheShuffle(testCase)
            % The mini-batches of an epoch are a seeded permutation; with one
            % batch of all rows the order cannot matter, so the same initial
            % weights give the same model whatever the shuffling seed.
            stream = RandStream('mrg32k3a', 'Seed', 6);
            X = randn(stream, 20, 2);
            T = X(:, 1).^2;
            specs = {denseSpec(5), struct('Type', "activation", 'Function', "tanh"), denseSpec(1)};
            [net, ~] = patworks.internal.nn.buildNetwork(specs, 2, RandStream('mrg32k3a', 'Seed', 1));
            settings = NeuralNetworkCoreTest.trainingSettings(1);
            settings.MiniBatchSize = 20;
            a = patworks.internal.nn.trainLoop(net, X, T, false(20, 1), settings);
            settings.Seed = 2;
            b = patworks.internal.nn.trainLoop(net, X, T, false(20, 1), settings);
            testCase.verifyEqual(b.Layers{3}.Params.W, a.Layers{3}.Params.W, AbsTol=1e-10);
        end

        function earlyStoppingKeepsTheBestEpoch(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 8);
            X = randn(stream, 40, 5);
            T = X(:, 1) + 0.5 * randn(stream, 40, 1);
            specs = [patworks.internal.nn.denseBlocks([64 64], "relu", false, 0), {denseSpec(1)}];
            [net, ~] = patworks.internal.nn.buildNetwork(specs, 5, RandStream('mrg32k3a', 'Seed', 1));
            settings = NeuralNetworkCoreTest.trainingSettings(3);
            settings.MaxEpochs = 300;
            settings.MiniBatchSize = 8;
            settings.LearningRate = 0.01;
            settings.WeightDecay = 0;
            settings.Patience = 5;
            validation = false(40, 1);
            validation(1:12) = true;
            [trained, history, info] = patworks.internal.nn.trainLoop(net, X, T, validation, settings);
            testCase.verifyEqual(info.TerminationReason, "early-stopping");
            [best, bestEpoch] = min(history.ValidationLoss);
            testCase.verifyEqual(info.BestEpoch, bestEpoch);
            testCase.verifyEqual(height(history), bestEpoch + settings.Patience);
            prediction = patworks.internal.nn.forwardPass(trained, X(validation, :));
            testCase.verifyEqual(mean((prediction - T(validation)).^2), best, RelTol=1e-12);
        end

        function shapeProblemsAreReported(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 1);
            [~, problem] = patworks.internal.nn.buildNetwork({convSpec(2, 15, 1, 1, "valid")}, [10 1], stream);
            testCase.verifyTrue(contains(problem, "too few"));
            [~, problem] = patworks.internal.nn.buildNetwork({struct('Type', "maxpool1d", 'PoolSize', 4)}, [3 1], stream);
            testCase.verifyTrue(contains(problem, "pool size"));
            [~, problem] = patworks.internal.nn.buildNetwork({denseSpec(2)}, [10 1], stream);
            testCase.verifyTrue(strlength(problem) > 0);
        end
    end

    methods (Static)
        function value = gradientError(specs, inputShape, numRows, training)
            % Relative error of all analytic gradients (input and parameters,
            % concatenated) against central differences, for the scalar
            % loss sum(Y .* R) with a fixed random R.
            stream = RandStream('mrg32k3a', 'Seed', 2);
            [net, problem] = patworks.internal.nn.buildNetwork(specs, inputShape, stream);
            assert(problem == "", 'patworks:test:Shape', '%s', problem);
            for k = 1:numel(net.Layers)
                names = string(fieldnames(net.Layers{k}.Params)).';
                for name = names
                    current = net.Layers{k}.Params.(name);
                    net.Layers{k}.Params.(name) = current + 0.3 * randn(stream, size(current));
                end
                if net.Layers{k}.Type == "batchnorm"
                    C = numel(net.Layers{k}.State.Mean);
                    net.Layers{k}.State.Mean = randn(stream, 1, C);
                    net.Layers{k}.State.Variance = rand(stream, 1, C) + 0.5;
                end
            end
            X = randn(stream, numRows, prod(inputShape));
            masks = patworks.internal.nn.drawMasks(net, numRows, stream);
            [Y, ~, caches] = patworks.internal.nn.forwardPass(net, X, training, masks);
            R = randn(stream, size(Y));
            objective = @(candidate, inputs) sum(patworks.internal.nn.forwardPass( ...
                candidate, inputs, training, masks) .* R, 'all');
            [dX, grads] = patworks.internal.nn.backwardPass(net, caches, R);
            h = 1e-6;
            finiteDifference = zeros(size(X));
            for i = 1:numel(X)
                up = X;
                up(i) = up(i) + h;
                down = X;
                down(i) = down(i) - h;
                finiteDifference(i) = (objective(net, up) - objective(net, down)) / (2 * h);
            end
            analyticAll = dX(:);
            numericAll = finiteDifference(:);
            for k = 1:numel(net.Layers)
                names = string(fieldnames(net.Layers{k}.Params)).';
                for name = names
                    current = net.Layers{k}.Params.(name);
                    numericParam = zeros(size(current));
                    for i = 1:numel(current)
                        up = net;
                        up.Layers{k}.Params.(name)(i) = current(i) + h;
                        down = net;
                        down.Layers{k}.Params.(name)(i) = current(i) - h;
                        numericParam(i) = (objective(up, X) - objective(down, X)) / (2 * h);
                    end
                    analyticAll = [analyticAll; reshape(grads{k}.(name), [], 1)]; %#ok<AGROW>
                    numericAll = [numericAll; numericParam(:)]; %#ok<AGROW>
                end
            end
            value = relativeError(analyticAll, numericAll);
        end

        function settings = trainingSettings(seed)
            settings = struct('Loss', "mse", 'Delta', 1, 'SampleWeights', [], 'Noise', 0, ...
                'Optimizer', "adam", 'WeightDecay', 1e-4, 'LearningRate', 0.01, ...
                'LearningRateSchedule', "constant", 'LearningRateDropFactor', 0.5, ...
                'LearningRateDropPeriod', 50, 'MaxEpochs', 15, 'MiniBatchSize', 8, ...
                'Patience', 20, 'Backend', "native", 'UseGPU', false, 'Seed', seed, 'Verbose', false);
        end

        function net = trainOnce(specs, X, T, validation, settings)
            stream = RandStream('mrg32k3a', 'Seed', settings.Seed);
            stream.Substream = 1;
            [net, ~] = patworks.internal.nn.buildNetwork(specs, size(X, 2), stream);
            net = patworks.internal.nn.trainLoop(net, X, T, validation, settings);
        end
    end
end

function spec = denseSpec(units)
    spec = struct('Type', "dense", 'Units', units, 'Init', "glorot");
end

function spec = convSpec(filters, kernelSize, stride, dilation, padding)
    spec = struct('Type', "conv1d", 'NumFilters', filters, 'KernelSize', kernelSize, ...
        'Stride', stride, 'Dilation', dilation, 'Padding', padding, 'Init', "he");
end

function value = relativeError(a, b)
    value = norm(a(:) - b(:)) / max(norm(a(:)) + norm(b(:)), realmin);
end

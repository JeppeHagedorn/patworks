classdef (Abstract) NetworkModel
    %NetworkModel - Training options and fitted state shared by the neural networks
    %   Mixin of patworks.regression.MLP, patworks.regression.CNN1D,
    %   patworks.classification.MLP, patworks.classification.CNN1D,
    %   patworks.decomposition.Autoencoder and
    %   patworks.decomposition.ConvAutoencoder. It stores the training options
    %   (set by each constructor's arguments block through
    %   applyTrainingOptions), scales the inputs, holds out validation rows,
    %   chooses the backend, trains the network (patworks.internal.nn.trainLoop)
    %   and records the result. axisHint words the note the convolutional
    %   models add to their architecture error when a pipeline hands them
    %   scores instead of spectra. It raises no errors itself: problems are
    %   returned to the public class, which raises them under its own
    %   namespace.

    properties (SetAccess = protected)
        Activation = "relu" % Hidden-layer activation
        Dropout = 0 % Dropout rate after hidden dense layers
        BatchNorm = false % Batch normalisation before activations
        Optimizer = "adam" % "adam", "adamw" or "sgdm"
        LearningRate = 1e-3 % Initial learning rate
        LearningRateSchedule = "constant" % "constant", "step" or "cosine"
        LearningRateDropFactor = 0.5 % Factor of the step schedule
        LearningRateDropPeriod = 50 % Epochs between steps of the step schedule
        MaxEpochs = 200 % Most passes over the training rows
        MiniBatchSize = 32 % Rows per parameter update
        WeightDecay = 1e-4 % L2 (adam, sgdm) or decoupled (adamw) weight decay
        ValidationFraction = 0.1 % Share of rows held out for early stopping
        Patience = 20 % Epochs without improvement before stopping
        Scale = true % Standardise the inputs
        Seed = 2300 % Seed of initialisation, split, shuffling and dropout
        Backend = "auto" % "auto", "native" or "dlt"
        Verbose = false % Print the loss of every epoch
        Network = struct() % Trained network (layer structs with weights)
        TrainingHistory = table() % Epoch, TrainingLoss, ValidationLoss, LearningRate
        NumEpochsTrained = 0 % Epochs run
        BestEpoch = 0 % Epoch whose weights are kept
        TerminationReason = "" % "max-epochs", "early-stopping" or "diverged"
        BackendUsed = "" % "native", "dlt" or "dlt-gpu"
        ValidationRows = false(0, 1) % Calibration rows held out for early stopping
        XMean = [] % Input centre, 1-by-p
        XScale = [] % Input scale, 1-by-p
    end

    methods (Access = protected)
        function obj = applyTrainingOptions(obj, options)
            % Copy the shared constructor options (validated by the caller).
            obj.Activation = lower(string(options.Activation));
            obj.Dropout = double(options.Dropout);
            obj.BatchNorm = logical(options.BatchNorm);
            obj.Optimizer = lower(string(options.Optimizer));
            obj.LearningRate = double(options.LearningRate);
            obj.LearningRateSchedule = lower(string(options.LearningRateSchedule));
            obj.LearningRateDropFactor = double(options.LearningRateDropFactor);
            obj.LearningRateDropPeriod = double(options.LearningRateDropPeriod);
            obj.MaxEpochs = double(options.MaxEpochs);
            obj.MiniBatchSize = double(options.MiniBatchSize);
            obj.WeightDecay = double(options.WeightDecay);
            obj.ValidationFraction = double(options.ValidationFraction);
            obj.Patience = double(options.Patience);
            obj.Scale = logical(options.Scale);
            obj.Seed = double(options.Seed);
            obj.Backend = lower(string(options.Backend));
            obj.Verbose = logical(options.Verbose);
        end

        function [backend, available, reason] = chooseBackend(obj)
            % "auto" uses Deep Learning Toolbox when it is installed and licensed.
            available = true;
            reason = "";
            backend = "native";
            if obj.Backend == "dlt"
                [available, reason] = patworks.internal.nn.dltAvailable();
                backend = "dlt";
            elseif obj.Backend == "auto" && patworks.internal.nn.dltAvailable()
                backend = "dlt";
            end
        end

        function hint = axisHint(~, metadata)
            % Sentence added to the architecture error of a convolutional
            % model when the metadata it was fitted with has named features
            % and no spectral axis: what a PCA, PLS, PLSDA or autoencoder
            % step of a Pipeline hands on (it removes XAxis and sets
            % FeatureNames). "" otherwise.
            hint = "";
            named = isfield(metadata, 'FeatureNames') && ~isempty(metadata.FeatureNames);
            hasAxis = isfield(metadata, 'XAxis') && ~isempty(metadata.XAxis);
            if named && ~hasAxis
                names = reshape(string(metadata.FeatureNames), 1, []);
                hint = sprintf([' The %d input variables are named features without a ' ...
                    'spectral axis (%s, ...). If they are PCA or PLS scores: a convolutional ' ...
                    'network needs spectra in axis order, so give it the spectra themselves ' ...
                    'and use an MLP or a kernel model on scores.'], numel(names), names(1));
            end
        end

        function [Z, obj] = fitScaling(obj, X, pooled)
            % Centre and scale X. POOLED true divides every variable by one
            % pooled SD (keeps the relative size of bands for convolutions).
            p = size(X, 2);
            obj.XMean = zeros(1, p);
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XMean = mean(X, 1);
                spread = std(X, 0, 1);
                if pooled
                    pooledSD = sqrt(mean(spread.^2));
                    if ~(pooledSD > 0)
                        pooledSD = 1;
                    end
                    obj.XScale = pooledSD * ones(1, p);
                else
                    spread(~(spread > 0)) = 1;
                    obj.XScale = spread;
                end
            end
            Z = obj.scaleInput(X);
        end

        function Z = scaleInput(obj, X)
            Z = (X - obj.XMean) ./ obj.XScale;
        end

        function [rows, ok] = holdOut(obj, n, codes)
            % Validation rows (substream 2 of Seed); stratified by CODES
            % when given. OK is false when fewer than two training rows or
            % no validation row would remain.
            rows = false(n, 1);
            ok = true;
            fraction = obj.ValidationFraction;
            if fraction <= 0
                return
            end
            stream = RandStream('mrg32k3a', 'Seed', obj.Seed);
            stream.Substream = 2;
            if isempty(codes)
                held = max(1, round(fraction * n));
                if n - held >= 2
                    rows(randperm(stream, n, held)) = true;
                end
            else
                codes = codes(:);
                for c = 1:max(codes)
                    members = find(codes == c);
                    held = round(fraction * numel(members));
                    if held > 0 && held < numel(members)
                        rows(members(randperm(stream, numel(members), held))) = true;
                    end
                end
                if ~any(rows) && n >= 3
                    rows(randperm(stream, n, 1)) = true;
                end
            end
            ok = any(rows) && nnz(~rows) >= 2;
        end

        function [obj, problem, info] = trainNetwork(obj, specs, inputShape, Z, T, validation, backend, extra)
            % Initialise (substream 1 of Seed) and train; record the result.
            % EXTRA has Loss, Delta, SampleWeights and Noise.
            stream = RandStream('mrg32k3a', 'Seed', obj.Seed);
            stream.Substream = 1;
            info = struct();
            [net, problem] = patworks.internal.nn.buildNetwork(specs, inputShape, stream);
            if strlength(problem) > 0
                return
            end
            useGPU = backend == "dlt" && canUseGPU();
            settings = struct('Loss', extra.Loss, 'Delta', extra.Delta, ...
                'SampleWeights', extra.SampleWeights, 'Noise', extra.Noise, ...
                'Optimizer', obj.Optimizer, 'WeightDecay', obj.WeightDecay, ...
                'LearningRate', obj.LearningRate, 'LearningRateSchedule', obj.LearningRateSchedule, ...
                'LearningRateDropFactor', obj.LearningRateDropFactor, ...
                'LearningRateDropPeriod', obj.LearningRateDropPeriod, ...
                'MaxEpochs', obj.MaxEpochs, 'MiniBatchSize', obj.MiniBatchSize, ...
                'Patience', obj.Patience, 'Backend', backend, 'UseGPU', useGPU, ...
                'Seed', obj.Seed, 'Verbose', obj.Verbose);
            [net, history, info] = patworks.internal.nn.trainLoop(net, Z, T, validation, settings);
            obj.Network = net;
            obj.TrainingHistory = history;
            obj.NumEpochsTrained = info.NumEpochs;
            obj.BestEpoch = info.BestEpoch;
            obj.TerminationReason = info.TerminationReason;
            obj.BackendUsed = backend;
            if useGPU
                obj.BackendUsed = "dlt-gpu";
            end
            obj.ValidationRows = validation;
        end

        function Y = networkOutput(obj, Z)
            Y = patworks.internal.nn.predictRows(obj.Network, Z);
        end
    end
end

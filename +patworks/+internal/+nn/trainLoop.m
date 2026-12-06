function [net, history, info] = trainLoop(net, X, T, validation, settings)
    %trainLoop - Mini-batch training with early stopping on held-out rows
    %   [NET,HISTORY,INFO] = trainLoop(NET,X,T,VALIDATION,SETTINGS) trains the
    %   network NET (buildNetwork) on the rows of X (inputs) and T (targets)
    %   that VALIDATION (logical, one per row) does not mark, and monitors
    %   the loss on the marked rows. SETTINGS fields:
    %       Loss, Delta          - lossValue kind and Huber DELTA
    %       SampleWeights        - N-by-1 weights or []
    %       Optimizer, WeightDecay - see optimizerStep
    %       LearningRate, LearningRateSchedule ("constant", "step",
    %       "cosine"), LearningRateDropFactor, LearningRateDropPeriod
    %       MaxEpochs, MiniBatchSize, Patience
    %       Noise                - SD of Gaussian input noise (denoising)
    %       Backend              - "native" or "dlt"; UseGPU (dlt only)
    %       Seed, Verbose
    %
    %   Every epoch shuffles the training rows (substream 3 of an mrg32k3a
    %   stream seeded with Seed) and walks through them in mini-batches of
    %   MiniBatchSize rows (a last batch of one row joins the previous one).
    %   Dropout masks and input noise come from substream 4, drawn before
    %   each forward pass. The global random stream is not used.
    %
    %   With validation rows the network of the epoch with the smallest
    %   validation loss is returned (ties: the earliest), and training stops
    %   after Patience epochs without improvement. Without validation rows
    %   the last network is returned. A non-finite training loss stops
    %   training and returns the last network with a finite loss.
    %
    %   HISTORY is a table with Epoch, TrainingLoss (mean mini-batch loss,
    %   with dropout and noise), ValidationLoss (inference mode; NaN
    %   without validation rows) and LearningRate. INFO has NumEpochs,
    %   BestEpoch, TerminationReason ("max-epochs", "early-stopping",
    %   "diverged"), Diverged and BestValidationLoss.
    validation = logical(validation(:));
    trainRows = find(~validation);
    validationRows = find(validation);
    hasValidation = ~isempty(validationRows);
    weights = settings.SampleWeights;
    Xtrain = X(trainRows, :);
    Ttrain = T(trainRows, :);
    Wtrain = [];
    Wvalidation = [];
    if ~isempty(weights)
        Wtrain = weights(trainRows);
        Wvalidation = weights(validationRows);
    end
    Xvalidation = X(validationRows, :);
    Tvalidation = T(validationRows, :);

    shuffleStream = RandStream('mrg32k3a', 'Seed', settings.Seed);
    shuffleStream.Substream = 3;
    noiseStream = RandStream('mrg32k3a', 'Seed', settings.Seed);
    noiseStream.Substream = 4;

    list = patworks.internal.nn.parameterList(net);
    useDlt = settings.Backend == "dlt";
    optimizer = [];
    nTrain = numel(trainRows);
    batchSize = min(settings.MiniBatchSize, nTrain);
    epochs = settings.MaxEpochs;
    trainingLoss = NaN(epochs, 1);
    validationLoss = NaN(epochs, 1);
    rates = NaN(epochs, 1);
    bestNet = net;
    bestLoss = Inf;
    bestEpoch = 0;
    stale = 0;
    completed = 0;
    reason = "max-epochs";
    diverged = false;

    for epoch = 1:epochs
        rate = scheduledRate(settings, epoch);
        permutation = randperm(shuffleStream, nTrain);
        starts = 1:batchSize:nTrain;
        stops = [starts(2:end) - 1, nTrain];
        if numel(starts) > 1 && stops(end) == starts(end)
            starts(end) = [];
            stops(end - 1) = [];
        end
        total = 0;
        for b = 1:numel(starts)
            rows = permutation(starts(b):stops(b));
            Xb = Xtrain(rows, :);
            Tb = Ttrain(rows, :);
            Wb = [];
            if ~isempty(Wtrain)
                Wb = Wtrain(rows);
            end
            if settings.Noise > 0
                Xb = Xb + settings.Noise * randn(noiseStream, size(Xb));
            end
            masks = patworks.internal.nn.drawMasks(net, numel(rows), noiseStream);
            if useDlt
                [loss, grads, stats] = patworks.internal.nn.dltGradients(net, list, Xb, Tb, Wb, masks, settings);
            else
                [Yb, stats, caches] = patworks.internal.nn.forwardPass(net, Xb, true, masks);
                [loss, dY] = patworks.internal.nn.lossValue(settings.Loss, Yb, Tb, Wb, settings.Delta);
                [~, grads] = patworks.internal.nn.backwardPass(net, caches, dY);
            end
            if ~isfinite(loss)
                diverged = true;
                break
            end
            net = updateNormalisation(net, stats);
            [net, optimizer] = patworks.internal.nn.optimizerStep(net, grads, optimizer, list, settings, rate);
            total = total + loss * numel(rows);
        end
        if diverged
            break
        end
        completed = epoch;
        rates(epoch) = rate;
        trainingLoss(epoch) = total / nTrain;
        if hasValidation
            prediction = patworks.internal.nn.predictRows(net, Xvalidation);
            validationLoss(epoch) = patworks.internal.nn.lossValue(settings.Loss, prediction, ...
                Tvalidation, Wvalidation, settings.Delta);
        end
        if settings.Verbose
            fprintf('Epoch %4d  training loss %.5g  validation loss %.5g  learning rate %.3g\n', ...
                epoch, trainingLoss(epoch), validationLoss(epoch), rate);
        end
        if ~isfinite(trainingLoss(epoch)) || (hasValidation && ~isfinite(validationLoss(epoch)))
            diverged = true;
            break
        end
        if hasValidation
            if validationLoss(epoch) < bestLoss
                bestLoss = validationLoss(epoch);
                bestNet = net;
                bestEpoch = epoch;
                stale = 0;
            else
                stale = stale + 1;
                if stale >= settings.Patience
                    reason = "early-stopping";
                    break
                end
            end
        else
            bestNet = net;
            bestEpoch = epoch;
        end
    end
    if diverged
        reason = "diverged";
    end
    net = bestNet;
    history = table((1:completed).', trainingLoss(1:completed), validationLoss(1:completed), ...
        rates(1:completed), 'VariableNames', {'Epoch', 'TrainingLoss', 'ValidationLoss', 'LearningRate'});
    info = struct('NumEpochs', completed, 'BestEpoch', bestEpoch, 'TerminationReason', reason, ...
        'Diverged', diverged, 'BestValidationLoss', bestLoss);
end

function rate = scheduledRate(settings, epoch)
    rate = settings.LearningRate;
    switch settings.LearningRateSchedule
        case "step"
            rate = rate * settings.LearningRateDropFactor ^ floor((epoch - 1) / settings.LearningRateDropPeriod);
        case "cosine"
            rate = rate * 0.5 * (1 + cos(pi * (epoch - 1) / settings.MaxEpochs));
    end
end

function net = updateNormalisation(net, stats)
    % Running statistics: (1-momentum)*running + momentum*batch, with the
    % unbiased batch variance m/(m-1)*var.
    for k = 1:numel(stats)
        if isempty(stats{k})
            continue
        end
        layer = net.Layers{k};
        m = stats{k}.Count;
        momentum = layer.Momentum;
        unbiased = stats{k}.Variance * (m / max(m - 1, 1));
        layer.State.Mean = (1 - momentum) * layer.State.Mean + momentum * stats{k}.Mean;
        layer.State.Variance = (1 - momentum) * layer.State.Variance + momentum * unbiased;
        net.Layers{k} = layer;
    end
end

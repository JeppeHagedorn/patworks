classdef CNN1D < patworks.classification.internal.NativeClassifierBase & patworks.internal.nn.NetworkModel
    %CNN1D - Classify spectra with a 1-D convolutional neural network
    %   OBJ = patworks.classification.CNN1D() creates an unfitted 1-D
    %   convolutional neural network (CNN) with a softmax output; FITTED =
    %   fit(OBJ,X,LABELS) (or fit(OBJ,D) for SpectralData D with a class
    %   column) trains it on the cross-entropy loss with early stopping on
    %   a stratified held-out share of the calibration rows.
    %   predict(FITTED,XNEW) returns the most probable class and
    %   predictProba the class probabilities. The network learns local band
    %   shapes along the spectral axis (Acquarelli et al. 2017). Use it when
    %   you have many spectra per class (hundreds or more); CNNs need far
    %   more samples than PLSDA, and with tens of spectra per class PLSDA or
    %   SVMDA usually classify as well or better. Compare them on the same
    %   crossValidate folds; spectral augmentation (patworks.augmentation)
    %   of the training folds can help.
    %
    %   Default network: two convolution blocks of 8 and 16 filters of size
    %   15, each with batch normalisation, relu and max pooling by 4; one
    %   dense layer of 32 units with dropout 0.2; a softmax output.
    %
    %   Options:
    %       ConvFilters       - filters per convolution block ([8 16]); the
    %                           number of entries is the number of blocks
    %       KernelSizes       - filter length per block, in variables (15);
    %                           one value for all blocks or one per block
    %       PoolSizes         - pooling size and stride per block (4); 1
    %                           leaves pooling out
    %       Pooling           - "max" (default) or "average"
    %       GlobalPooling     - average each filter over the axis instead of
    %                           flattening (false)
    %       DenseSizes        - units of the dense layers after the
    %                           convolutions (32); [] for none
    %       Activation        - "relu" (default), "leakyrelu", "elu",
    %                           "tanh", "sigmoid" or "linear"
    %       ClassWeights      - [] (equal), "balanced" (inverse class
    %                           frequency) or one positive weight per class
    %                           in sorted class order; weights the loss
    %       Dropout           - dropout rate after each dense layer (0.2)
    %       BatchNorm         - batch normalisation before each activation
    %                           (true)
    %       Optimizer         - "adam" (default), "adamw" or "sgdm"
    %       LearningRate      - initial learning rate (1e-3)
    %       LearningRateSchedule - "constant" (default), "step" or "cosine"
    %       LearningRateDropFactor - factor of the step schedule (0.5)
    %       LearningRateDropPeriod - epochs between steps (50)
    %       MaxEpochs         - most passes over the training rows (200)
    %       MiniBatchSize     - rows per update (32)
    %       WeightDecay       - L2 penalty on the weights (1e-4); decoupled
    %                           decay with Optimizer="adamw"
    %       ValidationFraction - share of each class held out for early
    %                           stopping (0.1); 0 keeps the last weights
    %       Patience          - epochs without a better validation loss
    %                           before stopping (20); Inf never stops early
    %       Scale             - centre every variable and divide all by one
    %                           pooled SD (true)
    %       Seed              - seed of weights, split, shuffling and
    %                           dropout (2300)
    %       Backend           - "auto" (default: Deep Learning Toolbox when
    %                           installed and licensed, else native),
    %                           "native" or "dlt"
    %       Verbose           - print the losses of every epoch (false)
    %
    %   Properties (after fit):
    %       Classes           - sorted class labels
    %       Network           - trained network (plain structs; predict
    %                           needs no toolbox)
    %       TrainingHistory   - table: Epoch, TrainingLoss, ValidationLoss
    %                           (cross-entropy), LearningRate
    %       NumEpochsTrained, BestEpoch, TerminationReason, ValidationRows,
    %       BackendUsed, XMean, XScale, FittedClassWeights
    %
    %   Methods: predict (labels), predictProba (softmax probabilities),
    %   score(FITTED,X,LABELS,SampleWeights=W) (accuracy). Methods take
    %   SpectralData or a matrix; fit and predict take Metadata=M from a
    %   pipeline and ignore it.
    %
    %   Notes:
    %       Variables must be in axis order with equal spacing; too many
    %       blocks or too large pools for the number of variables raise
    %       patworks:classification:Architecture.
    %       The same Seed and options give the same model; the global random
    %       state is not touched. Backend="dlt" gives the same model up to
    %       rounding.
    %       References: Acquarelli et al. (2017) Anal. Chim. Acta 954, 22-31;
    %       Cui & Fearn (2018) Chemom. Intell. Lab. Syst. 182, 9-20.
    %       Guide: docs/MODELS.md (neural networks).
    %
    %   Example:
    %       [X, labels, info] = patworks.datasets.loadCoffee(Output="matrix");
    %       d = patworks.SpectralData(X, Axis=info.Axis, Samples=table(labels, 'VariableNames', {'Class'}));
    %       model = fit(patworks.classification.CNN1D(MaxEpochs=30, Backend="native"), d);
    %       fprintf("Calibration accuracy %.3f (judge it by cross-validation)\n", score(model, d));
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.MLP, patworks.regression.CNN1D,
    %   patworks.classification.PLSDA, patworks.classification.SVMDA

    properties (SetAccess = private)
        ConvFilters = [8 16] % Filters per convolution block
        KernelSizes = 15 % Filter length per block
        PoolSizes = 4 % Pooling size per block
        Pooling = "max" % "max" or "average"
        GlobalPooling = false % Global average pooling instead of flatten
        DenseSizes = 32 % Units of the dense layers
        ClassWeights = [] % [], "balanced" or weights per class
        FittedClassWeights = [] % Weight of each class in the loss
    end

    methods
        function obj = CNN1D(options)
            arguments
                options.ConvFilters (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = [8 16]
                options.KernelSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = 15
                options.PoolSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = 4
                options.Pooling {mustBeTextScalar, mustBeMember(options.Pooling, ["max", "average"])} = "max"
                options.GlobalPooling (1,1) {mustBeA(options.GlobalPooling, 'logical')} = false
                options.DenseSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 32
                options.Activation {mustBeTextScalar, mustBeMember(options.Activation, ["relu", "leakyrelu", "elu", "tanh", "sigmoid", "linear"])} = "relu"
                options.ClassWeights {mustBeClassWeights(options.ClassWeights)} = []
                options.Dropout (1,1) {mustBeNumeric, mustBeReal, mustBeNonnegative, mustBeLessThan(options.Dropout, 1)} = 0.2
                options.BatchNorm (1,1) {mustBeA(options.BatchNorm, 'logical')} = true
                options.Optimizer {mustBeTextScalar, mustBeMember(options.Optimizer, ["adam", "adamw", "sgdm"])} = "adam"
                options.LearningRate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-3
                options.LearningRateSchedule {mustBeTextScalar, mustBeMember(options.LearningRateSchedule, ["constant", "step", "cosine"])} = "constant"
                options.LearningRateDropFactor (1,1) {mustBeNumeric, mustBeReal, mustBePositive, mustBeLessThanOrEqual(options.LearningRateDropFactor, 1)} = 0.5
                options.LearningRateDropPeriod (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 50
                options.MaxEpochs (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 200
                options.MiniBatchSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 32
                options.WeightDecay (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 1e-4
                options.ValidationFraction (1,1) {mustBeNumeric, mustBeReal, mustBeNonnegative, mustBeLessThan(options.ValidationFraction, 1)} = 0.1
                options.Patience (1,1) {mustBeNumeric, mustBeReal, mustBePositive, mustBeWholeOrInf(options.Patience)} = 20
                options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = true
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.Backend {mustBeTextScalar, mustBeMember(options.Backend, ["auto", "native", "dlt"])} = "auto"
                options.Verbose (1,1) {mustBeA(options.Verbose, 'logical')} = false
            end
            blocks = numel(options.ConvFilters);
            if ~any(numel(options.KernelSizes) == [1, blocks]) || ~any(numel(options.PoolSizes) == [1, blocks])
                error('patworks:classification:Architecture', ...
                    'KernelSizes and PoolSizes need one value or one per convolution block (%d).', blocks);
            end
            obj = obj.applyTrainingOptions(options);
            obj.ConvFilters = double(options.ConvFilters);
            obj.KernelSizes = double(options.KernelSizes);
            obj.PoolSizes = double(options.PoolSizes);
            obj.Pooling = string(options.Pooling);
            obj.GlobalPooling = options.GlobalPooling;
            obj.DenseSizes = double(options.DenseSizes);
            obj.ClassWeights = normaliseClassWeights(options.ClassWeights);
        end

        function obj = fit(obj, X, y, options)
            %FIT - Train the network on the labelled calibration spectra
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [backend, available, reason] = obj.chooseBackend();
            if ~available
                error('patworks:classification:BackendUnavailable', '%s', reason);
            end
            [obj, X, codes] = obj.beginFit(X, y);
            n = size(X, 1);
            K = numel(obj.Classes);
            if K < 2
                error('patworks:classification:TooFewClasses', 'The calibration rows need at least two classes.');
            end
            [obj.FittedClassWeights, weights] = classWeights(obj.ClassWeights, codes, K);
            [Z, obj] = obj.fitScaling(X, true);
            T = full(sparse((1:n).', codes, 1, n, K));
            [validation, ok] = obj.holdOut(n, codes);
            if ~ok
                error('patworks:classification:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            specs = patworks.internal.nn.cnnSpecs(obj.ConvFilters, obj.KernelSizes, obj.PoolSizes, ...
                obj.Pooling, obj.GlobalPooling, obj.DenseSizes, obj.Activation, obj.BatchNorm, ...
                obj.Dropout, K);
            extra = struct('Loss', "crossentropy", 'Delta', 1, 'SampleWeights', weights, 'Noise', 0);
            [obj, problem] = obj.trainNetwork(specs, [size(X, 2), 1], Z, T, validation, backend, extra);
            if strlength(problem) > 0
                error('patworks:classification:Architecture', '%s%s', problem, ...
                    obj.axisHint(options.Metadata));
            end
            if obj.TerminationReason == "diverged"
                warning('patworks:classification:Diverged', ['Training stopped at epoch %d: the loss ' ...
                    'was not finite. Lower LearningRate.'], obj.NumEpochsTrained + 1);
            end
            obj.IsFitted = true;
        end
    end

    methods (Access = protected)
        function probabilities = classProbabilities(obj, X)
            probabilities = patworks.internal.nn.softmaxRows(obj.networkOutput(obj.scaleInput(X)));
        end
    end
end

function [perClass, perSample] = classWeights(setting, codes, K)
    %classWeights - Class weights of the loss and the matching row weights
    counts = accumarray(codes, 1, [K, 1]).';
    if isempty(setting)
        perClass = ones(1, K);
        perSample = [];
        return
    end
    if isstring(setting)
        perClass = numel(codes) ./ (K * counts);
    else
        if numel(setting) ~= K
            error('patworks:classification:ClassWeights', ...
                'ClassWeights needs one weight per class (%d), in sorted class order.', K);
        end
        perClass = reshape(setting, 1, []);
    end
    perSample = perClass(codes).';
end

function value = normaliseClassWeights(value)
    if ischar(value) || isstring(value)
        value = "balanced";
    elseif ~isempty(value)
        value = double(reshape(value, 1, []));
    else
        value = [];
    end
end

function mustBeClassWeights(value)
    %mustBeClassWeights - [], "balanced" or positive finite weights
    isEmptyNumeric = isnumeric(value) && isempty(value);
    isWeights = isnumeric(value) && isreal(value) && isvector(value) && ...
        all(isfinite(value) & value > 0);
    isBalanced = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        string(value) == "balanced";
    if ~(isEmptyNumeric || isWeights || isBalanced)
        error('patworks:classification:ClassWeights', ...
            'ClassWeights must be empty, "balanced" or one positive weight per class.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - A positive integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:classification:Patience', 'Patience must be a positive integer or Inf.');
    end
end

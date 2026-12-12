classdef MLP < patworks.classification.internal.NativeClassifierBase & patworks.internal.nn.NetworkModel
    %MLP - Classify samples with a multilayer perceptron (neural network)
    %   OBJ = patworks.classification.MLP(HiddenLayerSizes=H) creates an
    %   unfitted fully connected neural network with a softmax output;
    %   FITTED = fit(OBJ,X,LABELS) (or fit(OBJ,D) for SpectralData D with a
    %   class column) standardises X and trains the network on the
    %   cross-entropy loss by mini-batch gradient descent, with early
    %   stopping on a stratified held-out share of the calibration rows.
    %   predict(FITTED,XNEW) returns the most probable class and
    %   predictProba the class probabilities. Use it for nonlinear class
    %   boundaries when you have hundreds of samples or more, preferably on
    %   a few inputs (PCA or PLS scores). With tens of spectra per class
    %   PLSDA or SVMDA are usually as good and easier to validate; compare
    %   them on the same crossValidate folds.
    %
    %   Options:
    %       HiddenLayerSizes  - units per hidden layer (32); [64 32] gives
    %                           two layers, [] multinomial logistic regression
    %       Activation        - "relu" (default), "leakyrelu", "elu",
    %                           "tanh", "sigmoid" or "linear"
    %       ClassWeights      - [] (equal), "balanced" (inverse class
    %                           frequency) or one positive weight per class
    %                           in sorted class order; weights the loss
    %       Dropout           - dropout rate after each hidden layer (0)
    %       BatchNorm         - batch normalisation before each activation
    %                           (false)
    %       Optimizer         - "adam" (default), "adamw" or "sgdm"
    %                           (momentum 0.9)
    %       LearningRate      - initial learning rate (1e-3)
    %       LearningRateSchedule - "constant" (default), "step" or "cosine"
    %       LearningRateDropFactor - factor of the step schedule (0.5)
    %       LearningRateDropPeriod - epochs between steps (50)
    %       MaxEpochs         - most passes over the training rows (200)
    %       MiniBatchSize     - rows per update (32)
    %       WeightDecay       - L2 penalty on the weights (1e-4); decoupled
    %                           decay with Optimizer="adamw"
    %       ValidationFraction - share of each class held out for early
    %                           stopping (0.1); 0 trains MaxEpochs epochs
    %                           and keeps the last weights
    %       Patience          - epochs without a better validation loss
    %                           before stopping (20); Inf never stops early
    %       Scale             - autoscale the variables (true)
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
    %       BackendUsed, XMean, XScale
    %       FittedClassWeights - weight of each class used in the loss
    %
    %   Methods: predict (labels), predictProba (softmax probabilities, one
    %   column per class), score(FITTED,X,LABELS,SampleWeights=W)
    %   (accuracy). Methods take SpectralData or a matrix; fit and predict
    %   take Metadata=M from a pipeline and ignore it. With SpectralData D
    %   and no LABELS, fit and score take the labels from D.classLabels().
    %
    %   Notes:
    %       The same Seed and options give the same model; the global
    %       random state is not touched. Backend="dlt" gives the same model
    %       up to rounding (gradients by dlgradient, same native optimiser).
    %       Probabilities of a network are often overconfident; check them
    %       on test samples before using them as risks.
    %       Guide: docs/MODELS.md (neural networks).
    %
    %   References:
    %       Rumelhart, D.E., Hinton, G.E. and Williams, R.J. (1986). Learning
    %         representations by back-propagating errors. Nature 323, 533-536.
    %       Kingma, D.P. and Ba, J. (2015). Adam: a method for stochastic
    %         optimization. ICLR 2015.
    %       Loshchilov, I. and Hutter, F. (2019). Decoupled weight decay
    %         regularization. ICLR 2019 (AdamW).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.MLP(HiddenLayerSizes=8, MaxEpochs=100, ...
    %           LearningRate=0.01, Backend="native"), d);
    %       p = predictProba(model, d);
    %       fprintf("Accuracy %.3f, mean top probability %.2f\n", score(model, d), mean(max(p, [], 2)));
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.CNN1D, patworks.regression.MLP,
    %   patworks.classification.PLSDA, patworks.classification.SVMDA

    properties (SetAccess = private)
        HiddenLayerSizes = 32 % Units per hidden layer
        ClassWeights = [] % [], "balanced" or weights per class
        FittedClassWeights = [] % Weight of each class in the loss
    end

    methods
        function obj = MLP(options)
            arguments
                options.HiddenLayerSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 32
                options.Activation {mustBeTextScalar, mustBeMember(options.Activation, ["relu", "leakyrelu", "elu", "tanh", "sigmoid", "linear"])} = "relu"
                options.ClassWeights {mustBeClassWeights(options.ClassWeights)} = []
                options.Dropout (1,1) {mustBeNumeric, mustBeReal, mustBeNonnegative, mustBeLessThan(options.Dropout, 1)} = 0
                options.BatchNorm (1,1) {mustBeA(options.BatchNorm, 'logical')} = false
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
            obj = obj.applyTrainingOptions(options);
            obj.HiddenLayerSizes = double(options.HiddenLayerSizes);
            obj.ClassWeights = normaliseClassWeights(options.ClassWeights);
        end

        function obj = fit(obj, X, y, options)
            %FIT - Train the network on the labelled calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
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
            [Z, obj] = obj.fitScaling(X, false);
            T = full(sparse((1:n).', codes, 1, n, K));
            [validation, ok] = obj.holdOut(n, codes);
            if ~ok
                error('patworks:classification:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            specs = [patworks.internal.nn.denseBlocks(obj.HiddenLayerSizes, obj.Activation, ...
                obj.BatchNorm, obj.Dropout), {struct('Type', "dense", 'Units', K, 'Init', "glorot")}];
            extra = struct('Loss', "crossentropy", 'Delta', 1, 'SampleWeights', weights, 'Noise', 0);
            [obj, problem] = obj.trainNetwork(specs, size(X, 2), Z, T, validation, backend, extra);
            if strlength(problem) > 0
                error('patworks:classification:Architecture', '%s', problem);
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

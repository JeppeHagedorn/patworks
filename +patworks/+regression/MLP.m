classdef MLP < patworks.regression.internal.NativeRegressorBase & patworks.internal.nn.NetworkModel
    %MLP - Predict responses with a multilayer perceptron (neural network)
    %   OBJ = patworks.regression.MLP(HiddenLayerSizes=H) creates an unfitted
    %   fully connected neural network; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D)
    %   for SpectralData D) standardises X and the responses, trains the
    %   network by mini-batch gradient descent with early stopping on a
    %   held-out share of the calibration rows, and predict(FITTED,XNEW)
    %   returns predictions in response units. Several responses are fitted
    %   together. Use it for smooth nonlinear relations when you have
    %   hundreds of samples or more, preferably on a few inputs (PCA or PLS
    %   scores, process variables). With tens of spectra PLS is almost
    %   always as good and far easier to validate; for small nonlinear sets
    %   try KernelPLS, SVR, LSSVM or GaussianProcess first. Always compare
    %   with PLS by crossValidate on the same folds.
    %
    %   Options:
    %       HiddenLayerSizes  - units per hidden layer (32); [64 32] gives
    %                           two layers, [] a linear model
    %       Activation        - "relu" (default), "leakyrelu", "elu",
    %                           "tanh", "sigmoid" or "linear"
    %       Loss              - "mse" (default) or "huber" (Huber loss with
    %                           delta 1 response SD; robust to wrong
    %                           reference values)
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
    %       ValidationFraction - share of the calibration rows held out for
    %                           early stopping (0.1); 0 trains MaxEpochs
    %                           epochs and keeps the last weights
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
    %       Network           - trained network: Layers with weights (plain
    %                           structs; predict needs no toolbox)
    %       TrainingHistory   - table: Epoch, TrainingLoss, ValidationLoss,
    %                           LearningRate (losses on standardised
    %                           responses)
    %       NumEpochsTrained, BestEpoch - epochs run, epoch whose weights
    %                           are kept (smallest validation loss)
    %       TerminationReason - "max-epochs", "early-stopping" or "diverged"
    %       ValidationRows    - calibration rows held out (logical)
    %       BackendUsed       - "native", "dlt" or "dlt-gpu"
    %       XMean, XScale, YMean, YScale - input and response scaling
    %
    %   Methods: predict, diagnostics(FITTED,X,Y), score(FITTED,X,Y) (R²);
    %   they take SpectralData or a matrix, and fit and predict take
    %   Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Results depend on Seed: initial weights (He or Glorot), the
    %       validation split, the shuffling and dropout use substreams of
    %       one mrg32k3a stream; the global random state is not touched.
    %       The same Seed and options give the same model.
    %       Backend="dlt" computes the gradients with dlgradient (on the GPU
    %       when one is usable) but the same native optimiser updates the
    %       weights, so both backends train the same model up to rounding;
    %       GPU reductions are not bit-reproducible run to run.
    %       Train inside crossValidate folds (in a Pipeline) to judge the
    %       network: the early-stopping rows come from the training fold.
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
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=5), ...
    %           patworks.regression.MLP(HiddenLayerSizes=8, MaxEpochs=150, Backend="native")}), cal);
    %       fprintf("RMSEP %.2f\n", sqrt(mean((predict(model, test) - test.Y).^2)));
    %       patworks.plot.predicted(model, cal, test);
    %
    %   See also patworks.regression.CNN1D, patworks.classification.MLP,
    %   patworks.regression.PLS, patworks.regression.KernelPLS,
    %   patworks.modelSelection.crossValidate

    properties (SetAccess = private)
        HiddenLayerSizes = 32 % Units per hidden layer
        Loss = "mse" % "mse" or "huber"
        YMean = [] % Response means
        YScale = [] % Response standard deviations
    end

    methods
        function obj = MLP(options)
            arguments
                options.HiddenLayerSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 32
                options.Activation {mustBeTextScalar, mustBeMember(options.Activation, ["relu", "leakyrelu", "elu", "tanh", "sigmoid", "linear"])} = "relu"
                options.Loss {mustBeTextScalar, mustBeMember(options.Loss, ["mse", "huber"])} = "mse"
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
            obj.Loss = string(options.Loss);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Train the network on the calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            [backend, available, reason] = obj.chooseBackend();
            if ~available
                error('patworks:regression:BackendUnavailable', '%s', reason);
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            mustBeFinite(Y);
            [Z, obj] = obj.fitScaling(X, false);
            obj.YMean = mean(Y, 1);
            obj.YScale = std(Y, 0, 1);
            obj.YScale(~(obj.YScale > 0)) = 1;
            T = (Y - obj.YMean) ./ obj.YScale;
            [validation, ok] = obj.holdOut(size(X, 1), []);
            if ~ok
                error('patworks:regression:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            specs = [patworks.internal.nn.denseBlocks(obj.HiddenLayerSizes, obj.Activation, ...
                obj.BatchNorm, obj.Dropout), ...
                {struct('Type', "dense", 'Units', size(T, 2), 'Init', "glorot")}];
            extra = struct('Loss', obj.Loss, 'Delta', 1, 'SampleWeights', [], 'Noise', 0);
            [obj, problem] = obj.trainNetwork(specs, size(X, 2), Z, T, validation, backend, extra);
            if strlength(problem) > 0
                error('patworks:regression:Architecture', '%s', problem);
            end
            if obj.TerminationReason == "diverged"
                warning('patworks:regression:Diverged', ['Training stopped at epoch %d: the loss ' ...
                    'was not finite. Lower LearningRate.'], obj.NumEpochsTrained + 1);
            end
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses of new samples
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = obj.predictorMatrix(X);
            Y = obj.networkOutput(obj.scaleInput(X)) .* obj.YScale + obj.YMean;
        end
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - A positive integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:regression:Patience', 'Patience must be a positive integer or Inf.');
    end
end

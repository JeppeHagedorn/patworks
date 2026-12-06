classdef CNN1D < patworks.regression.internal.NativeRegressorBase & patworks.internal.nn.NetworkModel
    %CNN1D - Predict responses from spectra with a 1-D convolutional network
    %   OBJ = patworks.regression.CNN1D() creates an unfitted 1-D
    %   convolutional neural network (CNN) for spectra; FITTED =
    %   fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D) trains it with early
    %   stopping on a held-out share of the calibration rows and
    %   predict(FITTED,XNEW) returns predictions in response units. The
    %   network slides small filters along the spectral axis (local band
    %   shapes, derivative-like features), pools, and maps the result to
    %   the responses through dense layers (Cui & Fearn 2018). Use it when
    %   you have many spectra (hundreds to thousands) and a nonlinear or
    %   heterogeneous relation; CNNs need far more samples than PLS, and
    %   with tens of spectra PLS usually predicts better. Compare it with
    %   PLS on the same crossValidate folds before trusting it; spectral
    %   augmentation (patworks.augmentation) of the training folds can help.
    %
    %   Default network (documented for n of about 50-1000 spectra): two
    %   convolution blocks of 8 and 16 filters of size 15, each with batch
    %   normalisation, relu and max pooling by 4; one dense layer of 32
    %   units with dropout 0.2; a linear output per response.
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
    %                           flattening (false): far fewer weights, but
    %                           band positions are lost
    %       DenseSizes        - units of the dense layers after the
    %                           convolutions (32); [] for none
    %       Activation        - "relu" (default), "leakyrelu", "elu",
    %                           "tanh", "sigmoid" or "linear"
    %       Loss              - "mse" (default) or "huber" (delta 1
    %                           response SD)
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
    %       ValidationFraction - share of the calibration rows held out for
    %                           early stopping (0.1); 0 keeps the last weights
    %       Patience          - epochs without a better validation loss
    %                           before stopping (20); Inf never stops early
    %       Scale             - centre every variable and divide all by one
    %                           pooled SD (true), keeping the relative size
    %                           of the bands
    %       Seed              - seed of weights, split, shuffling and
    %                           dropout (2300)
    %       Backend           - "auto" (default: Deep Learning Toolbox when
    %                           installed and licensed, else native),
    %                           "native" or "dlt"
    %       Verbose           - print the losses of every epoch (false)
    %
    %   Properties (after fit):
    %       Network           - trained network (plain structs; predict
    %                           needs no toolbox)
    %       TrainingHistory   - table: Epoch, TrainingLoss, ValidationLoss,
    %                           LearningRate (standardised responses)
    %       NumEpochsTrained, BestEpoch, TerminationReason, ValidationRows,
    %       BackendUsed, XMean, XScale, YMean, YScale
    %
    %   Methods: predict, diagnostics(FITTED,X,Y), score(FITTED,X,Y) (R²);
    %   they take SpectralData or a matrix, and fit and predict take
    %   Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Convolutions use "same" padding and stride 1; the variables must
    %       be in axis order with equal spacing. Too many blocks or too
    %       large pools for the number of variables raise
    %       patworks:regression:Architecture.
    %       The same Seed and options give the same model; the global random
    %       state is not touched. Backend="dlt" (dlconv, dlgradient, GPU when
    %       usable) gives the same model up to rounding.
    %       Training time grows with spectra x variables x filters; the
    %       native backend is vectorised over the mini-batch.
    %       References: Cui & Fearn (2018) Chemom. Intell. Lab. Syst. 182,
    %       9-20; Acquarelli et al. (2017) Anal. Chim. Acta 954, 22-31;
    %       Zhang et al. (2019) DeepSpectra, Anal. Chim. Acta 1058, 48-57.
    %       Guide: docs/MODELS.md (neural networks).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       cnn = fit(patworks.regression.CNN1D(MaxEpochs=40, Backend="native"), cal);
    %       pls = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       rmsep = @(m) sqrt(mean((predict(m, test) - test.Y).^2));
    %       fprintf("RMSEP CNN %.2f, PLS %.2f (40 spectra: PLS is the right model)\n", rmsep(cnn), rmsep(pls));
    %       patworks.plot.predicted(cnn, cal, test);
    %
    %   See also patworks.regression.MLP, patworks.classification.CNN1D,
    %   patworks.regression.PLS, patworks.augmentation.AddNoise,
    %   patworks.modelSelection.crossValidate

    properties (SetAccess = private)
        ConvFilters = [8 16] % Filters per convolution block
        KernelSizes = 15 % Filter length per block
        PoolSizes = 4 % Pooling size per block
        Pooling = "max" % "max" or "average"
        GlobalPooling = false % Global average pooling instead of flatten
        DenseSizes = 32 % Units of the dense layers
        Loss = "mse" % "mse" or "huber"
        YMean = [] % Response means
        YScale = [] % Response standard deviations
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
                options.Loss {mustBeTextScalar, mustBeMember(options.Loss, ["mse", "huber"])} = "mse"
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
                error('patworks:regression:Architecture', ...
                    'KernelSizes and PoolSizes need one value or one per convolution block (%d).', blocks);
            end
            obj = obj.applyTrainingOptions(options);
            obj.ConvFilters = double(options.ConvFilters);
            obj.KernelSizes = double(options.KernelSizes);
            obj.PoolSizes = double(options.PoolSizes);
            obj.Pooling = string(options.Pooling);
            obj.GlobalPooling = options.GlobalPooling;
            obj.DenseSizes = double(options.DenseSizes);
            obj.Loss = string(options.Loss);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Train the network on the calibration spectra
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [backend, available, reason] = obj.chooseBackend();
            if ~available
                error('patworks:regression:BackendUnavailable', '%s', reason);
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            mustBeFinite(Y);
            [Z, obj] = obj.fitScaling(X, true);
            obj.YMean = mean(Y, 1);
            obj.YScale = std(Y, 0, 1);
            obj.YScale(~(obj.YScale > 0)) = 1;
            T = (Y - obj.YMean) ./ obj.YScale;
            [validation, ok] = obj.holdOut(size(X, 1), []);
            if ~ok
                error('patworks:regression:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            specs = patworks.internal.nn.cnnSpecs(obj.ConvFilters, obj.KernelSizes, obj.PoolSizes, ...
                obj.Pooling, obj.GlobalPooling, obj.DenseSizes, obj.Activation, obj.BatchNorm, ...
                obj.Dropout, size(T, 2));
            extra = struct('Loss', obj.Loss, 'Delta', 1, 'SampleWeights', [], 'Noise', 0);
            [obj, problem] = obj.trainNetwork(specs, [size(X, 2), 1], Z, T, validation, backend, extra);
            if strlength(problem) > 0
                error('patworks:regression:Architecture', '%s%s', problem, ...
                    obj.axisHint(options.Metadata));
            end
            if obj.TerminationReason == "diverged"
                warning('patworks:regression:Diverged', ['Training stopped at epoch %d: the loss ' ...
                    'was not finite. Lower LearningRate.'], obj.NumEpochsTrained + 1);
            end
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Predict responses of new spectra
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

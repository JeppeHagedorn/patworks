classdef ConvAutoencoder < patworks.Transformer & patworks.internal.nn.NetworkModel
    %ConvAutoencoder - Compress spectra with a 1-D convolutional autoencoder
    %   OBJ = patworks.decomposition.ConvAutoencoder(LatentDimension=K)
    %   creates an unfitted convolutional autoencoder; FITTED = fit(OBJ,X)
    %   (or fit(OBJ,D) for SpectralData D) trains it to reproduce the
    %   calibration spectra. The encoder slides small filters along the
    %   spectral axis and pools (as patworks.regression.CNN1D), then maps
    %   the result to K linear latent codes; the decoder expands the codes,
    %   resizes the axis step by step and convolves back to the spectra.
    %   transform(FITTED,XNEW) returns the latent codes (n-by-K), reconstruct
    %   the decoded spectra and reconstructionError a per-sample error for
    %   anomaly detection. Because the filters are shared along the axis,
    %   the default model has fewer weights for long spectra than the dense
    %   patworks.decomposition.Autoencoder; like that one it is nonlinear,
    %   so a few codes can describe a change of band position that PCA
    %   spreads over many components. Use it when you have many spectra
    %   (hundreds or more) with such variation and PCA needs many
    %   components. With tens of calibration spectra PCA is the better tool:
    %   it has loadings you can read and Q residuals with an analytical
    %   limit (patworks.outliers.QResiduals). Start with PCA.
    %
    %   Default network: two encoder blocks of 8 and 16 filters of size
    %   15, tanh, average pooling by 4; a linear latent layer; a mirrored
    %   decoder that resizes by linear interpolation before each
    %   convolution and ends in one linear filter.
    %
    %   Options:
    %       LatentDimension   - number of latent units (2)
    %       ConvFilters       - filters per encoder block ([8 16]); the
    %                           number of entries is the number of blocks.
    %                           The decoder mirrors them
    %       KernelSizes       - filter length per block, in variables (15);
    %                           one value for all blocks or one per block
    %       PoolSizes         - pooling size and stride per block (4); 1
    %                           leaves pooling (and the decoder's resize)
    %                           out. X needs at least prod(PoolSizes)
    %                           variables
    %       Pooling           - "average" (default) or "max"
    %       Upsampling        - how the decoder resizes the axis before a
    %                           convolution: "linear" (default,
    %                           interpolation) or "nearest" (repeat values)
    %       DenseSizes        - units of hidden dense layers between the
    %                           convolutions and the latent units, mirrored
    %                           in the decoder ([]: none)
    %       Denoising         - SD of Gaussian noise added to the training
    %                           inputs, in scaled units (0: plain
    %                           autoencoder; e.g. 0.1 for a denoising one)
    %       Activation        - "tanh" (default), "relu", "leakyrelu",
    %                           "elu", "sigmoid" or "linear"
    %       Dropout           - dropout rate after each hidden dense layer
    %                           of DenseSizes (0)
    %       BatchNorm         - batch normalisation before each activation
    %                           (false)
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
    %                           of the bands; false keeps the spectra in
    %                           their units
    %       Seed              - seed of weights, split, shuffling, dropout
    %                           and noise (2300)
    %       Backend           - "auto" (default: Deep Learning Toolbox when
    %                           installed and licensed, else native),
    %                           "native" or "dlt"
    %       Verbose           - print the losses of every epoch (false)
    %
    %   Properties (after fit):
    %       Network           - trained network (plain structs; no toolbox
    %                           needed); layers 1..NumEncoderLayers form
    %                           the encoder
    %       AxisLengths       - positions along the axis at the input and
    %                           after each encoder block, e.g. [926 231 57]
    %       CalibrationError  - reconstruction error of each calibration row
    %       TrainingHistory   - table: Epoch, TrainingLoss, ValidationLoss
    %                           (mean squared error in scaled units),
    %                           LearningRate
    %       NumEpochsTrained, BestEpoch, TerminationReason, ValidationRows,
    %       BackendUsed, XMean, XScale
    %
    %   Methods: transform (latent codes named latent1, latent2, ...),
    %   fitTransform, reconstruct(FITTED,X) (decoded spectra, SpectralData
    %   in and out), reconstructionError(FITTED,X) (n-by-1 mean squared
    %   error over the variables, in scaled units) and
    %   inverseTransform(FITTED,CODES) (spectra decoded from n-by-K codes;
    %   inverseTransform(FITTED,transform(FITTED,X)) is reconstruct(FITTED,X)).
    %   Methods take SpectralData or a matrix and Metadata=M from a pipeline.
    %
    %   Notes:
    %       The variables must be in axis order with equal spacing.
    %       Any number of variables p >= prod(PoolSizes) works: pooling
    %       drops the positions left over when a length is not a multiple
    %       of the pool size, and each decoder stage resizes to the exact
    %       length its encoder block started from, so the reconstruction
    %       always has p variables. Fewer variables raise
    %       patworks:decomposition:Architecture.
    %       The decoder upsamples by resizing and then convolving with
    %       stride 1 (Odena et al. 2016) instead of a transposed
    %       convolution, whose kernels overlap unevenly along the axis
    %       when the kernel size is not a multiple of the stride and can
    %       leave a periodic pattern in the reconstruction.
    %       Convolutions pad with zeros ("same" padding), so the first and
    %       last KernelSizes/2 variables are reconstructed from less
    %       context.
    %       Anomaly limit: take a high quantile of the errors of spectra
    %       the model was not trained on (cross-validation or a held-out
    %       set); the calibration errors (CalibrationError) are optimistic.
    %       A denoising autoencoder (Vincent et al. 2008) learns to undo the
    %       input noise, which regularises the codes.
    %       tanh (default) starts from a reconstruction close to the mean
    %       spectrum; relu-type activations start further away (He
    %       initialisation) and usually need more epochs.
    %       The same Seed and options give the same model; the global random
    %       state is not touched. Backend="dlt" (dlconv, dlgradient, GPU when
    %       usable) gives the same model up to rounding.
    %       References: Masci et al. (2011) Proc. ICANN, LNCS 6791, 52-59;
    %       Odena, Dumoulin & Olah (2016) Distill, doi:10.23915/distill.00003;
    %       Vincent et al. (2008) Proc. ICML, 1096-1103.
    %       Guide: docs/MODELS.md (neural networks).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       cae = fit(patworks.decomposition.ConvAutoencoder(LatentDimension=2, MaxEpochs=30, ...
    %           ValidationFraction=0, Backend="native"), cal);
    %       codes = transform(cae, test);
    %       errors = reconstructionError(cae, test);
    %       fprintf("Test error %.3f vs calibration %.3f\n", mean(errors), mean(cae.CalibrationError));
    %       plot([test.X(1, :); reconstruct(cae, test.X(1, :))].');
    %
    %   See also patworks.decomposition.Autoencoder, patworks.decomposition.PCA,
    %   patworks.regression.CNN1D, patworks.outliers.QResiduals

    properties (SetAccess = private)
        LatentDimension = 2 % Latent units
        ConvFilters = [8 16] % Filters per encoder block
        KernelSizes = 15 % Filter length per block
        PoolSizes = 4 % Pooling size per block
        Pooling = "average" % "average" or "max"
        Upsampling = "linear" % "linear" or "nearest"
        DenseSizes = zeros(1, 0) % Hidden dense layers next to the latent units
        Denoising = 0 % SD of the training input noise
        NumEncoderLayers = 0 % Layers of Network that form the encoder
        AxisLengths = [] % Axis length at the input and after each encoder block
        CalibrationError = [] % Reconstruction error of the calibration rows
        NumSamples = 0 % Calibration rows
    end

    methods
        function obj = ConvAutoencoder(options)
            arguments
                options.LatentDimension (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.ConvFilters (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = [8 16]
                options.KernelSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = 15
                options.PoolSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive, mustBeNonempty} = 4
                options.Pooling {mustBeTextScalar, mustBeMember(options.Pooling, ["max", "average"])} = "average"
                options.Upsampling {mustBeTextScalar, mustBeMember(options.Upsampling, ["linear", "nearest"])} = "linear"
                options.DenseSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = zeros(1, 0)
                options.Denoising (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 0
                options.Activation {mustBeTextScalar, mustBeMember(options.Activation, ["relu", "leakyrelu", "elu", "tanh", "sigmoid", "linear"])} = "tanh"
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
            blocks = numel(options.ConvFilters);
            if ~any(numel(options.KernelSizes) == [1, blocks]) || ~any(numel(options.PoolSizes) == [1, blocks])
                error('patworks:decomposition:Architecture', ...
                    'KernelSizes and PoolSizes need one value or one per convolution block (%d).', blocks);
            end
            obj = obj.applyTrainingOptions(options);
            obj.LatentDimension = double(options.LatentDimension);
            obj.ConvFilters = double(options.ConvFilters);
            obj.KernelSizes = double(options.KernelSizes);
            obj.PoolSizes = double(options.PoolSizes);
            obj.Pooling = string(options.Pooling);
            obj.Upsampling = string(options.Upsampling);
            obj.DenseSizes = double(options.DenseSizes);
            obj.Denoising = double(options.Denoising);
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return the names of the latent units
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = "latent" + string(1:obj.LatentDimension);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace the spectral axis with latent names
            arguments
                obj
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end

        function Xhat = reconstruct(obj, X, options)
            %RECONSTRUCT - Encode spectra and decode them again
            %   XHAT = reconstruct(FITTED,X) returns the autoencoder output
            %   in the units of X (a SpectralData for SpectralData X).
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            X = obj.validateTransformInput(X);
            Xhat = obj.networkOutput(obj.scaleInput(X)) .* obj.XScale + obj.XMean;
            Xhat = patworks.internal.wrapOutput(Xhat, source, metadata);
        end

        function X = inverseTransform(obj, codes)
            %inverseTransform - Decode latent codes to spectra
            %   X = inverseTransform(FITTED,CODES) runs the decoder on the
            %   n-by-LatentDimension CODES (as returned by transform) and
            %   returns n-by-p spectra in the units of the calibration data.
            arguments
                obj
                codes {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Call fit or fitTransform and retain the returned object.');
            end
            codes = patworks.internal.matrix(codes);
            if size(codes, 2) ~= obj.LatentDimension
                error('patworks:decomposition:ScoreSize', ...
                    'Codes must have one column per latent unit (%d).', obj.LatentDimension);
            end
            decoderNet = obj.Network;
            decoderNet.Layers = decoderNet.Layers(obj.NumEncoderLayers + 1:end);
            decoderNet.InputShape = obj.LatentDimension;
            n = size(codes, 1);
            X = zeros(n, obj.NumFeaturesIn);
            blockSize = 256;   % as predictRows for networks with an axis
            for first = 1:blockSize:n
                block = first:min(n, first + blockSize - 1);
                X(block, :) = patworks.internal.nn.forwardPass(decoderNet, codes(block, :));
            end
            X = X .* obj.XScale + obj.XMean;
        end

        function errors = reconstructionError(obj, X, options)
            %reconstructionError - Per-sample mean squared reconstruction error
            %   E = reconstructionError(FITTED,X) returns, for every row of
            %   X, the mean over the variables of the squared difference
            %   between the scaled spectrum and its reconstruction (in the
            %   units of X with Scale=false).
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct() %#ok<INUSA>
            end
            X = obj.validateTransformInput(patworks.internal.unwrapData(X));
            Z = obj.scaleInput(X);
            errors = mean((obj.networkOutput(Z) - Z).^2, 2);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            [backend, available, reason] = obj.chooseBackend();
            if ~available
                error('patworks:decomposition:BackendUnavailable', '%s', reason);
            end
            [n, p] = size(X);
            if n < 2
                error('patworks:decomposition:TooFewSamples', ...
                    'ConvAutoencoder requires at least two calibration samples.');
            end
            [Z, obj] = obj.fitScaling(X, true);
            [validation, ok] = obj.holdOut(n, []);
            if ~ok
                error('patworks:decomposition:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            [specs, numEncoderLayers, axisLengths] = patworks.internal.nn.convAutoencoderSpecs(p, ...
                obj.ConvFilters, obj.KernelSizes, obj.PoolSizes, obj.Pooling, obj.Upsampling, ...
                obj.DenseSizes, obj.LatentDimension, obj.Activation, obj.BatchNorm, obj.Dropout);
            extra = struct('Loss', "mse", 'Delta', 1, 'SampleWeights', [], 'Noise', obj.Denoising);
            [obj, problem] = obj.trainNetwork(specs, [p, 1], Z, Z, validation, backend, extra);
            if strlength(problem) > 0
                minimum = prod(obj.PoolSizes .* ones(1, numel(obj.ConvFilters)));
                error('patworks:decomposition:Architecture', ['%s ConvAutoencoder needs at least ' ...
                    'prod(PoolSizes) = %d variables; X has %d.%s'], problem, minimum, p, ...
                    obj.axisHint(metadata));
            end
            if obj.TerminationReason == "diverged"
                warning('patworks:decomposition:Diverged', ['Training stopped at epoch %d: the loss ' ...
                    'was not finite. Lower LearningRate.'], obj.NumEpochsTrained + 1);
            end
            obj.NumEncoderLayers = numEncoderLayers;
            obj.AxisLengths = axisLengths;
            obj.NumSamples = n;
            obj.NumFeaturesOut = obj.LatentDimension;
            obj.CalibrationError = mean((obj.networkOutput(Z) - Z).^2, 2);
        end

        function codes = transformCore(obj, X)
            encoderNet = obj.Network;
            encoderNet.Layers = encoderNet.Layers(1:obj.NumEncoderLayers);
            encoderNet.OutputShape = obj.LatentDimension;
            codes = patworks.internal.nn.predictRows(encoderNet, obj.scaleInput(X));
        end
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - A positive integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:decomposition:Patience', 'Patience must be a positive integer or Inf.');
    end
end

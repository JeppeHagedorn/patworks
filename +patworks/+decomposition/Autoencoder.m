classdef Autoencoder < patworks.Transformer & patworks.internal.nn.NetworkModel
    %Autoencoder - Nonlinear compression of spectra with a neural network
    %   OBJ = patworks.decomposition.Autoencoder(LatentDimension=K) creates
    %   an unfitted dense autoencoder; FITTED = fit(OBJ,X) (or fit(OBJ,D)
    %   for SpectralData D) trains an encoder (EncoderSizes, then K linear
    %   latent units) and a decoder back to the spectra to reproduce the
    %   calibration spectra. transform(FITTED,XNEW) returns the latent codes
    %   (n-by-K), reconstruct the decoded spectra and reconstructionError a
    %   per-sample error for anomaly detection. Use it for nonlinear
    %   structure that PCA spreads over many components, or as a learned
    %   novelty detector when you have hundreds of spectra or more. With a
    %   linear decoder and few samples it is no better than PCA, which has
    %   loadings you can read and T²/Q limits: start with PCA.
    %
    %   Options:
    %       LatentDimension   - number of latent units (2)
    %       EncoderSizes      - units of the hidden encoder layers (32);
    %                           [] maps straight to the latent units
    %       DecoderSizes      - "symmetric" (default: EncoderSizes reversed)
    %                           or units of the hidden decoder layers
    %       Denoising         - SD of Gaussian noise added to the training
    %                           inputs, in scaled units (0: plain
    %                           autoencoder; e.g. 0.1 for a denoising one)
    %       Activation        - "tanh" (default), "relu", "leakyrelu",
    %                           "elu", "sigmoid" or "linear"
    %       Dropout           - dropout rate after each hidden layer (0)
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
    %       Scale             - autoscale the variables (true); false keeps
    %                           the spectra in their units
    %       Seed              - seed of weights, split, shuffling, dropout
    %                           and noise (2300)
    %       Backend           - "auto" (default: Deep Learning Toolbox when
    %                           installed and licensed, else native),
    %                           "native" or "dlt"
    %       Verbose           - print the losses of every epoch (false)
    %
    %   Properties (after fit):
    %       Network           - trained network; layers 1..NumEncoderLayers
    %                           form the encoder
    %       CalibrationError  - reconstruction error of each calibration row
    %       TrainingHistory   - table: Epoch, TrainingLoss, ValidationLoss
    %                           (mean squared error in scaled units),
    %                           LearningRate
    %       NumEpochsTrained, BestEpoch, TerminationReason, ValidationRows,
    %       BackendUsed, XMean, XScale, DecoderLayerSizes
    %
    %   Methods: transform (latent codes named latent1, latent2, ...),
    %   fitTransform, reconstruct(FITTED,X) (decoded spectra, SpectralData
    %   in and out), reconstructionError(FITTED,X) (n-by-1 mean squared
    %   error over the variables, in scaled units). Methods take
    %   SpectralData or a matrix and Metadata=M from a pipeline.
    %
    %   Notes:
    %       Anomaly limit: take a high quantile of the errors of spectra
    %       the model was not trained on (cross-validation or a held-out
    %       set); the calibration errors (CalibrationError) are optimistic.
    %       For example limit = quantile(errorsOfValidationSpectra, 0.99)
    %       and flag new spectra with reconstructionError above it.
    %       A denoising autoencoder (Vincent et al. 2008) learns to undo the
    %       input noise, which regularises the codes.
    %       This autoencoder is dense (every variable has its own
    %       weights); patworks.decomposition.ConvAutoencoder shares filters
    %       along the spectral axis.
    %       The same Seed and options give the same model; the global random
    %       state is not touched. Backend="dlt" gives the same model up to
    %       rounding.
    %       References: Hinton & Salakhutdinov (2006) Science 313, 504-507;
    %       Vincent et al. (2008) Proc. ICML, 1096-1103.
    %       Guide: docs/MODELS.md (neural networks).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       ae = fit(patworks.decomposition.Autoencoder(LatentDimension=2, MaxEpochs=60, ...
    %           ValidationFraction=0, Backend="native"), cal);
    %       codes = transform(ae, test);
    %       errors = reconstructionError(ae, test);
    %       fprintf("Test error %.3f vs calibration %.3f\n", mean(errors), mean(ae.CalibrationError));
    %       scatter(codes(:, 1), codes(:, 2), 24, test.Y, "filled");
    %
    %   See also patworks.decomposition.ConvAutoencoder, patworks.decomposition.PCA,
    %   patworks.decomposition.KernelPCA, patworks.regression.MLP, patworks.outliers.DModX

    properties (SetAccess = private)
        LatentDimension = 2 % Latent units
        EncoderSizes = 32 % Hidden encoder layers
        DecoderSizes = "symmetric" % Hidden decoder layers or "symmetric"
        Denoising = 0 % SD of the training input noise
        DecoderLayerSizes = [] % Hidden decoder layers used
        NumEncoderLayers = 0 % Layers of Network that form the encoder
        CalibrationError = [] % Reconstruction error of the calibration rows
        NumSamples = 0 % Calibration rows
    end

    methods
        function obj = Autoencoder(options)
            arguments
                options.LatentDimension (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.EncoderSizes (1,:) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 32
                options.DecoderSizes {mustBeDecoderSizes(options.DecoderSizes)} = "symmetric"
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
            obj = obj.applyTrainingOptions(options);
            obj.LatentDimension = double(options.LatentDimension);
            obj.EncoderSizes = double(options.EncoderSizes);
            if isnumeric(options.DecoderSizes)
                obj.DecoderSizes = double(reshape(options.DecoderSizes, 1, []));
            else
                obj.DecoderSizes = "symmetric";
            end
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
            %RECONSTRUCT - Decode the latent codes back to spectra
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
        function obj = fitCore(obj, X)
            [backend, available, reason] = obj.chooseBackend();
            if ~available
                error('patworks:decomposition:BackendUnavailable', '%s', reason);
            end
            n = size(X, 1);
            if n < 2
                error('patworks:decomposition:TooFewSamples', ...
                    'Autoencoder requires at least two calibration samples.');
            end
            [Z, obj] = obj.fitScaling(X, false);
            [validation, ok] = obj.holdOut(n, []);
            if ~ok
                error('patworks:decomposition:ValidationFraction', ...
                    'ValidationFraction must leave at least one held-out and two training rows.');
            end
            decoderSizes = obj.DecoderSizes;
            if ~isnumeric(decoderSizes)
                decoderSizes = fliplr(obj.EncoderSizes);
            end
            encoderSpecs = [patworks.internal.nn.denseBlocks(obj.EncoderSizes, obj.Activation, ...
                obj.BatchNorm, obj.Dropout), ...
                {struct('Type', "dense", 'Units', obj.LatentDimension, 'Init', "glorot")}];
            decoderSpecs = [patworks.internal.nn.denseBlocks(decoderSizes, obj.Activation, ...
                obj.BatchNorm, obj.Dropout), ...
                {struct('Type', "dense", 'Units', size(X, 2), 'Init', "glorot")}];
            extra = struct('Loss', "mse", 'Delta', 1, 'SampleWeights', [], 'Noise', obj.Denoising);
            [obj, problem] = obj.trainNetwork([encoderSpecs, decoderSpecs], size(X, 2), Z, Z, ...
                validation, backend, extra);
            if strlength(problem) > 0
                error('patworks:decomposition:Architecture', '%s', problem);
            end
            if obj.TerminationReason == "diverged"
                warning('patworks:decomposition:Diverged', ['Training stopped at epoch %d: the loss ' ...
                    'was not finite. Lower LearningRate.'], obj.NumEpochsTrained + 1);
            end
            obj.DecoderLayerSizes = decoderSizes;
            obj.NumEncoderLayers = numel(encoderSpecs);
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

function mustBeDecoderSizes(value)
    %mustBeDecoderSizes - "symmetric", [] or positive integer layer sizes
    isSymmetric = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        string(value) == "symmetric";
    isSizes = isnumeric(value) && isreal(value) && (isempty(value) || isvector(value)) && ...
        all(isfinite(value) & value >= 1 & value == fix(value));
    if ~(isSymmetric || isSizes)
        error('patworks:decomposition:DecoderSizes', ...
            'DecoderSizes must be "symmetric" or positive integer layer sizes.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - A positive integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:decomposition:Patience', 'Patience must be a positive integer or Inf.');
    end
end

classdef Pipeline < patworks.Transformer
    %Pipeline - Chain preprocessing steps and an optional final model
    %   PIPE = patworks.Pipeline(STEPS) chains a cell array of steps: any
    %   number of preprocessing steps (Transformers) and, optionally, a final
    %   model with fit and predict (PLS, PCA, PLSDA, ...). fit(PIPE,CAL) fits
    %   each step on the output of the one before; predict(FITTED,TEST) sends
    %   new spectra through the fitted steps and the model. Use it whenever
    %   preprocessing feeds a model, and always inside cross-validation
    %   (crossValidate, plsPathSearch), so that every step is refitted on the
    %   training folds only.
    %
    %   Methods:
    %       fit(PIPE,X,Y)           - fit every step in order (X matrix or SpectralData)
    %       transform(FITTED,X)     - apply the fitted steps (all must transform)
    %       fitTransform(PIPE,X,Y)  - fit and transform: [OUT,FITTED]
    %       predict(FITTED,X)       - transform, then predict with the final model
    %       score(FITTED,X,Y)       - the final model's score; SampleWeights=W optional
    %       diagnostics(FITTED,X,Y) - the final model's diagnostics after preprocessing
    %       transformThrough(FITTED,X,K) - spectra after the first K steps
    %       patworks.Pipeline.fromFittedSteps(STEPS) - assemble already fitted
    %                                 steps without refitting
    %   Each method accepts Metadata=M (a struct, e.g. XAxis or SampleIDs),
    %   which is passed on to the steps.
    %
    %   Properties:
    %       Steps          - cell array of steps (fitted after fit)
    %       IsFitted       - true once fit has run
    %       NumFeaturesIn  - number of input variables
    %       NumFeaturesOut - number of variables after the last step (0 if unknown)
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       sg = patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1);
    %       pls = patworks.regression.PLS(NumComponents=3);
    %       model = fit(patworks.Pipeline({sg, patworks.preprocessing.SNV(), pls}), cal);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also patworks.Transformer, patworks.modelSelection.crossValidate,
    %       patworks.plot.preprocessing

    properties (SetAccess = private)
        Steps cell
    end

    methods
        function obj = Pipeline(steps)
            arguments
                steps {mustBeA(steps, 'cell'), mustBeVector, mustBeNonempty}
            end
            nSteps = numel(steps);
            for k = 1:nSteps
                step = steps{k};
                isTransformer = isa(step, 'patworks.Transformer') && isscalar(step);
                isFinalPredictor = k == nSteps && isobject(step) && isscalar(step) && ...
                    ismethod(step, 'fit') && ismethod(step, 'predict') && ...
                    isprop(step, 'IsFitted') && isprop(step, 'NumFeaturesIn');
                if ~isTransformer && ~isFinalPredictor
                    error('patworks:InvalidStep', ...
                        'Steps must be Transformers; a final fitted-model interface may predict only.');
                end
            end
            obj.Steps = reshape(steps, 1, []);
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Fit and transform each pipeline step once
            %   [Y, FITTED] = fitTransform(OBJ, X, ...) fits the sequence and transforms X.
            %
            %   See also fit, transform
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            if ~ismethod(obj.Steps{end}, 'fitTransform')
                error('patworks:NoTransform', 'The final step does not support fitTransform.');
            end
            [X, y, metadata, source] = patworks.internal.unwrapData(X, y, options.Metadata);
            Y = patworks.internal.matrix(X);
            obj.IsFitted = false;
            obj.NumFeaturesIn = size(Y, 2);
            for k = 1:numel(obj.Steps)
                [Y, obj.Steps{k}] = obj.Steps{k}.fitTransform(Y, y, Metadata=metadata);
                metadata = applyStepMetadata(obj.Steps{k}, metadata);
            end
            obj.NumFeaturesOut = size(Y, 2);
            obj.IsFitted = true;
            Y = patworks.internal.wrapOutput(Y, source, metadata);
        end

        function Y = predict(obj, X, y, options)
            %PREDICT - Predict through fitted preprocessing and a final model
            %   Y = PREDICT(OBJ, X, ..., Metadata=M) transforms X through all
            %   intermediate steps, then calls the final step's predict method.
            %
            %   See also fit, transform
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            finalStep = obj.Steps{end};
            if ~ismethod(finalStep, 'predict')
                error('patworks:NoPredictor', 'The final pipeline step must implement predict.');
            end
            [X, ~, metadataIn] = patworks.internal.unwrapData(X, [], options.Metadata);
            [X, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            metaArgs = {};
            if ~isempty(fieldnames(metadata))
                metaArgs = {'Metadata', metadata};
            end
            if isempty(y)
                Y = finalStep.predict(X, metaArgs{:});
            else
                Y = finalStep.predict(X, y, metaArgs{:});
            end
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Evaluate diagnostics and regression metrics on the final model
            %   DATA = DIAGNOSTICS(OBJ, X, Y, Metadata=M) transforms X through all
            %   intermediate steps and delegates to the final model's diagnostics.
            %
            %   See also predict, score
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            finalStep = obj.Steps{end};
            if ~ismethod(finalStep, 'predict') && ~ismethod(finalStep, 'diagnostics')
                error('patworks:NoPredictor', 'The final pipeline step must implement predict or diagnostics.');
            end
            [X, y, metadataIn] = patworks.internal.unwrapData(X, y, options.Metadata);
            [Xt, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            metaArgs = {};
            if ~isempty(fieldnames(metadata))
                metaArgs = {'Metadata', metadata};
            end
            if ismethod(finalStep, 'diagnostics')
                if isempty(y)
                    data = finalStep.diagnostics(Xt, metaArgs{:});
                else
                    try
                        data = finalStep.diagnostics(Xt, y, metaArgs{:});
                    catch
                        data = finalStep.diagnostics(Xt, y);
                    end
                end
            else
                prediction = finalStep.predict(Xt, metaArgs{:});
                data = struct('Predictions', prediction, 'Residuals', [], 'Metrics', []);
                if ~isempty(y) && isnumeric(y) && isnumeric(prediction)
                    yMat = patworks.regression.internal.responseMatrix(y, size(prediction, 1), size(prediction, 2));
                    data.Residuals = yMat - prediction;
                    data.Metrics = patworks.regression.internal.predictionMetrics(yMat, prediction);
                end
            end
        end

        function value = score(obj, X, y, options)
            %SCORE - Evaluate the final fitted model after preprocessing
            %   VALUE = SCORE(OBJ, X, Y, Metadata=M, SampleWeights=W) transforms X
            %   through intermediate steps and calls the final model's score method.
            %
            %   See also fit, predict
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.SampleWeights = []
            end
            if ~ismethod(obj.Steps{end}, 'score')
                error('patworks:NoScore', 'The final step does not implement score.');
            end
            [X, y, metadataIn] = patworks.internal.unwrapData(X, y, options.Metadata);
            if isempty(y)
                error('patworks:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            [X, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            value = patworks.internal.scoreEstimator( ...
                obj.Steps{end}, X, y, metadata, options.SampleWeights);
        end

        function [X, metadata, stages] = transformThrough(obj, X, stepCount, options)
            %transformThrough - Apply the first K fitted pipeline steps
            %   [Z, M, STAGES] = transformThrough(PIPE, X, K, Metadata=M0) returns
            %   intermediate data, routed metadata, and per-step input/output widths.
            arguments
                obj (1,1) patworks.Pipeline
                X
                stepCount (1,1) double {mustBeInteger, mustBeNonnegative, mustBeFinite}
                options.Metadata (1,1) struct = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            if stepCount > numel(obj.Steps)
                error('patworks:InvalidStep', 'Step count exceeds the fitted pipeline length.');
            end
            X = obj.validateTransformInput(X);
            metadata = options.Metadata;
            recordStages = nargout > 2;
            if recordStages
                stages = table((1:stepCount).', strings(stepCount, 1), zeros(stepCount, 1), ...
                    zeros(stepCount, 1), 'VariableNames', ...
                    {'Step', 'Transformer', 'InputWidth', 'OutputWidth'});
            end
            for k = 1:stepCount
                stage = obj.Steps{k};
                if ~ismethod(stage, 'transform')
                    error('patworks:NoTransform', 'Step %d does not support transformation.', k);
                end
                inputWidth = size(X, 2);
                X = stage.transform(X, Metadata=metadata);
                metadata = applyStepMetadata(stage, metadata);
                if recordStages
                    stages.Transformer(k) = string(class(stage));
                    stages.InputWidth(k) = inputWidth;
                    stages.OutputWidth(k) = size(X, 2);
                end
            end
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Propagate metadata through fitted steps
            %   M = transformMetadata(OBJ, M) applies each step's metadata
            %   transformation without transforming the spectra again.
            %
            %   See also Transformer, transform
            arguments
                obj (1,1) patworks.Pipeline
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            for k = 1:numel(obj.Steps)
                metadata = applyStepMetadata(obj.Steps{k}, metadata);
            end
        end

        function names = getFeatureNamesOut(obj, names)
            %getFeatureNamesOut - Propagate feature labels through fitted steps
            %   NAMES = getFeatureNamesOut(OBJ, INPUT) passes labels sequentially
            %   through each fitted step's getFeatureNamesOut method.
            %
            %   See also Transformer, transformMetadata
            arguments
                obj (1,1) patworks.Pipeline
                names = []
            end
            if ~obj.IsFitted
                error('patworks:NotFitted', 'Fit the pipeline first.');
            end
            for k = 1:numel(obj.Steps)
                step = obj.Steps{k};
                if ~ismethod(step, 'getFeatureNamesOut')
                    error('patworks:NoFeatureNamesOut', ...
                        'Pipeline step %d does not provide getFeatureNamesOut.', k);
                end
                names = step.getFeatureNamesOut(names);
            end
        end
    end

    methods (Static)
        function obj = fromFittedSteps(steps)
            %fromFittedSteps - Assemble a fitted chain without recalibration
            %   OBJ = fromFittedSteps(STEPS) requires fitted scalar steps
            %   with compatible input/output widths.
            %
            %   See also Pipeline, fit, transform
            arguments
                steps {mustBeA(steps, 'cell'), mustBeVector, mustBeNonempty}
            end
            obj = patworks.Pipeline(steps);
            width = NaN;
            for k = 1:numel(obj.Steps)
                step = obj.Steps{k};
                if ~step.IsFitted
                    error('patworks:NotFitted', 'Every supplied step must be fitted.');
                end
                if isfinite(width) && width > 0 && width ~= step.NumFeaturesIn
                    error('patworks:FeatureMismatch', 'Fitted step widths are incompatible.');
                end
                width = NaN;
                if isprop(step, 'NumFeaturesOut')
                    width = step.NumFeaturesOut;
                end
            end
            obj.NumFeaturesIn = obj.Steps{1}.NumFeaturesIn;
            obj.NumFeaturesOut = 0;
            if isfinite(width)
                obj.NumFeaturesOut = width;
            end
            obj.IsFitted = true;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            for k = 1:numel(obj.Steps) - 1
                [X, obj.Steps{k}] = obj.Steps{k}.fitTransform(X, y, Metadata=metadata);
                metadata = obj.Steps{k}.transformMetadata(metadata);
            end
            obj.Steps{end} = obj.Steps{end}.fit(X, y, Metadata=metadata);
            if isprop(obj.Steps{end}, 'NumFeaturesOut')
                obj.NumFeaturesOut = obj.Steps{end}.NumFeaturesOut;
            else
                obj.NumFeaturesOut = 0;
            end
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end

        function Y = transformWithContextCore(obj, X, metadata)
            if ~ismethod(obj.Steps{end}, 'transform')
                error('patworks:NoTransform', 'The final step does not support transform.');
            end
            Y = X;
            for k = 1:numel(obj.Steps)
                Y = obj.Steps{k}.transform(Y, Metadata=metadata);
                metadata = obj.Steps{k}.transformMetadata(metadata);
            end
        end
    end
end

function metadata = applyStepMetadata(step, metadata)
    if ismethod(step, 'transformMetadata')
        metadata = step.transformMetadata(metadata);
    end
end

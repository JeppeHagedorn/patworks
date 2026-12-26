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
    %       predictProba(FITTED,X)  - class probabilities of a final classifier
    %       decisionFunction(FITTED,X) - decision values of a final classifier
    %       score(FITTED,X,Y)       - the final model's score; SampleWeights=W optional
    %       diagnostics(FITTED,X,Y) - the final model's diagnostics after preprocessing
    %       transformThrough(FITTED,X,K) - spectra after the first K steps
    %       summary(FITTED)         - table of the steps: name, settings,
    %                                 variables in and out, what was learned
    %       patworks.Pipeline.fromFittedSteps(STEPS) - assemble already fitted
    %                                 steps without refitting
    %   Each method accepts Metadata=M (a struct, e.g. XAxis or SampleIDs),
    %   which is passed on to the steps. With SpectralData and no Y, the
    %   responses come from the data: its class labels (classLabels) when the
    %   final model is a classifier, otherwise its responses D.Y.
    %
    %   Properties:
    %       Steps          - cell array of steps (fitted after fit)
    %       IsFitted       - true once fit has run
    %       NumFeaturesIn  - number of input variables
    %       NumFeaturesOut - number of variables after the last step (0 if unknown)
    %
    %   Missing values (NaN) pass through fit, predict and crossValidate
    %   only when the first step (after an optional FeatureSchema, which
    %   checks identities only) accepts them: a FittedImputer, a PCAImputer,
    %   or a PCA, PLS or PLSDA fitted with MissingX="em" (docs/MODELS.md, Missing
    %   values). Other steps reject NaN.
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
    %       patworks.plot.preprocessing, patworks.plot.pipeline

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
                    error('patworks:pipeline:InvalidStep', ...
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
                error('patworks:pipeline:NoTransform', 'The final step does not support fitTransform.');
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y, metadata, source] = patworks.internal.unwrapData(X, y, options.Metadata);
            if obj.acceptsMissingX()
                Y = patworks.preprocessing.internal.missingMatrix(X);
            else
                Y = patworks.internal.matrix(X);
            end
            obj.IsFitted = false;
            obj.NumFeaturesIn = size(Y, 2);
            for k = 1:numel(obj.Steps)
                stepY = y;
                if k == numel(obj.Steps)
                    stepY = finalResponses(obj.Steps{k}, y);
                end
                [Y, obj.Steps{k}] = obj.Steps{k}.fitTransform(Y, stepY, Metadata=metadata);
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
                error('patworks:pipeline:NoPredictor', 'The final pipeline step must implement predict.');
            end
            [X, ~, metadataIn] = patworks.internal.unwrapData(X, [], options.Metadata);
            [X, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            modelInputs = {X};
            if ~isempty(y)
                modelInputs{end+1} = y;
            end
            Y = patworks.internal.callWithMetadata(finalStep, 'predict', modelInputs, metadata);
        end

        function probabilities = predictProba(obj, X, options)
            %predictProba - Class probabilities of the final classifier after preprocessing
            %   P = predictProba(OBJ, X, Metadata=M) transforms X through all
            %   intermediate steps (scatter correction, PCA or PLS-DA scores,
            %   ...) and calls the final step's predictProba: one row per
            %   sample and one column per class, in the order of the final
            %   step's Classes. A final step without predictProba raises
            %   patworks:pipeline:NoPredictor.
            %
            %   See also predict, decisionFunction
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            probabilities = obj.finalStepOutput('predictProba', X, options.Metadata);
        end

        function values = decisionFunction(obj, X, options)
            %decisionFunction - Decision values of the final classifier after preprocessing
            %   S = decisionFunction(OBJ, X, Metadata=M) transforms X through
            %   all intermediate steps and calls the final step's
            %   decisionFunction (its sign and column conventions apply). A
            %   final step without decisionFunction raises
            %   patworks:pipeline:NoPredictor.
            %
            %   See also predict, predictProba
            arguments
                obj (1,1) patworks.Pipeline
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            values = obj.finalStepOutput('decisionFunction', X, options.Metadata);
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Evaluate diagnostics and regression metrics on the final model
            %   DATA = DIAGNOSTICS(OBJ, X, Y, Metadata=M) transforms X through all
            %   intermediate steps and delegates to the final model's diagnostics.
            %   A final classifier ignores the labels Y: Residuals and Metrics
            %   describe numeric responses only. A final model whose
            %   diagnostics takes no responses (PCA, MCR) ignores Y too.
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
                error('patworks:pipeline:NoPredictor', 'The final pipeline step must implement predict or diagnostics.');
            end
            explicitResponses = ~isempty(y);
            [X, y, metadataIn] = patworks.internal.unwrapData(X, y, options.Metadata, ...
                responseWidth(finalStep));
            isClassifier = patworks.internal.isClassifier(finalStep);
            if ~explicitResponses && isClassifier
                y = [];   % numeric responses are not class labels (as for the classifiers)
            end
            [Xt, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            if ismethod(finalStep, 'diagnostics')
                % Hand on what the model's diagnostics declares: models of
                % the X block alone (PCA, MCR) take no responses, and
                % linear regression, RobustPLS and others take no Metadata.
                declared = patworks.internal.methodInputs(finalStep, 'diagnostics');
                modelInputs = {Xt};
                if ~isempty(y) && (declared.IsOpen || declared.NumPositional > 2)
                    modelInputs{end+1} = y;
                end
                if ~declared.IsOpen && ~any(declared.Options == "Metadata")
                    metadata = struct();
                end
                data = patworks.internal.callWithMetadata( ...
                    finalStep, 'diagnostics', modelInputs, metadata);
            else
                prediction = patworks.internal.callWithMetadata( ...
                    finalStep, 'predict', {Xt}, metadata);
                data = struct('Predictions', {prediction}, 'Residuals', [], 'Metrics', []);
                if ~isClassifier && ~isempty(y) && isnumeric(y) && isnumeric(prediction)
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
                error('patworks:pipeline:NoScore', 'The final step does not implement score.');
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y, metadataIn] = patworks.internal.unwrapData(X, y, options.Metadata, ...
                responseWidth(obj.Steps{end}));
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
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
                error('patworks:pipeline:InvalidStep', 'Step count exceeds the fitted pipeline length.');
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
                    error('patworks:pipeline:NoTransform', 'Step %d does not support transformation.', k);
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

        function T = summary(obj)
            %summary - Table of the steps: name, settings, widths and what was learned
            %   T = summary(PIPE) returns one row per step (nested pipelines
            %   expanded, in order) with Step, Name (as in plot diagrams,
            %   e.g. "SG 15 · d1 · poly 2"), Class, Settings (options that
            %   differ from the defaults), WidthIn, WidthOut (variables in
            %   and out; NaN before fit), Learned (what fit estimated, e.g.
            %   "mean spectrum", "kept 312 of 650 (48 %)", "5 LV") and Group
            %   (the nested pipeline a step belongs to). Called without an
            %   output it prints the steps. For a bare fitted estimator use
            %   summary(patworks.Pipeline.fromFittedSteps({MODEL})).
            %
            %   See also patworks.plot.pipeline, transformThrough
            arguments
                obj (1,1) patworks.Pipeline
            end
            flat = patworks.plot.internal.pipelineSteps(obj);
            count = numel(flat.Steps);
            [names, classes, settingTexts, learned, groups] = deal(strings(count, 1));
            [widthIn, widthOut] = deal(NaN(count, 1));
            for k = 1:count
                step = flat.Steps{k};
                details = patworks.plot.internal.stepInfo(step, flat.IsModel(k));
                names(k) = details.Name;
                classes(k) = details.Class;
                settingTexts(k) = details.Settings;
                learned(k) = details.Learned;
                if isprop(step, 'IsFitted') && isequal(step.IsFitted, true)
                    if isprop(step, 'NumFeaturesIn')    % wrappers may not record a width
                        widthIn(k) = positiveWidth(step.NumFeaturesIn);
                    end
                    if isprop(step, 'NumFeaturesOut')
                        widthOut(k) = positiveWidth(step.NumFeaturesOut);
                    end
                end
                if flat.Group(k) > 0
                    groups(k) = flat.GroupNames(flat.Group(k));
                end
            end
            steps = table((1:count).', names, classes, settingTexts, widthIn, widthOut, learned, groups, ...
                'VariableNames', {'Step', 'Name', 'Class', 'Settings', 'WidthIn', 'WidthOut', ...
                'Learned', 'Group'});
            if nargout > 0
                T = steps;
            else
                printSummary(steps, obj.IsFitted);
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
                error('patworks:estimator:NotFitted', 'Fit the pipeline first.');
            end
            for k = 1:numel(obj.Steps)
                step = obj.Steps{k};
                if ~ismethod(step, 'getFeatureNamesOut')
                    error('patworks:pipeline:NoFeatureNamesOut', ...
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
                    error('patworks:estimator:NotFitted', 'Every supplied step must be fitted.');
                end
                if isfinite(width) && width > 0 && width ~= step.NumFeaturesIn
                    error('patworks:estimator:FeatureMismatch', 'Fitted step widths are incompatible.');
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

    methods (Hidden)
        function tf = acceptsMissingX(obj)
            %acceptsMissingX - True when the first step fits on data with NaN
            %   (FittedImputer, PCAImputer, or PCA/PLS/PLSDA with
            %   MissingX="em"), looking
            %   past a leading FeatureSchema. Later steps see what the first
            %   one returns.
            first = obj.Steps{1};
            if isa(first, 'patworks.io.FeatureSchema') && numel(obj.Steps) > 1
                % The schema only checks identities: the step after it
                % decides whether NaN may enter.
                first = obj.Steps{2};
            end
            tf = isa(first, 'patworks.Transformer') && first.acceptsMissingX();
        end

        function tf = acceptsAnyInputWidth(obj)
            %acceptsAnyInputWidth - True when the first step sets its own input width
            %   (XAxisInterpolator resamples spectra of any length onto its
            %   grid). Later steps see what the first one returns.
            first = obj.Steps{1};
            tf = isa(first, 'patworks.Transformer') && first.acceptsAnyInputWidth();
        end

        function obj = unnested(obj)
            %unnested - A last step that is a Pipeline replaced by its steps
            %   Every other property stays as it is, so a fitted pipeline
            %   stays fitted (see patworks.internal.unnestModel).
            while isa(obj.Steps{end}, 'patworks.Pipeline')
                obj.Steps = [obj.Steps(1:end-1), obj.Steps{end}.Steps];
            end
        end
    end

    methods (Access = private)
        function output = finalStepOutput(obj, methodName, X, metadataIn)
            % Transform X through the intermediate steps and call the final
            % step's METHODNAME (predictProba or decisionFunction) on the result.
            finalStep = obj.Steps{end};
            if ~ismethod(finalStep, methodName)
                error('patworks:pipeline:NoPredictor', ...
                    'The final pipeline step (%s) does not implement %s.', ...
                    class(finalStep), methodName);
            end
            [X, ~, metadataIn] = patworks.internal.unwrapData(X, [], metadataIn);
            [X, metadata] = obj.transformThrough(X, numel(obj.Steps) - 1, Metadata=metadataIn);
            output = patworks.internal.callWithMetadata(finalStep, methodName, {X}, metadata);
        end
    end

    methods (Access = protected)
        function X = validateTransformInput(obj, X)
            if ~obj.acceptsMissingX()
                X = validateTransformInput@patworks.Transformer(obj, X);
                return
            end
            X = patworks.preprocessing.internal.missingMatrix(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Call fit or fitTransform and retain the returned object.');
            end
            if size(X, 2) ~= obj.NumFeaturesIn && ~obj.acceptsAnyInputWidth()
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', ...
                    obj.NumFeaturesIn, size(X, 2));
            end
        end

        function obj = fitWithContextCore(obj, X, y, metadata)
            for k = 1:numel(obj.Steps) - 1
                [X, obj.Steps{k}] = obj.Steps{k}.fitTransform(X, y, Metadata=metadata);
                metadata = obj.Steps{k}.transformMetadata(metadata);
            end
            obj.Steps{end} = obj.Steps{end}.fit(X, finalResponses(obj.Steps{end}, y), ...
                Metadata=metadata);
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
                error('patworks:pipeline:NoTransform', 'The final step does not support transform.');
            end
            Y = X;
            for k = 1:numel(obj.Steps)
                Y = obj.Steps{k}.transform(Y, Metadata=metadata);
                metadata = obj.Steps{k}.transformMetadata(metadata);
            end
        end
    end
end

function y = finalResponses(step, y)
    % A final model that declares it has no use for responses (CLS or PACLS
    % with a fixed library) does not receive the pipeline's responses.
    if ~isempty(y) && ismethod(step, 'usesResponses') && ~step.usesResponses()
        y = [];
    end
end

function width = responseWidth(step)
    % Response count of a fitted final model (NaN when it does not say),
    % read through a last step that is itself a Pipeline.
    while isa(step, 'patworks.Pipeline')
        step = step.Steps{end};
    end
    width = NaN;
    if isprop(step, 'NumResponses')
        width = double(step.NumResponses);
    elseif isprop(step, 'NumTargets')   % estimators written for 0.18
        width = double(step.NumTargets);
    elseif isa(step, 'patworks.regression.CLS') || isa(step, 'patworks.regression.PACLS')
        width = double(step.NumComponents);
    elseif isa(step, 'patworks.regression.SBC') || ...
            isa(step, 'patworks.regression.DomainInvariantPLS') || ...
            isa(step, 'patworks.regression.PredictorEnvelope') || ...
            isa(step, 'patworks.regression.internal.PairedRegressor')
        width = 1;   % models of one response, without a count of their own
    end
    if ~(isscalar(width) && isnumeric(width))
        width = NaN;
    end
end

function metadata = applyStepMetadata(step, metadata)
    if ismethod(step, 'transformMetadata')
        metadata = step.transformMetadata(metadata);
    end
end

function value = positiveWidth(value)
    if ~(isnumeric(value) && isscalar(value) && value > 0)
        value = NaN;
    end
    value = double(value);
end

function printSummary(steps, isFitted)
    % Aligned one-line-per-step listing for the command window.
    count = height(steps);
    state = "not fitted";
    if isFitted || all(steps.Learned ~= "not fitted")
        state = "fitted";
    end
    flow = "";
    if count > 0 && isfinite(steps.WidthIn(1)) && isfinite(steps.WidthOut(end))
        flow = sprintf(", %d %s %d variables", steps.WidthIn(1), char(8594), steps.WidthOut(end));
    end
    fprintf('  Pipeline with %d steps (%s%s)\n\n', count, state, flow);
    widths = strings(count, 1);
    for k = 1:count
        if isfinite(steps.WidthIn(k)) && isfinite(steps.WidthOut(k))
            widths(k) = steps.WidthIn(k) + " " + char(8594) + " " + steps.WidthOut(k);
        else
            widths(k) = "–";
        end
    end
    labels = steps.Name;
    nested = steps.Group ~= "";
    labels(nested) = "  " + labels(nested);
    columns = {string(steps.Step), labels, widths, steps.Learned, steps.Settings};
    headers = ["Step", "Name", "Variables", "Learned", "Settings"];
    if any(nested)
        columns{end+1} = steps.Group;
        headers(end+1) = "In nested pipeline";
    end
    sizes = zeros(1, numel(headers));
    for c = 1:numel(headers)
        sizes(c) = max([strlength(headers(c)); strlength(columns{c})]);
    end
    row = "  ";
    for c = 1:numel(headers)
        row = row + pad(headers(c), sizes(c) + 3);
    end
    fprintf('%s\n', strip(row, 'right'));
    for k = 1:count
        row = "  ";
        for c = 1:numel(headers)
            row = row + pad(columns{c}(k), sizes(c) + 3);
        end
        fprintf('%s\n', strip(row, 'right'));
    end
    fprintf('\n');
end

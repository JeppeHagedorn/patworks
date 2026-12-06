classdef MatlabEstimator
    %MatlabEstimator - Use MATLAB's SVM or tree ensembles as a PATworks model
    %   OBJ = patworks.compose.MatlabEstimator(Task=T,Method=M) creates an
    %   unfitted model that trains a Statistics and Machine Learning Toolbox
    %   learner (fitrsvm, fitcecoc, fitrensemble or fitcensemble) inside
    %   PATworks pipelines, cross-validation and search. FITTED =
    %   fit(OBJ,X,Y) trains on the given rows only; predict(FITTED,X)
    %   returns predictions or class labels. Use it for nonlinear
    %   regression or classification (kernel SVM, bagged or boosted trees)
    %   after native preprocessing; use the native PLS, PLSDA or SVMDA when
    %   they suffice (no toolbox needed, interpretable).
    %
    %   Options:
    %       Task         - "regression" (default; one response) or
    %                      "classification"
    %       Method       - "svm" (default) or "ensemble" (trees)
    %       ModelOptions - struct of MATLAB training options, e.g.
    %                      struct('KernelFunction','gaussian','Standardize',true);
    %                      for ensembles TreeOptions (templateTree settings),
    %                      Method (default 'Bag') and NumLearningCycles (50).
    %                      CV, hyperparameter optimisation, Weights and
    %                      parallel options are rejected: use crossValidate
    %                      and gridSearch instead
    %       Seed         - random seed during fitting (2300); the caller's
    %                      rng is restored afterwards
    %
    %   Properties (after fit):
    %       Model    - the compact fitted MATLAB model
    %       Backend  - the MATLAB function used, e.g. "fitrsvm"
    %       Classes  - training classes (classification)
    %       NumFeaturesIn, NumSamples
    %
    %   Methods:
    %       [Y,SCORES] = predict(FITTED,X) - SCORES: MATLAB class scores in
    %                    Classes order (not calibrated probabilities)
    %       score(FITTED,X,Y,SampleWeights=W) - R² or accuracy
    %       MatlabEstimator.isAvailable() - true when the toolbox is installed
    %   fit accepts Metadata=M from a pipeline and ignores it.
    %
    %   Notes:
    %       Needs Statistics and Machine Learning Toolbox to fit and predict.
    %       MATLAB's defaults apply: fitrsvm uses a linear kernel and does not
    %       standardize unless ModelOptions says so.
    %       Guide: docs/MODELS.md (MATLAB estimators).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       % Requires: Statistics
    %       d = patworks.datasets.load("beer");
    %       svm = patworks.compose.MatlabEstimator(ModelOptions=struct('KernelFunction', 'gaussian', 'KernelScale', 'auto', 'Standardize', true));
    %       model = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=5), svm}), d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.Pipeline, patworks.modelSelection.gridSearch,
    %   patworks.classification.SVMDA

    properties (SetAccess=private)
        Task = "regression" % Regression or classification
        Method = "svm" % SVM or tree ensemble
        ModelOptions = struct() % Unfitted MATLAB training settings
        Seed = 2300 % Explicit seed used only during model fitting
        IsFitted = false % Whether a successful fit is stored
        NumFeaturesIn = 0 % Predictor columns in the training matrix
        NumSamples = 0 % Rows used in this fit
        NumResponses = 1 % One regression target or classification label
        Classes = [] % Observed training classes in encoded score order
        Model = [] % Compact fitted MATLAB estimator
        Backend = "" % MATLAB function that fitted the estimator
    end

    methods
        function obj = MatlabEstimator(options)
            arguments
                options.Task {mustBeTextScalar, ...
                    mustBeMember(options.Task,["regression","classification"])} = "regression"
                options.Method {mustBeTextScalar, ...
                    mustBeMember(options.Method,["svm","ensemble"])} = "svm"
                options.ModelOptions (1,1) ...
                    {mustBeA(options.ModelOptions,'struct')} = struct()
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeInteger,mustBeNonnegative, ...
                    mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
            end
            validateSettings(options.ModelOptions,options.Method);
            obj.Task = string(options.Task);
            obj.Method = string(options.Method);
            obj.ModelOptions = options.ModelOptions;
            obj.Seed = double(options.Seed);
        end

        function obj = fit(obj,X,y,options)
            %FIT - Train a fresh MATLAB model using only the supplied rows
            %   FITTED = FIT(OBJ,X,Y) replaces the object's training state.
            %   FITTED = FIT(...,Metadata=M) accepts native pipeline metadata.
            %
            %   See also predict, score
            arguments
                obj (1,1) patworks.compose.MatlabEstimator
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) ...
                    {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            mustBeFinite(X);
            requireToolbox();
            X = patworks.internal.matrix(X);
            if size(X,1)<2
                error('patworks:integration:TooFewSamples', ...
                    'MATLAB model fitting requires at least two sample rows.');
            end
            classes = [];
            if obj.Task=="regression"
                target = regressionTarget(y,size(X,1));
            else
                labels = classificationTarget(y,size(X,1));
                [classes,~,target] = unique(labels,'sorted');
                if numel(classes)<2
                    error('patworks:integration:TooFewClasses', ...
                        'Classification fitting requires two observed classes.');
                end
                classes = classes(:);
                target = double(target);
            end
            previous = rng;
            cleanup = onCleanup(@() rng(previous));
            rng(obj.Seed,'twister');
            settings = obj.ModelOptions;
            if obj.Method=="svm"
                if obj.Task=="regression"
                    argumentsCell = namedargs2cell(settings);
                    fitted = fitrsvm(X,target,argumentsCell{:});
                    backend = "fitrsvm";
                else
                    [learnerSettings,ecocSettings] = classificationSettings(settings);
                    learnerArgs = namedargs2cell(learnerSettings);
                    learners = templateSVM(learnerArgs{:});
                    ecocArgs = namedargs2cell(ecocSettings);
                    fitted = fitcecoc(X,target,'Learners',learners,ecocArgs{:});
                    backend = "fitcecoc";
                end
            else
                [settings,treeSettings] = ensembleSettings(settings);
                treeArgs = namedargs2cell(treeSettings);
                learners = templateTree(treeArgs{:});
                argumentsCell = namedargs2cell(settings);
                if obj.Task=="regression"
                    fitted = fitrensemble(X,target,'Learners',learners,argumentsCell{:});
                    backend = "fitrensemble";
                else
                    fitted = fitcensemble(X,target,'Learners',learners,argumentsCell{:});
                    backend = "fitcensemble";
                end
            end
            obj.Model = compact(fitted);
            obj.Backend = backend;
            obj.Classes = classes;
            obj.NumFeaturesIn = size(X,2);
            obj.NumSamples = size(X,1);
            obj.IsFitted = true;
        end

        function [prediction,scores] = predict(obj,X,options)
            %PREDICT - Predict responses or original-type class labels
            %   Y = PREDICT(OBJ,X) uses the retained compact MATLAB model.
            %   [Y,S] = PREDICT(...) also returns vendor class scores in
            %   Classes order, or an empty S for regression.
            %
            %   See also fit, score
            arguments
                obj (1,1) patworks.compose.MatlabEstimator
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) ...
                    {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            mustBeFinite(X);
            if ~obj.IsFitted
                error('patworks:NotFitted','Fit and retain the model first.');
            end
            requireToolbox();
            X = patworks.internal.matrix(X);
            if size(X,2)~=obj.NumFeaturesIn
                error('patworks:FeatureMismatch', ...
                    'Prediction input must have the fitted predictor width.');
            end
            scores = [];
            if obj.Task=="regression"
                prediction = predict(obj.Model,X);
                prediction = prediction(:);
            else
                [encoded,scores] = predict(obj.Model,X);
                prediction = obj.Classes(encoded);
                prediction = prediction(:);
            end
        end

        function value = score(obj,X,y,options)
            %SCORE - Calculate native R-squared or classification accuracy
            %   VALUE = SCORE(OBJ,X,Y) evaluates the stored model.
            %   VALUE = SCORE(...,SampleWeights=W) weights evaluation rows.
            %
            %   See also patworks.metrics.r2, patworks.metrics.accuracy
            arguments
                obj (1,1) patworks.compose.MatlabEstimator
                X {patworks.internal.mustBeDataInput}
                y = []
                options.SampleWeights = []
                options.Metadata (1,1) ...
                    {mustBeA(options.Metadata,'struct')} = struct()
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            mustBeFinite(X);
            if isempty(y)
                error('patworks:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            prediction = obj.predict(X,Metadata=metadata);
            if obj.Task=="regression"
                truth = regressionTarget(y,size(X,1));
                value = patworks.metrics.r2(truth,prediction, ...
                    SampleWeights=options.SampleWeights);
            else
                truth = classificationTarget(y,size(X,1));
                value = patworks.metrics.accuracy(truth,prediction, ...
                    SampleWeights=options.SampleWeights);
            end
        end
    end

    methods (Static)
        function [available,reason] = isAvailable()
            %isAvailable - Check the optional MATLAB modelling dependency
            %   TF = isAvailable() checks MATLAB training functions and a
            %   Statistics and Machine Learning Toolbox license.
            %   [TF,REASON] = isAvailable() also explains unavailability.
            %
            %   See also fit
            functions = {'fitrsvm','fitcecoc','fitrensemble','fitcensemble'};
            found = cellfun(@(name) ~isempty(which(name)),functions);
            available = all(found) && license('test','Statistics_Toolbox');
            reason = "";
            if ~available
                reason = "Requires a licensed Statistics and Machine Learning Toolbox installation on the MATLAB path.";
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end
end

function requireToolbox()
    [available,reason] = patworks.compose.MatlabEstimator.isAvailable();
    if ~available
        error('patworks:integration:MissingStatisticsToolbox','%s',reason);
    end
end

function validateSettings(settings,method)
    blocked = ["CrossVal","KFold","Holdout","Leaveout","CVPartition", ...
        "OptimizeHyperparameters","HyperparameterOptimizationOptions", ...
        "Weights","ClassNames","Options","ObservationsIn","Learners"];
    names = string(fieldnames(settings));
    for name=names.'
        if any(startsWith(lower(blocked),lower(name)))
            error('patworks:integration:UnsupportedModelOption', ...
                ['ModelOptions.%s is controlled by the native workflow. ' ...
                 'Use native splits/search and evaluation weights.'],name);
        end
        if method=="svm" && strcmpi(name,"TreeOptions")
            error('patworks:integration:UnsupportedModelOption', ...
                'TreeOptions is available only for tree ensembles.');
        end
    end
    treeField = find(strcmpi(names,"TreeOptions"),1);
    if ~isempty(treeField)
        treeSettings = settings.(names(treeField));
        if ~isstruct(treeSettings) || ~isscalar(treeSettings)
            error('patworks:integration:InvalidTreeOptions', ...
                'TreeOptions must be a scalar structure for templateTree.');
        end
        validateSettings(treeSettings,"svm");
    end
end

function target = regressionTarget(target,rows)
    if ~isnumeric(target) || ~isreal(target) || ~isvector(target) || ...
            numel(target)~=rows || any(~isfinite(target(:)))
        error('patworks:integration:InvalidRegressionTarget', ...
            'Supply one finite real numeric response per sample row.');
    end
    target = double(target(:));
end

function target = classificationTarget(target,rows)
    accepted = isnumeric(target) || islogical(target) || isstring(target) || ...
        iscellstr(target) || iscategorical(target);
    if ~accepted || ~isvector(target) || isempty(target) || numel(target)~=rows
        error('patworks:integration:InvalidClassLabels', ...
            'Supply one numeric, logical, text or categorical label per row.');
    end
    if isnumeric(target) && (~isreal(target) || any(~isfinite(target(:))))
        error('patworks:integration:InvalidClassLabels', ...
            'Numeric class labels must be finite and real.');
    end
    if (isstring(target) || iscellstr(target)) && any(ismissing(string(target(:)))) || ...
            iscategorical(target) && any(isundefined(target(:)))
        error('patworks:integration:InvalidClassLabels', ...
            'Class labels cannot be missing or undefined.');
    end
    target = target(:);
end

function [svm,ecoc] = classificationSettings(settings)
    names = string(fieldnames(settings));
    ecocNames = ["Coding","Cost","Prior","ScoreTransform", ...
        "PredictorNames","ResponseName","CategoricalPredictors"];
    svm = settings;
    ecoc = struct();
    for name=names.'
        if any(strcmpi(name,ecocNames))
            ecoc.(name) = settings.(name);
            svm = rmfield(svm,name);
        end
    end
end

function [ensemble,tree] = ensembleSettings(settings)
    names = string(fieldnames(settings));
    tree = struct();
    treeField = find(strcmpi(names,"TreeOptions"),1);
    if ~isempty(treeField)
        tree = settings.(names(treeField));
        settings = rmfield(settings,names(treeField));
    end
    if ~any(strcmpi(fieldnames(settings),'Method')), settings.Method='Bag'; end
    if ~any(strcmpi(fieldnames(settings),'NumLearningCycles'))
        settings.NumLearningCycles = 50;
    end
    ensemble = settings;
end

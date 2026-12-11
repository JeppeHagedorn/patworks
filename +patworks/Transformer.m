classdef (Abstract) Transformer
    %Transformer - Base class for preprocessing steps: fit once, then transform
    %   Every step in patworks.preprocessing is a Transformer. FITTED =
    %   fit(STEP,CAL) learns the step's parameters from calibration spectra
    %   (a matrix or SpectralData) and OUT = transform(FITTED,NEW) applies them
    %   unchanged to new spectra. Transformers are values: keep the object fit
    %   returns; STEP itself is not changed. Use the subclasses directly or
    %   chain them with patworks.Pipeline; derive from Transformer only to
    %   write a new step (implement transformCore, and fitCore if it learns).
    %
    %   Methods:
    %       fit(STEP,X)            - learn the parameters from X
    %       fit(STEP,X,Y,Metadata=M) - also pass responses Y and a metadata
    %                                struct M (XAxis, SampleIDs, ...) to steps
    %                                that use them; others ignore them
    %       transform(FITTED,X)    - apply the fitted step; a SpectralData input
    %                                gives a SpectralData when the columns
    %                                still follow its axis, else a matrix
    %       fitTransform(STEP,X)   - fit and transform in one call: [OUT,FITTED]
    %       transformMetadata      - update axis metadata (selectors, crops)
    %       getFeatureNamesOut     - names of the output variables
    %
    %   Properties:
    %       IsFitted       - true once fit has run
    %       NumFeaturesIn  - number of calibration variables
    %       NumFeaturesOut - number of output variables
    %
    %   Notes:
    %       Fit on calibration data only and transform test data with the
    %       fitted object; fitting on test data leaks information into the test.
    %       A step whose output for each spectrum depends only on that
    %       spectrum and fixed settings (it learns nothing in fit) can
    %       override the hidden method isRowWise to return true; screenPLS
    %       then applies it once to all rows instead of once per fold.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       [cal, fitted] = fitTransform(patworks.preprocessing.MSC(), d.role("calibration"));
    %       test = transform(fitted, d.role("test"));   % uses the calibration reference
    %       patworks.plot.spectra(test);
    %
    %   See also patworks.Pipeline, patworks.SpectralData, patworks.preprocessing.SNV

    properties (SetAccess = protected)
        IsFitted (1,1) logical = false
        NumFeaturesIn (1,1) double = 0
        NumFeaturesOut (1,1) double = 0
    end

    methods
        function obj = fit(obj, X, y, options)
            %FIT - Learn parameters from calibration spectra
            %   FITTED = FIT(OBJ,X) fits using a finite real numeric matrix X.
            %   Rows are samples and columns are spectral variables. Fitting
            %   again replaces the previous calibration state.
            %
            %   FITTED = FIT(OBJ,X,Y,Metadata=M) also provides responses Y
            %   and a scalar metadata structure to context-aware steps.
            %   Ordinary preprocessing steps ignore these extra inputs.
            %
            %   FITTED = FIT(OBJ,D) accepts a patworks.SpectralData D; its
            %   responses are used when Y is omitted (its class labels for
            %   classifiers and pipelines ending in one) and its axis is
            %   passed as metadata.
            %
            %   See also transform, fitTransform, patworks.SpectralData
            arguments
                obj (1,1) patworks.Transformer
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            if obj.acceptsMissingX()
                X = patworks.preprocessing.internal.missingMatrix(X);
            else
                X = patworks.internal.matrix(X);
            end
            obj.IsFitted = false;
            obj.NumFeaturesIn = size(X, 2);
            obj.NumFeaturesOut = size(X, 2);
            obj = obj.fitWithContextCore(X,y,metadata);
            obj.IsFitted = true;
        end

        function Y = transform(obj, X, options)
            %TRANSFORM - Apply a fitted spectral transformation
            %   Y = TRANSFORM(OBJ,X) uses the stored calibration parameters.
            %   X must have the same number of columns as the fitting data.
            %
            %   Y = TRANSFORM(OBJ,X,Metadata=M) provides prediction metadata.
            %
            %   OUT = TRANSFORM(OBJ,D) for a patworks.SpectralData D returns a
            %   SpectralData when the output columns still follow the spectral
            %   axis (scatter correction, derivatives, variable selection) and a
            %   numeric matrix otherwise (scores, projections).
            %
            %   See also fit, fitTransform, patworks.SpectralData
            arguments
                obj (1,1) patworks.Transformer
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            X = obj.validateTransformInput(X);
            Y = obj.transformWithContextCore(X,metadata);
            if ~isempty(source)
                try
                    metadataOut = obj.transformMetadata(metadata);
                catch problem
                    warning('patworks:data:MetadataNotPropagated', ...
                        ['%s could not carry the spectral metadata to its output ' ...
                         '(%s); returning a numeric matrix.'], class(obj), problem.message);
                    metadataOut = struct();
                end
                Y = patworks.internal.wrapOutput(Y, source, metadataOut);
            end
        end

        function [Y, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Fit and transform calibration spectra
            %   Y = fitTransform(OBJ,X) fits a copy and transforms X.
            %
            %   [Y,FITTED] = fitTransform(...) also returns the fitted value.
            %   Keep FITTED to transform future spectra without refitting.
            %
            %   [...] = fitTransform(OBJ,X,Y,Metadata=M) forwards responses
            %   and metadata during fitting, and metadata during prediction.
            %
            %   See also fit, transform
            arguments
                obj (1,1) patworks.Transformer
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            if ~obj.acceptsMissingX()
                if isnumeric(X)
                    mustBeFinite(X);
                else
                    mustBeFinite(X.X);
                end
            end
            obj = obj.fit(X,y,Metadata=options.Metadata);
            Y = obj.transform(X,Metadata=options.Metadata);
        end

        function metadata = transformMetadata(~,metadata)
            %transformMetadata - Propagate metadata after a transformation
            %   M = transformMetadata(OBJ,M) leaves metadata unchanged by
            %   default. Feature selection and interpolation override this
            %   hook to update axes or feature labels for later steps.
            %
            %   See also Pipeline, transform
            arguments
                ~
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
        end
    end

    methods
        function names = getFeatureNamesOut(obj, names)
            %getFeatureNamesOut - Return fitted one-to-one input feature names
            %   NAMES = getFeatureNamesOut(OBJ) returns x0, x1, and so on
            %   for the fitted input width. Fitting must complete first.
            %
            %   NAMES = getFeatureNamesOut(OBJ,INPUT) returns supplied labels
            %   as a string row after checking the original input width.
            %   Overrides handle selection and generated components.
            %
            %   See also transformMetadata, patworks.Pipeline
            arguments
                obj (1,1) patworks.Transformer
                names = []
            end
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted','Fit the transformer first.');
            end
            if isempty(names)
                names = "x"+string(0:obj.NumFeaturesIn-1);
            else
                names = reshape(string(names),1,[]);
                if numel(names) ~= obj.NumFeaturesIn
                    error('patworks:estimator:FeatureMismatch', ...
                        'Supply one label per original input variable.');
                end
            end
        end
    end

    methods (Hidden)
        function tf = acceptsMissingX(~)
            %acceptsMissingX - True when fit accepts NaN (missing) predictors
            %   Steps that fit on data with missing values (FittedImputer,
            %   PCA and PLS with MissingX="em", a Pipeline whose first step
            %   accepts them) return true; fit and crossValidate then let
            %   NaN through instead of rejecting it.
            tf = false;
        end

        function tf = acceptsAnyInputWidth(~)
            %acceptsAnyInputWidth - True when transform takes any number of columns
            %   A step whose input width is set by the data it is given, not
            %   by the fit (XAxisInterpolator resamples from the axis passed
            %   at transform), returns true; transform then skips the check
            %   against NumFeaturesIn and the step checks the width itself.
            tf = false;
        end

        function tf = isRowWise(~)
            %isRowWise - True when each output row depends only on its input row
            %   Override to return true in a step that learns nothing from
            %   the data in fit and transforms every spectrum on its own
            %   (smoothing, derivatives, SNV, fixed baselines). screenPLS
            %   then computes it once for all folds, which is faster and
            %   gives the same numbers. The default false is always safe.
            tf = false;
        end

        function [Y,details] = normalizeRows(~,~) %#ok<STOUT>
            %normalizeRows - Optional row-normalization reporting hook
            error('patworks:preprocessing:NormalizationMethod', ...
                'Select a transformer that divides each spectrum by a scalar.');
        end
    end
    methods (Access = protected)
        function obj = fitWithContextCore(obj,X,~,~)
            obj = obj.fitCore(X);
        end

        function Y = transformWithContextCore(obj,X,~)
            Y = obj.transformCore(X);
        end

        function obj = fitCore(obj, ~)
        end

        function X = validateTransformInput(obj, X)
            X = patworks.internal.matrix(X);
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
    end

    methods (Abstract, Access = protected)
        Y = transformCore(obj, X)
    end
end

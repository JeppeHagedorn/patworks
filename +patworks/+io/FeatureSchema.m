classdef FeatureSchema < patworks.Transformer
    %FeatureSchema - Check that new spectra have the calibration axis, order and units
    %   OBJ = patworks.io.FeatureSchema() is a pipeline step that learns the
    %   variable identities of the calibration spectra (Metadata.FeatureNames,
    %   XAxis, XAxisUnits and FeatureUnits; a SpectralData passes its axis and
    %   units) and, at prediction, stops with an error when new spectra have a
    %   different axis, column order or units. It does not change the values.
    %   Use it first in a pipeline whose spectra come from files, so a model is
    %   never applied to misaligned columns.
    %
    %   Options:
    %       Alignment     - "strict" (default; columns must arrive in the
    %                       calibration order) or "reorder" (put columns back
    %                       in calibration order by name or axis value)
    %       AxisTolerance - largest allowed axis difference, in axis units
    %                       (default 0: exact match)
    %
    %   Properties:
    %       Schema        - the learned FeatureNames, XAxis, XAxisUnits,
    %                       FeatureUnits (those present at fit)
    %       Alignment, AxisTolerance
    %
    %   Notes:
    %       Calibration needs FeatureNames or XAxis. Prediction must supply
    %       every identity field learned at fit. Nothing is interpolated,
    %       filled or converted: NaN (a missing channel) passes unchanged,
    %       so a FittedImputer may follow the schema in a Pipeline.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       schema = fit(patworks.io.FeatureSchema(Alignment="reorder"), cal);
    %       flipped = test.metadata(); flipped.XAxis = flip(flipped.XAxis);
    %       X = transform(schema, fliplr(test.X), Metadata=flipped);   % columns put back in order
    %       isequal(X, test.X)
    %
    %   See also importSpectra, patworks.Pipeline, patworks.SpectralData
    properties (SetAccess=private)
        Alignment = "strict"
        AxisTolerance = 0
        Schema = struct()
    end
    methods
        function obj=FeatureSchema(options)
            arguments
                options.Alignment {mustBeTextScalar,mustBeMember( ...
                    options.Alignment,["strict","reorder"])} = "strict"
                options.AxisTolerance (1,1) {mustBeNumeric,mustBeReal, ...
                    mustBeFinite,mustBeNonnegative} = 0
            end
            obj.Alignment=string(options.Alignment);
            obj.AxisTolerance=double(options.AxisTolerance);
        end
        function metadata=transformMetadata(obj,metadata)
            %transformMetadata - Return metadata in calibration feature order
            %   M = transformMetadata(OBJ,M) validates incoming identities
            %   and propagates aligned feature labels and coordinates.
            arguments
                obj
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
            obj.requireFitted();
            order=obj.resolveOrder(metadata);
            vectorFields=["FeatureNames","XAxis","FeatureUnits"];
            for name=vectorFields
                key=char(name);
                if isfield(metadata,key) && ~isempty(metadata.(key))
                    value=metadata.(key);
                    if numel(value)==obj.NumFeaturesIn
                        metadata.(key)=reshape(value,1,[]);
                        metadata.(key)=metadata.(key)(order);
                    end
                end
                if isfield(obj.Schema,key)
                    metadata.(key)=obj.Schema.(key);
                end
            end
            if isfield(obj.Schema,'XAxisUnits')
                metadata.XAxisUnits=obj.Schema.XAxisUnits;
            end
        end
        function names=getFeatureNamesOut(obj,~)
            %getFeatureNamesOut - Return labels in fitted output order
            %   NAMES = getFeatureNamesOut(OBJ) returns fitted labels or
            %   coordinate-derived labels when calibration used axes only.
            obj.requireFitted();
            if isfield(obj.Schema,'FeatureNames')
                names=obj.Schema.FeatureNames;
            else
                names=compose("x_%g",obj.Schema.XAxis);
            end
        end
    end
    methods (Access=protected)
        function obj=fitWithContextCore(obj,~,~,metadata)
            obj.Schema=readSchema(metadata,obj.NumFeaturesIn,obj.AxisTolerance);
            if ~isfield(obj.Schema,'FeatureNames') && ~isfield(obj.Schema,'XAxis')
                error('patworks:io:MissingFeatureMetadata', ...
                    'Calibration needs Metadata.FeatureNames or Metadata.XAxis.');
            end
        end
        function output=transformCore(obj,X)
            output=obj.transformWithContextCore(X,struct());
        end
        function output=transformWithContextCore(obj,X,metadata)
            output=X(:,obj.resolveOrder(metadata));
        end
        function X=validateTransformInput(obj,X)
            % NaN passes unchanged (a missing channel keeps its identity).
            X=patworks.preprocessing.internal.missingMatrix(X);
            obj.requireFitted();
            if size(X,2)~=obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.',obj.NumFeaturesIn,size(X,2));
            end
        end
    end
    methods (Hidden)
        function tf=acceptsMissingX(~)
            %acceptsMissingX - True: the schema checks identities, not values
            %   NaN passes through unchanged, so a FittedImputer may follow
            %   a leading FeatureSchema in a Pipeline. The next step accepts
            %   or rejects NaN.
            tf=true;
        end
    end
    methods (Access=private)
        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted','Fit the feature schema first.');
            end
        end
        function order=resolveOrder(obj,metadata)
            required=fieldnames(obj.Schema);
            for index=1:numel(required)
                key=required{index};
                if ~isfield(metadata,key) || isempty(metadata.(key))
                    error('patworks:io:MissingFeatureMetadata', ...
                        'Prediction metadata must contain %s.',key);
                end
            end
            incoming=readSchema(metadata,obj.NumFeaturesIn,obj.AxisTolerance);
            order=1:obj.NumFeaturesIn;
            if isfield(obj.Schema,'FeatureNames')
                [found,order]=ismember(obj.Schema.FeatureNames,incoming.FeatureNames);
                if ~all(found)
                    error('patworks:io:FeatureIdentity', ...
                        'Prediction feature names must match the calibration set.');
                end
            elseif obj.Alignment=="reorder" && isfield(obj.Schema,'XAxis')
                [~,referenceOrder]=sort(obj.Schema.XAxis);
                [~,inputOrder]=sort(incoming.XAxis);
                order(referenceOrder)=inputOrder;
            end
            if obj.Alignment=="strict" && ~isequal(order,1:obj.NumFeaturesIn)
                error('patworks:io:FeatureOrder', ...
                    'Prediction variables are reordered; request Alignment="reorder" explicitly.');
            end
            if isfield(obj.Schema,'XAxis') && ...
                    any(abs(incoming.XAxis(order)-obj.Schema.XAxis)>obj.AxisTolerance)
                error('patworks:io:FeatureAxis', ...
                    'Prediction coordinates do not match the fitted physical axis.');
            end
            if isfield(obj.Schema,'XAxisUnits') && ...
                    incoming.XAxisUnits~=obj.Schema.XAxisUnits
                error('patworks:io:FeatureUnits','Prediction axis units changed.');
            end
            if isfield(obj.Schema,'FeatureUnits') && ...
                    ~isequal(incoming.FeatureUnits(order),obj.Schema.FeatureUnits)
                error('patworks:io:FeatureUnits','Prediction variable units changed.');
            end
        end
    end
end
function schema=readSchema(metadata,width,tolerance)
    schema=struct();
    if isfield(metadata,'FeatureNames') && ~isempty(metadata.FeatureNames)
        names=reshape(string(metadata.FeatureNames),1,[]);
        if numel(names)~=width || any(ismissing(names) | strlength(names)==0)
            error('patworks:io:FeatureIdentity','Supply one nonempty feature label per column.');
        end
        if numel(unique(names))~=width
            error('patworks:io:DuplicateFeatures','Feature labels must be unique.');
        end
        schema.FeatureNames=names;
    end
    if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
        values=metadata.XAxis;
        if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || ...
                numel(values)~=width || any(~isfinite(values))
            error('patworks:io:FeatureAxis','Supply one finite numeric axis coordinate per column.');
        end
        values=reshape(double(values),1,[]);
        if any(diff(sort(values))<=2*tolerance)
            error('patworks:io:FeatureAxis','Axis coordinates are duplicate or ambiguous at this tolerance.');
        end
        schema.XAxis=values;
    end
    if isfield(metadata,'XAxisUnits') && ~isempty(metadata.XAxisUnits)
        if ~(ischar(metadata.XAxisUnits) || isstring(metadata.XAxisUnits))
            error('patworks:io:FeatureUnits','XAxisUnits must be a text unit name.');
        end
        units=string(metadata.XAxisUnits);
        if ~isscalar(units) || ismissing(units) || strlength(units)==0
            error('patworks:io:FeatureUnits','XAxisUnits must be one nonempty unit name.');
        end
        schema.XAxisUnits=units;
    end
    if isfield(metadata,'FeatureUnits') && ~isempty(metadata.FeatureUnits)
        if ~(ischar(metadata.FeatureUnits) || isstring(metadata.FeatureUnits) || iscellstr(metadata.FeatureUnits))
            error('patworks:io:FeatureUnits','FeatureUnits must contain text unit names.');
        end
        units=reshape(string(metadata.FeatureUnits),1,[]);
        if isscalar(units), units=repmat(units,1,width); end
        if numel(units)~=width || any(ismissing(units) | strlength(units)==0)
            error('patworks:io:FeatureUnits','FeatureUnits needs a scalar or one unit per column.');
        end
        schema.FeatureUnits=units;
    end
end

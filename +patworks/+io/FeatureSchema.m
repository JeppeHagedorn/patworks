classdef FeatureSchema < patworks.Transformer
    %FeatureSchema - Validate and explicitly align fitted feature identities
    %   OBJ = FeatureSchema learns Metadata.FeatureNames, XAxis and
    %   XAxisUnits from calibration. At least names or an axis is required.
    %   Prediction must supply every learned identity field. No missing
    %   variable is filled and no interpolation or unit conversion occurs.
    %
    %   OBJ = FeatureSchema(Alignment="reorder",AxisTolerance=T) permits
    %   explicit column reordering to the calibration identities. Default
    %   "strict" requires their original order. AxisTolerance defaults to
    %   zero and is measured in the supplied axis units. FeatureUnits is
    %   also validated when supplied as scalar or per-variable metadata.
    %
    %   See also patworks.io.importSpectra, patworks.Pipeline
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
                error('patworks:integration:MissingFeatureMetadata', ...
                    'Calibration needs Metadata.FeatureNames or Metadata.XAxis.');
            end
        end
        function output=transformCore(obj,X)
            output=obj.transformWithContextCore(X,struct());
        end
        function output=transformWithContextCore(obj,X,metadata)
            output=X(:,obj.resolveOrder(metadata));
        end
    end
    methods (Access=private)
        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:NotFitted','Fit the feature schema first.');
            end
        end
        function order=resolveOrder(obj,metadata)
            required=fieldnames(obj.Schema);
            for index=1:numel(required)
                key=required{index};
                if ~isfield(metadata,key) || isempty(metadata.(key))
                    error('patworks:integration:MissingFeatureMetadata', ...
                        'Prediction metadata must contain %s.',key);
                end
            end
            incoming=readSchema(metadata,obj.NumFeaturesIn,obj.AxisTolerance);
            order=1:obj.NumFeaturesIn;
            if isfield(obj.Schema,'FeatureNames')
                [found,order]=ismember(obj.Schema.FeatureNames,incoming.FeatureNames);
                if ~all(found)
                    error('patworks:integration:FeatureIdentity', ...
                        'Prediction feature names must match the calibration set.');
                end
            elseif obj.Alignment=="reorder" && isfield(obj.Schema,'XAxis')
                [~,referenceOrder]=sort(obj.Schema.XAxis);
                [~,inputOrder]=sort(incoming.XAxis);
                order(referenceOrder)=inputOrder;
            end
            if obj.Alignment=="strict" && ~isequal(order,1:obj.NumFeaturesIn)
                error('patworks:integration:FeatureOrder', ...
                    'Prediction variables are reordered; request Alignment="reorder" explicitly.');
            end
            if isfield(obj.Schema,'XAxis') && ...
                    any(abs(incoming.XAxis(order)-obj.Schema.XAxis)>obj.AxisTolerance)
                error('patworks:integration:FeatureAxis', ...
                    'Prediction coordinates do not match the fitted physical axis.');
            end
            if isfield(obj.Schema,'XAxisUnits') && ...
                    incoming.XAxisUnits~=obj.Schema.XAxisUnits
                error('patworks:integration:FeatureUnits','Prediction axis units changed.');
            end
            if isfield(obj.Schema,'FeatureUnits') && ...
                    ~isequal(incoming.FeatureUnits(order),obj.Schema.FeatureUnits)
                error('patworks:integration:FeatureUnits','Prediction variable units changed.');
            end
        end
    end
end
function schema=readSchema(metadata,width,tolerance)
    schema=struct();
    if isfield(metadata,'FeatureNames') && ~isempty(metadata.FeatureNames)
        names=reshape(string(metadata.FeatureNames),1,[]);
        if numel(names)~=width || any(ismissing(names) | strlength(names)==0)
            error('patworks:integration:FeatureIdentity','Supply one nonempty feature label per column.');
        end
        if numel(unique(names))~=width
            error('patworks:integration:DuplicateFeatures','Feature labels must be unique.');
        end
        schema.FeatureNames=names;
    end
    if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
        values=metadata.XAxis;
        if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || ...
                numel(values)~=width || any(~isfinite(values))
            error('patworks:integration:FeatureAxis','Supply one finite numeric axis coordinate per column.');
        end
        values=reshape(double(values),1,[]);
        if any(diff(sort(values))<=2*tolerance)
            error('patworks:integration:FeatureAxis','Axis coordinates are duplicate or ambiguous at this tolerance.');
        end
        schema.XAxis=values;
    end
    if isfield(metadata,'XAxisUnits') && ~isempty(metadata.XAxisUnits)
        if ~(ischar(metadata.XAxisUnits) || isstring(metadata.XAxisUnits))
            error('patworks:integration:FeatureUnits','XAxisUnits must be a text unit name.');
        end
        units=string(metadata.XAxisUnits);
        if ~isscalar(units) || ismissing(units) || strlength(units)==0
            error('patworks:integration:FeatureUnits','XAxisUnits must be one nonempty unit name.');
        end
        schema.XAxisUnits=units;
    end
    if isfield(metadata,'FeatureUnits') && ~isempty(metadata.FeatureUnits)
        if ~(ischar(metadata.FeatureUnits) || isstring(metadata.FeatureUnits) || iscellstr(metadata.FeatureUnits))
            error('patworks:integration:FeatureUnits','FeatureUnits must contain text unit names.');
        end
        units=reshape(string(metadata.FeatureUnits),1,[]);
        if isscalar(units), units=repmat(units,1,width); end
        if numel(units)~=width || any(ismissing(units) | strlength(units)==0)
            error('patworks:integration:FeatureUnits','FeatureUnits needs a scalar or one unit per column.');
        end
        schema.FeatureUnits=units;
    end
end

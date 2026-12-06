classdef (Abstract) Selector < patworks.Transformer
    %Selector - Abstract base value class for column-subset feature selectors

    properties (SetAccess = protected)
        SupportMask = false(1, 0)
    end

    methods
        function support = getSupport(obj, options)
            %getSupport - Return a fitted feature mask or one-based indices
            arguments
                obj (1,1) patworks.featureSelection.internal.Selector
                options.Indices (1,1) {mustBeA(options.Indices, 'logical')} = false
            end
            requireFitted(obj);
            support = obj.SupportMask;
            if options.Indices
                support = find(support);
            end
        end

        function X = inverseTransform(obj, Y)
            %inverseTransform - Reinsert selected columns into a zero matrix
            arguments
                obj (1,1) patworks.featureSelection.internal.Selector
                Y {mustBeNumeric, mustBeReal, mustBeFinite}
            end
            requireFitted(obj);
            if ~ismatrix(Y) || issparse(Y) || size(Y, 1) < 1 || size(Y, 2) ~= obj.NumFeaturesOut
                error('patworks:estimator:FeatureMismatch', ...
                    'Input must have the selected feature count.');
            end
            X = zeros(size(Y, 1), obj.NumFeaturesIn);
            X(:, obj.SupportMask) = double(Y);
        end

        function names = getFeatureNamesOut(obj, names)
            %getFeatureNamesOut - Select feature labels using the fitted mask
            arguments
                obj (1,1) patworks.featureSelection.internal.Selector
                names = []
            end
            requireFitted(obj);
            if isempty(names)
                names = "x" + string(0:obj.NumFeaturesIn - 1);
            else
                names = reshape(string(names), 1, []);
                if numel(names) ~= obj.NumFeaturesIn
                    error('patworks:estimator:FeatureMismatch', ...
                        'Supply one label per original variable.');
                end
            end
            names = names(obj.SupportMask);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Select spectral coordinates and feature names
            arguments
                obj (1,1) patworks.featureSelection.internal.Selector
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            requireFitted(obj);
            if isfield(metadata, 'XAxis')
                metadata.XAxis = selectValues(metadata.XAxis, obj.SupportMask);
            elseif isprop(obj, 'Axis') && ~isempty(obj.Axis)
                metadata.XAxis = obj.Axis(obj.SupportMask);
            end
            if isfield(metadata, 'FeatureNames')
                metadata.FeatureNames = selectValues(metadata.FeatureNames, obj.SupportMask);
            end
            if isfield(metadata, 'FeatureUnits') && ~isempty(metadata.FeatureUnits) && ...
                    ~ischar(metadata.FeatureUnits) && ~isscalar(metadata.FeatureUnits)
                metadata.FeatureUnits = selectValues(metadata.FeatureUnits, obj.SupportMask);
            end
            % Spectra that later steps learn from (EPO, GLSW, transfer) keep
            % the same variables as X.
            for field = ["XSource", "XExternal"]
                if isfield(metadata, field) && isnumeric(metadata.(field)) && ...
                        ismatrix(metadata.(field)) && ...
                        size(metadata.(field), 2) == numel(obj.SupportMask)
                    metadata.(field) = metadata.(field)(:, obj.SupportMask);
                end
            end
        end
    end

    methods (Access = protected)
        function obj = setMask(obj, mask)
            obj.SupportMask = reshape(logical(mask), 1, []);
            obj.NumFeaturesOut = nnz(obj.SupportMask);
        end

        function Y = transformCore(obj, X)
            if ~any(obj.SupportMask)
                warning('patworks:featureSelection:NoFeaturesSelected', ...
                    'No variables meet the selection criteria.');
            end
            Y = X(:, obj.SupportMask);
        end
    end
end

function requireFitted(obj)
    if ~obj.IsFitted
        error('patworks:estimator:NotFitted', ...
            'Fit the selector and retain the returned value.');
    end
end

function selected = selectValues(values, mask)
    if isvector(values) && numel(values) == numel(mask)
        selected = values(mask);
    elseif ismatrix(values) && size(values, 2) == numel(mask)
        selected = values(:, mask);
    else
        error('patworks:estimator:FeatureMismatch', ...
            'Metadata must align with the original feature width.');
    end
end

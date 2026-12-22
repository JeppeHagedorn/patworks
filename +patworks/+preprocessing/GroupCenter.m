classdef GroupCenter < patworks.Transformer
    %GroupCenter - Center spectra by the mean spectrum of their known group
    %   OBJ = patworks.preprocessing.GroupCenter() learns the mean spectrum of
    %   each calibration group (batch, instrument, day, ...) and subtracts from
    %   each sample the mean of its own group, which removes offsets between
    %   groups. Use it when every new sample belongs to a group seen in
    %   calibration; use MeanCenter for one global mean.
    %
    %   The groups are passed as metadata, one label (number or text) per row:
    %   fit(OBJ, X, Y, Metadata=M) and transform(FITTED, X, Metadata=M) with
    %   M.GroupLabels (or the field named by MetadataField).
    %
    %   Options:
    %       Mode          - "within" (default): subtract the sample's own group
    %                       mean; "centroid": subtract the average of the group
    %                       means (labels then only needed for fit)
    %       MetadataField - metadata field that holds the labels (default "GroupLabels")
    %       PooledScale   - also divide each variable by its pooled within-group
    %                       standard deviation (default false)
    %       UnseenGroup   - label not seen in calibration: "error" (default) or
    %                       "centroid" (subtract the average of the group means)
    %
    %   Properties:
    %       GroupNames, GroupMeans, GroupCounts - calibration groups, their mean
    %                       spectra and sizes
    %       Centroid      - average of the group means (each group weighs equally)
    %       Scale         - pooled SD per variable (ones if PooledScale=false)
    %   inverseTransform(FITTED,Z,Metadata=M) adds the group means back.
    %
    %   Example:
    %       d = patworks.datasets.load("corn");   % 80 samples on three instruments
    %       meta = struct("GroupLabels", d.Samples.Instrument);
    %       fitted = fit(patworks.preprocessing.GroupCenter(), d, [], Metadata=meta);
    %       out = transform(fitted, d, Metadata=meta);
    %       patworks.plot.spectra(out, ColorBy="Instrument");
    %
    %   See also MeanCenter, BlockScaler, VastScaler, patworks.Pipeline

    properties (SetAccess = private)
        Mode
        MetadataField
        UnseenGroup
        PooledScale
        GroupNames = []
        GroupMeans = []
        GroupCounts = []
        Centroid = []
        Scale = []
    end

    methods
        function obj = GroupCenter(options)
            arguments
                options.Mode (1,1) string {mustBeMember(options.Mode, ["within", "centroid"])} = "within"
                options.MetadataField (1,1) string = "GroupLabels"
                options.PooledScale (1,1) logical = false
                options.UnseenGroup (1,1) string {mustBeMember(options.UnseenGroup, ["error", "centroid"])} = "error"
            end
            if ismissing(options.MetadataField) || ~isvarname(options.MetadataField)
                error('patworks:preprocessing:InvalidMetadataField', ...
                    'MetadataField must name a valid structure field.');
            end
            obj.Mode = options.Mode;
            obj.MetadataField = options.MetadataField;
            obj.UnseenGroup = options.UnseenGroup;
            obj.PooledScale = options.PooledScale;
        end

        function X = inverseTransform(obj, Y, options)
            %inverseTransform - Restore offsets using the original group IDs
            arguments
                obj (1,1) patworks.preprocessing.GroupCenter
                Y
                options.Metadata (1,1) struct = struct()
            end
            Y = obj.validateTransformInput(Y);
            X = Y .* obj.Scale + obj.offsets(size(Y, 1), options.Metadata);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            [obj.GroupNames, codes] = obj.readLabels(metadata, size(X, 1));
            nGroups = numel(obj.GroupNames);
            obj.GroupCounts = accumarray(codes, 1, [nGroups, 1]);
            obj.GroupMeans = zeros(nGroups, size(X, 2));
            for i = 1:nGroups
                rows = X(codes == i, :);
                obj.GroupMeans(i, :) = mean(rows, 1);
                % The mean of repeated decimals is rounded, which would
                % give a constant channel a pooled SD of about eps.
                constant = all(rows == rows(1, :), 1);
                obj.GroupMeans(i, constant) = rows(1, constant);
            end
            obj.Centroid = mean(obj.GroupMeans, 1);

            if obj.PooledScale
                degrees = size(X, 1) - nGroups;
                if degrees < 1
                    error('patworks:preprocessing:InsufficientRows', ...
                        'Pooled dispersion requires within-group replication.');
                end
                residual = X - obj.GroupMeans(codes, :);
                obj.Scale = vecnorm(residual, 2, 1) / sqrt(degrees);
                obj.Scale(obj.Scale == 0) = 1;
            else
                obj.Scale = ones(1, size(X, 2));
            end
            if any(~isfinite(obj.GroupMeans), 'all') || any(~isfinite(obj.Scale))
                error('patworks:preprocessing:NumericalRange', ...
                    'Group statistics exceed floating-point range.');
            end
        end

        function Y = transformWithContextCore(obj, X, metadata)
            Y = (X - obj.offsets(size(X, 1), metadata)) ./ obj.Scale;
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end
    end

    methods (Access = private)
        function [groups, codes, labels] = readLabels(obj, metadata, count)
            if ~isfield(metadata, obj.MetadataField)
                error('patworks:preprocessing:MissingGroupLabels', ...
                    'Provide one known group ID per row in Metadata.%s.', obj.MetadataField);
            end
            supplied = metadata.(obj.MetadataField);
            [groups, codes, labels] = patworks.classification.internal.nativeClassLabels(supplied, count);
            if iscategorical(supplied) || iscell(supplied)
                groups = string(groups);
                labels = string(labels);
            end
        end

        function offset = offsets(obj, count, metadata)
            if obj.Mode == "centroid"
                offset = obj.Centroid;
                return
            end
            [~, ~, labels] = obj.readLabels(metadata, count);
            if isstring(labels) ~= isstring(obj.GroupNames)
                error('patworks:preprocessing:GroupLabelType', ...
                    'Use the fitted numeric or text group ID type.');
            end
            [known, locations] = ismember(labels, obj.GroupNames);
            if ~all(known) && obj.UnseenGroup == "error"
                error('patworks:preprocessing:UnseenGroup', ...
                    'A sample belongs to a group absent from calibration.');
            end
            offset = repmat(obj.Centroid, count, 1);
            offset(known, :) = obj.GroupMeans(locations(known), :);
        end
    end
end

classdef WorkflowMetadata
    %WorkflowMetadata - Route explicit sample fields within fitted workflows

    methods (Static)
        function names = names(value)
            if isempty(value)
                names = strings(0, 1);
                return
            end
            if ~((ischar(value) && isrow(value)) || isstring(value) || iscellstr(value)) || ~isvector(value)
                error('patworks:regression:WorkflowMetadata', 'SampleMetadataFields must be a text vector.');
            end
            names = string(value(:));
            if any(ismissing(names)) || any(~arrayfun(@(v) isvarname(char(v)), names))
                error('patworks:regression:WorkflowMetadata', 'Sample metadata names must be valid field identifiers.');
            end
            names = unique(names, 'stable');
        end

        function [static, sample, groups] = partition(metadata, sample, fields, groupField, n)
            static = metadata;
            names = patworks.regression.internal.WorkflowMetadata.names(fields);
            groupField = string(groupField);
            if ismissing(groupField) || (strlength(groupField) > 0 && ~isvarname(char(groupField)))
                error('patworks:regression:WorkflowMetadata', 'GroupField must be empty or a valid metadata field.');
            end
            if strlength(groupField) > 0
                names = unique([names; groupField], 'stable');
            end
            if ~isempty(intersect(fieldnames(static), fieldnames(sample)))
                error('patworks:modelSelection:MetadataOverlap', 'Static and sample metadata fields cannot overlap.');
            end
            for name = names(:).'
                if isfield(static, name)
                    sample.(name) = static.(name);
                    static = rmfield(static, name);
                elseif ~isfield(sample, name)
                    error('patworks:regression:WorkflowMetadata', 'Missing declared sample metadata field %s.', name);
                end
            end
            sampleNames = fieldnames(sample);
            for index = 1:numel(sampleNames)
                if size(sample.(sampleNames{index}), 1) ~= n
                    error('patworks:modelSelection:SampleMetadataSize', ...
                        'Every sample metadata field must have one row per sample.');
                end
            end
            groups = [];
            if strlength(groupField) > 0
                groups = sample.(groupField);
                patworks.regression.internal.WorkflowMetadata.groupCodes(groups, n);
            end
        end

        function result = rows(static, sample, indices)
            result = static;
            names = fieldnames(sample);
            for index = 1:numel(names)
                array = sample.(names{index});
                subs = repmat({':'}, 1, max(2, ndims(array)));
                subs{1} = indices;
                result.(names{index}) = array(subs{:});
            end
        end

        function codes = groupCodes(value, n)
            valid = isnumeric(value) || islogical(value) || isstring(value) || ...
                iscellstr(value) || iscategorical(value);
            if ~valid || ~isvector(value) || numel(value) ~= n || ...
                    (isnumeric(value) && (~isreal(value) || any(~isfinite(value), 'all'))) || ...
                    (isstring(value) && any(ismissing(value), 'all')) || ...
                    (iscategorical(value) && any(isundefined(value), 'all'))
                error('patworks:regression:WorkflowGroups', ...
                    'Group metadata must contain one finite nonmissing label per sample.');
            end
            [~, ~, codes] = unique(value(:), 'stable');
        end
    end
end

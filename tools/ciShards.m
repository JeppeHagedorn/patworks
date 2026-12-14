function [shard, estimate] = ciShards(names, count, options)
    %ciShards - Assign test classes to CI shards, balanced by measured time
    %   SHARD = ciShards(NAMES,COUNT) returns, for each test-class name in
    %   NAMES, the shard (1..COUNT) that runs it. Classes listed in
    %   tools/ciTestTimes.json are placed first, longest first (equal times
    %   in name order), each on the shard with the least time so far (the
    %   lowest-numbered one on a tie). Classes not listed follow in name
    %   order with the median listed time.
    %
    %   The result depends only on NAMES, COUNT and the timing file, so the
    %   shards of one run, on any operating system, compute the same
    %   partition: every class runs in exactly one shard. A new class never
    %   moves a listed one. Refresh the times with tools/ciTestTimes.py when
    %   the shard durations drift apart.
    %
    %   [SHARD,ESTIMATE] = ciShards(...) also returns the estimated seconds
    %   of each shard (1-by-COUNT).
    %
    %   ciShards(...,TimesFile=FILE) reads another timing file.
    %
    %   Example:
    %       [shard, seconds] = ciShards(["ATest" "BTest" "CTest"], 2)
    %
    %   See also ciValidate
    arguments
        names {mustBeText}
        count (1,1) {mustBeNumeric,mustBeInteger,mustBePositive}
        options.TimesFile {mustBeTextScalar} = ...
            fullfile(fileparts(mfilename('fullpath')), 'ciTestTimes.json')
    end
    names = reshape(string(names), [], 1);
    if any(names == "") || numel(unique(names)) ~= numel(names)
        error('patworks:ci:InvalidShardNames', ...
            'Test-class names must be non-empty and unique.');
    end
    known = strings(0, 1);
    measuredSeconds = zeros(0, 1);
    if isfile(options.TimesFile)
        decoded = jsondecode(fileread(options.TimesFile));
        if ~isempty(decoded.classes)
            known = reshape(string({decoded.classes.name}), [], 1);
            measuredSeconds = reshape(double([decoded.classes.seconds]), [], 1);
        end
    end
    fallback = 1;
    if ~isempty(measuredSeconds)
        fallback = median(measuredSeconds);
    end
    [isKnown, where] = ismember(names, known);
    weight = repmat(fallback, size(names));
    weight(isKnown) = measuredSeconds(where(isKnown));

    % Name order first; the stable sort then keeps it among equal times.
    [~, byName] = sort(names);
    listed = byName(isKnown(byName));
    [~, longest] = sort(weight(listed), 'descend');
    order = [listed(longest); byName(~isKnown(byName))];

    shard = zeros(size(names));
    estimate = zeros(1, double(count));
    for index = reshape(order, 1, [])
        [~, target] = min(estimate);
        shard(index) = target;
        estimate(target) = estimate(target) + weight(index);
    end
end

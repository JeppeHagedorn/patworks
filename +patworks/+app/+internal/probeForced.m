function done = probeForced(obj, what)
    % Temporary probe: which callbacks make MATLAB update a plot at once?
    persistent count
    if isempty(count), count = 0; end
    if isempty(getenv('PATWORKS_TRACE')) || count > 400, done = []; return, end
    count = count + 1;
    found = findall(obj, 'Type', 'axes');
    parts = cell(1, numel(found));
    for k = 1:numel(found)
        parts{k} = event.listener(found(k), 'MarkedClean', ...
            @(~, ~) patworks.app.internal.tracePoint(['FORCED in ' what]));
    end
    done = onCleanup(@() cellfun(@delete, parts));
end

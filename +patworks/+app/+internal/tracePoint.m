function tracePoint(text)
    % Temporary: one line per step, to see where MATLAB stops.
    persistent start
    if isempty(start), start = tic; end
    fprintf('  T %8.2f %s\n', toc(start), text);
end

function tracePoint(text)
    % Temporary probe: one line per event with the call stack.
    persistent file
    if isempty(file)
        file = -1;
        name = getenv('PATWORKS_TRACE');
        if ~isempty(name), file = fopen(name, 'a'); end
    end
    if file < 0, return, end
    calls = dbstack(1);
    fprintf(file, '%s %s | %s\n', char(datetime('now', Format='HH:mm:ss.SSS')), text, ...
        strjoin({calls.name}, ' < '));
end

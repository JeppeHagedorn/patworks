function tf = insideApp()
    % Temporary probe: did the timer interrupt code of an app window?
    tf = false;
    if isempty(getenv('PATWORKS_PROBE_FIX')), return, end
    calls = dbstack('-completenames');
    names = {calls.name};
    first = find(strcmp(names, 'timercb'), 1);
    if isempty(first), return, end
    calls = calls(first+1:end);
    tf = any(contains({calls.file}, [filesep, '+app', filesep]));
end

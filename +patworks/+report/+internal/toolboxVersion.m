function value = toolboxVersion()
    %toolboxVersion - PATworks version text, e.g. "0.18.0"
    %   Uses patworks.version when such a function exists, otherwise the
    %   "Version" line of +patworks/Contents.m; "unknown" when neither is found.
    value = "unknown";
    if exist('patworks.version', 'file') == 2
        try
            value = string(feval('patworks.version'));
            return
        catch
            % fall back to Contents.m below
        end
    end
    packageFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    contents = fullfile(packageFolder, 'Contents.m');
    if isfile(contents)
        tokens = regexp(fileread(contents), 'Version\s+(\S+)', 'tokens', 'once');
        if ~isempty(tokens)
            value = string(tokens{1});
        end
    end
end

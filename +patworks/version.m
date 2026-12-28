function value = version()
    %version - PATworks version as text, for example "1.3.0"
    %   V = patworks.version returns the version of the PATworks copy that
    %   MATLAB runs, as a string. Use it to record in a script or a saved
    %   result which toolbox version produced it; patworks.report.calibration
    %   records the same value in its provenance section.
    %
    %   The value is the "Version" line of the package's Contents.m, the
    %   same text that ver and the toolbox installer show. When that file is
    %   missing or empty the value is "unknown" and the function warns, once
    %   per session (patworks:version:Unreadable): the copy is then damaged,
    %   and other files may be empty too. patworks.doctor checks some of them.
    %
    %   Example:
    %       provenance = struct("PATworks", patworks.version, "MATLAB", string(version));
    %       disp(provenance)
    %
    %   See also patworks.setup, patworks.doctor, patworks.report.calibration, version
    persistent hasWarned
    value = "unknown";
    contents = fullfile(fileparts(mfilename('fullpath')), 'Contents.m');
    if isfile(contents)
        tokens = regexp(fileread(contents), 'Version\s+(\S+)', 'tokens', 'once');
        if ~isempty(tokens)
            value = string(tokens{1});
        end
    end
    if value == "unknown" && isempty(hasWarned)
        hasWarned = true;
        warning('patworks:version:Unreadable', ...
            ['PATworks cannot read its version from Contents.m in %s. This copy of the toolbox ' ...
            'seems damaged, and other files may be empty too. Copy or install the toolbox again.'], ...
            fileparts(contents));
    end
end

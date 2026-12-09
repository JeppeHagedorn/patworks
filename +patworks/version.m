function value = version()
    %version - PATworks version as text, for example "0.20.0"
    %   V = patworks.version returns the version of the PATworks copy that
    %   MATLAB runs, as a string. Use it to record in a script or a saved
    %   result which toolbox version produced it; patworks.report.calibration
    %   records the same value in its provenance section.
    %
    %   The value is the "Version" line of the package's Contents.m, the
    %   same text that ver and the toolbox installer show; "unknown" when
    %   that file cannot be read.
    %
    %   Example:
    %       provenance = struct("PATworks", patworks.version, "MATLAB", string(version));
    %       disp(provenance)
    %
    %   See also patworks.setup, patworks.report.calibration, version
    value = "unknown";
    contents = fullfile(fileparts(mfilename('fullpath')), 'Contents.m');
    if isfile(contents)
        tokens = regexp(fileread(contents), 'Version\s+(\S+)', 'tokens', 'once');
        if ~isempty(tokens)
            value = string(tokens{1});
        end
    end
end

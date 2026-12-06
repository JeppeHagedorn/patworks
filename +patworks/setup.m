function setup
    %setup - Add PATworks to the MATLAB path for this session
    %   patworks.setup adds the repository root (the folder that holds
    %   +patworks) to the MATLAB path. Use it once per session when you run
    %   PATworks from a cloned or unzipped folder; an installed toolbox is
    %   already on the path. It adds nothing else (no examples or developer
    %   folders) and does not save the path.
    %
    %   Example:
    %       patworks.setup
    %       disp(which("patworks.SpectralData"))
    %
    %   See also patworks.GettingStarted, addpath
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
end

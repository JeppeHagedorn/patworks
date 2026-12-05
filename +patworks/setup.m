function setup
    %SETUP - Add the PATworks package root to the current MATLAB path
    %   patworks.setup adds only the parent of the +patworks folder.
    %   Examples and developer folders are not added. The saved MATLAB path
    %   is unchanged. Installed toolboxes already expose this package root.
    %
    %   See also patworks.GettingStarted, addpath
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
end

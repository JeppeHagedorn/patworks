function setup
    %SETUP - Compatibility entry point for a PATworks source checkout
    %   SETUP delegates to patworks.setup. Prefer the qualified entry point
    %   to distinguish it from setup functions belonging to other toolboxes.
    %   This compatibility wrapper is excluded from the installer.
    %
    %   See also patworks.setup, patworks.GettingStarted,
    %       runPATworksTests
    patworks.setup;
end

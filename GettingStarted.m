function result = GettingStarted
    %GettingStarted - Compatibility entry point for a PATworks checkout
    %   RESULT = GettingStarted delegates to patworks.GettingStarted.
    %   Prefer the qualified entry point to distinguish it from other
    %   toolboxes. This wrapper is excluded from the installer.
    %
    %   See also patworks.GettingStarted, patworks.setup
    result = patworks.GettingStarted;
end

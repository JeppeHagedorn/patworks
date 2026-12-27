function states = appGalleryStates()
    %appGalleryStates - Registry of the app windows and states renderAppGallery captures
    %   STATES = appGalleryStates() returns a struct array with one element
    %   per gallery state:
    %
    %       Name        - file-name stem, lower case with hyphens; unique
    %       Description - one sentence: what the reviewer should look at
    %       Kind        - "app": Build returns one app window (an object with
    %                     a Figure property, or a uifigure); it is captured
    %                     with exportapp at every gallery size.
    %                     "figures": every figure Build opens is captured
    %                     with exportgraphics at its own size (classic
    %                     inspectors, one window per view).
    %       Data        - function handle with no inputs that returns the
    %                     input of Build (loaded outside the timed region)
    %       Build       - function handle taking the output of Data and a
    %                     window position [left bottom width height] ([] for
    %                     "figures"); it opens the window hidden
    %                     (Visible="off") at that position, so it is never
    %                     resized before the capture, drives it to the state
    %                     through its public methods and returns it
    %
    %   The states live in one file per window under tools/+appGallery
    %   (appGallery.preprocessingStates, appGallery.modelStates, ...), so
    %   that builders of different windows do not edit the same file. To add
    %   a state, add one appGallery.entry(...) line to its window's file. To
    %   add a window, add a file <window>States.m there with a local opener
    %   like openPreprocessing (the class name written once) and list it
    %   below.
    %
    %   Example:
    %       states = appGalleryStates();
    %       disp([states.Name].')
    %
    %   See also renderAppGallery, appGallery.entry, benchmarkPreprocessingApp

    states = [ ...
        appGallery.preprocessingStates()
        appGallery.dataStates()
        appGallery.modelStates()
        appGallery.compareStates()
        appGallery.experimentStates()
        appGallery.responseSurfaceStates()
        appGallery.inspectorStates()
        appGallery.cvSchemeStates()
        appGallery.variableSelectionStates()
        appGallery.exploreStates()
        appGallery.classificationStates()
        appGallery.validationStates()
        appGallery.diagnosticsStates()
        appGallery.predictStates()
        appGallery.workbenchStates()];
end

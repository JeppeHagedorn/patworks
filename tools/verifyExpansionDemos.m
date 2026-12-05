function report = verifyExpansionDemos()
    %verifyExpansionDemos - Export the new calibration workflow examples
    %   REPORT = verifyExpansionDemos runs the expansion demonstrations and
    %   writes a native PNG/HTML gallery under artifacts/expansion_demos.
    %
    %   See also runDemos, demoInnerRelations
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    stream = RandStream.getGlobalStream(); state = stream.State;
    cleanup = onCleanup(@() restoreState(originalPath,stream,state)); %#ok<NASGU>
    addpath(root,fullfile(root,'examples'));
    report = runDemos(Names=["demoInnerRelations","demoSelectionExpansion", ...
        "demoUncertaintyFusion","demoModelExpansion", ...
        "demoMultiBlockExpansion","demoHandoffExpansion","demoMultiwayModels", ...
        "demoPreprocessingWorkflow","demoBeerTuning","demoSpectralDiagnostics"], ...
        OutputFolder=fullfile(root,'artifacts','expansion_demos'),Visible='off');
    assert(isequal(RandStream.getGlobalStream(),stream) && isequal(stream.State,state), ...
        'patworks:demos:RNGChanged','Expansion demos changed caller RNG state.');
    report.RandomStreamPreserved = true;
end

function restoreState(originalPath,stream,state)
    RandStream.setGlobalStream(stream); stream.State = state;
    path(originalPath);
end

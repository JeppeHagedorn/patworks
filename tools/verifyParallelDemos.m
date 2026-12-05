function report=verifyParallelDemos()
    %verifyParallelDemos - Export the parallel release workflow gallery
    %   REPORT = verifyParallelDemos runs thirteen generated-data examples
    %   and saves PNG, HTML and JSON under artifacts/parallel_demos.
    %
    %   See also runDemos, demoParallelWorkflows
    root=fileparts(fileparts(mfilename('fullpath')));
    originalPath=path; stream=RandStream.getGlobalStream(); state=stream.State;
    cleanup=onCleanup(@() restoreSession(originalPath,stream,state)); %#ok<NASGU>
    addpath(root,fullfile(root,'examples'));
    names=["demoInnerRelations","demoSelectionExpansion","demoUncertaintyFusion", ...
        "demoModelExpansion","demoMultiBlockExpansion","demoHandoffExpansion", ...
        "demoInfluenceExplorer","demoSpectralExplainability","demoExperimentalDesign", ...
        "demoFutureBatchMonitoring","demoSelectionStability","demoMultiwayModels", ...
        "demoParallelWorkflows"];
    report=runDemos(Names=names,OutputFolder=fullfile(root,'artifacts','parallel_demos'),Visible='off');
    assert(isequal(RandStream.getGlobalStream(),stream) && isequal(stream.State,state), ...
        'patworks:demos:RNG','Integrated examples changed caller randomness.');
    report.RandomStreamPreserved=true;
end
function restoreSession(originalPath,stream,state)
    path(originalPath); RandStream.setGlobalStream(stream); stream.State=state;
end

function verifyOptimizationExport
    %verifyOptimizationExport - Recheck path search and export matched inputs
    %   verifyOptimizationExport runs analysis and focused path tests, then
    %   exports synthetic inputs for the actual Python workflow comparison.
    %   Run after complete release validation; it does not build an add-on.
    %
    %   See also validateRelease, exportOptimizationBenchmarkData
    root = fileparts(fileparts(mfilename('fullpath')));
    original = path; cleanup = onCleanup(@() path(original));
    addpath(root,fullfile(root,'tools'));
    buildtool check
    results = runtests(fullfile(root,'tests','PLSPathSearchTest.m'));
    report = struct('Count',numel(results),'Passed',sum([results.Passed]), ...
        'Failed',sum([results.Failed]),'Incomplete',sum([results.Incomplete]));
    fileID = fopen(fullfile(root,'artifacts','optimization_final_checks.json'),'w');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
    clear fileCleanup
    assertSuccess(results);
    exportOptimizationBenchmarkData;
end

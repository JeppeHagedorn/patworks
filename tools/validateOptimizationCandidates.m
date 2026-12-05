function validateOptimizationCandidates
    %validateOptimizationCandidates - Verify speed changes before measurement
    %   validateOptimizationCandidates runs focused numerical, validation
    %   and path-search tests, then the isolated remaining prototypes.
    %   A failing check stops execution before candidate timing continues.
    %
    %   See also benchmarkOptimization, runTests
    root = fileparts(fileparts(mfilename('fullpath')));
    original = path; cleanup = onCleanup(@() path(original));
    addpath(root,fullfile(root,'tools'),fullfile(root,'tests'));
    files = {'PLSVarianceOptimizationTest.m','PreprocessingOptimizationTest.m', ...
        'PLSPathSearchTest.m','CrossValidationTest.m','ModelsReferenceTest.m','ReferenceTest.m'};
    suites = cell(size(files));
    for index=1:numel(files)
        suites{index} = matlab.unittest.TestSuite.fromFile(fullfile(root,'tests',files{index}));
    end
    results = run([suites{:}]);
    report = struct('Count',numel(results),'Passed',sum([results.Passed]), ...
        'Failed',sum([results.Failed]),'Incomplete',sum([results.Incomplete]));
    fileID = fopen(fullfile(root,'artifacts','optimization_focused_tests.json'),'w');
    fileCleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',jsonencode(report,PrettyPrint=true));
    assertSuccess(results);
    probePLSOptimizationMeanReuse;
    probeScalerBranchOptimization;
end

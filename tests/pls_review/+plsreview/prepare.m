function prepare(testCase)
    %PREPARE - Add isolated source and review-test path fixtures
    %   PREPARE(TESTCASE) registers path restoration with TESTCASE.
    reviewFolder = fileparts(fileparts(mfilename('fullpath')));
    projectRoot = fileparts(fileparts(reviewFolder));
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture(projectRoot));
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture(reviewFolder));
end

classdef CanonicalPathCompatibilityTest < matlab.unittest.TestCase
    %CanonicalPathCompatibilityTest - Resolve package paths without Java
    methods (Test)
        function existingFileAndFolderHaveAbsoluteIdentities(testCase)
            folder=string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            file=fullfile(folder,'existing.txt');fid=fopen(file,'w');fclose(fid);
            testCase.verifyEqual(patworks.internal.canonicalPath(folder),folder);
            testCase.verifyEqual(patworks.internal.canonicalPath(file),file);
        end
        function futureNestedPathsResolveDotsBeforeContainmentChecks(testCase)
            folder=string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            path=fullfile(folder,'future','..','new folder','payload.m');
            expected=fullfile(folder,'new folder','payload.m');
            testCase.verifyEqual(patworks.internal.canonicalPath(path),expected);
            testCase.verifyFalse(isfolder(fullfile(folder,'future')));
        end
        function relativePathsUseCurrentFolderWithoutChangingIt(testCase)
            original=pwd;expected=fullfile(original,'future package','code.m');
            testCase.verifyEqual(patworks.internal.canonicalPath(fullfile('.','future package','code.m')),string(expected));
            testCase.verifyEqual(pwd,original);
        end
        function emptyPathIsRejected(testCase)
            testCase.verifyError(@()patworks.internal.canonicalPath(""),'patworks:io:InvalidPath');
        end
    end
end

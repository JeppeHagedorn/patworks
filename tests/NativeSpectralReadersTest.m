classdef NativeSpectralReadersTest < matlab.unittest.TestCase
    %NativeSpectralReadersTest - Check importSpectra dispatch and metadata overlay
    methods (Test)
        function nativeImportAppliesMetadataOverlay(testCase)
            folder=temporaryFolder(testCase);
            file=fullfile(folder,'overlay.csv');
            writetable(array2table([1 2 3],VariableNames={'a','b','c'}),file);
            result=patworks.io.importSpectra(file,Metadata=struct('Units',"Raman shift"));
            testCase.verifyEqual(result.X,[1 2 3]);
            testCase.verifyEqual(result.Metadata.Units,"Raman shift");
            testCase.verifyEqual(result.Source.Engine,"native");
        end
    end
end
function folder=temporaryFolder(testCase)
    fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    folder=string(fixture.Folder);
end

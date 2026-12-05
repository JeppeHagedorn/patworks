classdef NativeReadersDemoTest < matlab.unittest.TestCase
    %NativeReadersDemoTest - Check the generated native-reader walkthrough
    properties
        Result
        CallerStatePreserved=false
        CallerFigurePreserved=false
    end
    methods (TestClassSetup)
        function runWalkthroughOnce(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
            figureBefore=figure('Visible','off','Name','Reader demo caller figure');
            testCase.addTeardown(@()close(figureBefore));
            axesBefore=axes(figureBefore);plot(axesBefore,[1 2],[3 4]);
            set(groot,'CurrentFigure',figureBefore);set(figureBefore,'CurrentAxes',axesBefore);
            stream=RandStream.getGlobalStream;state=stream.State;folder=pwd;oldPath=path;
            result=demoSpectralReaders(Visible="off");
            testCase.addTeardown(@()close(result.Figures));
            testCase.Result=result;
            testCase.CallerStatePreserved=isequal(RandStream.getGlobalStream,stream) && ...
                isequal(stream.State,state) && strcmp(pwd,folder) && strcmp(path,oldPath);
            testCase.CallerFigurePreserved=isgraphics(figureBefore) && isgraphics(axesBefore) && ...
                isequal(get(groot,'CurrentFigure'),figureBefore) && ...
                isequal(get(figureBefore,'CurrentAxes'),axesBefore) && ...
                strcmp(get(figureBefore,'Name'),'Reader demo caller figure');
        end
    end
    methods (Test,TestTags={'Graphics','Integration','Demos'})
        function returnsOneReadableNativeFigure(testCase)
            result=testCase.Result;
            testCase.verifyEqual(result.Name,"demoSpectralReaders");
            testCase.verifyEqual(result.Status,"passed");
            testCase.verifyNumElements(result.Figures,1);
            testCase.verifyTrue(all(isgraphics(result.Figures,'figure')));
            testCase.verifyEqual(string(result.Figures.Visible),"off");
            testCase.verifyGreaterThanOrEqual(result.Figures.Position(3:4),[1200 700]);
            testCase.verifyEqual(result.Metrics.FormatsRead,3);
            testCase.verifyTrue(result.Metrics.NativeEngines);
            testCase.verifyFalse(result.Metrics.VendorDependencyUsed);
        end
        function generatedSignalsAxesAndUnitsMatchTheirOracles(testCase)
            metrics=testCase.Result.Metrics;
            testCase.verifyLessThan(metrics.SignalMaxAbsError,2e-7);
            testCase.verifyEqual(metrics.AxisMaxAbsError,0);
            testCase.verifyEqual(metrics.RowsPerFormat,[6 6 1]);
            testCase.verifyTrue(metrics.SampleIDsUnique);
            testCase.verifyTrue(metrics.PhysicalUnitsPreserved);
            testCase.verifyTrue(metrics.CanonicalUnitsReachFeatureSchema);
            testCase.verifyEqual(metrics.SHA256Lengths,[64 64 64]);
            testCase.verifyEqual(metrics.OPUSSelectedBlock,"a_2");
            testCase.verifyEqual(metrics.OPUSOriginalBlock,"a");
        end
        function timestampsAndSortedIdentityRemainTogether(testCase)
            metrics=testCase.Result.Metrics;
            testCase.verifyEqual(metrics.SPCOriginalRows,[2;4;6;1;5;3]);
            testCase.verifyEqual(metrics.SPCTemporalOffsetMaxError,0);
            testCase.verifyTrue(metrics.SPCSortedIdentityPreserved);
            testCase.verifyTrue(metrics.OPUSTimestampAvailable);
            testCase.verifyTrue(metrics.GeneratedInputsRemoved);
            testCase.verifyFalse(isfolder(testCase.Result.TemporaryFolder));
            testCase.verifyFalse(any(isfile(testCase.Result.TemporaryFiles)));
        end
        function callerRngPathFolderAndFigureSurvive(testCase)
            testCase.verifyTrue(testCase.CallerStatePreserved);
            testCase.verifyTrue(testCase.CallerFigurePreserved);
        end
    end
end

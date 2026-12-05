classdef ImportReportHandoffExpansionTest < matlab.unittest.TestCase
    %ImportReportHandoffExpansionTest - Validate portable import and reports
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function numericCsvPreservesValuesAndColumnNames(testCase)
            file=csvFixture(testCase);
            actual=patworks.io.importSpectra(file);
            testCase.verifyEqual(actual.X,[1 2 3;4 5 6]);
            testCase.verifyEqual(actual.Metadata.FeatureNames,["alpha" "beta" "gamma"]);
            testCase.verifyEqual(actual.Source.Engine,"native");
            testCase.verifyEqual(strlength(actual.Source.SHA256),64);
            testCase.verifyEqual(actual.Rows,[1;2]);
        end
        function unknownFormatsDoNotStartInteractiveImport(testCase)
            folder=scratchFolder(testCase); file=fullfile(folder,'unknown.zzz');
            writelines("unknown",file);
            testCase.verifyError(@()patworks.io.importSpectra(file), ...
                'patworks:integration:UnsupportedImportFormat');
        end
        function nonnumericColumnsAreNotSilentlyDropped(testCase)
            folder=scratchFolder(testCase); file=fullfile(folder,'mixed.csv');
            writetable(table([1;2],["a";"b"],VariableNames={'value','text'}),file);
            testCase.verifyError(@()patworks.io.importSpectra(file), ...
                'patworks:integration:NonNumericSpectra');
        end
        function reportContainsActualHeldoutMetricsAndEscapedTitle(testCase)
            [model,X,y,Xtest,ytest]=regressionData();
            folder=fullfile(scratchFolder(testCase),'report');
            actual=patworks.validation.writeModelReport(model,X,y, ...
                XTest=Xtest,YTest=ytest,OutputFolder=folder,Title="<calibration & test>", ...
                Provenance=struct('Dataset',"analytical mixture"));
            summary=jsondecode(fileread(actual.SummaryFile));
            html=fileread(actual.HTMLFile);
            expected=sqrt(mean((model.predict(Xtest)-ytest).^2));
            testCase.verifyEqual(summary.Splits.test.RMSE,expected,AbsTol=1e-12);
            testCase.verifyTrue(contains(html,'&lt;calibration &amp; test&gt;'));
            testCase.verifyFalse(contains(html,'<calibration & test>'));
            testCase.verifyTrue(all(isfile(actual.FigureFiles)));
            testCase.verifyEqual(strlength(summary.ModelDescriptionSHA256),64);
            testCase.verifyEqual(summary.Provenance.Dataset,'analytical mixture');
        end
        function reportPreservesCallerFiguresFolderAndRandomStream(testCase)
            [model,X,y]=regressionData();
            folder=fullfile(scratchFolder(testCase),'report');
            existing=figure('Visible','off'); testCase.addTeardown(@()close(existing));
            beforeFigures=sort(double(findall(groot,'Type','figure')));
            beforeFolder=pwd; stream=RandStream.getGlobalStream(); state=stream.State;
            patworks.validation.writeModelReport(model,X,y,OutputFolder=folder);
            testCase.verifyEqual(sort(double(findall(groot,'Type','figure'))),beforeFigures);
            testCase.verifyEqual(pwd,beforeFolder);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function reportNeverOverwritesAnExistingOutputFolder(testCase)
            [model,X,y]=regressionData();
            folder=scratchFolder(testCase); marker=fullfile(folder,'important.txt');
            writelines("keep",marker);
            testCase.verifyError(@() patworks.validation.writeModelReport( ...
                model,X,y,OutputFolder=folder),'patworks:integration:ReportFolderNotEmpty');
            testCase.verifyEqual(strtrim(fileread(marker)),'keep');
        end
    end
end
function file=csvFixture(testCase)
    folder=scratchFolder(testCase); file=fullfile(folder,'spectra.csv');
    writetable(array2table([1 2 3;4 5 6],VariableNames={'alpha','beta','gamma'}),file);
end
function folder=scratchFolder(~)
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=tempname(fullfile(root,'artifacts')); mkdir(folder);
end
function [model,X,y,Xtest,ytest]=regressionData()
    t=linspace(-1,1,30).'; X=[t t.^2 sin(2*t) cos(3*t) exp(.4*t)];
    y=2*t-.1*t.^2+.6*sin(2*t);
    model=fit(patworks.regression.PLS(NumComponents=3),X,y);
    Xtest=X([2 7 16 29],:)+.001; ytest=y([2 7 16 29])+.02;
end

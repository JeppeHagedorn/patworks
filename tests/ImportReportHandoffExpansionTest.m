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
                'patworks:io:UnsupportedImportFormat');
        end
        function nonnumericColumnsAreNotSilentlyDropped(testCase)
            folder=scratchFolder(testCase); file=fullfile(folder,'mixed.csv');
            writetable(table([1;2],["a";"b"],VariableNames={'value','text'}),file);
            testCase.verifyError(@()patworks.io.importSpectra(file), ...
                'patworks:io:NonNumericSpectra');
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
                model,X,y,OutputFolder=folder),'patworks:validation:ReportFolderNotEmpty');
            testCase.verifyEqual(strtrim(fileread(marker)),'keep');
        end
        function reportMatchesTheInspectorNumbers(testCase)
            % writeModelReport no longer builds a PLSInspector; it must
            % still report the numbers the inspector computes.
            [model,X,y,Xtest,ytest]=pipelineData();
            folder=fullfile(scratchFolder(testCase),'report');
            before=sort(double(findall(groot,'Type','figure')));
            report=patworks.validation.writeModelReport(model,X,y,XTest=Xtest,YTest=ytest, ...
                OutputFolder=folder);
            testCase.verifyEqual(sort(double(findall(groot,'Type','figure'))),before);
            summary=jsondecode(fileread(report.SummaryFile));
            inspector=patworks.inspector.PLSInspector(model,X,y,XTest=Xtest,YTest=ytest);
            testCase.addTeardown(@() inspector.closeFigures());
            for split=["train" "test"]
                data=inspector.getDataset(split);
                expected=patworks.regression.internal.predictionMetrics( ...
                    double(data.Y),inspector.getPredictions(split));
                actual=summary.Splits.(split);
                testCase.verifyEqual(actual.Samples,size(data.X,1));
                for name=["RMSE" "MAE" "Bias" "SEP" "Syx" "R2" "Slope" "Intercept"]
                    % report.json holds the values as decimal text; allow
                    % for that round trip only.
                    testCase.verifyEqual(actual.(name),expected.(name), ...
                        split+" "+name,RelTol=1e-13,AbsTol=1e-15);
                end
            end
            testCase.verifyTrue(all(isfile(report.FigureFiles)));
        end
        function reportRejectsWhatTheInspectorRejected(testCase)
            [model,X,y,Xtest]=pipelineData();
            folder=scratchFolder(testCase);
            testCase.verifyError(@() patworks.validation.writeModelReport(model,X,y, ...
                XTest=Xtest,OutputFolder=fullfile(folder,'a')),'patworks:validation:MissingResponses');
            testCase.verifyError(@() patworks.validation.writeModelReport(model,X,y, ...
                XTest=Xtest(:,1:end-1),YTest=ones(size(Xtest,1),1),OutputFolder=fullfile(folder,'b')), ...
                'patworks:validation:FeatureMismatch');
            pca=fit(patworks.decomposition.PCA(NumComponents=2),X);
            testCase.verifyError(@() patworks.validation.writeModelReport(pca,X,y, ...
                OutputFolder=fullfile(folder,'c')),'patworks:validation:InvalidModel');
        end
    end
end
function file=csvFixture(testCase)
    folder=scratchFolder(testCase); file=fullfile(folder,'spectra.csv');
    writetable(array2table([1 2 3;4 5 6],VariableNames={'alpha','beta','gamma'}),file);
end
function folder=scratchFolder(testCase)
    % A new, empty folder removed when the test ends.
    folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
end
function [model,X,y,Xtest,ytest]=regressionData()
    t=linspace(-1,1,30).'; X=[t t.^2 sin(2*t) cos(3*t) exp(.4*t)];
    y=2*t-.1*t.^2+.6*sin(2*t);
    model=fit(patworks.regression.PLS(NumComponents=3),X,y);
    Xtest=X([2 7 16 29],:)+.001; ytest=y([2 7 16 29])+.02;
end
function [model,X,y,Xtest,ytest]=pipelineData()
    % A Pipeline (MeanCenter, PLS) so the report has a preprocessing prefix.
    t=linspace(-1,1,30).'; X=[t t.^2 sin(2*t) cos(3*t) exp(.4*t) t.^3];
    X(7,3)=X(7,3)+0.4;
    y=2*t-.1*t.^2+.6*sin(2*t)+0.01*cos(17*t);
    s=linspace(-.9,.9,8).'; Xtest=[s s.^2 sin(2*s) cos(3*s) exp(.4*s) s.^3];
    ytest=2*s-.1*s.^2+.6*sin(2*s)+0.02;
    model=fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
        patworks.regression.PLS(NumComponents=3)}),X,y);
end

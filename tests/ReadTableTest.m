classdef ReadTableTest < matlab.unittest.TestCase
    %ReadTableTest - Read tidy tables (one row per sample) into SpectralData
    methods (Test)
        function tidyCsvInfersColumnRoles(testCase)
            file=writeTidy(testCase,"tidy.csv");
            data=patworks.io.readTable(file,ResponseColumns="Moisture",AxisName="Wavelength", ...
                AxisUnits="nm",ResponseUnits="%");
            testCase.verifyClass(data,'patworks.SpectralData');
            testCase.verifyEqual(data.X,spectra());
            testCase.verifyEqual(data.Axis,[1100 1102.5 1105]);
            testCase.verifyEqual(data.AxisName,"Wavelength");
            testCase.verifyEqual(data.AxisUnits,"nm");
            testCase.verifyEqual(data.Y,[2.5;3.1;2.8]);
            testCase.verifyEqual(data.ResponseNames,"Moisture");
            testCase.verifyEqual(data.ResponseUnits,"%");
            testCase.verifyEqual(string(data.SampleID),["A1";"A2";"A3"]);
            testCase.verifyEqual(string(data.Samples.Properties.VariableNames),["SampleID" "Batch" "Day"]);
            testCase.verifyEqual(string(data.Samples.Batch),["lot1";"lot1";"lot2"]);
            testCase.verifyEqual(data.Name,"tidy");
            testCase.verifyEqual(strlength(data.Provenance.Source.SHA256),64);
            testCase.verifyEqual(data.Info.SpectraColumns,["1100" "1102.5" "1105"]);
        end
        function withoutResponsesEveryOtherColumnIsMetadata(testCase)
            file=writeTidy(testCase,"metadata.csv");
            data=patworks.io.readTable(file);
            testCase.verifyEqual(data.NumResponses,0);
            testCase.verifyEqual(string(data.Samples.Properties.VariableNames),["SampleID" "Moisture" "Batch" "Day"]);
            data=patworks.io.readTable(file,MetadataColumns="Batch",SampleIDColumn="");
            testCase.verifyEqual(string(data.Samples.Properties.VariableNames),["SampleID" "Batch"]);
            testCase.verifyEqual(data.SampleID,(1:3).');
        end
        function explicitSpectraColumnsWithoutNumericNames(testCase)
            T=table(["a";"b"],[1;2],[3;4],VariableNames={'SampleID','left','right'});
            data=patworks.io.readTable(T,SpectraColumns=["left" "right"]);
            testCase.verifyEqual(data.X,[1 3;2 4]);
            testCase.verifyEqual(data.Axis,[1 2]);
            testCase.verifyEqual(string(data.SampleID),["a";"b"]);
        end
        function tableInputNeedsNoFile(testCase)
            T=[table(["s1";"s2"],[10;20],VariableNames={'SampleID','Fat'}), ...
                array2table([1 2 3;4 5 6],VariableNames={'400','410','420'})];
            data=patworks.io.readTable(T,ResponseColumns="Fat");
            testCase.verifyEqual(data.Axis,[400 410 420]);
            testCase.verifyEqual(data.Y,[10;20]);
            testCase.verifyEqual(data.Name,"");
        end
        function excelFileReadsLikeCsv(testCase)
            file=writeTidy(testCase,"tidy.xlsx");
            data=patworks.io.readTable(file,ResponseColumns="Moisture");
            testCase.verifyEqual(data.X,spectra(),AbsTol=1e-12);
            testCase.verifyEqual(data.Axis,[1100 1102.5 1105]);
            testCase.verifyEqual(data.Y,[2.5;3.1;2.8],AbsTol=1e-12);
            testCase.verifyEqual(string(data.SampleID),["A1";"A2";"A3"]);
        end
        function importSpectraReadsTidyTables(testCase)
            file=writeTidy(testCase,"import.csv");
            [result,data]=patworks.io.importSpectra(file,Metadata=struct('XAxisUnits',"nm"));
            testCase.verifyEqual(result.Format,"table");
            testCase.verifyEqual(result.X,spectra());
            testCase.verifyEqual(result.Metadata.XAxis,[1100 1102.5 1105]);
            testCase.verifyEqual(result.Metadata.FeatureNames,["1100" "1102.5" "1105"]);
            testCase.verifyEqual(result.Metadata.SampleIDs,["A1";"A2";"A3"]);
            testCase.verifyEqual(string(result.SampleMetadata.Batch),["lot1";"lot1";"lot2"]);
            testCase.verifyEqual(strlength(result.Source.SHA256),64);
            testCase.verifyEqual(data.Axis,[1100 1102.5 1105]);
            testCase.verifyEqual(data.AxisUnits,"nm");
            testCase.verifyEqual(string(data.SampleID),["A1";"A2";"A3"]);
        end
        function roundTripsWithSpectralDataExport(testCase)
            original=patworks.SpectralData(spectra(),Axis=[1100 1102.5 1105],AxisName="Wavelength", ...
                AxisUnits="nm",Y=[2.5;3.1;2.8],ResponseNames="Moisture", ...
                Samples=table(["A1";"A2";"A3"],["lot1";"lot1";"lot2"],VariableNames={'SampleID','Batch'}));
            testCase.assumeTrue(ismember('export',methods(original)), ...
                'SpectralData has no export method in this build.');
            fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            file=string(fullfile(fixture.Folder,"exported.csv"));
            export(original,file);
            data=patworks.io.readTable(file,ResponseColumns=original.ResponseNames, ...
                AxisName=original.AxisName,AxisUnits=original.AxisUnits);
            testCase.verifyEqual(data.X,original.X,RelTol=1e-12);
            testCase.verifyEqual(data.Axis,original.Axis);
            testCase.verifyEqual(data.Y,original.Y,RelTol=1e-12);
            testCase.verifyEqual(string(data.SampleID),string(original.SampleID));
            testCase.verifyEqual(string(data.Samples.Batch),string(original.Samples.Batch));
        end
        function errorsNameTheProblem(testCase)
            T=table(["a";"b"],[1;2],VariableNames={'SampleID','left'});
            testCase.verifyError(@()patworks.io.readTable(T),'patworks:io:TableNoSpectra');
            testCase.verifyError(@()patworks.io.readTable(T,SpectraColumns="missing"),'patworks:io:TableColumn');
            testCase.verifyError(@()patworks.io.readTable(T,SpectraColumns="SampleID"),'patworks:io:TableColumns');
            T=table(["a";"b"],["x";"y"],[1;2],VariableNames={'Batch','100','101'});
            testCase.verifyError(@()patworks.io.readTable(T),'patworks:io:TableSpectra');
            T=table(["a";"b"],[1;2],[3;4],VariableNames={'Batch','100','101'});
            testCase.verifyError(@()patworks.io.readTable(T,ResponseColumns="Batch"),'patworks:io:TableResponses');
            % Units without a response column: say so, instead of a size error.
            testCase.verifyError(@()patworks.io.readTable(T,ResponseUnits="%"),'patworks:io:TableResponses');
            testCase.verifyEqual(patworks.io.readTable(T,ResponseUnits="").NumResponses,0);
            testCase.verifyError(@()patworks.io.readTable(T,SampleIDColumn="Code"),'patworks:io:TableColumn');
            testCase.verifyError(@()patworks.io.readTable(42),'patworks:io:TableInput');
            testCase.verifyError(@()patworks.io.readTable("no-such-file.csv"),'patworks:io:FileNotFound');
        end
    end
end

function X=spectra()
    X=[0.1 0.2 0.3;0.4 0.5 0.6;0.7 0.8 0.9];
end

function file=writeTidy(testCase,name)
    fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    file=string(fullfile(fixture.Folder,name));
    T=[table(["A1";"A2";"A3"],[2.5;3.1;2.8],["lot1";"lot1";"lot2"],[1;1;2], ...
        VariableNames={'SampleID','Moisture','Batch','Day'}), ...
        array2table(spectra(),VariableNames={'1100','1102.5','1105'})];
    writetable(T,file);
end

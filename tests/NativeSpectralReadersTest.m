classdef NativeSpectralReadersTest < matlab.unittest.TestCase
    %NativeSpectralReadersTest - Check binary order, identity and strict sizes
    methods (Test)
        function mrspectraRowsFollowCOrderAndKeepAxes(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"sample",[2 3 4],1:24,[10 20 30 40]);
            result=patworks.io.readMRSpectra(file);
            testCase.verifyEqual(result.X,reshape(1:24,4,6)');
            testCase.verifyEqual(result.Metadata.XAxis,[10 20 30 40]);
            testCase.verifyEqual(result.SampleMetadata.Channel,[0;0;0;1;1;1]);
            testCase.verifyEqual(result.SampleMetadata.Repetition,[1;2;3;1;2;3]);
            testCase.verifyEqual(result.Columns,1:4);
            testCase.verifyEqual(strlength(result.Source.SHA256),64);
        end
        function mrspectraSingleDimensionMeansOneSpectrum(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"single",4,[3 6 9 12],[1 2 3 4]);
            result=patworks.io.readMRSpectra(file);
            testCase.verifyEqual(result.X,[3 6 9 12]);
            testCase.verifySize(result.Metadata.SampleIDs,[1 1]);
        end
        function mrspectraExclusionUsesUnionAcrossFiles(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            first=writeRaman(folder,"first",[1 2 3],[1 NaN 3 4 5 6],[10 20 30]);
            second=writeRaman(folder,"second",[1 2 3],[7 8 9 10 11 12],[10 20 30]);
            result=patworks.io.readMRSpectra([first second]);
            testCase.verifyEqual(result.X,[1 3;4 6;7 9;10 12]);
            testCase.verifyEqual(result.Metadata.XAxis,[10 30]);
            testCase.verifyEqual(result.Columns,[1 3]);
            testCase.verifyEqual(result.ExcludedVariables,2);
        end
        function mrspectraCanKeepMissingForExplicitImputation(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"missing",[1 2 3],[1 NaN 3 4 5 6],[10 20 30]);
            result=patworks.io.readMRSpectra(file,MissingVariables="keep");
            testCase.verifyTrue(isnan(result.X(1,2)));
            testCase.verifyError(@()patworks.io.readMRSpectra(file,MissingVariables="error"),'patworks:io:NonfiniteVariables');
        end
        function keptMissingVariablesAreNotExcluded(testCase)
            % ExcludedVariables lists the columns that were removed; it used
            % to list the incomplete columns also when they were kept.
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            raman=writeRaman(folder,"missing",[1 2 3],[1 NaN 3 4 5 6],[10 20 30]);
            jcamp=string(fullfile(folder,"missing.jdx"));
            writelines(["##TITLE=missing";"##JCAMP-DX=4.24";"##DATA TYPE=INFRARED SPECTRUM"; ...
                "##XUNITS=1/CM";"##YUNITS=ABSORBANCE";"##XFACTOR=1";"##YFACTOR=1"; ...
                "##FIRSTX=10";"##LASTX=30";"##NPOINTS=3";"##XYDATA=(X++(Y..Y))"; ...
                "10 1 ? 3";"##END="],jcamp);
            readers={@(varargin)patworks.io.readMRSpectra(raman,varargin{:}), ...
                @(varargin)patworks.io.importSpectra(raman,varargin{:}), ...
                @(varargin)patworks.io.importSpectra(jcamp,varargin{:})};
            for index=1:numel(readers)
                kept=readers{index}('MissingVariables',"keep");
                testCase.verifyEqual(kept.ExcludedVariables,zeros(1,0));
                testCase.verifyEqual(kept.Columns,1:3);
                testCase.verifyEqual(kept.Metadata.XAxis,[10 20 30]);
                testCase.verifyEqual(kept.X(1,:),[1 NaN 3]);
                excluded=readers{index}('MissingVariables',"exclude");
                testCase.verifyEqual(excluded.ExcludedVariables,2);
                testCase.verifyEqual(excluded.Columns,[1 3]);
                testCase.verifyEqual(excluded.X(1,:),[1 3]);
            end
        end
        function mrspectraRejectsTruncationInsteadOfPadding(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"short",[2 3 4],1:23,[10 20 30 40]);
            testCase.verifyError(@()patworks.io.readMRSpectra(file),'patworks:io:SizeMismatch');
        end
        function mrspectraRejectsAxisMismatchAcrossFiles(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            first=writeRaman(folder,"first",[1 1 3],[1 2 3],[10 20 30]);
            second=writeRaman(folder,"second",[1 1 3],[4 5 6],[11 21 31]);
            testCase.verifyError(@()patworks.io.readMRSpectra([first second]),'patworks:io:AxisMismatch');
        end
        function mrspectraGuardsByteBudgetBeforeRead(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"budget",[1 1 3],[1 2 3],[10 20 30]);
            testCase.verifyError(@()patworks.io.readMRSpectra(file,MaxBytes=4),'patworks:io:MemoryBudget');
        end
        function nativeImportAcceptsMrspectraAndMetadataOverlay(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=writeRaman(folder,"import",[1 1 3],[1 2 3],[10 20 30]);
            result=patworks.io.importSpectra(file,Metadata=struct('Units',"Raman shift"));
            testCase.verifyEqual(result.X,[1 2 3]);
            testCase.verifyEqual(result.Metadata.Units,"Raman shift");
            testCase.verifyEqual(result.Source.Engine,"native");
        end
        function mrspectraRejectsEqualCoordinatesWithDifferentUnits(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            first=writeRaman(folder,"first",[1 1 3],[1 2 3],[10 20 30]);
            second=writeRaman(folder,"second",[1 1 3],[4 5 6],[10 20 30]);
            file=fullfile(folder,'second.json');meta=jsondecode(fileread(file));
            meta.spectraDimensions.Units=["","","cm^-1"];writelines(string(jsonencode(meta)),file);
            testCase.verifyError(@()patworks.io.readMRSpectra([first second]),'patworks:io:AxisMismatch');
        end
        function mrspectraRejectsMalformedProvidedLeadingCoordinates(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            first=writeRaman(folder,"first",[2 2 3],1:12,[10 20 30]);
            file=fullfile(folder,'first.json');meta=jsondecode(fileread(file));
            meta.spectraDimensions.AxesCoords={[0 1 2],[1 2],[10 20 30]};
            writelines(string(jsonencode(meta)),file);
            testCase.verifyError(@()patworks.io.readMRSpectra(first),'patworks:io:InvalidMetadata');
        end
    end
end
function file=writeRaman(folder,name,shape,data,axis)
    file=string(fullfile(folder,name+".mrspectra"));
    fid=fopen(file,'wb','ieee-le');cleanup=onCleanup(@()fclose(fid));fwrite(fid,single(data),'single');clear cleanup;
    labels="Axis"+(1:numel(shape));coordinates=cell(1,numel(shape));
    if numel(shape)>1,labels(1)="Channel";end
    if numel(shape)>2,labels(2)="Repetition";end
    coordinates{end}=axis;
    dimensions=struct('Shape',shape,'Labels',labels,'Units',repmat("",1,numel(shape)),'AxesCoords',{coordinates});
    writelines(string(jsonencode(struct('spectraDimensions',dimensions))),fullfile(folder,name+".json"));
end

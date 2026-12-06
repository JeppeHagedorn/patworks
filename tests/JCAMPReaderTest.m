classdef JCAMPReaderTest < matlab.unittest.TestCase
    %JCAMPReaderTest - Decode hand-written JCAMP-DX files and reject malformed ones
    %   The data tables encode Y = [1000 1000 1000 1001 1003 1003 1003 998
    %   -5 -5] at X = 100:109 in AFFN, SQZ and DIF/DUP form (McDonald &
    %   Wilks 1988), so every compressed form must decode to the same row.
    properties (Constant)
        Expected=[1000 1000 1000 1001 1003 1003 1003 998 -5 -5]
    end
    methods (Test)
        function affnTableDecodes(testCase)
            file=writeJCAMP(testCase,"affn.jdx",header(), ...
                ["100 1000 1000 1000 1001 1003";"105 1003, 1003, 998, -5, -5"]);
            [result,data]=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,testCase.Expected);
            testCase.verifyEqual(result.Metadata.XAxis,100:109);
            testCase.verifyEqual(result.Metadata.XAxisUnits,"cm^-1");
            testCase.verifyEqual(result.Metadata.AxisLabel,"Wavenumber");
            testCase.verifyEqual(result.SampleMetadata.Encoding,"AFFN");
            testCase.verifyEqual(result.SampleMetadata.YUnits,"ABSORBANCE");
            testCase.verifyEqual(result.Format,"jcamp");
            testCase.verifyEqual(strlength(result.Source.SHA256),64);
            testCase.verifyClass(data,'patworks.SpectralData');
            testCase.verifyEqual(data.X,testCase.Expected);
            testCase.verifyEqual(data.Axis,100:109);
            testCase.verifyEqual(data.AxisUnits,"cm^-1");
        end
        function affnExponentsAndMissingValues(testCase)
            file=writeJCAMP(testCase,"missing.jdx",header(NPoints=5,LastX=104), ...
                "100 1.0E3 1000 ? 1001 1003");
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,[1000 1000 NaN 1001 1003]);
        end
        function sqzTableDecodes(testCase)
            file=writeJCAMP(testCase,"sqz.jdx",header(), ...
                ["100A000A000A000A001A003";"105A003A003I98ee"]);
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,testCase.Expected);
            testCase.verifyEqual(result.SampleMetadata.Encoding,"ASDF");
        end
        function difDupTableWithYChecksDecodes(testCase)
            % Lines 2 and 3 start with the Y check (the last value of the
            % line before); the third line holds only the final check.
            file=writeJCAMP(testCase,"difdup.jdx",header(), ...
                ["100A000%TJK";"104A003%Tnj003%";"109e"]);
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,testCase.Expected);
        end
        function factorsScaleXAndY(testCase)
            file=writeJCAMP(testCase,"factors.jdx",header(XFactor=0.1,YFactor=0.5), ...
                ["1000A000%TJK";"1040A003%Tnj003%";"1090e"]);
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,0.5*testCase.Expected);
            testCase.verifyEqual(result.Metadata.XAxis,100:109);
        end
        function xyPointsKeepExplicitAxis(testCase)
            records=["##TITLE=points";"##JCAMP-DX=5.01";"##DATA TYPE=UV/VIS SPECTRUM"; ...
                "##XUNITS=NANOMETERS";"##YUNITS=ABSORBANCE";"##XFACTOR=1";"##YFACTOR=0.1"; ...
                "##FIRSTX=200";"##LASTX=230";"##NPOINTS=3";"##XYPOINTS=(XY..XY)"];
            file=writeJCAMP(testCase,"points.dx",records,["200, 15; 210, 25";"230, 30"]);
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.Metadata.XAxis,[200 210 230]);
            testCase.verifyEqual(result.X,[1.5 2.5 3],AbsTol=1e-12);
            testCase.verifyEqual(result.Metadata.XAxisUnits,"nm");
            testCase.verifyEqual(result.Metadata.AxisLabel,"Wavelength");
        end
        function commentsAndLabelSpellingAreIgnored(testCase)
            records=["##TITLE=comments $$ a note";"##JCAMP-DX=4.24 $$ version";"##DATATYPE=RAMAN SPECTRUM"; ...
                "##X_UNITS=1/CM";"##YUNITS=ARBITRARY UNITS";"##FIRST X=100";"##LASTX=109";"##N POINTS=10"; ...
                "##XYDATA=(X++(Y..Y)) $$ checked"];
            file=writeJCAMP(testCase,"comments.jdx",records,["100A000A000A000A001A003";"105A003A003I98ee $$ end"]);
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.X,testCase.Expected);
            testCase.verifyEqual(result.Metadata.AxisLabel,"Raman shift");
            testCase.verifyEqual(result.SampleMetadata.Title,"comments");
        end
        function linkFileGivesOneRowPerBlock(testCase)
            file=writeLines(testCase,"link.jdx",[ ...
                "##TITLE=series";"##JCAMP-DX=5.01";"##DATA TYPE=LINK";"##BLOCKS=3"; ...
                block("first",["100A000%TJK";"104A003%Tnj003%";"109e"]); ...
                peakBlock(); ...
                block("second","100 1 2 3 4 5 6 7 8 9 10");"##END="]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPPeakTable');
            result=patworks.io.readJCAMP(file,PeakTables="skip");
            testCase.verifyEqual(result.X,[testCase.Expected;1:10]);
            testCase.verifyEqual(result.SampleMetadata.Title,["first";"second"]);
            testCase.verifyEqual(result.SampleMetadata.Block,[2;4]);
            testCase.verifyEqual(result.Metadata.SampleIDs,result.SampleMetadata.SpectrumID);
            testCase.verifyEqual(result.Metadata.SourceMetadata{1}.SkippedPeakTables,1);
        end
        function longDateBecomesTimestamp(testCase)
            records=header();
            records=[records(1:end-1);"##LONG DATE=2026/11/15 09:37:12";records(end)];
            file=writeJCAMP(testCase,"dated.jdx",records,"100 1 2 3 4 5 6 7 8 9 10");
            result=patworks.io.readJCAMP(file);
            testCase.verifyEqual(result.SampleMetadata.Timestamp,datetime(2026,11,15,9,37,12));
        end
        function filesStackAsRowsWhenAxesMatch(testCase)
            first=writeJCAMP(testCase,"one.jdx",header(),"100 1 2 3 4 5 6 7 8 9 10");
            second=writeJCAMP(testCase,"two.jdx",header(),"100 10 9 8 7 6 5 4 3 2 1");
            result=patworks.io.readJCAMP([first second]);
            testCase.verifyEqual(result.X,[1:10;10:-1:1]);
            testCase.verifyTrue(all(endsWith(result.SampleMetadata.File,["one.jdx";"two.jdx"])));
            shifted=writeJCAMP(testCase,"shifted.jdx",header(FirstX=101,LastX=110),"101 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP([first shifted]),'patworks:io:AxisMismatch');
        end
        function importSpectraDispatchesJCAMP(testCase)
            file=writeJCAMP(testCase,"import.jcamp",header(),"100 1 2 3 4 5 6 7 8 9 10");
            [result,data]=patworks.io.importSpectra(file);
            testCase.verifyEqual(result.Format,"jcamp");
            testCase.verifyEqual(result.X,1:10);
            testCase.verifyEqual(data.Axis,100:109);
        end
        function wrongPointCountIsRejected(testCase)
            file=writeJCAMP(testCase,"npoints.jdx",header(NPoints=11,LastX=110),"100 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPNPoints');
        end
        function wrongFirstAndLastXAreRejected(testCase)
            file=writeJCAMP(testCase,"firstx.jdx",header(FirstX=90,LastX=99),"100 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPFirstX');
            file=writeJCAMP(testCase,"lastx.jdx",header(LastX=120), ...
                ["100A000A000A000A001A003";"105A003A003I98ee"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPLastX');
        end
        function lineXOutOfStepIsRejected(testCase)
            file=writeJCAMP(testCase,"xcheck.jdx",header(), ...
                ["100 1 2 3";"113 4 5 6";"106 7 8 9 10"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPXCheck');
        end
        function failedYCheckIsRejected(testCase)
            file=writeJCAMP(testCase,"ycheck.jdx",header(), ...
                ["100A000%TJK";"104A004%Tnj003%";"109e"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPYCheck');
        end
        function badCompressionIsRejected(testCase)
            file=writeJCAMP(testCase,"dif.jdx",header(),["100A000%TJK";"104J5"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPCompression');
            file=writeJCAMP(testCase,"dup.jdx",header(),"100A000%TJKS3T");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPCompression');
        end
        function malformedFilesAreRejected(testCase)
            file=writeLines(testCase,"plain.jdx",["4000 1";"3999 2"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPFormat');
            file=writeLines(testCase,"noend.jdx",[header();"100 1 2 3 4 5 6 7 8 9 10"]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPFormat');
            file=writeJCAMP(testCase,"junk.jdx",header(),"100 1 2 3 4 5 6 7 8 9 x10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPFormat');
            file=writeJCAMP(testCase,"nopoints.jdx",header(NPoints=NaN),"100 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPHeader');
            file=writeJCAMP(testCase,"version.jdx",header(Version="3.0"),"100 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPVersion');
        end
        function unsupportedTablesAreRejected(testCase)
            records=header();records(end)="##XYDATA=(X++(R..R))";
            file=writeJCAMP(testCase,"real.jdx",records,"100 1 2 3 4 5 6 7 8 9 10");
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPUnsupported');
            file=writeLines(testCase,"ntuples.jdx",["##TITLE=nmr";"##JCAMP-DX=5.01"; ...
                "##DATA TYPE=NMR SPECTRUM";"##NTUPLES=NMR SPECTRUM";"##END NTUPLES=NMR SPECTRUM";"##END="]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPUnsupported');
            file=writeLines(testCase,"peaks.jdx",[peakBlock()]);
            testCase.verifyError(@()patworks.io.readJCAMP(file),'patworks:io:JCAMPPeakTable');
            testCase.verifyError(@()patworks.io.readJCAMP(file,PeakTables="skip"),'patworks:io:JCAMPNoData');
        end
    end
end

function records=header(options)
    arguments
        options.FirstX=100
        options.LastX=109
        options.NPoints=10
        options.XFactor=1
        options.YFactor=1
        options.Version="4.24"
    end
    records=["##TITLE=test";"##JCAMP-DX="+options.Version;"##DATA TYPE=INFRARED SPECTRUM"; ...
        "##XUNITS=1/CM";"##YUNITS=ABSORBANCE";"##XFACTOR="+options.XFactor; ...
        "##YFACTOR="+options.YFactor;"##FIRSTX="+options.FirstX;"##LASTX="+options.LastX];
    if ~isnan(options.NPoints)
        records(end+1)="##NPOINTS="+options.NPoints;
    end
    records(end+1)="##XYDATA=(X++(Y..Y))";
end

function records=block(title,data)
    records=["##TITLE="+title;"##DATA TYPE=INFRARED SPECTRUM";"##XUNITS=1/CM"; ...
        "##YUNITS=ABSORBANCE";"##FIRSTX=100";"##LASTX=109";"##NPOINTS=10"; ...
        "##XYDATA=(X++(Y..Y))";data;"##END="];
end

function records=peakBlock()
    records=["##TITLE=peaks";"##JCAMP-DX=5.01";"##DATA TYPE=INFRARED PEAK TABLE"; ...
        "##XUNITS=1/CM";"##YUNITS=ABSORBANCE";"##PEAK TABLE=(XY..XY)";"104, 1003; 107, 998";"##END="];
end

function file=writeJCAMP(testCase,name,records,data)
    file=writeLines(testCase,name,[records;data;"##END="]);
end

function file=writeLines(testCase,name,content)
    fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    file=string(fullfile(fixture.Folder,name));
    writelines(content,file);
end

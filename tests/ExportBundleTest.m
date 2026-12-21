classdef ExportBundleTest < matlab.unittest.TestCase
    properties (Access=private)
        Folder
        X
        Y
    end

    methods (TestMethodSetup)
        function prepare(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            scratch = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = fullfile(string(scratch.Folder),"new export");
            k = (1:24)';
            testCase.X = sin(k*(1:4)/5)+cos(k/7);
            testCase.Y = [k/13,sin(k/5)];
        end
    end

    methods (Test,TestTags={'Unit','Native','IO'})
        function portableRowsMatchTheNativePredictor(testCase)
            m = fit(patworks.regression.PLS(NumComponents=2),testCase.X,testCase.Y);
            probes = [1 0 1 0;0 2 -1 4];
            folder = testCase.Folder;
            info = patworks.io.exportBundle(m,folder,probes,ModelID="our ""batch"" α");
            testCase.verifyEqual(info.NumOutputs,2);
            entry = jsondecode(fileread(fullfile(folder,"manifest.json")));
            testCase.verifyEqual(string(entry.ModelID),info.ModelID);
            testCase.verifyEqual(string(entry.Operation),"predict");
            testCase.verifyEqual(entry.Checks.Rows,2);
            lines = readlines(fullfile(folder,"reference.tsv"),EmptyLineRule="skip");
            values = str2double(split(lines(5:end),char(9)));
            testCase.verifyEqual(values(:,1:4),probes);
            testCase.verifyEqual(values(:,5:6),predict(m,probes),AbsTol=1e-14);
            testCase.verifySubstring(fileread(fullfile(folder,"verify.py")),'model.predict(row)');
            testCase.verifySubstring(fileread(fullfile(folder,"Verify.java")),'Calibration.predict(row)');
        end

        function schemaKeepsOnlyTheInputContract(testCase)
            meta = struct('FeatureNames',["red","blue","λ","green"],'XAxis',1:4, ...
                'XAxisUnits',"nm",'FeatureUnits',"a.u.",'PrivateNotes',"private-sentinel");
            m = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
                patworks.regression.PLS(NumComponents=2)}),testCase.X,testCase.Y,Metadata=meta);
            folder = testCase.Folder;
            info = patworks.io.exportBundle(m,folder,[1 0 1 0],Metadata=meta);
            testCase.verifyEqual([info.Checks.Rejection],["","FeatureUnits",""]);
            testCase.verifyEqual([info.Checks.File],["reference.tsv","invalid-header.tsv","reversed.tsv"]);
            content = fileread(fullfile(folder,"manifest.json"));
            testCase.verifyFalse(contains(content,"private-sentinel"));
            testCase.verifyFalse(contains(content,string(folder)));
            testCase.verifyFalse(contains(fileread(fullfile(folder,"reference.tsv")),"private-sentinel"));
        end

        function strictAxisRejectsReversalAndMissingHeader(testCase)
            meta = struct('XAxis',1:4);
            m = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="strict"), ...
                patworks.regression.PLS(NumComponents=2)}),testCase.X,testCase.Y,Metadata=meta);
            folder = testCase.Folder;
            testCase.verifyError(@() patworks.io.exportBundle(m,folder,[1 0 1 0]), ...
                'patworks:io:MissingFeatureMetadata');
            testCase.verifyFalse(isfolder(folder));
            info = patworks.io.exportBundle(m,folder,[1 0 1 0],Metadata=meta);
            testCase.verifyEqual([info.Checks.Rejection],["","MissingFeatureMetadata","FeatureAxis"]);
        end

        function transformsStayTransformsAndExistingFilesSurvive(testCase)
            m = fit(patworks.decomposition.PCA(NumComponents=2,Whiten=true),testCase.X);
            folder = testCase.Folder;
            info = patworks.io.exportBundle(m,folder,[1 0 1 0]);
            testCase.verifyEqual(info.Operation,"transform");
            testCase.verifySubstring(fileread(fullfile(folder,"Verify.java")),'Calibration.transform(row)');
            before = fileread(fullfile(folder,"reference.tsv"));
            testCase.verifyError(@() patworks.io.exportBundle(m,folder,[2 0 1 0]), ...
                'patworks:io:ExportExists');
            testCase.verifyEqual(fileread(fullfile(folder,"reference.tsv")),before);
        end

        function positionalModelsCannotPromiseHeaderChecks(testCase)
            m = fit(patworks.regression.PLS(NumComponents=2),testCase.X,testCase.Y);
            testCase.verifyError(@() patworks.io.exportBundle(m,testCase.Folder, ...
                [1 0 1 0],Metadata=struct('XAxis',1:4)),'patworks:io:NoExportSchema');
            testCase.verifyFalse(isfolder(testCase.Folder));
        end
    end
end

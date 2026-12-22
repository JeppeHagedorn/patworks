classdef PortableExportTest < matlab.unittest.TestCase
    properties
        Folder
    end

    methods (TestClassSetup)
        function localCheckout(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (TestMethodSetup)
        function scratch(testCase)
            temp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(temp.Folder);
        end
    end

    methods (Test)
        function refusalDoesNotCreateAPartialFile(testCase)
            out = fullfile(testCase.Folder,"Model.py");
            [X,y] = spectra();
            raw = patworks.regression.PLS(NumComponents=2);
            unsupported = fit(patworks.preprocessing.SavGol(Dimension=1),X);
            singlePLS = fit(patworks.regression.PLS(NumComponents=2,DType="single"),X,y);
            testCase.verifyError(@() patworks.io.exportModel(raw,out),'patworks:io:UnfittedExport');
            testCase.verifyError(@() patworks.io.exportModel(unsupported,out),'patworks:io:UnsupportedExport');
            testCase.verifyError(@() patworks.io.exportModel(singlePLS,out),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(out));
        end

        function existingFileAndInvalidClassNameAreProtected(testCase)
            [X,y] = spectra();
            model = fit(patworks.regression.PLS(NumComponents=2),X,y);
            out = fullfile(testCase.Folder,"Model.java");
            writelines("keep",out);
            testCase.verifyError(@() patworks.io.exportModel(model,out),'patworks:io:ExportExists');
            testCase.verifyEqual(strtrim(string(fileread(out))),"keep");
            testCase.verifyError(@() patworks.io.exportModel(model,fullfile(testCase.Folder,"a-b.java")), ...
                'patworks:io:ExportName');
        end

        function schemaStepRequiresAnIdentifiedPrediction(testCase)
            [X,y,m] = spectra();
            m.FeatureNames(1) = "escaped""label"+newline+"second line";
            model = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
                patworks.regression.PLS(NumComponents=2)}),X,y,Metadata=m);
            p = patworks.io.exportModel(model,fullfile(testCase.Folder,"Spec.py"));
            j = patworks.io.exportModel(model,fullfile(testCase.Folder,"Spec.java"));
            testCase.verifyEqual(p.Alignment,"reorder");
            testCase.verifyEqual(sort(p.RequiredMetadata),sort(["FeatureNames","XAxis","XAxisUnits"]));
            testCase.verifyEqual(j.RequiredMetadata,p.RequiredMetadata);
            py = string(fileread(p.File));
            java = string(fileread(j.File));
            testCase.verifyFalse(contains(py,"escaped""label"));
            testCase.verifyFalse(contains(java,"escaped""label"));
            testCase.verifyTrue(contains(py,"def predict(row, metadata):"));
            testCase.verifyFalse(contains(py,"def predict(row):"));
            testCase.verifyTrue(contains(java,"predict(double[] row, Metadata metadata)"));
            testCase.verifyFalse(contains(java,"public static double[] predict(double[] row)"));
        end

        function unsupportedSchemaPositionFailsClosed(testCase)
            [X,y,m] = spectra();
            model = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.io.FeatureSchema(),patworks.regression.PLS(NumComponents=2)}),X,y,Metadata=m);
            out = fullfile(testCase.Folder,"Guard.java");
            testCase.verifyError(@() patworks.io.exportModel(model,out),'patworks:io:UnsupportedExport');
            testCase.verifyFalse(isfile(out));
        end

        function whitenedScoresAndPLSHaveDistinctInterfaces(testCase)
            [X,y] = spectra();
            pc = fit(patworks.decomposition.PCA(NumComponents=2,Whiten=true),X);
            pls = fit(patworks.regression.PLS(NumComponents=2),X,y);
            a = patworks.io.exportModel(pc,fullfile(testCase.Folder,"scores.py"));
            b = patworks.io.exportModel(pls,fullfile(testCase.Folder,"Regression.java"));
            testCase.verifyEqual([a.Operation,b.Operation],["transform","predict"]);
            testCase.verifyEqual([a.NumOutputs,b.NumOutputs],[2 1]);
            testCase.verifyEqual(a.Alignment,"positional");
            testCase.verifyEmpty(b.RequiredMetadata);
        end
    end
end

function [X,y,m] = spectra()
    i = (1:12)';
    X = [sin(i),cos(i),i/12,cos(i/2)];
    y = X*[1;2;3;0.1];
    m = struct('FeatureNames',["a","b","c","d"],'XAxis',900:10:930,'XAxisUnits',"nm");
end

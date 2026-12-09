classdef NativeOnlyContractsTest < matlab.unittest.TestCase
    %NativeOnlyContractsTest - Verify public native-only import/model seams
    properties (TestParameter)
        DatasetLoader={"loadCoffee","loadFermentationTrain","loadFermentationTest"}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function retiredDataSetOutputFailsWithMigrationGuidance(testCase,DatasetLoader)
            loader=str2func("patworks.datasets."+DatasetLoader);
            testCase.verifyError(@()loader(Output="dataset"),'patworks:datasets:NativeOnly');
        end
        function retiredImportEngineFailsBeforeFileOrProviderLookup(testCase)
            testCase.verifyError(@()patworks.io.importSpectra( ...
                "nonexistent.csv",Engine="plstoolbox"),'patworks:io:NativeOnly');
        end
        function nativeTextImportKeepsInputValuesAndExplicitCoordinates(testCase)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=fullfile(folder,'spectra.csv');
            writetable(array2table([1 2 4;8 16 32],VariableNames={'one','two','three'}),file);
            data=patworks.io.importSpectra(file,Metadata=struct('XAxis',[1100 1102 1104]));
            testCase.verifyEqual(data.X,[1 2 4;8 16 32]);
            testCase.verifyEqual(data.Metadata.FeatureNames,["one" "two" "three"]);
            testCase.verifyEqual(data.Metadata.XAxis,[1100 1102 1104]);
            testCase.verifyEqual(data.Rows,[1;2]);
            testCase.verifyEqual(data.Columns,1:3);
            testCase.verifyEqual(data.Source.Engine,"native");
        end
        function latentModelNamesDoNotAdmitForeignDuckTypedStructures(testCase)
            foreign=struct('IsFitted',true,'ModelKind',"pca");
            testCase.verifyError(@()patworks.inspector.PCAInspector(foreign,ones(4,3)), ...
                'patworks:outliers:InvalidModel');
            testCase.verifyError(@()patworks.inspector.plsInnerRelations(foreign,ones(4,3),(1:4).'), ...
                'patworks:diagnostics:InvalidModel');
            testCase.verifyError(@()patworks.featureSelection.VIPSelector(foreign), ...
                'patworks:featureSelection:InvalidModel');
            testCase.verifyError(@()patworks.featureSelection.SRSelector(foreign), ...
                'patworks:featureSelection:InvalidModel');
        end
        function influenceEntryPointsRejectRetiredConventionsBeforeShowingFigures(testCase)
            X=[1 2 4;2 3 3;3 1 2;4 4 1;5 2 0];
            model=patworks.decomposition.PCA(NumComponents=1).fit(X);
            inspector=patworks.inspector.PCAInspector(model,X);
            testCase.verifyError(@()patworks.plotting.InfluenceExplorer( ...
                model,X,Convention="vendor"),'patworks:plotting:NativeOnly');
            testCase.verifyError(@()inspector.createInfluenceExplorer( ...
                Convention="vendor",Visible="off"),'patworks:inspector:NativeOnly');
        end
    end
end

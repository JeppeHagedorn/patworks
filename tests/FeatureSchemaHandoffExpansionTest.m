classdef FeatureSchemaHandoffExpansionTest < matlab.unittest.TestCase
    %FeatureSchemaHandoffExpansionTest - Check explicit input identity
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function strictSchemaPreservesMatchingSpectra(testCase)
            metadata = schemaMetadata();
            template = patworks.io.FeatureSchema();
            fitted = template.fit([1 2 3;4 5 6],Metadata=metadata);
            actual = fitted.transform([7 8 9],Metadata=metadata);
            testCase.verifyEqual(actual,[7 8 9]);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fitted.getFeatureNamesOut(),["a" "b" "c"]);
        end
        function explicitReorderingRestoresDataAndMetadata(testCase)
            metadata = schemaMetadata();
            fitted = fit(patworks.io.FeatureSchema(Alignment='reorder'), ...
                [1 2 3;4 5 6],Metadata=metadata);
            incoming = struct('FeatureNames',["c" "a" "b"], ...
                'XAxis',[1100 900 1000],'XAxisUnits',"nm");
            actual = fitted.transform([30 10 20],Metadata=incoming);
            propagated = fitted.transformMetadata(incoming);
            testCase.verifyEqual(actual,[10 20 30]);
            testCase.verifyEqual(propagated,metadata);
        end
        function strictSchemaRejectsReorderedLabels(testCase)
            metadata = schemaMetadata();
            fitted = fit(patworks.io.FeatureSchema(),[1 2 3],Metadata=metadata);
            incoming = metadata; incoming.FeatureNames = ["c" "a" "b"];
            testCase.verifyError(@() fitted.transform([3 1 2],Metadata=incoming), ...
                'patworks:integration:FeatureOrder');
        end
        function missingUnitsAndWrongUnitsFail(testCase)
            metadata = schemaMetadata();
            fitted = fit(patworks.io.FeatureSchema(),[1 2 3],Metadata=metadata);
            missing = rmfield(metadata,'XAxisUnits');
            wrong = metadata; wrong.XAxisUnits="cm^-1";
            testCase.verifyError(@() fitted.transform([1 2 3],Metadata=missing), ...
                'patworks:integration:MissingFeatureMetadata');
            testCase.verifyError(@() fitted.transform([1 2 3],Metadata=wrong), ...
                'patworks:integration:FeatureUnits');
        end
        function duplicateAndMissingLabelsAreNeverInvented(testCase)
            metadata = schemaMetadata();
            fitted = fit(patworks.io.FeatureSchema(Alignment='reorder'), ...
                [1 2 3],Metadata=metadata);
            duplicate = metadata; duplicate.FeatureNames=["a" "a" "c"];
            wrong = metadata; wrong.FeatureNames=["a" "b" "z"];
            testCase.verifyError(@() fitted.transform([1 2 3],Metadata=duplicate), ...
                'patworks:integration:DuplicateFeatures');
            testCase.verifyError(@() fitted.transform([1 2 3],Metadata=wrong), ...
                'patworks:integration:FeatureIdentity');
        end
        function axisToleranceIsExplicitAndNeverInterpolates(testCase)
            metadata = schemaMetadata();
            fitted = fit(patworks.io.FeatureSchema(AxisTolerance=.01), ...
                [1 2 3],Metadata=metadata);
            near = metadata; near.XAxis=metadata.XAxis+.001;
            far = metadata; far.XAxis=metadata.XAxis+.1;
            testCase.verifyEqual(fitted.transform([7 8 9],Metadata=near),[7 8 9]);
            testCase.verifyError(@() fitted.transform([7 8 9],Metadata=far), ...
                'patworks:integration:FeatureAxis');
        end
        function axisOnlySchemaCanExplicitlyRestoreADecreasingGrid(testCase)
            metadata = struct('XAxis',[1100 1000 900],'XAxisUnits',"nm");
            fitted = fit(patworks.io.FeatureSchema(Alignment='reorder'), ...
                [1 2 3],Metadata=metadata);
            incoming = struct('XAxis',[900 1100 1000],'XAxisUnits',"nm");
            testCase.verifyEqual(fitted.transform([30 10 20],Metadata=incoming),[10 20 30]);
        end
        function schemasRequireAnIdentityAtCalibration(testCase)
            testCase.verifyError(@() fit(patworks.io.FeatureSchema(),[1 2 3]), ...
                'patworks:integration:MissingFeatureMetadata');
        end
        function schemaWorksInsideAFittedPipeline(testCase)
            metadata = schemaMetadata();
            X = [1 2 3;4 5 6;2 4 8;5 1 4]; y=[1;2;3;4];
            pipeline = fit(patworks.Pipeline({ ...
                patworks.io.FeatureSchema(Alignment='reorder'), ...
                patworks.regression.PLS(NumComponents=2)}), ...
                X,y,Metadata=metadata);
            incoming = struct('FeatureNames',["c" "a" "b"], ...
                'XAxis',[1100 900 1000],'XAxisUnits',"nm");
            testCase.verifyEqual(pipeline.predict(X(:,[3 1 2]),Metadata=incoming), ...
                pipeline.predict(X,Metadata=metadata),AbsTol=1e-12);
        end
    end
end
function metadata=schemaMetadata()
    metadata=struct('FeatureNames',["a" "b" "c"], ...
        'XAxis',[900 1000 1100],'XAxisUnits',"nm");
end

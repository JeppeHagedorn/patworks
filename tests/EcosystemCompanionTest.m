classdef EcosystemCompanionTest < matlab.unittest.TestCase
    %EcosystemCompanionTest - Verify scaling, branching and PCA companions

    properties (TestParameter)
        pcaReference = {1,2,3,4}
        solver = struct('full',"full",'covariance',"covariance_eigh", ...
            'randomized',"randomized")
    end

    methods (Test)
        function pcaMatchesActualSklearn(testCase,pcaReference)
            reference = fixture();
            expected = reference.pcaCases(pcaReference);
            model = patworks.decomposition.PCA(NumComponents=3, ...
                Solver=string(expected.solver),Whiten=expected.whiten).fit(reference.X);
            scores = model.transform(reference.XTest);
            testCase.verifyEqual(model.Components,expected.components,AbsTol=3e-12);
            testCase.verifyEqual(model.ExplainedVariance,expected.variance,AbsTol=2e-12);
            testCase.verifyEqual(model.ExplainedVarianceRatio,expected.ratio,AbsTol=2e-12);
            testCase.verifyEqual(model.NoiseVariance,expected.noise,AbsTol=2e-12);
            testCase.verifyEqual(scores,expected.transformed,AbsTol=2e-11);
            testCase.verifyEqual(model.inverseTransform(scores), ...
                expected.reconstructed,AbsTol=2e-11);
        end

        function scalerKeepsCalibrationLimitsAndConstantColumns(testCase)
            reference = fixture();
            source = reference.scaler;
            model = patworks.preprocessing.MinMaxScaler(FeatureRange=[-1 2]).fit(source.X);
            result = model.transform(source.XTest);
            testCase.verifyEqual(result,source.transformed,AbsTol=2e-13);
            testCase.verifyEqual(model.DataMin,source.dataMin.',AbsTol=2e-13);
            testCase.verifyEqual(model.Scale,source.scale.',AbsTol=2e-13);
            testCase.verifyEqual(model.Offset,source.offset.',AbsTol=2e-13);
            testCase.verifyEqual(model.inverseTransform(result),source.XTest,AbsTol=2e-13);
            testCase.verifyEqual(model.NumSamples,24);
            testCase.verifyGreaterThan(max(result,[],'all'),2);
        end

        function scalerClippingMatchesSklearn(testCase)
            reference = fixture();
            source = reference.scaler;
            model = patworks.preprocessing.MinMaxScaler(FeatureRange=[-1 2],Clip=true).fit(source.X);
            testCase.verifyEqual(model.transform(source.XTest),source.clipped,AbsTol=2e-13);
        end

        function columnBranchesMatchSklearnValuesAndNames(testCase)
            reference = fixture();
            model = makeColumns().fit(reference.X);
            testCase.verifyEqual(model.transform(reference.XTest), ...
                reference.columns.transformed,AbsTol=3e-13);
            testCase.verifyEqual(model.getFeatureNamesOut(), ...
                reshape(string(reference.columns.names),1,[]));
            testCase.verifyEqual(model.ColumnIndices,{[1 3 5];[2 4];6});
            testCase.verifyEqual(model.OutputSlices,[1 3;4 5;6 6]);
        end

        function featureUnionMatchesSklearnValuesAndNames(testCase)
            reference = fixture();
            model = patworks.compose.FeatureUnion({ ...
                'standard',patworks.preprocessing.StandardScaler(); ...
                'limits',patworks.preprocessing.MinMaxScaler()}).fit(reference.X);
            testCase.verifyEqual(model.transform(reference.XTest), ...
                reference.union.transformed,AbsTol=3e-13);
            testCase.verifyEqual(model.getFeatureNamesOut(), ...
                reshape(string(reference.union.names),1,[]));
            testCase.verifyEqual(model.NumFeaturesOut,12);
        end

        function branchesSliceAxesAndNamesInDeclaredOrder(testCase)
            reference = fixture();
            metadata = struct('XAxis',100:100:600, ...
                'FeatureNames',["a","b","c","d","e","f"],'Batch',7);
            model = makeColumns().fit(reference.X,Metadata=metadata);
            output = model.transformMetadata(metadata);
            testCase.verifyEqual(output.XAxis,[100 300 500 200 400 600]);
            testCase.verifyEqual(output.FeatureNames, ...
                ["center__a","center__c","center__e","limits__b","limits__d","remainder__f"]);
            testCase.verifyEqual(output.BranchSlices.center,1:3);
            testCase.verifyEqual(output.Batch,7);
            y=reference.X(:,1)-reference.X(:,2);
            fitted=patworks.Pipeline({makeColumns(), ...
                patworks.regression.PLS(NumComponents=2)}).fit( ...
                reference.X,y,Metadata=metadata);
            inspector=patworks.inspector.PLSInspector( ...
                fitted,reference.X,y,XAxis=metadata.XAxis);
            testCase.verifyEqual(inspector.getPreprocessedXAxis(),output.XAxis);
            nested=patworks.Pipeline({ ...
                patworks.Pipeline({makeColumns(), ...
                    patworks.preprocessing.StandardScaler(WithStd=false)}), ...
                patworks.regression.PLS(NumComponents=2)}).fit( ...
                reference.X,y,Metadata=metadata);
            nestedInspector=patworks.inspector.PLSInspector( ...
                nested,reference.X,y,XAxis=metadata.XAxis);
            testCase.verifyEqual(nestedInspector.getPreprocessedXAxis(),output.XAxis);
            textInspector=patworks.inspector.PLSInspector( ...
                fitted,reference.X,y,XAxis=metadata.FeatureNames);
            testCase.verifyEqual(textInspector.getPreprocessedXAxis(),output.FeatureNames);
        end

        function namesSelectColumnsAndRemainFixedAfterFitting(testCase)
            reference = fixture();
            names = ["a","b","c","d","e","f"];
            template = patworks.compose.ColumnTransformer({ ...
                'chosen','passthrough',["f","b"]});
            model = template.fit(reference.X,Metadata=struct('FeatureNames',names));
            testCase.verifyEqual(model.transform(reference.XTest),reference.XTest(:,[6 2]));
            testCase.verifyEqual(model.getFeatureNamesOut(),["chosen__f","chosen__b"]);
            testCase.verifyFalse(template.IsFitted);
        end

        function pcaBranchRemovesCombinedPhysicalAxis(testCase)
            reference = fixture();
            metadata = struct('XAxis',100:100:600);
            model = patworks.compose.ColumnTransformer({ ...
                'latent',patworks.decomposition.PCA(NumComponents=2),1:3; ...
                'raw','passthrough',4:6}).fit(reference.X,Metadata=metadata);
            output = model.transformMetadata(metadata);
            testCase.verifyFalse(isfield(output,'XAxis'));
            testCase.verifyEqual(output.FeatureNames, ...
                ["latent__pca0","latent__pca1","raw__x3","raw__x4","raw__x5"]);
            testCase.verifySize(model.transform(reference.XTest),[4 5]);
            y=reference.X(:,1)-reference.X(:,2);
            mixed=patworks.compose.ColumnTransformer({ ...
                'latent',patworks.decomposition.PCA(NumComponents=3),1:3; ...
                'raw','passthrough',4:6});
            fitted=patworks.Pipeline({mixed, ...
                patworks.regression.PLS(NumComponents=2)}).fit( ...
                reference.X,y,Metadata=metadata);
            inspector=patworks.inspector.PLSInspector( ...
                fitted,reference.X,y,XAxis=metadata.XAxis);
            testCase.verifyEqual(inspector.getPreprocessedXAxis(),1:6);
            textInspector=patworks.inspector.PLSInspector( ...
                fitted,reference.X,y,XAxis=["a","b","c","d","e","f"]);
            testCase.verifyEqual(textInspector.getPreprocessedXAxis(), ...
                ["latent__pca0","latent__pca1","latent__pca2", ...
                "raw__d","raw__e","raw__f"]);
            preprocessing=patworks.inspector.PreprocessingInspector( ...
                fitted,reference.X,XAxis=metadata.XAxis);
            mixedStates=preprocessing.getStepData();
            testCase.verifyEqual(preprocessing.getPreprocessedXAxis(),1:6);
            testCase.verifyEqual(mixedStates(end).XAxis,1:6);
            textPreprocessing=patworks.inspector.PreprocessingInspector( ...
                fitted,reference.X,XAxis=["a","b","c","d","e","f"]);
            testCase.verifyEqual(textPreprocessing.getPreprocessedXAxis(), ...
                ["latent__pca0","latent__pca1","latent__pca2", ...
                "raw__d","raw__e","raw__f"]);
        end

        function branchMetadataOverridesAreExplicitAndLocal(testCase)
            reference = fixture();
            source = reference.X;
            model = patworks.compose.ColumnTransformer({ ...
                'first',patworks.adaptation.MetadataFunctionTransformer( ...
                    Func=@(X,M) X+M.Offset,MetadataFields={'Offset'}),1:2; ...
                'second','passthrough',3:6});
            metadata = struct('Branches',struct('first',struct('Offset',2)));
            model = model.fit(source,Metadata=metadata);
            testCase.verifyEqual(model.transform(reference.XTest,Metadata=metadata), ...
                [reference.XTest(:,1:2)+2,reference.XTest(:,3:6)]);
            testCase.verifyFalse(isfield(model.transformMetadata(metadata),'Branches'));
        end

        function compositesRefitOnEachTrainingFold(testCase)
            reference = fixture();
            y = reference.X(:,1)-reference.X(:,2);
            folds = repmat((1:3).',8,1);
            template = patworks.Pipeline({makeColumns(), ...
                patworks.regression.PLS(NumComponents=2)});
            result = patworks.modelSelection.crossValidate(template,reference.X,y, ...
                FoldIDs=folds,Scoring='rmse',ReturnModels=true);
            first = result.FittedModels{1}.Steps{1}.FittedBranches{1,2};
            testCase.verifyEqual(first.Mean,mean(reference.X(folds~=1,[1 3 5]),1),AbsTol=2e-14);
            testCase.verifyTrue(all(isfinite(result.OutOfFoldPredictions)));
            testCase.verifyFalse(template.IsFitted);
            preprocessing=patworks.inspector.PreprocessingInspector( ...
                result.FittedModels{1},reference.X,XAxis=100:100:600);
            states=preprocessing.getStepData();
            testCase.verifyEqual(preprocessing.getPreprocessedXAxis(), ...
                [100 300 500 200 400 600]);
            testCase.verifyEqual(states(end).XAxis,[100 300 500 200 400 600]);
            testCase.verifyEqual(states(end).X, ...
                result.FittedModels{1}.Steps{1}.transform(reference.X));
            textPreprocessing=patworks.inspector.PreprocessingInspector( ...
                result.FittedModels{1},reference.X, ...
                XAxis=["a","b","c","d","e","f"]);
            testCase.verifyEqual(textPreprocessing.getPreprocessedXAxis(), ...
                ["center__a","center__c","center__e", ...
                "limits__b","limits__d","remainder__f"]);
            nested=patworks.Pipeline({ ...
                patworks.Pipeline({makeColumns(), ...
                    patworks.preprocessing.StandardScaler(WithStd=false)}), ...
                patworks.regression.PLS(NumComponents=2)}).fit( ...
                reference.X,y,Metadata=struct('XAxis',100:100:600));
            originalWarning=warning('off','patworks:inspector:OpaquePipeline');
            testCase.addTeardown(@() warning(originalWarning));
            nestedPreprocessing=patworks.inspector.PreprocessingInspector( ...
                nested,reference.X,XAxis=100:100:600);
            nestedStates=nestedPreprocessing.getStepData();
            testCase.verifyEqual(nestedPreprocessing.getPreprocessedXAxis(), ...
                [100 300 500 200 400 600]);
            testCase.verifyEqual(nestedStates(end).XAxis,[100 300 500 200 400 600]);
        end

        function fittedBranchDependenciesAreRejectedByCV(testCase)
            reference = fixture();
            fittedScaler = patworks.preprocessing.StandardScaler().fit(reference.X(:,1:3));
            branch = patworks.compose.ColumnTransformer({'fittedScaler',fittedScaler,1:3});
            template = patworks.Pipeline({branch,patworks.regression.PLS(NumComponents=1)});
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,reference.X,reference.X(:,1),FoldIDs=repmat((1:3).',8,1)), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function varianceFractionMatchesSklearn(testCase)
            reference = fixture();
            model = patworks.decomposition.PCA(NumComponents=.95).fit(reference.X);
            testCase.verifyEqual(model.NumComponentsFitted,reference.fractionCount);
            testCase.verifyGreaterThan(sum(model.ExplainedVarianceRatio),.95);
        end

        function nestedNativePreprocessingCannotHideAFittedDependency(testCase)
            reference = fixture();
            calibrated = patworks.regression.PLS(NumComponents=2).fit( ...
                reference.X,reference.X(:,1));
            selector = patworks.featureSelection.VIPSelector(calibrated);
            nested = patworks.Pipeline({selector,patworks.preprocessing.StandardScaler()});
            template = patworks.Pipeline({nested, ...
                patworks.regression.PLS(NumComponents=1)});
            testCase.verifyError(@() patworks.modelSelection.crossValidate( ...
                template,reference.X,reference.X(:,1),FoldIDs=repmat((1:3).',8,1)), ...
                'patworks:modelSelection:FittedTemplate');
        end

        function whiteningPreservesReconstructionAndDiagnostics(testCase)
            reference = fixture();
            plain = patworks.decomposition.PCA(NumComponents=3).fit(reference.X);
            white = patworks.decomposition.PCA(NumComponents=3,Whiten=true).fit(reference.X);
            testCase.verifyEqual(var(white.transform(reference.X),0,1),ones(1,3),AbsTol=2e-12);
            testCase.verifyEqual(white.transformLatent(reference.XTest),plain.transform(reference.XTest),AbsTol=2e-13);
            testCase.verifyEqual(white.inverseTransform(white.transform(reference.XTest)), ...
                plain.inverseTransform(plain.transform(reference.XTest)),AbsTol=2e-13);
            first = patworks.outliers.HotellingT2(plain).fit(reference.X);
            second = patworks.outliers.HotellingT2(white).fit(reference.X);
            testCase.verifyEqual(second.predictResiduals(reference.XTest), ...
                first.predictResiduals(reference.XTest),AbsTol=2e-12);
            inspector = patworks.inspector.PCAInspector(white,reference.X);
            testCase.verifyEqual(inspector.getLatentScores(),plain.transform(reference.X),AbsTol=2e-12);
        end

        function eachSolverReconstructsKnownRankTwoData(testCase,solver)
            row = (1:30).';
            X = [sin(row),cos(row)]*[1 2 -1 3 5;2 -1 1 0 4]+[1 2 3 4 5];
            model = patworks.decomposition.PCA(NumComponents=2,Solver=solver, ...
                Seed=19,Oversamples=2,PowerIterations=2).fit(X);
            testCase.verifyEqual(model.inverseTransform(model.transform(X)),X,AbsTol=3e-12);
            testCase.verifyEqual(sum(model.ExplainedVarianceRatio),1,AbsTol=3e-12);
        end

        function randomizedSolverPreservesGlobalRNGAndIsRepeatable(testCase)
            reference = fixture();
            original = rng;
            model = patworks.decomposition.PCA(NumComponents=3,Solver='randomized',Seed=7);
            first = model.fit(reference.X);
            second = model.fit(reference.X);
            testCase.verifyEqual(rng,original);
            testCase.verifyEqual(first.Components,second.Components);
            testCase.verifyEqual(first.Components*first.Components.',eye(3),AbsTol=2e-12);
        end

        function wideRandomizedSolverRetainsCorrectOrientation(testCase)
            row = (1:12).';
            col = 1:80;
            X = sin(row/3)*sin(col/7)+cos(row/4)*cos(col/5);
            model = patworks.decomposition.PCA(NumComponents=2,Solver='randomized',Oversamples=3).fit(X);
            testCase.verifySize(model.Components,[2 80]);
            testCase.verifySize(model.XScores,[12 2]);
            testCase.verifyEqual(model.inverseTransform(model.transform(X)),X,AbsTol=2e-12);
        end

        function constantWhitenedComponentsStayFinite(testCase)
            X = repmat([3 5 7],8,1);
            model = patworks.decomposition.PCA(Whiten=true).fit(X);
            scores = model.transform(X);
            testCase.verifyEqual(scores,zeros(8,3));
            testCase.verifyEqual(model.inverseTransform(scores),X);
            testCase.verifyError(@() patworks.decomposition.PCA(NumComponents=.9).fit(X), ...
                'patworks:decomposition:ZeroVariance');
        end

        function persistenceRetainsFittedCompositeAndPCA(testCase)
            reference = fixture();
            model = patworks.Pipeline({makeColumns(), ...
                patworks.decomposition.PCA(NumComponents=3,Whiten=true)}).fit(reference.X);
            destination = string(tempname)+".mat";
            testCase.addTeardown(@() delete(destination));
            save(destination,'model');
            restored = load(destination,'model');
            testCase.verifyEqual(restored.model.transform(reference.XTest),model.transform(reference.XTest));
        end

        function invalidCompanionOptionsFailClearly(testCase)
            testCase.verifyError(@() patworks.preprocessing.MinMaxScaler(FeatureRange=[1 1]), ...
                'patworks:preprocessing:InvalidRange');
            testCase.verifyError(@() patworks.compose.ColumnTransformer({'a','passthrough'}), ...
                'patworks:compose:InvalidBranches');
            testCase.verifyError(@() patworks.compose.FeatureUnion({'a','passthrough';'a','passthrough'}), ...
                'patworks:compose:InvalidName');
            testCase.verifyError(@() patworks.decomposition.PCA(NumComponents=.9,Solver='randomized'), ...
                'patworks:decomposition:InvalidComponentCount');
        end

        function invalidColumnSelectionsAndEmptyOutputFail(testCase)
            reference = fixture();
            duplicate = patworks.compose.ColumnTransformer({'a','passthrough',[1 1]});
            dropped = patworks.compose.ColumnTransformer({'a','drop',1:6});
            outside = patworks.compose.ColumnTransformer({'a','passthrough',7});
            named = patworks.compose.ColumnTransformer({'a','passthrough',"x0"});
            testCase.verifyError(@() duplicate.fit(reference.X),'patworks:compose:InvalidColumns');
            testCase.verifyError(@() outside.fit(reference.X),'patworks:compose:InvalidColumns');
            testCase.verifyError(@() dropped.fit(reference.X),'patworks:compose:EmptyOutput');
            testCase.verifyError(@() named.fit(reference.X),'patworks:compose:InvalidColumns');
        end
    end
end

function value = fixture()
    persistent reference
    if isempty(reference)
        root = fileparts(mfilename('fullpath'));
        reference = jsondecode(fileread(fullfile(root,'fixtures','ecosystem_reference.json')));
    end
    value = reference;
end

function model = makeColumns()
    model = patworks.compose.ColumnTransformer({ ...
        'center',patworks.preprocessing.StandardScaler(WithStd=false),[1 3 5]; ...
        'limits',patworks.preprocessing.MinMaxScaler(FeatureRange=[-1 1]),[2 4]}, ...
        Remainder='passthrough');
end

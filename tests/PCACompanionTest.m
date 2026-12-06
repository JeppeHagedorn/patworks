classdef PCACompanionTest < matlab.unittest.TestCase
    %PCACompanionTest - Verify the centered full-SVD PCA companion

    methods (Test)
        function fitsKnownVarianceAndCanonicalLoading(testCase)
            X = [-2 0; -1 0; 1 0; 2 0];
            template = patworks.decomposition.PCA(NumComponents=1);

            model = template.fit(X);

            testCase.verifyEqual(model.Components,[1 0],AbsTol=1e-12);
            testCase.verifyEqual(model.XLoadings,[1;0],AbsTol=1e-12);
            testCase.verifyEqual(model.ExplainedVariance,10/3,AbsTol=1e-12);
            testCase.verifyEqual(model.ExplainedVarianceRatio,1,AbsTol=1e-12);
            testCase.verifyEqual(model.SingularValues,sqrt(10),AbsTol=1e-12);
            testCase.verifyEqual(model.NoiseVariance,0,AbsTol=eps);
            testCase.verifyFalse(template.IsFitted);
        end

        function retainsTrainingCenterForFutureRows(testCase)
            X = [9 0; 10 0; 12 0; 13 0];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);

            actual = model.transform([15 0]);

            testCase.verifyEqual(model.Mean,[11 0],AbsTol=1e-12);
            testCase.verifyEqual(actual,4,AbsTol=1e-12);
            testCase.verifyEqual(model.inverseTransform(actual),[15 0],AbsTol=1e-12);
        end

        function fullComponentRoundTripReconstructsInputs(testCase)
            X = [1 3 2; 2 0 4; 5 -1 1; 0 2 -1];
            template = patworks.decomposition.PCA();

            [scores,model] = template.fitTransform(X);
            restored = model.inverseTransform(scores);

            testCase.verifyEqual(restored,X,AbsTol=1e-12);
            testCase.verifyEqual(scores,model.XScores,AbsTol=1e-12);
            testCase.verifyEqual(model.NumComponentsFitted,3);
            testCase.verifyEqual(model.NumFeaturesOut,3);
            testCase.verifyEqual(sum(model.ExplainedVariance), ...
                sum(var(X,0,1)),AbsTol=1e-12);
            testCase.verifyEqual(sum(model.ExplainedVarianceRatio),1,AbsTol=1e-12);
            testCase.verifyEqual(model.NumSamples,4);
        end

        function defaultCountUsesSmallerMatrixDimension(testCase)
            X = [1 2 3 5 7; 3 1 4 2 9; 2 7 1 0 3];

            model = fit(patworks.decomposition.PCA(),X);

            testCase.verifyEqual(model.NumComponentsFitted,3);
            testCase.verifySize(model.Components,[3 5]);
            testCase.verifySize(model.XScores,[3 3]);
        end

        function computesDiscardedNoiseVariance(testCase)
            X = [-3 -1; -3 1; 3 -1; 3 1];

            model = fit(patworks.decomposition.PCA(NumComponents=1),X);

            testCase.verifyEqual(model.ExplainedVariance,12,AbsTol=1e-12);
            testCase.verifyEqual(model.NoiseVariance,4/3,AbsTol=1e-12);
            testCase.verifyEqual(model.ExplainedVarianceRatio,0.9,AbsTol=1e-12);
        end

        function reducedReconstructionLeavesOrthogonalResiduals(testCase)
            X = [1 3 2; 2 0 4; 5 -1 1; 0 2 -1];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);

            reconstructed = model.inverseTransform(model.transform(X));

            testCase.verifyEqual((X-reconstructed)*model.Components.', ...
                zeros(4,1),AbsTol=1e-12);
        end

        function replacesSpectralMetadataWithLatentNames(testCase)
            model = fit(patworks.decomposition.PCA(NumComponents=1), ...
                [-2 0;-1 0;1 0;2 0]);
            metadata = struct('XAxis',[100 200], ...
                'FeatureNames',["first" "second"],'Batch',7);

            transformed = model.transformMetadata(metadata);

            testCase.verifyFalse(isfield(transformed,'XAxis'));
            testCase.verifyEqual(transformed.FeatureNames,"pca0");
            testCase.verifyEqual(transformed.Batch,7);
        end

        function supportsAPreprocessingPipeline(testCase)
            pipeline = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.decomposition.PCA(NumComponents=1)});
            X = [9 0;10 0;12 0;13 0];

            [scores,fitted] = pipeline.fitTransform(X);

            testCase.verifySize(scores,[4 1]);
            testCase.verifyEqual(fitted.NumFeaturesOut,1);
            testCase.verifyEqual(fitted.transform([15 0]),4,AbsTol=1e-12);
        end

        function rejectsIncompatibleFeatureAndScoreWidths(testCase)
            model = fit(patworks.decomposition.PCA(NumComponents=1), ...
                [-2 0;-1 0;1 0;2 0]);

            testCase.verifyError(@() model.transform(ones(2,3)), ...
                'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() model.inverseTransform(ones(2,2)), ...
                'patworks:decomposition:ScoreSize');
        end

        function rejectsTooManyComponentsAndTooFewSamples(testCase)
            model = patworks.decomposition.PCA(NumComponents=3);

            testCase.verifyError(@() model.fit(ones(4,2)), ...
                'patworks:decomposition:TooManyComponents');
            testCase.verifyError(@() model.fit(ones(1,3)), ...
                'patworks:decomposition:TooFewSamples');
        end

        function rejectsInvalidComponentOptions(testCase)
            testCase.verifyError(@() patworks.decomposition.PCA(NumComponents=0), ...
                'patworks:decomposition:InvalidComponentCount');
            testCase.verifyError(@() patworks.decomposition.PCA(NumComponents=1.5), ...
                'patworks:decomposition:InvalidComponentCount');
        end
    end
end

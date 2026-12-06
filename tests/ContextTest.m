classdef ContextTest < matlab.unittest.TestCase
    methods (Test)
        function routesResponsesAndMetadataToEveryStep(testCase)
            pipeline = patworks.Pipeline({support.ContextStep(),support.ContextStep()});
            [Y,fitted] = pipeline.fitTransform([1 2;3 4],[1;3], ...
                Metadata=struct('Offset',3));
            testCase.verifyEqual(Y,[21 22;23 24],AbsTol=1e-13);
            testCase.verifyEqual(fitted.transform([5 6], ...
                Metadata=struct('Offset',3)),[25 26],AbsTol=1e-13);
            testCase.verifyEqual(fitted.NumFeaturesOut,2,AbsTol=eps);
        end

        function fitAndFitTransformHaveTheSameContext(testCase)
            pipeline = patworks.Pipeline({support.ContextStep(),support.ContextStep()});
            fitted = pipeline.fit([1 2;3 4],[1;3],Metadata=struct('Offset',3));
            testCase.verifyEqual(fitted.predict([5 6], ...
                Metadata=struct('Offset',3)),[25 26],AbsTol=1e-13);
            testCase.verifyFalse(pipeline.IsFitted);
        end

        function nestedPipelinePropagatesMetadataOnce(testCase)
            pipeline = patworks.Pipeline({ ...
                patworks.Pipeline({support.ContextStep()}),support.ContextStep()});
            [Y,fitted] = pipeline.fitTransform([1 2;3 4],[1;3], ...
                Metadata=struct('Offset',3));
            testCase.verifyEqual(Y,[21 22;23 24],AbsTol=1e-13);
            metadata = fitted.transformMetadata(struct('Offset',3));
            testCase.verifyEqual(metadata.Offset,23,AbsTol=eps);
        end

        function predictionRequiresAFinalPredictor(testCase)
            fitted = fit(patworks.Pipeline({patworks.preprocessing.RangeNormalizer()}),[1 2]);
            testCase.verifyError(@() fitted.predict([3 4]),'patworks:pipeline:NoPredictor');
        end

        function legacyTransformersCanIgnoreSupervisedContext(testCase)
            step = patworks.preprocessing.StandardScaler(WithStd=false);
            [Y,fitted] = step.fitTransform([1 2;3 4],[5;6],Metadata=struct('tag',"calibration"));
            testCase.verifyEqual(Y,[-1 -1;1 1],AbsTol=1e-13);
            testCase.verifyEqual(fitted.NumFeaturesOut,2,AbsTol=eps);
        end

        function assemblesFittedPrefixWithoutChangingCalibration(testCase)
            scaler = fit(patworks.preprocessing.StandardScaler(WithStd=false),[1 2;3 6]);
            pipeline = patworks.Pipeline.fromFittedSteps({scaler});
            testCase.verifyEqual(pipeline.transform([6 10]),[4 6],AbsTol=1e-13);
            testCase.verifyEqual(pipeline.Steps{1}.Mean,[2 4],AbsTol=1e-13);
            testCase.verifyTrue(pipeline.IsFitted);
        end

        function fittedFactoryRejectsUnfittedOrIncompatibleSteps(testCase)
            first = fit(patworks.preprocessing.IndexSelector(Features=[1 3]),ones(2,3));
            second = fit(patworks.preprocessing.StandardScaler(),[1 2 3;4 5 6]);
            testCase.verifyError(@() patworks.Pipeline.fromFittedSteps( ...
                {patworks.preprocessing.StandardScaler()}),'patworks:estimator:NotFitted');
            testCase.verifyError(@() patworks.Pipeline.fromFittedSteps( ...
                {first,second}),'patworks:estimator:FeatureMismatch');
        end

        function pipelineScoreAppliesPreprocessingBeforeTheModel(testCase)
            X = [1 2;2 1;3 5;4 2;5 8;6 3];
            y = 3*X(:,1)+2*X(:,2);
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.regression.PLS(NumComponents=2)}),X,y);
            testCase.verifyEqual(pipeline.score(X,y),1,AbsTol=1e-12);
            testCase.verifyEqual(pipeline.score(X,y,SampleWeights=(1:6).'),1,AbsTol=1e-12);
        end

        function pipelineSupportsPredictOnlyOutlierTerminal(testCase)
            X = [1 2 4;2 1 3;3 5 7;4 2 8;5 8 6;6 3 2];
            centered = X-mean(X,1);
            model = fit(patworks.decomposition.PCA(NumComponents=2),centered);
            detector = patworks.outliers.QResiduals(model);
            expected = detector.fit(centered);
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false),detector}),X);
            testCase.verifyEqual(pipeline.predict(X),expected.predict(centered));
            testCase.verifyError(@() pipeline.transform(X),'patworks:pipeline:NoTransform');
            testCase.verifyError(@() pipeline.fitTransform(X),'patworks:pipeline:NoTransform');
        end
    end
end

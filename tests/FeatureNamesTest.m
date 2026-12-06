classdef FeatureNamesTest < matlab.unittest.TestCase
    %FeatureNamesTest - Verify fitted feature-name methods and pipeline chains

    methods (Test)
        function oneToOneNamesRequireFitAndPreserveSuppliedLabels(testCase)
            step = patworks.preprocessing.SNV();
            fitted = step.fit(reshape(1:20,5,4));

            testCase.verifyError(@() step.getFeatureNamesOut(),'patworks:estimator:NotFitted');
            testCase.verifyEqual(fitted.getFeatureNamesOut(),["x0" "x1" "x2" "x3"]);
            testCase.verifyEqual(fitted.getFeatureNamesOut({'a';'b';'c';'d'}), ...
                ["a" "b" "c" "d"]);
            testCase.verifyError(@() fitted.getFeatureNamesOut(["a" "b"]), ...
                'patworks:estimator:FeatureMismatch');
        end

        function pipelinePassesNamesThroughSelectionAndOneToOneSteps(testCase)
            X = FeatureNamesTest.example();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.SNV(), ...
                patworks.preprocessing.IndexSelector(Features=[2 4]), ...
                patworks.preprocessing.StandardScaler()}),X);

            testCase.verifyEqual(pipeline.getFeatureNamesOut(),["x1" "x3"]);
            testCase.verifyEqual(pipeline.getFeatureNamesOut(["a" "b" "c" "d" "e"]), ...
                ["b" "d"]);
        end

        function pipelineChainsNamesIntoNativePLSModel(testCase)
            X = FeatureNamesTest.example();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[1 3 5]), ...
                patworks.regression.PLS(NumComponents=2)}),X,X(:,1));

            testCase.verifyEqual(pipeline.getFeatureNamesOut(), ...
                ["plsregression0" "plsregression1"]);
            testCase.verifyEqual(pipeline.getFeatureNamesOut(["a" "b" "c" "d" "e"]), ...
                ["plsregression0" "plsregression1"]);
        end

        function generatedModelNamesValidateInputRatherThanOutputWidth(testCase)
            X = FeatureNamesTest.example();
            pca = fit(patworks.decomposition.PCA(NumComponents=2),X);
            pls = fit(patworks.regression.PLS(NumComponents=2),X,X(:,1));
            classifier = fit(patworks.classification.PLSDA(NumComponents=2), ...
                X,repmat([1;2;3],4,1));
            labels = ["a" "b" "c" "d" "e"];

            testCase.verifyEqual(pca.getFeatureNamesOut(labels),["pca0" "pca1"]);
            testCase.verifyEqual(pls.getFeatureNamesOut(labels),["plsregression0" "plsregression1"]);
            testCase.verifyEqual(classifier.getFeatureNamesOut(labels),["plsda0" "plsda1"]);
            testCase.verifyError(@() pca.getFeatureNamesOut(["a" "b"]),'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() pls.getFeatureNamesOut(["a" "b"]),'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() classifier.getFeatureNamesOut(["a" "b"]),'patworks:estimator:FeatureMismatch');
        end

        function interpolatorIgnoresOptionalInputNamesAsInSource(testCase)
            X = FeatureNamesTest.example();
            interpolator = fit(patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=[100 150 200]),X);

            testCase.verifyEqual(interpolator.getFeatureNamesOut("ignored"), ...
                ["x_100" "x_150" "x_200"]);
            testCase.verifyEqual(interpolator.getFeatureNamesOut(struct('Anything',42)), ...
                ["x_100" "x_150" "x_200"]);
        end

        function pipelineUsesChangedInterpolationWidthForFollowingSteps(testCase)
            X = FeatureNamesTest.example();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.adaptation.XAxisInterpolator( ...
                    CommonXAxis=[100 150 200],Method='linear'), ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.decomposition.PCA(NumComponents=1)}),X, ...
                Metadata=struct('XAxis',100:25:200));

            testCase.verifyEqual(pipeline.getFeatureNamesOut("ignored by first step"),"pca0");
        end

        function pdsPreservesInputWidthAndNames(testCase)
            X = FeatureNamesTest.example();
            pds = fit(patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1,NumComponents=1),X,Metadata=struct('XSource',1.2*X+0.1));

            testCase.verifyEqual(size(pds.transform(X),2),5);
            testCase.verifyEqual(pds.getFeatureNamesOut(),["x0" "x1" "x2" "x3" "x4"]);
            testCase.verifyEqual(pds.getFeatureNamesOut(["a" "b" "c" "d" "e"]), ...
                ["a" "b" "c" "d" "e"]);
        end

        function rejectsPredictionOnlyTerminalWithoutFeatureNaming(testCase)
            X = FeatureNamesTest.example();
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            pipeline = fit(patworks.Pipeline({ ...
                patworks.outliers.QResiduals(model,Method='percentile')}),X);

            testCase.verifyError(@() pipeline.getFeatureNamesOut(), ...
                'patworks:pipeline:NoFeatureNamesOut');
        end

        function nestedPipelinesPropagateNamesWithoutRegeneratingIndices(testCase)
            X = FeatureNamesTest.example();
            nested = patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[1 3 5]), ...
                patworks.preprocessing.StandardScaler()});
            pipeline = fit(patworks.Pipeline({nested, ...
                patworks.preprocessing.IndexSelector(Features=[2 3])}),X);

            testCase.verifyEqual(pipeline.getFeatureNamesOut(),["x2" "x4"]);
        end
    end

    methods (Static, Access = private)
        function X = example()
            X = sin((1:12).'*(1:5)/3)+0.1*(1:12).'+(1:5)/10;
        end
    end
end

classdef NativeCatalogPreprocessingTest < matlab.unittest.TestCase
    %NativeCatalogPreprocessingTest - Verify native former catalog methods
    methods (Test)
        function subsetSnvUsesSampleDeviationAndFullSpectrum(testCase)
            X=[1 4 9 16;2 8 18 32];indices=[1 3 4];
            model=patworks.preprocessing.SubsetSNV(Variables=indices).fit(X);
            expected=(X-mean(X(:,indices),2))./std(X(:,indices),0,2);
            testCase.verifyEqual(model.transform(X),expected,AbsTol=1e-14);
        end
        function subsetSnvPreservesPerSpectrumIndependence(testCase)
            X=[1 4 9 16;2 8 18 32];model=patworks.preprocessing.SubsetSNV().fit(X);
            together=model.transform(X);
            testCase.verifyEqual(model.transform(X(2,:)),together(2,:),AbsTol=1e-14);
        end
        function centeredVectorMatchesSubsetCenteredUnitNorm(testCase)
            X=[1 4 9 16;2 8 18 32];indices=[1 3 4];
            model=patworks.preprocessing.CenteredVectorNormalizer(Variables=indices).fit(X);
            Z=X-mean(X(:,indices),2);expected=Z./sqrt(sum(Z(:,indices).^2,2));
            testCase.verifyEqual(model.transform(X),expected,AbsTol=1e-14);
        end
        function flatSelectedVariablesHaveExplicitPolicy(testCase)
            X=[1 1 4;2 2 7];snv=patworks.preprocessing.SubsetSNV(Variables=[1 2]).fit(X);
            testCase.verifyError(@()snv.transform(X),'patworks:preprocessing:ZeroNormalizationScale');
            zero=patworks.preprocessing.CenteredVectorNormalizer(Variables=[1 2],ZeroScale="zero").fit(X);
            testCase.verifyEqual(zero.transform(X),zeros(2,3));
        end
        function derivativeMatchesAnalyticalQuadraticInsideWindow(testCase)
            coordinate=1:23;X=[coordinate.^2;3+2*coordinate+4*coordinate.^2];
            model=patworks.preprocessing.SIMCADerivative(Window=5).fit(X);
            expected=[2*coordinate(3:21);2+8*coordinate(3:21)];
            testCase.verifyEqual(model.transform(X),expected,AbsTol=3e-12);
            testCase.verifyEqual(model.NumFeaturesOut,19);
        end
        function derivativeEvenWidthRoundsUpAndLegacyEdgesAreExplicit(testCase)
            model=patworks.preprocessing.SIMCADerivative(Window=4,PaddingMode="nan").fit(ones(1,12));
            result=model.transform((1:12).^2);
            testCase.verifyEqual(model.ActualWindow,5);
            testCase.verifyTrue(all(isnan(result([1 2 11 12]))));
            testCase.verifyEqual(result(3:10),2*(3:10),AbsTol=1e-12);
        end
        function croppedDerivativePropagatesAxesAndFeatureLabels(testCase)
            model=patworks.preprocessing.SIMCADerivative(Window=5).fit(ones(2,12));
            metadata=struct('XAxis',100:111,'FeatureNames',"v"+(1:12));
            result=model.transformMetadata(metadata);
            testCase.verifyEqual(result.XAxis,102:109);
            testCase.verifyEqual(result.FeatureNames,"v"+(3:10));
            testCase.verifyEqual(model.getFeatureNamesOut(metadata.FeatureNames),"v"+(3:10));
        end
        function derivativeFitsAsFinitePipelineStep(testCase)
            X=(1:12).^2+(1:10)';Y=(1:10)';
            model=patworks.Pipeline({patworks.preprocessing.SIMCADerivative(Window=5), ...
                patworks.regression.MLR()}).fit(X,Y);
            testCase.verifyTrue(all(isfinite(model.predict(X))));
        end
    end
end

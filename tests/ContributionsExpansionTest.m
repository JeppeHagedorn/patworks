classdef ContributionsExpansionTest < matlab.unittest.TestCase
    %ContributionsExpansionTest - Verify wavelength-resolved distances
    properties (TestParameter)
        modelKind = {'pca','pls'}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function nativeContributionsSumToExistingDetectorStatistics(testCase,modelKind)
            [X,y,Xtest] = spectra(); model = fittedModel(modelKind,X,y);
            actual = patworks.inspector.modelContributions(model,Xtest);
            q = fit(patworks.outliers.QResiduals(model,Method="percentile"),X,y);
            t2 = fit(patworks.outliers.HotellingT2(model),X,y);
            testCase.verifyEqual(sum(actual.QContributions,2),q.predictResiduals(Xtest),AbsTol=2e-10);
            testCase.verifyEqual(sum(actual.T2Contributions,2),t2.predictResiduals(Xtest),AbsTol=2e-10);
            testCase.verifyEqual(actual.QAmplitude.^2,actual.QContributions,AbsTol=1e-14);
            testCase.verifyEqual(actual.T2Amplitude.^2,actual.T2Contributions,AbsTol=1e-14);
        end
        function nativeQUsesOriginalEstimatorInputUnits(testCase,modelKind)
            [X,y,Xtest] = spectra(); model = fittedModel(modelKind,X,y);
            actual = patworks.inspector.modelContributions(model,Xtest);
            expected = Xtest-model.inverseTransform(model.transform(Xtest));
            testCase.verifyEqual(actual.QAmplitude,expected,AbsTol=2e-10);
            testCase.verifyEqual(actual.Convention,"native");
        end
        function reflectedSamplesReverseSignedAmplitudes(testCase,modelKind)
            [X,y,Xtest] = spectra(); model = fittedModel(modelKind,X,y);
            original = patworks.inspector.modelContributions(model,Xtest);
            reflected = patworks.inspector.modelContributions(model,2*mean(X,1)-Xtest);
            testCase.verifyEqual(reflected.QAmplitude,-original.QAmplitude,AbsTol=2e-10);
            testCase.verifyEqual(reflected.T2Amplitude,-original.T2Amplitude,AbsTol=2e-10);
        end
        function pipelineSelectionRetainsTheCorrespondingWavelengthAxis(testCase)
            [X,y,Xtest] = spectra();
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[1 3 5 7]), ...
                patworks.regression.PLS(NumComponents=2,Scale=true)});
            pipe = pipe.fit(X,y);
            actual = patworks.inspector.modelContributions(pipe,Xtest,Axis=100:111);
            testCase.verifyEqual(actual.Axis,[100 102 104 106]);
            testCase.verifySize(actual.QContributions,[7 4]);
        end
        function unfittedModelIsRejected(testCase)
            testCase.verifyError(@() patworks.inspector.modelContributions( ...
                patworks.regression.PLS(),ones(3,4)), ...
                'patworks:estimator:NotFitted');
        end
    end
    methods (Test)
        function retiredExternalConventionHasAClearNativeOnlyError(testCase,modelKind)
            [X,y,Xtest] = spectra();model = fittedModel(modelKind,X,y);
            testCase.verifyError(@()patworks.inspector.modelContributions( ...
                model,Xtest,Convention="vendor"),'patworks:diagnostics:NativeOnly');
        end
    end
end
function [X,y,Xtest] = spectra()
    rows = (1:48).';
    X = cos(rows*(1:12)/13)+sin(rows*(1:12)/19)+.01*cos(rows.^2*(1:12)/11);
    X = X.*(1:12)+10;
    y = [2*X(:,1)-X(:,3),X(:,2)+.4*X(:,6)];
    Xtest = X(2:8,:)+.05*cos((1:7).'*(1:12));
end
function model = fittedModel(kind,X,y)
    if strcmp(kind,'pca')
        model = fit(patworks.decomposition.PCA(NumComponents=3),X);
    else
        model = fit(patworks.regression.PLS(NumComponents=3,Scale=true),X,y);
    end
end

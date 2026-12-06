classdef MultiwayExpansionTest < matlab.unittest.TestCase
    %MultiwayExpansionTest - Establish explicit tensor unfolding contracts
    properties (TestParameter)
        sampleMode={1,3}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function tensorFitMatchesTheExplicitNativeUnfolding(testCase,sampleMode)
            [tensor,unfolded]=tensorFixture(sampleMode);
            multi=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=sampleMode),tensor);
            direct=fit(patworks.decomposition.PCA(NumComponents=2),unfolded);
            actual=multi.transform(tensor); expected=direct.transform(unfolded);
            testCase.verifyEqual(actual*multi.Loadings.',expected*direct.XLoadings.',AbsTol=2e-10);
            testCase.verifyEqual(multi.ExplainedVariance,direct.ExplainedVariance,AbsTol=2e-11);
        end
        function inverseFoldingRestoresAxisOrder(testCase,sampleMode)
            [tensor,unfolded]=tensorFixture(sampleMode);
            multi=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=sampleMode),tensor);
            reconstruction=multi.inverseTransform(multi.transform(tensor));
            direct=fit(patworks.decomposition.PCA(NumComponents=2),unfolded);
            expected=direct.inverseTransform(direct.transform(unfolded));
            testCase.verifyEqual(unfold(reconstruction,sampleMode),expected,AbsTol=2e-10);
            testCase.verifySize(reconstruction,size(tensor));
        end
        function oneNewBatchKeepsTheCalibrationShapeAndMean(testCase)
            [tensor,~]=tensorFixture(3);
            fitted=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=3),tensor);
            single=tensor(:,:,2)+.04;
            scores=fitted.transform(single);
            testCase.verifySize(scores,[1 2]);
            testCase.verifySize(fitted.inverseTransform(scores),size(single));
            testCase.verifyEqual(fitted.Mean,mean(unfold(tensor,3),1),AbsTol=2e-13);
        end
        function samplesAreInTheFirstModeByDefault(testCase)
            [tensor,unfolded]=tensorFixture(1);
            multi=fit(patworks.multiway.MultiwayPCA(NumComponents=2),tensor);
            testCase.verifyEqual(multi.SampleMode,1);
            testCase.verifyEqual(multi.Mean,mean(unfolded,1),AbsTol=2e-13);
            cp=patworks.multiway.PARAFAC(NumComponents=1);
            testCase.verifyEqual(cp.SampleMode,1);
            testCase.verifyFalse(cp.Center);
            npls=patworks.multiway.NPLS();
            testCase.verifyEqual(npls.SampleMode,1);
            tucker=patworks.multiway.Tucker(Ranks=[2 2 2]);
            testCase.verifyEqual(tucker.SampleMode,1);
            fitted=tucker.fit(tensor);
            testCase.verifySize(fitted.TrainingScores,[size(tensor,1) 2]);
            testCase.verifyError(@() patworks.multiway.Tucker().fit(tensor), ...
                'patworks:multiway:Ranks');
        end
        function changingANonsampleDimensionIsRejected(testCase)
            [tensor,~]=tensorFixture(3);
            fitted=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=3),tensor);
            testCase.verifyError(@() fitted.transform(ones(3,5,2)), ...
                'patworks:projection:TensorShapeMismatch');
        end
    end
end
function [tensor,matrix]=tensorFixture(sampleMode)
    n=16; t=(1:n).'; matrix=sin(t*(1:12)/9)+cos(t*(1:12)/17);
    shape=[4 3 n]; order=[3 1 2];
    if sampleMode==1, shape=[n 4 3]; order=[1 2 3]; end
    arranged=reshape(matrix,[n shape(setdiff(1:3,sampleMode,'stable'))]);
    tensor=ipermute(arranged,order);
end
function matrix=unfold(tensor,sampleMode)
    order=[sampleMode,setdiff(1:3,sampleMode,'stable')];
    matrix=reshape(permute(tensor,order),size(tensor,sampleMode),[]);
end

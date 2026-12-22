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
        function relativeReconstructionErrorIgnoresDataUnits(testCase)
            % The fitted pattern is the entry (1,1) alone. The query has
            % length 5, of which 4 lies in (2,2): the ratio is 4/5.
            X=zeros(4,2,2); X(:,1,1)=[1;-1;1;-1];
            query=zeros(2,2,2); query(1,1,1)=3; query(2,2,2)=4;
            models={patworks.multiway.PARAFAC(NumComponents=1,Center=false), ...
                patworks.multiway.Tucker(Ranks=[1 1 1],Center=false)};
            for k=1:numel(models)
                fitted=models{k}.fit(X);
                for unit=[1 1e-9 1e-12]
                    result=fitted.diagnostics(unit*query);
                    testCase.verifyEqual(result.RelativeReconstructionError,0.8,RelTol=1e-13);
                end
                result=fitted.diagnostics(zeros(2,2,2));
                testCase.verifyEqual(result.RelativeReconstructionError,0);
            end
            % A blank query against a model with a nonzero mean outside the
            % pattern: the residual is that mean, the data length is zero.
            X(:,2,2)=4;
            fitted=patworks.multiway.Tucker(Ranks=[1 1 1],Center=true).fit(X);
            result=fitted.diagnostics(zeros(1,2,2));
            testCase.verifyEqual(result.QResiduals,16,RelTol=1e-13);
            testCase.verifyEqual(result.RelativeReconstructionError,Inf);
        end
        function changingANonsampleDimensionIsRejected(testCase)
            [tensor,~]=tensorFixture(3);
            fitted=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=3),tensor);
            testCase.verifyError(@() fitted.transform(ones(3,5,2)), ...
                'patworks:multiway:TensorShapeMismatch');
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

classdef MultiwayTuckerExpansionTest < matlab.unittest.TestCase
    %MultiwayTuckerExpansionTest - Verify genuine Tucker tensor models
    properties (TestParameter)
        algorithm={"hosvd","hooi"}
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function multilinearRankTwoTensorReconstructsExactly(testCase,algorithm)
            [X,~,~,~]=fixture();
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,Algorithm=algorithm,SampleMode=3).fit(X);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=2e-10);
            testCase.verifySize(fitted.Core,[2 2 2]);
            testCase.verifyEqual(fitted.Factors{1}.'*fitted.Factors{1},eye(2),AbsTol=2e-12);
            testCase.verifyEqual(fitted.Factors{2}.'*fitted.Factors{2},eye(2),AbsTol=2e-12);
            testCase.verifyEqual(fitted.Factors{3}.'*fitted.Factors{3},eye(2),AbsTol=2e-12);
        end
        function calibratedPatternsProjectNewCompleteBatches(testCase,algorithm)
            [X,A,B,~]=fixture();
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,Algorithm=algorithm,SampleMode=3).fit(X);
            before=fitted.Factors;
            query=outer(A(:,1),B(:,1),[3;2;-1])+outer(A(:,2),B(:,2),[-1;4;2]);
            scores=fitted.transform(query);
            testCase.verifySize(scores,[3 2]);
            testCase.verifyEqual(fitted.inverseTransform(scores),query,AbsTol=2e-10);
            testCase.verifyEqual(fitted.Factors,before);
        end
        function sampleModePermutationAndCenterAreFixed(testCase,algorithm)
            [X,A,B,~]=fixture();
            X=permute(X,[3 1 2]);
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=true, ...
                SampleMode=1,Algorithm=algorithm).fit(X);
            previous=fitted.Mean;
            query=permute(outer(A(:,1),B(:,1),[8;13])+ ...
                outer(A(:,2),B(:,2),[-3;11]),[3 1 2]);
            testCase.verifyEqual(fitted.reconstruct(query),query,AbsTol=3e-10);
            testCase.verifyEqual(fitted.Mean,previous);
        end
        function objectiveMatchesActualCoreFactorReconstruction(testCase,algorithm)
            [X,~,~,~]=fixture();
            noisy=X+.002*sin(reshape(1:numel(X),size(X)));
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,Algorithm=algorithm,SampleMode=3).fit(noisy);
            residual=noisy-fitted.reconstruct();
            testCase.verifyEqual(fitted.ObjectiveHistory(end),sum(residual.^2,'all'),AbsTol=1e-10);
            testCase.verifyTrue(all(diff(fitted.ObjectiveHistory)<=1e-10));
        end
        function calibratedPatternsMatchExplicitSmallKroneckerOracle(testCase,algorithm)
            [X,~,~,~]=fixture();
            fitted=patworks.multiway.Tucker(Ranks=[5 6 2],Center=false,Algorithm=algorithm,SampleMode=3).fit(X);
            explicitKronecker=kron(fitted.Factors{2},fitted.Factors{1});
            coreMatrix=reshape(permute(fitted.Core,[3 1 2]),2,[]);
            expected=explicitKronecker*coreMatrix.';
            testCase.verifyEqual(fitted.FeatureBasis,expected,AbsTol=3e-12);
            testCase.verifySize(explicitKronecker,[30 30]);
            testCase.verifySize(fitted.FeatureBasis,[30 2]);
            intermediate=whos('explicitKronecker'); pattern=whos('expected');
            testCase.verifyEqual(intermediate.bytes,7200);
            testCase.verifyEqual(pattern.bytes,480);
        end
        function projectionDiagnosticsDoNotPretendHOSVDFactorsAreNewScores(testCase)
            [X,~,~,~]=fixture();
            noisy=X+.03*sin(reshape(1:numel(X),size(X))/7);
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,Algorithm="hosvd",SampleMode=3).fit(noisy);
            diagnostics=fitted.diagnostics(noisy);
            residual=reshape(permute(noisy-diagnostics.Reconstruction,[3 1 2]),size(X,3),[]);
            testCase.verifyEqual(diagnostics.QResiduals,sum(residual.^2,2),AbsTol=1e-12);
            testCase.verifyEqual(fitted.TrainingScores,fitted.transform(noisy),AbsTol=1e-12);
            testCase.verifyFalse(fitted.Converged);
            testCase.verifyEqual(fitted.TerminationReason,"hosvd-completed");
            testCase.verifyEqual(fitted.NumIterations,0);
        end
        function rankOneFourWayTuckerKeepsTensorStructure(testCase)
            X=reshape((1:3).',[3 1 1 1]).*reshape([1 -2 4 3],[1 4 1 1]).* ...
                reshape([.5 2],[1 1 2 1]).*reshape((-2:2),[1 1 1 5]);
            fitted=patworks.multiway.Tucker(Ranks=[1 1 1 1],Center=false,SampleMode=4).fit(X);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=2e-10);
            testCase.verifySize(fitted.transform(X),[5 1]);
        end
        function hooiIterationLimitRemainsExplicit(testCase)
            [X,~,~,~]=fixture();
            noisy=X+.1*sin(reshape(1:numel(X),size(X))/7);
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false, ...
                Algorithm="hooi",MaxIterations=1,Tolerance=1e-15,SampleMode=3).fit(noisy);
            testCase.verifyFalse(fitted.Converged);
            testCase.verifyEqual(fitted.TerminationReason,"maximum-iterations");
            testCase.verifyEqual(fitted.NumIterations,1);
        end
        function preservesCallerRandomStateAndTemplate(testCase)
            [X,~,~,~]=fixture();
            before=rng;
            template=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,SampleMode=3);
            fitted=template.fit(X);
            testCase.verifyEqual(rng,before);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() template.transform(X),'patworks:estimator:NotFitted');
        end
        function rejectsIncompatibleRanksAndTensorShapes(testCase)
            [X,~,~,~]=fixture();
            testCase.verifyError(@() patworks.multiway.Tucker(Ranks=[2 2],Center=false,SampleMode=3).fit(X), ...
                'patworks:multiway:Ranks');
            testCase.verifyError(@() patworks.multiway.Tucker(Ranks=[6 2 2],Center=false,SampleMode=3).fit(X), ...
                'patworks:multiway:Ranks');
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,SampleMode=3).fit(X);
            testCase.verifyError(@() fitted.transform(ones(4,6,3)),'patworks:multiway:ShapeMismatch');
            testCase.verifyError(@() fitted.inverseTransform(ones(3,3)),'patworks:multiway:ScoreShape');
        end
        function rejectsZeroInformationInsteadOfInventingFactors(testCase)
            testCase.verifyError(@() patworks.multiway.Tucker( ...
                Ranks=[1 1 1],Center=false,SampleMode=3).fit(zeros(4,5,6)), ...
                'patworks:multiway:DegenerateTensor');
        end
        function learnedCoreAndProjectionSurvivePersistence(testCase)
            [X,~,~,~]=fixture();
            fitted=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false,SampleMode=3).fit(X);
            root=fileparts(fileparts(mfilename('fullpath')));
            file=[tempname(fullfile(root,'artifacts')) '.mat'];
            testCase.addTeardown(@() delete(file)); save(file,'fitted');
            restored=load(file,'fitted');
            testCase.verifyEqual(restored.fitted.reconstruct(),fitted.reconstruct(),AbsTol=0);
            testCase.verifyEqual(restored.fitted.transform(X),fitted.transform(X),AbsTol=0);
        end
    end
end
function [X,A,B,C]=fixture()
    [A,~]=qr([ones(5,1),(-2:2).'],0);
    [B,~]=qr([ones(6,1),cos((0:5).')],0);
    [C,~]=qr([sin((1:9).'/3),cos((1:9).'/5)],0);
    C=C.*[3 1]; X=outer(A(:,1),B(:,1),C(:,1))+outer(A(:,2),B(:,2),C(:,2));
end
function X=outer(A,B,C)
    X=reshape(A,[],1,1).*reshape(B,1,[],1).*reshape(C,1,1,[]);
end

classdef MultiwayCPExpansionTest < matlab.unittest.TestCase
    %MultiwayCPExpansionTest - Verify native CP tensor factorization
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function rankOneReconstructionIsAnalytical(testCase)
            [X,~,~,~]=rankOne();
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3).fit(X);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=1e-10);
            testCase.verifyEqual(fitted.inverseTransform(fitted.TrainingScores),X,AbsTol=1e-10);
            testCase.verifyLessThan(fitted.ObjectiveHistory(end),1e-18);
        end
        function rankTwoFactorsRecoverSeparablePatterns(testCase)
            [X,A,B]=rankTwo();
            fitted=patworks.multiway.PARAFAC(NumComponents=2,Center=false,SampleMode=3).fit(X);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=2e-7);
            testCase.verifyEqual(sort(max(abs(A.'*fitted.Factors{1}),[],1)),[1 1],AbsTol=1e-7);
            testCase.verifyEqual(sort(max(abs(B.'*fitted.Factors{2}),[],1)),[1 1],AbsTol=1e-7);
            testCase.verifyEqual(vecnorm(fitted.Factors{1}),[1 1],AbsTol=1e-12);
            testCase.verifyEqual(vecnorm(fitted.Factors{2}),[1 1],AbsTol=1e-12);
        end
        function scalingAndPermutationDoNotAlterTheRepresentedTensor(testCase)
            [X,A,B,C]=rankTwo();
            transformed=outer(A(:,2)*7,B(:,2)/2,C(:,2)*(2/7))+ ...
                outer(-A(:,1),B(:,1)/3,-C(:,1)*3);
            first=patworks.multiway.PARAFAC(NumComponents=2,Center=false,SampleMode=3).fit(X);
            second=patworks.multiway.PARAFAC(NumComponents=2,Center=false,SampleMode=3).fit(transformed);
            testCase.verifyEqual(second.reconstruct(),first.reconstruct(),AbsTol=4e-7);
        end
        function newCompleteBatchesUseCalibrationFeaturePatterns(testCase)
            [X,A,B,~]=rankOne();
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3).fit(X);
            before=fitted.Factors;
            query=outer(A,B,[3;-2;7]);
            scores=fitted.transform(query);
            testCase.verifySize(scores,[3 1]);
            testCase.verifyEqual(fitted.inverseTransform(scores),query,AbsTol=1e-10);
            testCase.verifyEqual(fitted.Factors,before);
        end
        function sampleModePermutationIsExplicit(testCase)
            [X,A,B,~]=rankOne();
            query=outer(A,B,[3;-2;7]);
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=1).fit(permute(X,[3 1 2]));
            actual=fitted.inverseTransform(fitted.transform(permute(query,[3 1 2])));
            testCase.verifyEqual(actual,permute(query,[3 1 2]),AbsTol=1e-10);
        end
        function heldoutBatchUsesTrainingCenter(testCase)
            [X,A,B,~]=rankOne();
            X=X+outer(A,B,20*ones(size(X,3),1));
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=true,SampleMode=3).fit(X);
            query=outer(A,B,[20;30]);
            previous=fitted.Mean;
            actual=fitted.inverseTransform(fitted.transform(query));
            testCase.verifyEqual(actual,query,AbsTol=1e-10);
            testCase.verifyEqual(fitted.Mean,previous);
            testCase.verifyEqual(fitted.Mean,mean(reshape(permute(X,[3 1 2]),size(X,3),[]),1),AbsTol=1e-14);
        end
        function fourWayRankOnePreservesAllModeSizes(testCase)
            X=reshape((1:3).',[3 1 1 1]).*reshape([1 -2 4 3],[1 4 1 1]).* ...
                reshape([.5 2],[1 1 2 1]).*reshape((-2:2),[1 1 1 5]);
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=4).fit(X);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=1e-10);
            testCase.verifySize(fitted.transform(X),[5 1]);
        end
        function singletonNewTrailingSampleModeIsAccepted(testCase)
            [X,A,B,~]=rankOne();
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3).fit(X);
            query=2*A*B.';
            actual=fitted.inverseTransform(fitted.transform(query));
            testCase.verifyEqual(actual,query,AbsTol=1e-10);
        end
        function diagnosticsAreSampleResolvedAndObjectiveIsHonest(testCase)
            [X,~,~,~]=rankOne();
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3).fit(X);
            noisy=X; noisy(2,3,4)=noisy(2,3,4)+.4;
            diagnostics=fitted.diagnostics(noisy);
            residual=reshape(permute(noisy-diagnostics.Reconstruction,[3 1 2]),size(X,3),[]);
            testCase.verifyEqual(diagnostics.QResiduals,sum(residual.^2,2),AbsTol=1e-12);
            testCase.verifyTrue(all(diff(fitted.ObjectiveHistory)<=1e-10));
            testCase.verifyEqual(fitted.NumIterations,numel(fitted.ObjectiveHistory)-1);
        end
        function iterationLimitIsNotAConvergenceClaim(testCase)
            [X,~,~,~]=rankTwo();
            fitted=patworks.multiway.PARAFAC(NumComponents=2,Center=false, ...
                Initialization="random",Seed=19,MaxIterations=1,Tolerance=1e-14,SampleMode=3).fit(X);
            testCase.verifyFalse(fitted.Converged);
            testCase.verifyEqual(fitted.TerminationReason,"maximum-iterations");
            testCase.verifyEqual(fitted.NumIterations,1);
        end
        function seededInitializationPreservesCallerStream(testCase)
            [X,~,~,~]=rankTwo();
            original=RandStream.getGlobalStream(); previous=original.State;
            fitted=patworks.multiway.PARAFAC(NumComponents=2,Center=false, ...
                Initialization="random",Seed=29,MaxIterations=3,SampleMode=3).fit(X);
            repeated=patworks.multiway.PARAFAC(NumComponents=2,Center=false, ...
                Initialization="random",Seed=29,MaxIterations=3,SampleMode=3).fit(X);
            testCase.verifySameHandle(RandStream.getGlobalStream(),original);
            testCase.verifyEqual(original.State,previous);
            testCase.verifyEqual(fitted.reconstruct(),repeated.reconstruct(),AbsTol=0);
        end
        function invalidShapesAndDegenerateInputsFailClearly(testCase)
            [X,~,~,~]=rankOne();
            template=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3);
            fitted=template.fit(X);
            testCase.verifyError(@() fitted.transform(ones(4,6,2)), ...
                'patworks:multiway:ShapeMismatch');
            testCase.verifyError(@() template.fit(zeros(5,6,7)), ...
                'patworks:multiway:DegenerateTensor');
            testCase.verifyError(@() fitted.inverseTransform(ones(3,2)), ...
                'patworks:multiway:ScoreShape');
        end
        function fittedValueDoesNotMutateItsTemplate(testCase)
            [X,~,~,~]=rankOne();
            template=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3);
            fitted=template.fit(X);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() template.transform(X),'patworks:estimator:NotFitted');
        end
        function factorsAndCalibrationProjectionSurvivePersistence(testCase)
            [X,~,~,~]=rankOne();
            fitted=patworks.multiway.PARAFAC(NumComponents=1,Center=false,SampleMode=3).fit(X);
            root=fileparts(fileparts(mfilename('fullpath')));
            file=[tempname(fullfile(root,'artifacts')) '.mat'];
            testCase.addTeardown(@() delete(file)); save(file,'fitted');
            restored=load(file,'fitted');
            testCase.verifyEqual(restored.fitted.transform(X),fitted.transform(X),AbsTol=0);
        end
    end
end
function [X,A,B,C]=rankOne()
    A=[1;-2;3;2;.5]; B=[2;1;-1;3;4;.25]; C=(-4:4).';
    X=outer(A,B,C);
end
function [X,A,B,C]=rankTwo()
    [A,~]=qr([ones(5,1),(-2:2).'],0);
    [B,~]=qr([ones(6,1),cos((0:5).')],0);
    [C,~]=qr([sin((1:9).'/3),cos((1:9).'/5)],0);
    C=C.*[3 1]; X=outer(A(:,1),B(:,1),C(:,1))+outer(A(:,2),B(:,2),C(:,2));
end
function X=outer(A,B,C)
    X=reshape(A,[],1,1).*reshape(B,1,[],1).*reshape(C,1,1,[]);
end

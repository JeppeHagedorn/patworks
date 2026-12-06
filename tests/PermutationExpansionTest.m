classdef PermutationExpansionTest < matlab.unittest.TestCase
    %PermutationExpansionTest - Check complete-workflow randomization tests
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function empiricalPValueIncludesObservedStatistic(testCase)
            result = patworks.modelSelection.permutationTest(@dotScore,(1:3).',(1:3).', ...
                Permutations=[2 3;1 2;3 1],Direction="maximize");
            testCase.verifyEqual(result.ObservedStatistic,14);
            testCase.verifyEqual(result.NullStatistics,[13;10]);
            testCase.verifyEqual(result.PValue,1/3,AbsTol=1e-15);
        end
        function tiesCountAsAtLeastAsExtreme(testCase)
            result = patworks.modelSelection.permutationTest(@dotScore,(1:3).',(1:3).', ...
                Permutations=[1 2 3;2 1 2;3 3 1],Direction="maximize");
            testCase.verifyEqual(result.PValue,.5,AbsTol=1e-15);
        end
        function smallerLossIsTheCorrectTail(testCase)
            result = patworks.modelSelection.permutationTest( ...
                @(X,y) sum((X-y).^2),(1:3).',(1:3).', ...
                Permutations=[2 3;1 2;3 1],Direction="minimize");
            testCase.verifyEqual(result.PValue,1/3,AbsTol=1e-15);
        end
        function multiresponseRowsMoveTogether(testCase)
            result = patworks.modelSelection.permutationTest(@pairedResponseScore, ...
                (1:4).',[(1:4).',2*(1:4).'],NumPermutations=7,Seed=11,ReturnPermutations=true,Direction="maximize");
            testCase.verifySize(result.Permutations,[4 7]);
            testCase.verifyEqual(result.NumEvaluations,8);
        end
        function blockedPermutationsCannotCrossExchangeabilitySets(testCase)
            blocks = [1;1;2;2];
            result = patworks.modelSelection.permutationTest(@dotScore,(1:4).',(1:4).', ...
                ExchangeabilityBlocks=blocks,Permutations=[2;1;4;3],ReturnPermutations=true, ...
                Direction="maximize");
            testCase.verifyEqual(blocks(result.Permutations),blocks);
            testCase.verifyError(@() patworks.modelSelection.permutationTest( ...
                @dotScore,(1:4).',(1:4).',ExchangeabilityBlocks=blocks, ...
                Permutations=[3;2;1;4]),'patworks:modelSelection:PermutationExchangeability');
        end
        function wholeGroupsMoveWithoutBreakingTheirRowOrder(testCase)
            result = patworks.modelSelection.permutationTest(@dotScore,(1:4).',(1:4).', ...
                Groups=[1;1;2;2],Permutations=[3;4;1;2],ReturnPermutations=true, ...
                Direction="maximize");
            testCase.verifyEqual(result.Permutations,[3;4;1;2]);
            testCase.verifyError(@() patworks.modelSelection.permutationTest( ...
                @dotScore,(1:4).',(1:4).',Groups=[1;1;2;2], ...
                Permutations=[3;2;1;4]),'patworks:modelSelection:PermutationExchangeability');
        end
        function rerunsTheCompleteWorkflowForEveryPermutation(testCase)
            [workflow,calls] = countingWorkflow();
            result = patworks.modelSelection.permutationTest(workflow,(1:5).',(1:5).', ...
                NumPermutations=4,Seed=17,NJobs=1,Direction="maximize");
            testCase.verifyEqual(calls(),5);
            testCase.verifyEqual(result.NumEvaluations,5);
        end
        function repeatedSeedAndCallerStreamArePreserved(testCase)
            stream = RandStream.getGlobalStream(); before = stream.State;
            first = patworks.modelSelection.permutationTest(@scoreUsingRng, ...
                (1:7).',(1:7).',NumPermutations=5,Seed=19,Direction="maximize");
            second = patworks.modelSelection.permutationTest(@scoreUsingRng, ...
                (1:7).',(1:7).',NumPermutations=5,Seed=19,Direction="maximize");
            testCase.verifyEqual(second.NullStatistics,first.NullStatistics);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,before);
        end
        function autoDirectionFollowsTheReturnedScoring(testCase)
            X = (1:4).';
            loss = @(X,y) struct('Score',sum((X-y).^2),'Scoring',"rmse");
            gain = @(X,y) struct('Score',dotScore(X,y),'Scoring',"r2");
            low = patworks.modelSelection.permutationTest(loss,X,X,Permutations=[2;1;4;3]);
            high = patworks.modelSelection.permutationTest(gain,X,X,Permutations=[2;1;4;3]);
            testCase.verifyEqual(low.Direction,"minimize");
            testCase.verifyEqual(low.Scoring,"rmse");
            testCase.verifyEqual(low.ObservedStatistic,0);
            testCase.verifyEqual(low.PValue,.5,AbsTol=1e-15);
            testCase.verifyEqual(high.Direction,"maximize");
            testCase.verifyEqual(high.PValue,.5,AbsTol=1e-15);
        end
        function autoDirectionNeedsANamedMetric(testCase)
            testCase.verifyError(@() patworks.modelSelection.permutationTest( ...
                @dotScore,(1:3).',(1:3).',Permutations=[2;1;3]), ...
                'patworks:modelSelection:MissingDirection');
            explicit = patworks.modelSelection.permutationTest(@dotScore,(1:3).',(1:3).', ...
                Permutations=[2 3;1 2;3 1],Direction="maximize");
            testCase.verifyEqual(explicit.Scoring,"");
        end
        function crossValidateResultGivesRmsecvDirection(testCase)
            X = [(1:12).',sin(1:12).'];
            y = X(:,1)+0.1*cos(1:12).';
            folds = mod((0:11).',3)+1;
            workflow = @(X,y) patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=1),X,y,FoldIDs=folds,NJobs=1);
            result = patworks.modelSelection.permutationTest(workflow,X,y, ...
                NumPermutations=4,Seed=3,NJobs=1);
            testCase.verifyEqual(result.Direction,"minimize");
            testCase.verifyEqual(result.Scoring,"rmse");
            testCase.verifyEqual(result.PValue,(1+nnz(result.NullStatistics<=result.ObservedStatistic))/5, ...
                AbsTol=1e-15);
        end
        function rejectsMalformedPermutationsAndUnequalGroups(testCase)
            testCase.verifyError(@() patworks.modelSelection.permutationTest( ...
                @dotScore,(1:3).',(1:3).',Permutations=[1;1;3]), ...
                'patworks:modelSelection:PermutationIndices');
            testCase.verifyError(@() patworks.modelSelection.permutationTest( ...
                @dotScore,(1:3).',(1:3).',Groups=[1;1;2],NumPermutations=2), ...
                'patworks:modelSelection:PermutationExchangeability');
        end
    end
end

function value = dotScore(X,y)
    value = X(:,1).'*y(:,1);
end

function value = pairedResponseScore(X,y)
    assert(isequal(y(:,2),2*y(:,1)),'The response row pairing was broken.');
    value = dotScore(X,y);
end

function value = scoreUsingRng(X,y)
    rand();
    value = dotScore(X,y);
end

function [workflow,count] = countingWorkflow()
    calls = 0;
    workflow = @evaluate;
    count = @readCount;
    function value = evaluate(X,y)
        calls = calls+1;
        value = dotScore(X,y);
    end
    function value = readCount()
        value = calls;
    end
end

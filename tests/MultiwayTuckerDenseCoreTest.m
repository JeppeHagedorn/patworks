classdef MultiwayTuckerDenseCoreTest < matlab.unittest.TestCase
    %MultiwayTuckerDenseCoreTest - Verify non-diagonal Tucker interactions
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
        function denseCoreRetainsRankThreeModeAndHeldoutPatterns(testCase,algorithm)
            [A,~]=qr([ones(5,1),(-2:2).'],0);
            [B,~]=qr([ones(6,1),cos((1:6).'),sin((1:6).'/3)],0);
            [C,~]=qr([sin((1:9).'/3),cos((1:9).'/5)],0);
            core=cat(3,[1 .2 .4;.5 -.3 .1],[.2 1 -.5;1 .7 .3]);
            X=expandByOuterProducts(core,A,B,C);
            queryCoefficients=[2 -1;-.5 3;1.3 .7];
            query=expandByOuterProducts(core,A,B,queryCoefficients);
            fitted=patworks.multiway.Tucker(Ranks=[2 3 2],Center=false,Algorithm=algorithm,SampleMode=3).fit(X);
            independent=expandByOuterProducts(fitted.Core,fitted.Factors{1}, ...
                fitted.Factors{2},fitted.Factors{3});
            testCase.verifyEqual(rank(reshape(permute(X,[2 1 3]),6,[])),3);
            testCase.verifySize(fitted.Core,[2 3 2]);
            testCase.verifyEqual(independent,X,AbsTol=4e-11);
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=4e-11);
            testCase.verifyEqual(fitted.reconstruct(query),query,AbsTol=8e-11);
            testCase.verifySize(fitted.transform(query),[3 2]);
        end
    end
end
function X=expandByOuterProducts(core,A,B,C)
    X=zeros(size(A,1),size(B,1),size(C,1));
    for first=1:size(core,1)
        for second=1:size(core,2)
            for third=1:size(core,3)
                X=X+core(first,second,third)*reshape(A(:,first),[],1,1).* ...
                    reshape(B(:,second),1,[],1).*reshape(C(:,third),1,1,[]);
            end
        end
    end
end

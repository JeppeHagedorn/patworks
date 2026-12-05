classdef NativeNumericalStressTest < matlab.unittest.TestCase
    %NativeNumericalStressTest - Compare constrained fits to small oracles
    properties (TestParameter)
        basis=struct('positive',[1 .2 .5 1 0;.1 1 .3 0 1;.5 .1 1 .3 .2], ...
            'signed',[1 -.2 .5 -1 0;-.1 1 .3 0 -1;.5 -.1 1 .3 .2], ...
            'correlated',[1 .2 .5 1 0;1.001 .201 .499 1 .001;.5 .1 1 .3 .2]);
    end
    methods (TestClassSetup)
        function project(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function constrainedSpectralFitMatchesEveryActiveFace(testCase,basis)
            X=reshape(sin(1:30),6,5);
            fitted=patworks.regression.CLS(PureSpectra=basis,Algorithm="cnnls",NJobs=1).fit(X);
            actual=fitted.predict(X);expected=exhaustiveFit(basis,X,true(3,1),[]);
            testCase.verifyGreaterThanOrEqual(min(actual,[],'all'),-1e-11);
            testCase.verifyEqual(sum((actual*basis-X).^2,2),sum((expected*basis-X).^2,2),AbsTol=1e-9);
            gradient=(actual*basis-X)*basis.';
            testCase.verifyGreaterThanOrEqual(min(gradient,[],'all'),-1e-8);
            testCase.verifyLessThan(max(abs(actual.*gradient),[],'all'),1e-8);
        end
        function signedInterferentMatchesPartiallyBoundedGlobalSolution(testCase,basis)
            X=reshape(cos(1:30),6,5);mask=[true;false;true];
            fitted=patworks.regression.CLS(PureSpectra=basis,Algorithm="cnnls", ...
                NonnegativeComponents=mask,NJobs=1).fit(X);
            actual=fitted.predict(X);expected=exhaustiveFit(basis,X,mask,[]);
            testCase.verifyGreaterThanOrEqual(min(actual(:,mask),[],'all'),-1e-11);
            testCase.verifyEqual(sum((actual*basis-X).^2,2),sum((expected*basis-X).^2,2),AbsTol=1e-9);
        end
        function closureMatchesIndependentEnumerationOfSimplexFaces(testCase)
            S=[1 .2 .5 1 0;.1 1 .3 0 1;.5 .1 1 .3 .2];
            C=[eye(3);.2 .3 .5;.4 .3 .3;.1 .8 .1];
            model=patworks.decomposition.MCR(NumComponents=3,InitialSpectra=S,KnownSpectra=S, ...
                Closure=true,NJobs=1).fit(C*S);
            X=[-1 .5 2 .5 1;2 -1 .2 1 0;ones(1,5);zeros(1,5)];
            actual=model.predict(X);expected=exhaustiveFit(S,X,true(3,1),1);
            testCase.verifyEqual(sum(actual,2),ones(4,1),AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(min(actual,[],'all'),-1e-12);
            testCase.verifyEqual(actual,expected,AbsTol=1e-9);
        end
    end
end
function C=exhaustiveFit(S,X,bounded,total)
    count=size(S,1);boundIndices=find(bounded);C=zeros(size(X,1),count);
    for row=1:size(X,1)
        best=Inf;
        for bits=0:2^numel(boundIndices)-1
            passive=~bounded;passive(boundIndices)=logical(bitget(bits,1:numel(boundIndices)));
            coefficients=zeros(count,1);
            if ~any(passive)
                if ~isempty(total) && total~=0,continue;end
            elseif isempty(total)
                coefficients(passive)=pinv(S(passive,:).')*X(row,:).';
            else
                A=S(passive,:).';k=size(A,2);
                solution=[A.'*A ones(k,1);ones(1,k) 0]\[A.'*X(row,:).';total];
                coefficients(passive)=solution(1:k);
            end
            if any(coefficients(bounded)<-1e-9),continue;end
            objective=sum((X(row,:)-coefficients.'*S).^2);
            if objective<best,best=objective;C(row,:)=coefficients.';end
        end
    end
end

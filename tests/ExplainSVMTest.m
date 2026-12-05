classdef ExplainSVMTest < matlab.unittest.TestCase
    %ExplainSVMTest - Check raw classifier score routing against MATLAB SVM
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test,TestTags={'Statistics','Integration'})
        function fullPipelineScoreEqualsTheActualRequestedECOCColumn(testCase)
            [available,reason]=patworks.compose.MatlabEstimator.isAvailable();
            testCase.assumeTrue(available,reason);
            X=[(-8:8).',sin((-8:8).')]; labels=repmat("warm",17,1);
            labels(X(:,1)<0)="cold";
            template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.compose.MatlabEstimator(Task="classification", ...
                ModelOptions=struct('KernelFunction','linear'),Seed=41)});
            fitted=template.fit(X,labels);
            adapter=fitted.Steps{end}; processed=fitted.Steps{1}.transform(X);
            [~,scores]=adapter.predict(processed);
            column=find(adapter.Classes=="warm");
            gateway=patworks.explain.PredictionGateway(fitted,ClassLabel="warm");
            testCase.verifyEqual(gateway.predict(X),scores(:,column),AbsTol=1e-12);
            testCase.verifyEqual(gateway.Provenance.ClassLabel,"warm");
        end
    end
end

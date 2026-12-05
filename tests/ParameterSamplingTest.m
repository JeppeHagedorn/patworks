classdef ParameterSamplingTest < matlab.unittest.TestCase
    %ParameterSamplingTest - Verify local-stream distribution sampling
    methods (TestClassSetup)
        function rootOnPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function localSeedPreservesGlobalStateAndReplaysDraws(testCase)
            spec = descriptors();
            before = rng;
            first = patworks.modelSelection.sampleParameters(spec,NumCandidates=24,Seed=53);
            again = patworks.modelSelection.sampleParameters(spec,NumCandidates=24,Seed=53);
            different = patworks.modelSelection.sampleParameters(spec,NumCandidates=24,Seed=54);

            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(first,again);
            testCase.verifyNotEqual(first,different);
            testCase.verifySize(first,[1 24]);
        end

        function numericRangesAndCategoriesRespectDescriptors(testCase)
            actual = patworks.modelSelection.sampleParameters(descriptors(),NumCandidates=500,Seed=12);
            components = [actual.Components]; lambda = [actual.Lambda]; shift = [actual.Shift];

            testCase.verifyTrue(all(components>=1 & components<=4 & fix(components)==components));
            testCase.verifyEqual(unique(components),1:4);
            testCase.verifyTrue(all(lambda>=1e-3 & lambda<=1e3));
            testCase.verifyTrue(all(shift>=-2 & shift<=3));
            testCase.verifyTrue(all(ismember(string({actual.Scheme}),["a","b"])));
            testCase.verifyLessThan(abs(mean(log10(lambda))),.3);
        end

        function arbitraryCategoricalSettingsRemainValues(testCase)
            spec = struct('Settings',struct('Type',"categorical", ...
                'Values',{{struct('Window',7),struct('Window',11)}}));
            candidates = patworks.modelSelection.sampleParameters(spec,NumCandidates=30,Seed=41);
            values = [candidates.Settings];

            testCase.verifyTrue(all(ismember([values.Window],[7 11])));
            testCase.verifyEqual(unique([values.Window]),[7 11]);
        end

        function sampledSettingsRunThroughNormalSearch(testCase)
            t = (1:18).'; X = [sin(t),cos(t/3),sin(t/5)]; y = X(:,1)-2*X(:,2);
            spec = struct('Components',struct('Type',"integer",'Lower',1,'Upper',3));
            candidates = patworks.modelSelection.sampleParameters(spec,NumCandidates=6,Seed=19);
            result = patworks.modelSelection.gridSearch( ...
                @(s) patworks.regression.PLS(NumComponents=s.Components), ...
                candidates,X,y,FoldIDs=repmat((1:3).',6,1));

            testCase.verifyTrue(result.BestEstimator.IsFitted);
            testCase.verifyEqual(result.Results.Status,repmat("passed",6,1));
            testCase.verifyLessThan(result.BestScore,1e-10);
        end

        function rejectsInvalidBoundsTypesAndExtraFields(testCase)
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"loguniform",'Lower',0,'Upper',1))), ...
                'patworks:modelSelection:InvalidDistribution');
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"integer",'Lower',1.5,'Upper',4))), ...
                'patworks:modelSelection:InvalidDistribution');
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"uniform",'Lower',2,'Upper',1))), ...
                'patworks:modelSelection:InvalidDistribution');
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"normal",'Lower',0,'Upper',1))), ...
                'patworks:modelSelection:InvalidDistribution');
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"categorical",'Values',[]))), ...
                'patworks:modelSelection:InvalidDistribution');
            testCase.verifyError(@() patworks.modelSelection.sampleParameters( ...
                struct('A',struct('Type',"uniform",'Lower',0,'Upper',1,'Typo',2))), ...
                'patworks:modelSelection:InvalidDistribution');
        end
    end
end

function result = descriptors()
    result = struct('Components',struct('Type',"integer",'Lower',1,'Upper',4), ...
        'Lambda',struct('Type',"loguniform",'Lower',1e-3,'Upper',1e3), ...
        'Shift',struct('Type',"uniform",'Lower',-2,'Upper',3), ...
        'Scheme',struct('Type',"categorical",'Values',["a","b"]));
end

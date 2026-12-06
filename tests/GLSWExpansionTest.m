classdef GLSWExpansionTest < matlab.unittest.TestCase
    %GLSWExpansionTest - Establish compact nuisance-filter contracts
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function relativeFilterHasKnownAnalyticalAttenuation(testCase)
            nuisance = [-3 0;-1 0;1 0;3 0];
            template = patworks.preprocessing.GLSW(Alpha=.5);
            fitted = template.fit(nuisance);
            actual = fitted.transform([4 7;-2 3]);
            testCase.verifyEqual(actual,[4/sqrt(5) 7;-2/sqrt(5) 3],AbsTol=2e-12);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifySize(fitted.Basis,[2 1]);
        end
        function covarianceFilterUsesSampleCovarianceScale(testCase)
            nuisance = [-3 0;-1 0;1 0;3 0];
            fitted = fit(patworks.preprocessing.GLSW( ...
                Alpha=2,Normalization="covariance"),nuisance);
            attenuation = 1/sqrt(1+(20/3)/4);
            testCase.verifyEqual(fitted.transform([4 7]),[4*attenuation 7],AbsTol=2e-12);
            testCase.verifyEqual(fitted.Eigenvalues,20/3,AbsTol=2e-12);
        end
        function externalNuisanceDoesNotLearnSignalFromCalibrationRows(testCase)
            calibration = [1 2;3 5;7 11;13 17];
            external = [-3 0;-1 0;1 0;3 0];
            template = patworks.preprocessing.GLSW(Alpha=.5);
            first = template.fit(calibration,Metadata=struct('XExternal',external));
            second = template.fit(1e6*calibration,Metadata=struct('XExternal',external));
            testCase.verifyEqual(first.transform([4 7]),second.transform([4 7]),AbsTol=1e-12);
        end
        function groupedFilterIgnoresBetweenGroupLocation(testCase)
            nuisance = [-1 0;1 0;-1 100;1 100];
            fitted = fit(patworks.preprocessing.GLSW( ...
                Alpha=.5,Mode="grouped"),nuisance, ...
                Metadata=struct('SampleIDs',[10;10;30;30]));
            testCase.verifyEqual(fitted.transform([4 7]),[4/sqrt(5) 7],AbsTol=2e-12);
        end
        function pairedMeanCorrectionMapsTargetToReference(testCase)
            reference = [1 0;3 2;5 4;7 6];
            target = reference+[2 -4];
            fitted = fit(patworks.preprocessing.GLSW( ...
                Mode="paired",ApplyMean=true),target, ...
                Metadata=struct('XReference',reference));
            testCase.verifyEqual(fitted.transform([4 -1]),[2 3],AbsTol=2e-12);
            testCase.verifyEqual(fitted.Offset,[2 -4],AbsTol=2e-12);
            testCase.verifyEmpty(fitted.Basis);
        end
        function pairedFilterRemovesOnlyMeasuredDifferenceDirections(testCase)
            reference = [zeros(4,1),(1:4).'];
            target = reference+[[-3;-1;1;3],zeros(4,1)];
            fitted = fit(patworks.preprocessing.GLSW( ...
                Mode="paired",Alpha=.5),target, ...
                Metadata=struct('XReference',reference));
            testCase.verifyEqual(fitted.transform([4 7]),[4/sqrt(5) 7],AbsTol=2e-12);
        end
        function constantNuisanceGivesIdentityWithoutAnArbitraryDirection(testCase)
            fitted = fit(patworks.preprocessing.GLSW(), ...
                repmat([3 7 9],5,1));
            testCase.verifyEmpty(fitted.Basis);
            testCase.verifyEqual(fitted.transform([1 2 3]),[1 2 3]);
        end
        function componentCapPreservesTheUnmodeledDirection(testCase)
            nuisance = [-2 -1;2 -1;-2 1;2 1];
            fitted = fit(patworks.preprocessing.GLSW( ...
                Alpha=.5,NumComponents=1),nuisance);
            testCase.verifyEqual(fitted.transform([4 7]),[4/sqrt(5) 7],AbsTol=2e-12);
        end
        function predictionDoesNotConsumeCallerRandomness(testCase)
            original = RandStream.getGlobalStream(); state = original.State;
            fitted = fit(patworks.preprocessing.GLSW(), ...
                [-2 1;0 0;2 -1]);
            fitted.transform([100 200]);
            testCase.verifySameHandle(RandStream.getGlobalStream(),original);
            testCase.verifyEqual(original.State,state);
        end
        function learnedFilterSurvivesMatPersistence(testCase)
            fitted = fit(patworks.preprocessing.GLSW(), ...
                [-2 1;0 0;2 -1]);
            file = [tempname(artifactFolder()) '.mat'];
            testCase.addTeardown(@() delete(file));
            save(file,'fitted'); loaded = load(file,'fitted');
            testCase.verifyEqual(loaded.fitted.transform([4 7]),fitted.transform([4 7]),AbsTol=1e-12);
        end
        function pairedModeRequiresMatchedReferenceRows(testCase)
            step = patworks.preprocessing.GLSW(Mode="paired");
            testCase.verifyError(@() step.fit(ones(4,2), ...
                Metadata=struct('XReference',ones(3,2))), ...
                'patworks:preprocessing:PairedReferenceSize');
        end
        function groupedModeRequiresIdentifiers(testCase)
            step = patworks.preprocessing.GLSW(Mode="grouped");
            testCase.verifyError(@() step.fit(ones(4,2)), ...
                'patworks:preprocessing:GroupIDsRequired');
        end
        function transformRejectsTheWrongSpectralWidth(testCase)
            fitted = fit(patworks.preprocessing.GLSW(), ...
                [-2 1;0 0;2 -1]);
            testCase.verifyError(@() fitted.transform(ones(2,3)), ...
                'patworks:estimator:FeatureMismatch');
        end
    end
    methods (Test)
        function relativeModeMatchesIndependentCovarianceMatrixFunction(testCase)
            X=reshape(sin(1:60),12,5)+cos((1:12).'*(1:5));
            test=reshape(cos(1:15),3,5);
            native=fit(patworks.preprocessing.GLSW(Alpha=.3),X);
            expected=test*covarianceFilter(cov(X),.3,true);
            testCase.verifyEqual(native.transform(test),expected,AbsTol=2e-10);
        end
        function pairedCovarianceMatchesIndependentMatrixFunction(testCase)
            reference=reshape(cos(1:60),12,5);
            difference=sin((1:12).'*(1:5)); difference=difference-mean(difference,1);
            target=reference+difference;
            native=fit(patworks.preprocessing.GLSW( ...
                Alpha=.3,Mode="paired",Normalization="covariance"),target, ...
                Metadata=struct('XReference',reference));
            expected=reference*covarianceFilter(cov(difference),.3,false);
            testCase.verifyEqual(native.transform(reference),expected,AbsTol=2e-10);
        end
        function unequalGroupsMatchTheEqualGroupCovarianceAverage(testCase)
            X=reshape(sin(1:45),9,5)+cos((1:9).'*(1:5));
            ids=[10;10;10;30;30;30;30;30;30];
            native=fit(patworks.preprocessing.GLSW( ...
                Alpha=.3,Mode="grouped"),X,Metadata=struct('SampleIDs',ids));
            average=(cov(X(1:3,:))+cov(X(4:9,:)))/2;
            expected=X*covarianceFilter(average,.3,true);
            testCase.verifyEqual(native.transform(X),expected,AbsTol=2e-10);
        end
    end
end
function H=covarianceFilter(C,alpha,relative)
    [vectors,diagonal]=eig((C+C.')/2);values=max(diag(diagonal),0);
    if relative,values=values/max(values);end
    H=vectors*diag(1./sqrt(1+values/alpha^2))*vectors.';
end
function folder = artifactFolder()
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = fullfile(root,'artifacts');
    if ~isfolder(folder), mkdir(folder); end
end

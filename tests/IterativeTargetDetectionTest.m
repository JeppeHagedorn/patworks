classdef IterativeTargetDetectionTest < matlab.unittest.TestCase
    %IterativeTargetDetectionTest - Check replacement fits and image partitions

    properties (TestParameter)
        method = {"els","els-gls"}
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Unit','Native','Detection'})
        function jointContributionsMatchIndependentActiveSetOracle(testCase,method)
            [X,targets] = mixtureScene();
            result = patworks.detection.iterativeTargetDetection(X,targets, ...
                ClutterComponents=1,Method=method,MaxCondition=10,MaxIterations=1);

            [expected,bestResidual,independent] = twoTargetOracle(X,targets,result.Model);

            testCase.verifyEqual(result.Contributions,expected,AbsTol=2e-8);
            testCase.verifyGreaterThanOrEqual(min(result.Contributions,[],'all'),-1e-12);
            % The two overlapping library spectra give a materially different
            % answer when each is fitted on its own.
            testCase.verifyGreaterThan(norm(expected-independent,'fro'),0.05);
            testCase.verifyEqual(result.QResiduals,bestResidual,AbsTol=5e-11);
        end

        function scoreAndConcentrationAreInvariantToRowIntensity(testCase)
            [X,targets] = mixtureScene();
            scaled = X.*linspace(0.18,3.4,size(X,1))';
            original = patworks.detection.iterativeTargetDetection(X,targets, ...
                ClutterComponents=1,Method="els");
            rescaled = patworks.detection.iterativeTargetDetection(scaled, ...
                targets.*[3.1;0.27],ClutterComponents=1,Method="els");

            testCase.verifyEqual(rescaled.Contributions,original.Contributions,AbsTol=5e-10);
            testCase.verifyEqual(rescaled.Scores,original.Scores,AbsTol=2e-7);
            testCase.verifyEqual(rescaled.Classifications,original.Classifications);
            testCase.verifyEqual(rescaled.ModelClutterMask,original.ModelClutterMask);
        end

        function rectangularCubeAndRegionPreserveOriginalRows(testCase)
            [X,targets] = mixtureScene();
            cube = reshape(X,12,16,[]);
            mask = true(12,16);
            mask(2:3:10,2:4:14) = false;
            rows = find(mask(:));
            names = ["polymer A","polymer B"];
            image = patworks.detection.iterativeTargetDetection(cube,targets, ...
                Mask=mask,ClutterComponents=1,TargetNames=names);
            subset = patworks.detection.iterativeTargetDetection(X(rows,:),targets, ...
                ClutterComponents=1,TargetNames=names);

            testCase.verifyEqual(image.ImageSize,[12 16]);
            testCase.verifyEqual(string(image.TargetNames(:)),names(:));
            testCase.verifySize(image.Classifications,[size(X,1),2]);
            testCase.verifyEqual(image.Classifications(rows,:),subset.Classifications);
            testCase.verifyEqual(image.Contributions(rows,:),subset.Contributions,AbsTol=3e-10);
            testCase.verifyEqual(image.Scores(rows,:),subset.Scores,AbsTol=2e-7);
            testCase.verifyTrue(all(image.Classifications(~mask(:),:)=="excluded",'all'));
            testCase.verifyFalse(any(image.ModelClutterMask(~mask(:))));
        end

        function targetLikeAndUnmodeledPixelsTakeDifferentRoutes(testCase)
            [X,targets] = mixtureScene();
            firstTarget = size(X,1)-3;
            secondTarget = size(X,1)-2;
            anomaly = size(X,1);
            result = patworks.detection.iterativeTargetDetection(X,targets, ...
                Method="els",ClutterComponents=1,MaxIterations=10);
            highThreshold = max(result.Scores,[],'all') + 1;
            conservative = patworks.detection.iterativeTargetDetection(X,targets, ...
                Method="els",ClutterComponents=1,HighThreshold=highThreshold,MaxIterations=10);

            testCase.verifyEqual(result.Classifications(firstTarget,1),"detected");
            testCase.verifyEqual(result.Classifications(secondTarget,2),"detected");
            testCase.verifyTrue(all(result.Classifications(anomaly,:)=="no-call"));
            testCase.verifyGreaterThan(result.QResiduals(anomaly),result.QLimit);
            testCase.verifyGreaterThan(nnz(all(result.Classifications=="clutter",2)),100);
            testCase.verifyEqual(conservative.Classifications(firstTarget,1),"possible");
            testCase.verifyEqual(conservative.Classifications(secondTarget,2),"possible");
            testCase.verifyEqual(conservative.ModelClutterMask,result.ModelClutterMask);
        end

        function iterationBudgetBoundsTheReportedHistory(testCase)
            [X,targets] = mixtureScene();
            one = patworks.detection.iterativeTargetDetection(X,targets, ...
                Method="els",ClutterComponents=1,MaxIterations=1);
            two = patworks.detection.iterativeTargetDetection(X,targets, ...
                Method="els",ClutterComponents=1,MaxIterations=2);

            testCase.verifyEqual(height(one.History),1);
            testCase.verifyGreaterThanOrEqual(height(two.History),1);
            testCase.verifyLessThanOrEqual(height(two.History),2);
            testCase.verifyFalse(any(two.ModelClutterMask & ~one.ModelClutterMask));
        end

        function collinearTargetLibraryIsRejected(testCase)
            [X,targets] = mixtureScene();
            call = @() patworks.detection.iterativeTargetDetection(X, ...
                [targets(1,:);2*targets(1,:)],ClutterComponents=1);
            testCase.verifyError(call,'patworks:detection:UnidentifiableTargets');
        end

        function wrongSpatialMaskIsRejected(testCase)
            [X,targets] = mixtureScene();
            call = @() patworks.detection.iterativeTargetDetection(reshape(X,12,16,[]), ...
                targets,Mask=true(15,12),ClutterComponents=1);
            testCase.verifyError(call,'patworks:detection:InvalidMask');
        end

        function highThresholdBelowLowIsRejected(testCase)
            [X,targets] = mixtureScene();
            call = @() patworks.detection.iterativeTargetDetection(X,targets, ...
                LowThreshold=5,HighThreshold=2.5,ClutterComponents=1);
            testCase.verifyError(call,'patworks:detection:InvalidThresholds');
        end

        function exactBlankHasFiniteScoresAndPositiveResidualTolerance(testCase)
            X = repmat([1 2 3 4 5 6],12,1);
            result = patworks.detection.iterativeTargetDetection(X,[6 1 3 2 1 3]);
            testCase.verifyTrue(all(result.ClutterMask));
            testCase.verifyTrue(all(isfinite(result.Scores)));
            testCase.verifyGreaterThan(result.QLimit,0);
            testCase.verifyTrue(result.Converged);
        end

        function nullScaleRetainsNegativeBlankVariation(testCase)
            [X,targets] = mixtureScene();
            target = targets(1,:);
            result = patworks.detection.iterativeTargetDetection(X,target,Method="els");
            X = X./sum(abs(X),2);
            design = [target(:)/norm(target,1),result.Model.ClutterBasis];
            signed = (design\X')';
            null = signed(result.ModelClutterMask,1);
            testCase.verifyLessThan(min(null),0);
            testCase.verifyEqual(result.Model.ClutterSD,std(null),AbsTol=2e-12);
            testCase.verifyEqual(result.Model.ClutterMeanContribution,mean(null),AbsTol=2e-12);
            testCase.verifyEqual(result.Contributions,max(0,signed(:,1)),AbsTol=2e-12);
        end

        function GLSWithUnitConditionAgreesWithOrdinaryELS(testCase)
            [X,targets] = mixtureScene();
            ordinary = patworks.detection.iterativeTargetDetection(X,targets,Method="els");
            identity = patworks.detection.iterativeTargetDetection(X,targets,MaxCondition=1);
            testCase.verifyEqual(identity.Contributions,ordinary.Contributions,AbsTol=1e-13);
            testCase.verifyEqual(identity.Classifications,ordinary.Classifications);
        end

        function rejectFlatLibraryInClutterSubspace(testCase)
            X = repmat([1 2 3 4 5],10,1);
            call = @() patworks.detection.iterativeTargetDetection(X,2*X(1,:));
            testCase.verifyError(call,'patworks:detection:UnidentifiableTargets');
        end

        function maskAllowsInvalidPixelsOutsideTheAnalysis(testCase)
            [X,targets] = mixtureScene();
            mask = true(size(X,1),1);
            mask([1 3]) = false;
            X(1,:) = nan;
            X(3,:) = 0;
            result = patworks.detection.iterativeTargetDetection(X,targets,Mask=mask);
            testCase.verifyEqual(result.PixelClass(~mask),["excluded";"excluded"]);
            testCase.verifyTrue(all(isnan(result.QResiduals(~mask))));
            testCase.verifyTrue(all(isfinite(result.QResiduals(mask))));
        end

        function calibratedModelMatchesJointOracleAndFinalPass(testCase,method)
            [X,T] = mixtureScene();
            r = patworks.detection.iterativeTargetDetection(X,T,Method=method,MaxIterations=1);
            f = patworks.detection.applyTargetDetection(r.Model,X);
            [C,q] = twoTargetOracle(X,T,r.Model);
            testCase.verifyEqual(f.Contributions,C,AbsTol=2e-8);
            testCase.verifyEqual(f.QResiduals,q,AbsTol=5e-11);
            testCase.verifyEqual(f.Scores,r.Scores,AbsTol=1e-9);
            possible = C>r.Model.CoefficientResolution & f.Scores>r.Settings.LowThreshold;
            detected = C>r.Model.CoefficientResolution & f.Scores>r.Settings.HighThreshold;
            labels = repmat("clutter",size(C));
            labels(possible)="possible";
            labels(detected)="detected";
            labels(q>r.QLimit,:)="no-call";
            testCase.verifyEqual(f.Classifications,labels);
            testCase.verifyEqual(f.DecisionMode,"calibrated");
            testCase.verifyEqual(r.DecisionMode,"iterative-scene");
            testCase.verifyFalse(isfield(f,'ModelClutterMask'));
        end

        function heldOutSpectraScoreIndependentlyOfCompanionRows(testCase,method)
            [X,T] = mixtureScene();
            r = patworks.detection.iterativeTargetDetection(X(1:180,:),T,Method=method);
            originalModel = r.Model;
            holdout = X(181:end,:);
            f = patworks.detection.applyTargetDetection(r,holdout);
            order = size(holdout,1):-1:1;
            cube = reshape(holdout(order,:),3,4,[]);
            mask = true(3,4); mask(2)=false;
            cube(2,1,:)=NaN;
            reordered = patworks.detection.applyTargetDetection(r.Model,cube,Mask=mask);
            testCase.verifyEqual(reordered.ImageSize,[3 4]);
            testCase.verifyEqual(reordered.Scores(mask,:),f.Scores(order(mask),:),AbsTol=2e-9);
            testCase.verifyEqual(reordered.Classifications(mask,:),f.Classifications(order(mask),:));
            testCase.verifyEqual(reordered.PixelClass(2),"excluded");
            for row = 1:size(holdout,1)
                point = patworks.detection.applyTargetDetection(r.Model,holdout(row,:));
                testCase.verifyEqual(point.Scores,f.Scores(row,:),AbsTol=2e-9);
                testCase.verifyEqual(point.QResiduals,f.QResiduals(row),AbsTol=1e-13);
                testCase.verifyEqual(point.Classifications,f.Classifications(row,:));
            end
            testCase.verifyEqual(r.Model,originalModel);
            testCase.verifyEqual(f.QLimit,r.QLimit);
            testCase.verifyEqual(f.PixelClass(end),"no-call");
        end

        function axisValidationAndWhollyExcludedImages(testCase)
            [X,T] = mixtureScene();
            nm = 1000:-8:928;
            r = patworks.detection.iterativeTargetDetection(X,T,XAxis=nm,XAxisUnits="nm");
            f = patworks.detection.applyTargetDetection(r,nan(2,3,10),Mask=false(2,3), ...
                XAxis=nm(:),XAxisUnits="nm");
            testCase.verifyEqual(f.PixelClass,repmat("excluded",6,1));
            testCase.verifySize(f.Scores,[6 2]);
            testCase.verifyTrue(all(isnan(f.QResiduals)));
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r,X), ...
                'patworks:detection:SpectralAxisMismatch');
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r,X,XAxis=flip(nm),XAxisUnits="nm"), ...
                'patworks:detection:SpectralAxisMismatch');
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r,X,XAxis=nm,XAxisUnits="cm-1"), ...
                'patworks:detection:SpectralAxisMismatch');
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r,X(:,1:9)), ...
                'patworks:detection:BandMismatch');
            testCase.verifyError(@()patworks.detection.iterativeTargetDetection(X,T,XAxis=[nm(1:9) nm(9)],XAxisUnits="nm"), ...
                'patworks:detection:SpectralAxis');
        end

        function earlierCompleteSceneCanBeLoadedWithoutIterationMasks(testCase)
            [X,T] = mixtureScene();
            r = patworks.detection.iterativeTargetDetection(X,T(1,:));
            expected = patworks.detection.applyTargetDetection(r,X(end-3:end,:));
            r.Model = rmfield(r.Model,{'FormatVersion','QLimit','LowThreshold','HighThreshold', ...
                'TargetNames','XAxis','XAxisUnits'});
            r = rmfield(r,{'History','PixelClass','Classifications','ModelClutterMask'});
            actual = patworks.detection.applyTargetDetection(r,X(end-3:end,:));
            testCase.verifyEqual(actual,expected);
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r.Model,X), ...
                'patworks:detection:InvalidModel');
            r.Model.FormatVersion=2;
            testCase.verifyError(@()patworks.detection.applyTargetDetection(r,X), ...
                'patworks:detection:ModelVersion');
        end
    end
end

function [X,T] = mixtureScene()
    % Positive spectra containing independent near-null variation, two
    % overlapping library spectra, a mixture, and an orthogonal interferent.
    background = ones(1,10)/10;
    T = [1 2 8 5 1 1 2 2 1 1; 1 2 5 7 2 1 1 2 1 1];
    T = T./sum(T,2);
    unknown = [1 1 1 1 1 1 1 1 7 14];
    unknown = unknown/sum(unknown);
    baseRows = (1:188)';
    a = 0.012*sin(baseRows*0.67);
    b = 0.009*cos(baseRows*0.41);
    noise = 0.0007*sin(baseRows*0.21)*(unknown-background);
    X = background + a.*(T(1,:)-background) + b.*(T(2,:)-background) + noise;
    X = [X;0.54*background+0.46*T(1,:);0.59*background+0.41*T(2,:); ...
        0.49*background+0.29*T(1,:)+0.22*T(2,:);0.48*background+0.52*unknown];
end

function [C,bestResidual,independent] = twoTargetOracle(X,T,model)
    % Enumerate every active set for two nonnegative target coefficients.
    % Clutter coefficients remain unconstrained in every least-squares fit.
    X = X./sum(abs(X),2);
    T = T./sum(abs(T),2);
    directions = model.WhiteningDirections;
    factors = model.WhiteningFactors(:);
    W = eye(size(X,2)) + directions*diag(factors-1)*directions';
    y = W'*X';
    targets = W'*T';
    clutter = W'*model.ClutterBasis;
    independent = zeros(size(X,1),2);
    C = zeros(size(X,1),2);
    bestResidual = sum((y-clutter*(clutter\y)).^2,1)';
    sets = {1,2,[1 2]};
    for index = 1:numel(sets)
        active = sets{index};
        design = [targets(:,active),clutter];
        beta = design\y;
        selected = beta(1:numel(active),:)';
        loss = sum((y-design*beta).^2,1)';
        if isscalar(active)
            independent(:,active) = max(0,selected);
        end
        improve = all(selected>=0,2) & loss < bestResidual;
        bestResidual(improve) = loss(improve);
        C(improve,:) = 0;
        C(improve,active) = selected(improve,:);
    end
end

classdef RobustCoreTest < matlab.unittest.TestCase
    %RobustCoreTest - Contracts of the native robust estimation kernels
    %   Covers patworks.internal.robust: distribution helpers, exact
    %   univariate MCD, FAST-MCD (classical limit, affine equivariance,
    %   outlier resistance, determinism, exact fit), rank-aware Mahalanobis
    %   distances and ROBPCA subspace recovery.
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function distributionHelpersMatchTabulatedValues(testCase)
            testCase.verifyEqual(patworks.internal.robust.normalQuantile(.975),1.959963984540054,AbsTol=1e-12);
            testCase.verifyEqual(patworks.internal.robust.chi2Quantile(.95,1),1.959963984540054^2,RelTol=1e-12);
            testCase.verifyEqual(patworks.internal.robust.chi2Quantile(.95,2),-2*log(.05),RelTol=1e-12);
            testCase.verifyEqual(patworks.internal.robust.chi2Cdf(-2*log(.05),2),.95,AbsTol=1e-14);
            testCase.verifyEqual(patworks.internal.robust.mcdConsistency(1,3),1);
            testCase.verifyEqual(patworks.internal.robust.subsetSize(100,3,1),100);
            testCase.verifyEqual(patworks.internal.robust.subsetSize(100,3,.5),52);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function univariateMcdEqualsBruteForceWindowSearch(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(5));
            x=[randn(stream,33,1);12+randn(stream,8,1)];n=numel(x);h=30;
            [location,scale,subset]=patworks.internal.robust.uniMCD(x,h);
            [sorted,order]=sort(x);spread=Inf;best=0;
            for start=1:n-h+1
                window=sorted(start:start+h-1);value=sum((window-mean(window)).^2);
                if value<spread,spread=value;best=start;end
            end
            window=sorted(best:best+h-1);
            factor=(h/n)/gammainc(gammaincinv(h/n,1/2),3/2);
            testCase.verifyEqual(location,mean(window),AbsTol=1e-12);
            testCase.verifyEqual(scale,sqrt(factor*var(window,1)),AbsTol=1e-12);
            testCase.verifyEqual(sort(subset),sort(order(best:best+h-1)));
            [fullLocation,fullScale]=patworks.internal.robust.uniMCD(x,n);
            testCase.verifyEqual([fullLocation fullScale],[mean(x) std(x)],AbsTol=1e-12);
            [~,zeroScale]=patworks.internal.robust.uniMCD([zeros(10,1);(1:3)'],8);
            testCase.verifyEqual(zeroScale,0);
        end
    end

    methods (Test)
        function fullCoverageFastMcdIsClassical(testCase)
            stream=RandStream('mt19937ar','Seed',6);X=randn(stream,30,3)*[2 0 0;1 1 0;0 .5 3];
            result=patworks.internal.robust.fastMCD(X,30,20,RandStream('mt19937ar','Seed',1));
            testCase.verifyEqual(result.Center,mean(X,1),AbsTol=1e-12);
            testCase.verifyEqual(result.Covariance,cov(X),AbsTol=1e-12);
            testCase.verifyTrue(all(result.Weights));
            testCase.verifyFalse(result.ExactFit);
        end
        function fastMcdIsAffineEquivariant(testCase)
            X=contaminatedCloud(7);
            A=[2 .3 0;-.4 1 .2;.1 0 .5];b=[10 -3 7];
            h=patworks.internal.robust.subsetSize(size(X,1),3,.75);
            first=patworks.internal.robust.fastMCD(X,h,100,RandStream('mt19937ar','Seed',3));
            second=patworks.internal.robust.fastMCD(X*A+b,h,100,RandStream('mt19937ar','Seed',3));
            testCase.verifyEqual(second.Subset,first.Subset);
            testCase.verifyEqual(second.Center,first.Center*A+b,AbsTol=1e-9);
            testCase.verifyEqual(second.Covariance,A'*first.Covariance*A,AbsTol=1e-9);
            testCase.verifyEqual(second.Distances,first.Distances,AbsTol=1e-8);
        end
        function plantedOutliersAreFlaggedAndCenterStaysNearTruth(testCase)
            [X,isOutlier]=contaminatedCloud(8);
            h=patworks.internal.robust.subsetSize(size(X,1),3,.75);
            result=patworks.internal.robust.fastMCD(X,h,200,RandStream('mt19937ar','Seed',0));
            testCase.verifyFalse(any(result.Weights(isOutlier)));
            testCase.verifyGreaterThan(mean(result.Weights(~isOutlier)),.9);
            testCase.verifyLessThan(norm(result.Center),.4);
            testCase.verifyLessThan(norm(result.Covariance-eye(3)),.6);
            testCase.verifyFalse(any(ismember(result.Subset,find(isOutlier))));
        end
        function fixedSeedIsDeterministicAndCallerRngUnchanged(testCase)
            X=contaminatedCloud(9);before=rng;
            first=patworks.internal.robust.fastMCD(X,75,60,RandStream('mt19937ar','Seed',11));
            second=patworks.internal.robust.fastMCD(X,75,60,RandStream('mt19937ar','Seed',11));
            testCase.verifyEqual(second,first);
            testCase.verifyEqual(rng,before);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function exactFitIsDetectedWithItsHyperplane(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(10));
            plane=randn(stream,85,2);onPlane=[plane,sum(plane,2)];
            offPlane=randn(stream,15,3)+[0 0 6];X=[onPlane;offPlane];
            h=patworks.internal.robust.subsetSize(100,3,.75);
            result=patworks.internal.robust.fastMCD(X,h,50,RandStream('mt19937ar','Seed',2));
            testCase.verifyTrue(result.ExactFit);
            testCase.verifyEqual(abs(result.Hyperplane'*[1;1;-1]/sqrt(3)),1,AbsTol=1e-8);
            testCase.verifyTrue(all(result.Weights(1:85)));
            testCase.verifyFalse(any(result.Weights(86:end)));
            testCase.verifyTrue(all(isinf(result.Distances(86:end))));
        end
    end

    methods (Test)
        function mahalanobisHandlesSingularDirections(testCase)
            E=[1 0;2 1e-3;3 0];S=diag([4 0]);
            d=patworks.internal.robust.mahalanobis(E,S);
            testCase.verifyEqual(d,[.5;Inf;1.5],AbsTol=1e-14);
            d=patworks.internal.robust.mahalanobis(E,S,[1e-9;1e-2;1e-9]);
            testCase.verifyEqual(d,[.5;1;1.5],AbsTol=1e-14);
            full=patworks.internal.robust.mahalanobis([1 2],[2 1;1 2]);
            testCase.verifyEqual(full,sqrt([1 2]/[2 1;1 2]*[1;2]),AbsTol=1e-14);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function robpcaRecoversSubspaceUnderOrthogonalContamination(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(12));[Q,~]=qr(randn(stream,10));truth=Q(:,1:2);
            clean=randn(stream,80,2)*diag([4 2])*truth'+.05*randn(stream,80,10);
            % The outliers are off the plane only: inside it they are spread
            % as the clean rows. A tighter cluster would shrink the MCD
            % scatter of the projected scores (ROBPCA projects every row in
            % its last stage), and the projection-pursuit route would then
            % flag more than 11 of the 80 clean rows in 12 % of data sets.
            % With this spread that happens in 5 of 10,000.
            bad=randn(stream,20,2)*diag([4 2])*truth'+20*Q(:,3)'+.05*randn(stream,20,10);X=[clean;bad];
            for useMCD=[false true]
                result=patworks.internal.robust.robpca(X,2,.75,.975,250,useMCD,RandStream('mt19937ar','Seed',0));
                testCase.verifyEqual(result.Loadings'*result.Loadings,eye(2),AbsTol=1e-10);
                testCase.verifyLessThan(norm(result.Loadings*result.Loadings'-truth*truth','fro'),.1);
                testCase.verifyFalse(any(result.InlierMask(81:end)));
                testCase.verifyGreaterThan(mean(result.InlierMask(1:80)),.85);
            end
            testCase.verifyEqual(result.Route,"mcd");
        end
    end

    methods (Test)
        function robpcaFullCoverageIsClassicalPca(testCase)
            stream=RandStream('mt19937ar','Seed',13);X=randn(stream,25,4)*diag([3 2 1 .5]);
            result=patworks.internal.robust.robpca(X,2,1,.975,10,true,RandStream('mt19937ar','Seed',0));
            [~,S,V]=svd(X-mean(X,1),'econ');
            testCase.verifyEqual(result.Mean,mean(X,1),AbsTol=1e-12);
            testCase.verifyEqual(result.Loadings*result.Loadings',V(:,1:2)*V(:,1:2)',AbsTol=1e-10);
            testCase.verifyEqual(result.Eigenvalues,diag(S(1:2,1:2)).^2/24,AbsTol=1e-10);
            testCase.verifyEqual(result.Route,"classical");
        end

        function orthogonalRefinementKeepsAnExactFitSubsetAndExcludesOutliers(testCase)
            % ROBPCA's refinement step on an initial subset of exact rank
            % K = 3 whose third direction is weak (relative scale down to
            % 1e-10), plus 5 rows 1% of the typical row norm off its span.
            % Every clean row's OD is rounding noise and must pass; the
            % outliers must not. Eigenvectors of the subset covariance are
            % accurate only to eps*cond^2 in the weak direction: with
            % them, a tolerance of 2*||E||*||d|| (E their projection error
            % on the span, about 1) zeroed the outliers' OD and the
            % refined subset took every row; without it the clean rows'
            % noise exceeded the row rounding and some were dropped.
            p = 6;
            for weak = [1e-2 1e-6 1e-9 1e-10]
                for offset = [0 5]
                    for seed = 1:5
                        stream = RandStream('mt19937ar', 'Seed', 300 + seed);
                        [Q, ~] = qr(randn(stream, p));
                        clean = (randn(stream, 30, 3) .* [1 0.5 weak]) * Q(:, 1:3).' + offset;
                        typical = median(sqrt(sum((clean - mean(clean, 1)) .^ 2, 2)));
                        outliers = (randn(stream, 5, 3) .* [1 0.5 weak]) * Q(:, 1:3).' + offset + ...
                            0.01 * typical * (randn(stream, 5, 3) * Q(:, 4:6).') / sqrt(3);
                        X = [clean; outliers];
                        refined = patworks.internal.robust.orthogonalRefinement(X, (1:26)', 3, 26);
                        label = sprintf('weak %g, offset %g, seed %d', weak, offset, seed);
                        testCase.verifyEqual(refined, [true(30, 1); false(5, 1)], label);
                    end
                end
            end
        end

        function orthogonalDistanceIsTheDistanceToAnExactSpan(testCase)
            % A model whose weak direction is wrong (its second loading
            % tilted 45 degrees out of the span, as eigenvectors or SIMPLS
            % weights with an error of eps*cond^2 can be). On data of rank
            % 2 its projector is the identity on the span in exact
            % arithmetic, so the OD is the distance to the span: 0 for rows
            % in it, however large their weak coordinate, and the full
            % deviation for a row 1% off it. A tolerance of
            % 2*||E||*||d|| (||E|| = 0.71, the 1.0.0 rule) hides that row.
            stream = RandStream('mt19937ar', 'Seed', 31);
            [Q, ~] = qr(randn(stream, 5));
            X = (randn(stream, 40, 2) .* [1 1e-4]) * Q(:, 1:2).' + 2;
            loadings = Q(:, 1:2);
            loadings(:, 2) = (Q(:, 2) + Q(:, 4)) / sqrt(2);
            rotations = loadings / (loadings.' * loadings);
            [span, rank] = patworks.internal.robust.orthogonalSpan(X, 2);
            testCase.verifyEqual(rank, 2);
            testCase.verifySize(span.Basis, [5 2]);
            center = span.Center;
            typical = median(sqrt(sum((X - center) .^ 2, 2)));
            rows = [X; center + typical * Q(:, 2).'; center + typical * Q(:, 2).' + 0.01 * typical * Q(:, 5).'];
            [od, tolerance] = patworks.internal.robust.orthogonalDistance(rows, center, rotations, loadings, span);
            testCase.verifyTrue(all(od(1:41) <= tolerance(1:41)));
            testCase.verifyEqual(od(42), 0.01 * typical, RelTol=1e-8);
            testCase.verifyGreaterThan(od(42), 1e5 * tolerance(42));
            % The model's own OD of the in-span row with a large weak
            % coordinate is about 0.71 of its norm; the 1.0.0 rule (no span,
            % level RHO) counts the off-span row as rounding.
            [modelOD, legacy] = patworks.internal.robust.orthogonalDistance(rows, center, ...
                rotations, loadings, [], norm(span.Basis.' - (span.Basis.' * rotations) * loadings.'));
            testCase.verifyGreaterThan(modelOD(41), 0.5 * typical);
            testCase.verifyGreaterThanOrEqual(legacy(42), modelOD(42));
        end

        function consistentSpanRejectsAModelOffTheSpan(testCase)
            % A span is used only when the model's loadings and centre lie
            % on it up to rounding: a tilt of 0.014 or a centre 0.029 off
            % the span (a reweighted subset that differs from the rows the
            % estimate used) drops it; a rotation within the span and a
            % centre shifted along it keep it.
            stream = RandStream('mt19937ar', 'Seed', 41);
            [Q, ~] = qr(randn(stream, 6));
            X = (randn(stream, 70, 2) .* [2 1]) * Q(:, 1:2).' + 5;
            span = patworks.internal.robust.orthogonalSpan(X, 2);
            testCase.assertNotEmpty(span);
            M = max(abs(X), [], 'all');
            rotation = [cos(0.3) -sin(0.3); sin(0.3) cos(0.3)];
            inSpan = span.Basis * rotation;
            testCase.verifyNotEmpty(patworks.internal.robust.consistentSpan(span, inSpan, ...
                span.Center + 0.5 * Q(:, 1).', M));
            tilted = inSpan;
            tilted(:, 2) = cos(0.0138) * tilted(:, 2) + sin(0.0138) * Q(:, 3);
            testCase.verifyEmpty(patworks.internal.robust.consistentSpan(span, tilted, span.Center, M));
            testCase.verifyEmpty(patworks.internal.robust.consistentSpan(span, inSpan, ...
                span.Center + 0.029 * Q(:, 3).', M));
        end

        function orthogonalSpanCoversTheRoundingOfLongMeans(testCase)
            % 5e4 rows of 10 variables, offset 1e8, exact rank 2. The
            % rounding of a one-pass column mean adds a rank-one error that
            % grows with the number of rows: with a sequential sum (cumsum,
            % whatever order mean uses) the threshold before this release,
            % max(max(n,p)*eps(s1), 4*sqrt(n*p)*eps(max|x|)), counts rank 3
            % on this fixture. orthogonalSpan's two-pass mean and threshold
            % find the span; a genuine third direction whose row
            % coefficients are 1e-10 of the largest entry still counts.
            stream = RandStream('mt19937ar', 'Seed', 43);
            n = 5e4;
            p = 10;
            X = 1e8 + (randn(stream, n, 2) .* [2 1]) * randn(stream, 2, p);
            largest = max(abs(X), [], 'all');
            total = cumsum(X, 1);
            values = svd(X - total(end, :) / n);
            earlier = max(max(n, p) * eps(values(1)), 4 * sqrt(n * p) * eps(largest));
            testCase.assertGreaterThan(nnz(values > earlier), 2);
            [span, rank] = patworks.internal.robust.orthogonalSpan(X, 2);
            testCase.verifyEqual(rank, 2);
            testCase.verifyNotEmpty(span);
            direction = randn(stream, 1, p);
            direction = direction / norm(direction);
            [~, rank] = patworks.internal.robust.orthogonalSpan( ...
                X + 1e-10 * largest * randn(stream, n, 1) * direction, 2);
            testCase.verifyEqual(rank, 3);
        end

        function orthogonalSpanRankIgnoresTheRoundingOfOffsetEntries(testCase)
            % Offset spectra (offset 1, variation 0.01) of exact rank 2: the
            % storage and centring rounding of entries of size 1 is far
            % above eps of the centred spread, so the threshold of
            % centeredRank counts it as rank; orthogonalSpan's threshold
            % covers it and finds the span.
            for seed = 1:5
                stream = RandStream('mt19937ar', 'Seed', 60 + seed);
                X = 1 + 0.01 * (randn(stream, 40, 2) .* [2 1]) * randn(stream, 2, 50);
                [span, rank] = patworks.internal.robust.orthogonalSpan(X, 2);
                label = sprintf('seed %d', seed);
                testCase.verifyEqual(rank, 2, label);
                testCase.verifySize(span.Basis, [50 2], label);
                [od, tolerance] = patworks.internal.robust.orthogonalDistance(X, span.Center, ...
                    span.Basis, span.Basis, span);
                testCase.verifyTrue(all(od <= tolerance), label);
            end
        end
    end
end

function [X,isOutlier]=contaminatedCloud(seed)
    stream=RandStream('mt19937ar','Seed',seed);
    X=[randn(stream,80,3);randn(stream,20,3)+[9 9 -9]];
    isOutlier=[false(80,1);true(20,1)];
end

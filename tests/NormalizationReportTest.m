classdef NormalizationReportTest < matlab.unittest.TestCase
    %NormalizationReportTest - Check row audit against actual transformations
    properties (TestParameter)
        basic = struct('l1',patworks.preprocessing.VectorNormalizer(LNorm=1), ...
            'l2',patworks.preprocessing.VectorNormalizer(),'range',patworks.preprocessing.RangeNormalizer(), ...
            'maximum',patworks.preprocessing.RangeNormalizer(UseMin=false), ...
            'snv',patworks.preprocessing.SNV(), ...
            'subset',patworks.preprocessing.SubsetSNV(Variables=[1 3]), ...
            'centered',patworks.preprocessing.CenteredVectorNormalizer(Variables=[1 3]), ...
            'msc',patworks.preprocessing.MSC(), ...
            'emsc',patworks.preprocessing.EMSC(Order=0), ...
            'pqn',patworks.preprocessing.PQN(), ...
            'poisson',patworks.preprocessing.PoissonScaler(Dimension="samples"));
    end
    methods (Test)
        function matchesNormalTransformOnFutureRows(t,basic)
            f = basic.fit([1 2 4 8; 3 5 7 12]);
            X = [3 8 11 20; 2 6 9 13];
            [r,Y] = patworks.preprocessing.normalizationReport(f,X);
            t.verifyEqual(Y,f.transform(X),AbsTol=1e-12);
            t.verifyFalse(any(r.Scans.NeedsReview));
            one = patworks.preprocessing.normalizationReport(f,X(2,:));
            t.verifyEqual(r.Scans.Divisor(2),one.Scans.Divisor,AbsTol=1e-12);
        end
        function pointDistinguishesSmallZeroAndMalformedScans(t)
            X = [2 5 8; 1 1e-12 3; 1 0 3; NaN 5 7];
            f = fit(patworks.preprocessing.PeakNormalizer(Point=2),X(1,:));
            [r,Y] = patworks.preprocessing.normalizationReport(f,X, ...
                ScanIDs=["A","B","C","D"],AbsDivisorLimits=[1e-8 Inf]);
            t.verifyEqual(r.Scans.ScanID,["A";"B";"C";"D"]);
            % A zero peak gets a unit divisor (flagged), not Inf/NaN output.
            t.verifyEqual(r.Scans.Divisor,[5;1e-12;1;NaN]);
            t.verifyEqual(r.Scans.RawDivisor(1:3),[5;1e-12;0]);
            t.verifyEqual(r.Scans.NeedsReview,[false;true;true;true]);
            t.verifyEqual(r.Scans.BandSet,[1;1;1;0]);
            t.verifyEqual(r.BandSets.Indices{1},2);
            t.verifyEqual(r.Scans.Action(3),"use unit divisor");
            t.verifyTrue(contains(r.Scans.Reason(3),"zero"));
            t.verifyEqual(Y(3,:),X(3,:));
            t.verifyEqual(r.Scans.Action(4),"reject");
            t.verifyTrue(all(isnan(Y(4,:))));
        end
        function baselineCorrectedBandReportsMeasuredAndAppliedDivisors(t)
            axis = [10 12 16 24]; X = [1 5 1 9; 1 2 4 8];
            f = fit(patworks.preprocessing.BandNormalizer(XAxis=axis,Start=10,End=16, ...
                Aggregation="area",BaselineCorrection=true),X);
            meta = struct('XAxis',axis,'XAxisUnits',"nm",'FeatureNames',["a","b","c","d"]);
            [r,Y] = patworks.preprocessing.normalizationReport(f,X,Metadata=meta);
            t.verifyEqual(r.BandSets.Indices{1},1:3);
            t.verifyEqual(r.BandSets.Coordinates{1},axis(1:3));
            t.verifyEqual(r.BandSets.FeatureNames{1},["a","b","c"]);
            t.verifyEqual(r.XAxisUnits,"nm");
            t.verifyEqual(r.Scans.RawDivisor,[12;0],AbsTol=1e-13);
            t.verifyEqual(r.Scans.Divisor,[12;1]);
            t.verifyEqual(r.Scans.Action,["divide";"use unit divisor"]);
            t.verifyEqual(Y,X./[12;1]);
        end
        function robustLowerTailsHavePerScanBandSets(t)
            X = [1 2 5 8;9 3 1 7;2 3 7 8;4 4 4 4];
            f = fit(patworks.preprocessing.RNV(Percentile=50,Epsilon=.1),X);
            r = patworks.preprocessing.normalizationReport(f,X);
            t.verifyEqual(r.BandSets.Indices(r.Scans.BandSet),{[1 2];[2 3];[1 2];1:4});
            t.verifyEqual(r.Scans.RawDivisor,[.5;1;.5;0],AbsTol=1e-14);
            t.verifyEqual(r.Scans.Divisor,[.6;1.1;.6;.1],AbsTol=1e-14);
            t.verifyEqual(r.Scans.NeedsReview,[false;false;false;true]);
        end
        function invalidQuotientLeavesOtherScansInspectable(t)
            f = fit(patworks.preprocessing.PQN( ...
                Reference=[0 2 4],InitialNormalization="none"),[0 2 4]);
            X = [99 6 12; 1 -2 -4];
            [r,Y] = patworks.preprocessing.normalizationReport(f,X);
            t.verifyEqual(r.BandSets.Indices{1},[2 3]);
            t.verifyEqual(r.Scans.RawDivisor,[3;-1]);
            t.verifyEqual(r.Scans.Divisor,[3;NaN]);
            t.verifyEqual(Y(1,:),X(1,:)/3);
            t.verifyTrue(all(isnan(Y(2,:))));
            t.verifyError(@()f.transform(X),'patworks:preprocessing:InvalidDilution');
        end
        function flatPolicyAndPoissonFallbackRemainDistinct(t)
            X = [0 0 0;1 2 4];
            reject = fit(patworks.preprocessing.CenteredVectorNormalizer(),X);
            fill = fit(patworks.preprocessing.SubsetSNV(ZeroScale="zero"),X);
            pois = fit(patworks.preprocessing.PoissonScaler(Dimension="samples",OffsetPercent=0),X);
            [a,A] = patworks.preprocessing.normalizationReport(reject,X);
            [b,B] = patworks.preprocessing.normalizationReport(fill,X);
            c = patworks.preprocessing.normalizationReport(pois,X);
            t.verifyEqual([a.Scans.Action(1) b.Scans.Action(1) c.Scans.Action(1)], ...
                ["reject","return zeros","use unit divisor"]);
            t.verifyEqual([a.Scans.Divisor(1) b.Scans.Divisor(1) c.Scans.Divisor(1)],[NaN NaN 1]);
            t.verifyTrue(all(isnan(A(1,:)))); t.verifyEqual(B(1,:),[0 0 0]);
            t.verifyEqual(a.Scans.Divisor(2),norm(X(2,:)-mean(X(2,:))),AbsTol=1e-12);
        end
        function weightedScatterReportsFittedSupportAndSlope(t)
            ref = [1 2 4 8];
            X = [2+3*ref; 5+7*ref]; X(:,2) = 999;
            f = fit(patworks.preprocessing.MSC(Reference=ref,Weights=[1 0 2 1]),X);
            r = patworks.preprocessing.normalizationReport(f,X);
            t.verifyEqual(r.BandSets.Indices{1},[1 3 4]);
            t.verifyEqual(r.BandSets.Weights{1},[1 2 1]);
            t.verifyEqual(r.Scans.Divisor,[3;7],AbsTol=1e-13);
        end
        function vsnRetainsSequentialFactorsAndFlatStatus(t)
            ref = [2 6 3 5 4 7];
            X = [ref;2*ref+2;3*ref-1;4*ref+1];
            f = fit(patworks.preprocessing.VSN(NumParameters=2, ...
                NumCouples=6,NumIterations=32,ResidualTolerance=1e-8,NJobs=1),X);
            [r,Y] = patworks.preprocessing.normalizationReport(f,[X;ones(1,6)]);
            t.verifyEqual(r.Scans.Divisor(1:4),r.Scans.Amplitude(1:4).*r.Scans.ScaledSpread(1:4));
            t.verifyEqual(Y(1:4,:),f.transform(X),AbsTol=1e-12);
            t.verifyEqual(r.Scans.Action(5),"reject");
            t.verifyEqual(r.BandSets.Indices{1},find(f.Weights~=0));
        end
        function pipelineUsesActualIntermediateSpectra(t)
            X = [1 4 9;3 8 12;5 9 15];
            pipe = fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.preprocessing.VectorNormalizer(LNorm=1)}),X);
            [r,Y] = patworks.preprocessing.normalizationReport(pipe,X,Step=2);
            t.verifyEqual(r.Scans.Divisor,sum(abs(X-mean(X,1)),2));
            t.verifyEqual(Y,pipe.transform(X));
        end
        function rejectsAmbiguousLabelsAndMethods(t)
            X = [1 2 3]; f = fit(patworks.preprocessing.PeakNormalizer(XAxis=[10 20 30],Point=20),X);
            t.verifyError(@()patworks.preprocessing.normalizationReport(f,X, ...
                Metadata=struct('XAxis',[11 20 30])),'patworks:preprocessing:NormalizationAxis');
            t.verifyError(@()patworks.preprocessing.normalizationReport(f,X,ScanIDs=[1 2]), ...
                'patworks:preprocessing:NormalizationIDs');
            t.verifyError(@()patworks.preprocessing.normalizationReport(f,X,AbsDivisorLimits=[2 1]), ...
                'patworks:preprocessing:NormalizationLimits');
            t.verifyError(@()patworks.preprocessing.normalizationReport(fit(patworks.preprocessing.StandardScaler(),X),X), ...
                'patworks:preprocessing:NormalizationMethod');
        end
    end
end

classdef BatchMonitorTest < matlab.unittest.TestCase
    %BatchMonitorTest - Check fitted calibration and future-batch summaries
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function identicalBatchesHaveZeroDistributionAndMeanShift(testCase)
            X=data(); monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X);
            actual=monitor.compare(X);
            testCase.verifyEqual(actual.StandardizedMeanShift,zeros(1,4),AbsTol=1e-14);
            testCase.verifyEqual(actual.PSI,zeros(1,4),AbsTol=1e-14);
            testCase.verifyEqual(actual.Q,monitor.CalibrationQ,AbsTol=1e-12);
            testCase.verifyEqual(actual.T2,monitor.CalibrationT2,AbsTol=1e-12);
        end
        function identicalProportionsDoNotDriftWhenBatchSizeChanges(testCase)
            X=[0 0;1 1];
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,NumBins=10),X);
            actual=monitor.compare(repmat(X,100,1));
            testCase.verifyEqual(actual.PSI,[0 0],AbsTol=1e-14);
            testCase.verifyFalse(actual.PSIFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,[0 0],AbsTol=1e-14);
        end
        function futureBatchesCannotUpdateReferenceStatistics(testCase)
            X=data(); monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X);
            before=monitor.ReferenceMean;
            shifted=monitor.compare(X+20);
            actual=monitor.compare(X);
            testCase.verifyEqual(monitor.ReferenceMean,before);
            testCase.verifyTrue(shifted.MeanShiftFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,zeros(1,4),AbsTol=1e-14);
        end
        function psiMatchesSmoothedTwoBinCalculation(testCase)
            X=(1:8).'; monitor=fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=1,NumBins=2,PseudoCount=.5),X);
            actual=monitor.compare(100*ones(8,1));
            p=[.5 .5]; q=[.5 8.5]/9;
            testCase.verifyEqual(actual.PSI,sum((q-p).*log(q./p)),AbsTol=1e-12);
            testCase.verifyEqual(actual.BatchBinCounts{1},[0 8]);
            testCase.verifyEqual(monitor.ReferenceBinCounts{1},[4 4]);
        end
        function constantVariablesHaveExplicitUndefinedT2(testCase)
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1),ones(8,2));
            actual=monitor.compare(11*ones(3,2));
            testCase.verifyFalse(actual.DefinedT2);
            testCase.verifyTrue(all(isnan(actual.T2)));
            testCase.verifyTrue(actual.MeanShiftFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,[10 10]);
            testCase.verifyTrue(all(isfinite(actual.PSI)));
        end
        function featureSchemaRejectsReorderedAxesAndUnits(testCase)
            X=data(); metadata=struct('XAxis',[100 200 300 400],'XAxisUnits',"nm");
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X,Metadata=metadata);
            bad=metadata; bad.XAxis=fliplr(metadata.XAxis);
            testCase.verifyError(@() monitor.compare(X,Metadata=bad), ...
                'patworks:io:FeatureAxis');
        end
        function fittedPrefixPreservesSelectedPhysicalCoordinates(testCase)
            X=data();
            metadata=struct('XAxis',[100 200 300 400],'XAxisUnits',"nm");
            prefix=patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=[1 3]), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,Preprocessing=prefix), ...
                data(),Metadata=metadata);
            actual=monitor.compare(data(),Metadata=metadata);
            testCase.verifyEqual(actual.Axis,[100 300]);
            testCase.verifyEqual(actual.XAxis,actual.Axis);
            testCase.verifyEqual(monitor.Axis,[100 300]);
            testCase.verifyEqual(monitor.Preprocessing.Steps{2}.Mean,mean(X(:,[1 3]),1),AbsTol=1e-12);
        end
        function calibrationThresholdIsStatedOrderStatistic(testCase)
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,Confidence=.75, ...
                LimitMethod="resubstitution"),data());
            q=sort(monitor.CalibrationQ); t2=sort(monitor.CalibrationT2);
            testCase.verifyEqual(monitor.QLimit,q(ceil(.75*numel(q))));
            testCase.verifyEqual(monitor.T2Limit,t2(ceil(.75*numel(t2))));
            testCase.verifyEqual(monitor.ThresholdMethod,"empirical-calibration");
        end
        function limitRankIsExactForDecimalConfidence(testCase)
            % 0.55*100 rounds to just above 55; ceil took the 56th distance.
            t=(1:100).'; X=[sin(t) cos(1.7*t) sin(2.3*t)+.1*t];
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,Confidence=.55, ...
                LimitMethod="resubstitution"),X);
            ordered=sort(monitor.CalibrationQ);
            testCase.verifyEqual(monitor.QLimit,ordered(55));
            testCase.verifyGreaterThan(ordered(56),ordered(55));
        end
        function crossValidatedLimitsMatchIndependentLeaveOneOut(testCase)
            % Each row's Q and T2 come from a standardisation and PCA (SVD)
            % fitted without it; the limit is the ceil(c*(n+1))-th of them.
            X=data(); n=size(X,1); A=2;
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=A,Confidence=.8),X);
            q=zeros(n,1); t2=zeros(n,1);
            for row=1:n
                train=X([1:row-1 row+1:n],:);
                center=mean(train,1); scale=std(train,0,1);
                Z=(train-center)./scale; [~,S,V]=svd(Z-mean(Z,1),'econ');
                V=V(:,1:A); variance=diag(S(1:A,1:A)).^2/(n-2);
                z=(X(row,:)-center)./scale-mean(Z,1); t=z*V;
                q(row)=sum((z-t*V.').^2); t2(row)=sum(t.^2./variance.');
            end
            testCase.verifyEqual(monitor.LimitQ,q,AbsTol=1e-10);
            testCase.verifyEqual(monitor.LimitT2,t2,AbsTol=1e-10);
            q=sort(q); t2=sort(t2); position=ceil(.8*(n+1));
            testCase.verifyEqual(monitor.QLimit,q(position),AbsTol=1e-10);
            testCase.verifyEqual(monitor.T2Limit,t2(position),AbsTol=1e-10);
            testCase.verifyEqual(monitor.ThresholdMethod,"empirical-crossvalidated");
            testCase.verifyEqual(monitor.LimitMethod,"crossvalidated");
        end
        function crossValidatedLimitsRefitPreprocessingInEveryFold(testCase)
            % MSC learns its reference spectrum (the mean) from the rows it
            % is fitted on. Each held-out row must be corrected with the
            % reference of the other rows, not of all rows. Reference:
            % leave-one-out with MSC, standardisation and PCA (SVD) by hand.
            X=scatterData(); n=size(X,1); A=2;
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=A,Confidence=.8, ...
                Preprocessing=patworks.preprocessing.MSC()),X);
            [q,t2]=heldOutMSC(X,A,true);
            testCase.verifyEqual(monitor.LimitQ,q,RelTol=1e-9,AbsTol=1e-12);
            testCase.verifyEqual(monitor.LimitT2,t2,RelTol=1e-9,AbsTol=1e-12);
            q=sort(q); position=ceil(.8*(n+1));
            testCase.verifyEqual(monitor.QLimit,q(position),RelTol=1e-9);
            % MSC fitted once on all rows (the rule before 1.0) gives
            % different held-out distances: the test would see the leak.
            [qLeak,~]=heldOutMSC(X,A,false);
            testCase.verifyGreaterThan(max(abs(qLeak-monitor.LimitQ)./monitor.LimitQ),5e-4);
            % compare still uses the MSC fitted on all calibration rows.
            testCase.verifyEqual(monitor.Preprocessing.ReferenceSpectrum,mean(X,1),AbsTol=1e-12);
        end
        function heldOutFitsSliceRowMetadataToTheirRows(testCase)
            % GLSW(Mode="grouped") reads one SampleID per fitted row. With a
            % SpectralData of triplicates, every leave-one-out fit must see
            % the IDs of its own 14 rows (before 1.0 it received all 15
            % and raised patworks:preprocessing:SampleIDsSize). Reference:
            % GLSW fitted by hand on each fold with the sliced IDs, then
            % standardisation and PCA (SVD) as above.
            X=scatterData(15); n=size(X,1); A=2;
            ids=repelem("S"+(1:5),3).';
            d=patworks.SpectralData(X,SampleIDs=ids);
            template=patworks.preprocessing.GLSW(Mode="grouped",Alpha=.5);
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=A,Confidence=.8, ...
                Preprocessing=template),d);
            q=zeros(n,1); t2=zeros(n,1);
            for row=1:n
                keep=[1:row-1 row+1:n];
                step=fit(template,X(keep,:),[],Metadata=struct('SampleIDs',ids(keep)));
                train=transform(step,X(keep,:)); test=transform(step,X(row,:));
                center=mean(train,1); scale=std(train,0,1);
                Z=(train-center)./scale; [~,S,V]=svd(Z-mean(Z,1),'econ');
                V=V(:,1:A); variance=diag(S(1:A,1:A)).^2/(n-2);
                z=(test-center)./scale-mean(Z,1); t=z*V;
                q(row)=sum((z-t*V.').^2); t2(row)=sum(t.^2./variance.');
            end
            testCase.verifyEqual(monitor.LimitQ,q,RelTol=1e-8,AbsTol=1e-12);
            testCase.verifyEqual(monitor.LimitT2,t2,RelTol=1e-8,AbsTol=1e-12);
            testCase.verifyEqual(monitor.ThresholdMethod,"empirical-crossvalidated");
            % compare uses the GLSW fitted on all 15 rows and their IDs.
            full=fit(template,X,[],Metadata=struct('SampleIDs',ids));
            testCase.verifyEqual(monitor.Preprocessing.Basis*monitor.Preprocessing.Basis.', ...
                full.Basis*full.Basis.',AbsTol=1e-10);
        end
        function crossValidatedLimitsHoldNominalFalseAlarmRate(testCase)
            % Simulation (fixed seed): 40 calibration rows of a 3-factor
            % model in 60 variables, Confidence 0.95, 30 calibrations x 500
            % new in-control spectra. Resubstitution limits flag about 27%
            % (Q) and 11% (T2) of new spectra; cross-validated limits about
            % 4% each (python simulation of the same design: 3.2-4.7%).
            stream=RandStream("mrg32k3a",Seed=11);
            n=40; p=60; reps=30;
            loadings=randn(stream,p,3).*[3 2 1.5];
            draw=@(m) randn(stream,m,3)*loadings.'+randn(stream,m,p);
            rates=zeros(reps,4);
            for rep=1:reps
                X=draw(n); future=draw(500);
                cv=fit(patworks.monitoring.BatchMonitor(NumComponents=3,Confidence=.95),X);
                resub=fit(patworks.monitoring.BatchMonitor(NumComponents=3,Confidence=.95, ...
                    LimitMethod="resubstitution"),X);
                a=cv.compare(future); b=resub.compare(future);
                rates(rep,:)=[mean(a.QExceeded) mean(a.T2Exceeded) mean(b.QExceeded) mean(b.T2Exceeded)];
            end
            rate=mean(rates,1);
            testCase.verifyGreaterThan(rate(1:2),[.015 .015]);
            testCase.verifyLessThan(rate(1:2),[.08 .08]);
            testCase.verifyGreaterThan(rate(3),.15);
            testCase.verifyGreaterThan(rate(4),.07);
        end
        function degenerateHeldOutFitDoesNotSwitchOffT2(testCase)
            % Variable 2 varies only in row 1, so the fit without row 1 has
            % a zero-variance second component and no T2 for that row. The
            % T2 limit must come from the other 9 held-out rows (finite),
            % not become Inf (which switched the T2 chart off).
            X=[(1:10).'/3 [1; zeros(9,1)]];
            monitor=testCase.verifyWarning(@() fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=2,Confidence=.99),X),'patworks:monitoring:LimitFallback');
            testCase.verifyTrue(monitor.DefinedT2);
            testCase.verifyTrue(isnan(monitor.LimitT2(1)));
            testCase.verifyTrue(all(isfinite(monitor.LimitT2(2:end))));
            testCase.verifyEqual(monitor.T2Limit,max(monitor.LimitT2(2:end)));
            testCase.verifyTrue(contains(monitor.ThresholdMethod,"9 of 10"));
            report=monitor.compare([0 0;100 5]);
            testCase.verifyTrue(report.T2Exceeded(2));
        end

        function tooFewRowsFallBackToResubstitution(testCase)
            X=[0 0;1 1;2 1];
            monitor=testCase.verifyWarning(@() fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=2),X),'patworks:monitoring:LimitFallback');
            testCase.verifyEqual(monitor.ThresholdMethod, ...
                "empirical-calibration (cross-validation fallback)");
            testCase.verifyEqual(monitor.LimitQ,monitor.CalibrationQ);
        end
        function stochasticPrefixesAndUnfittedUseAreRejected(testCase)
            monitor=patworks.monitoring.BatchMonitor();
            testCase.verifyError(@() monitor.compare(data()),'patworks:estimator:NotFitted');
            testCase.verifyError(@() patworks.monitoring.BatchMonitor( ...
                Preprocessing=patworks.augmentation.AddNoise(Seed=1)), ...
                'patworks:monitoring:StochasticPrefix');
        end
        function monitorDoesNotConsumeGlobalRandomness(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),data());
            actual=monitor.compare(data()+1);
            testCase.verifySize(actual.PSI,[1 4]);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
    end
end

function X=data()
    rows=(1:16).'; X=[sin(rows),cos(rows),rows/8,sin(2*rows)];
end

function X=scatterData(n)
    % Positive spectra with row-wise offset and scale (what MSC removes) and
    % two chemical components (14 rows by default).
    if nargin<1, n=14; end
    rows=(1:n).'; j=1:8;
    base=[1 2 3 2.5 1.5 1 .8 .6];
    band=[0 .5 1 .5 0 -.2 -.1 0];
    second=[.3 .1 0 -.2 .4 .2 0 .1];
    X=(1+.2*cos(rows)).*(base+.3*sin(2.3*rows).*band+.2*cos(1.7*rows).*second) ...
        +.1*sin(rows)+.01*sin(rows.*j);
end

function [q,t2]=heldOutMSC(X,A,perFold)
    n=size(X,1); q=zeros(n,1); t2=zeros(n,1);
    reference=mean(X,1);
    for row=1:n
        keep=[1:row-1 row+1:n];
        if perFold, reference=mean(X(keep,:),1); end
        corrected=msc(X,reference);
        train=corrected(keep,:);
        center=mean(train,1); scale=std(train,0,1);
        Z=(train-center)./scale; [~,S,V]=svd(Z-mean(Z,1),'econ');
        V=V(:,1:A); variance=diag(S(1:A,1:A)).^2/(n-2);
        z=(corrected(row,:)-center)./scale-mean(Z,1); t=z*V;
        q(row)=sum((z-t*V.').^2); t2(row)=sum(t.^2./variance.');
    end
end

function Y=msc(X,reference)
    design=[ones(numel(reference),1) reference(:)];
    coefficients=design\X.';
    Y=(X-coefficients(1,:).')./coefficients(2,:).';
end


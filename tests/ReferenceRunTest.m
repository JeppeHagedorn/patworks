classdef ReferenceRunTest < matlab.unittest.TestCase
    methods (Test)
        function fixedReferenceAndAssaysAreTraceable(t)
            [X,s,S,i,a] = fixture();
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            g = r.Predictions(r.Predictions.Analyte=="G",:);
            t.verifyEqual(g.ComponentScore,.1*s.ScanTime,AbsTol=1e-14);
            t.verifyEqual(g.Version,[0;0;0;0;1;1;1;1]);
            t.verifyEqual(g.Prediction,[1;2;3;4;10;12;14;16],AbsTol=1e-12);
            q = patworks.monitoring.traceRunPrediction(r,"s4","G");
            t.verifyEqual(q.Prediction.ReferenceScanID,"s0");
            t.verifyEqual(q.Prediction.ReferenceTime,0);
            t.verifyEqual(q.Assays.AssayID,["a";"b"]);
            t.verifyEqual(q.Assays.MatchedScanTime,[1;3]);
            t.verifyEqual(q.Calibrations.Slope,20,AbsTol=1e-12);
            t.verifyEqual(q.Calibrations.Intercept,2,AbsTol=1e-12);
            t.verifyEmpty(patworks.monitoring.traceRunPrediction(r,"s4","L").Assays);
        end
        function availabilityAndMatchedScanBothGateUpdates(t)
            [X,s,S,i,a] = fixture();
            a.AvailableTime(2)=5;
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            t.verifyEqual(r.Assays.FirstEligibleRow(2),7);
            t.verifyEqual(r.Calibrations.FirstScanTime(r.Calibrations.Version==1),6);
            a.AvailableTime(2)=2; a.AnchorScanID(2)="s6";
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            t.verifyEqual(r.Assays.FirstEligibleRow(2),8);
            t.verifyEqual(r.Calibrations.FirstScanTime(r.Calibrations.Version==1),7);
        end
        function futureValuesCannotChangeEarlierOutputs(t)
            [X,s,S,i,a] = fixture();
            a(4,:) = a(2,:); a.AssayID(4)="late"; a.SampleTime(4)=5;
            a.AvailableTime(4)=6; a.AnchorScanID(4)="s5"; a.Value(4)=100;
            opts = {'MinAssays',2,'PredictionWindow',3};
            full = patworks.monitoring.replayReferenceRun(X,s,S,i,a,opts{:});
            a.Value(4)=-100; a.Value(3)=9999;
            short = patworks.monitoring.replayReferenceRun(X(1:7,:),s(1:7,:),S,i,a,opts{:});
            t.verifyEqual(full.Predictions(full.Predictions.ScanRow<=7,:),short.Predictions);
            trace = patworks.monitoring.traceRunPrediction(full,"s7","G");
            t.verifyEqual(trace.Calibrations.Version,[1;2]);
            t.verifyEqual(trace.Assays.AssayID,["a";"b";"late"]);
        end
        function trailingEstimateCarriesEarlierVersions(t)
            [X,s,S,i,a] = fixture();
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2,PredictionWindow=3);
            q = patworks.monitoring.traceRunPrediction(r,"s4","G");
            t.verifyEqual(q.Contributors.ScanID,["s2";"s3";"s4"]);
            t.verifyEqual(q.Contributors.Version,[0;0;1]);
            t.verifyEqual(q.Contributors.Weight,[-1;2;5]/6,AbsTol=1e-15);
            t.verifyEqual(q.Prediction.Prediction,q.Contributors.Weight.'*q.Contributors.RawPrediction,AbsTol=1e-13);
            t.verifyEqual(q.Calibrations.Version,[0;1]);
            t.verifyEqual(q.Assays.AssayID,["a";"b"]);
        end
        function unknownTimesMissingResultsAndEvaluationStayOut(t)
            [X,s,S,i,a] = fixture();
            a.AvailableTime(1)=NaN; a.Value(2)=NaN;
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            t.verifyEqual(r.Assays.Status,["unknown availability";"missing result";"evaluation only"]);
            t.verifyEqual(r.Calibrations.Version,[0;0]);
            t.verifyEmpty(r.Updates);
        end
        function automaticMatchingKeepsSampleAndScanTimes(t)
            [X,s,S,i,a] = fixture();
            a = removevars(a,'AnchorScanID');
            a.SampleTime=[1.5;2.75;20]; a.AvailableTime=[2;3;21];
            base=datetime(2026,1,2,TimeZone="UTC");
            s.ScanTime=base+hours(s.ScanTime);
            a.SampleTime=base+hours(a.SampleTime); a.AvailableTime=base+hours(a.AvailableTime);
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            q = patworks.monitoring.traceRunPrediction(r,"s4","G");
            t.verifyEqual(q.Assays.MatchedScanID,["s1";"s2"]);
            t.verifyEqual(q.Assays.SampleTime,base+hours([1.5;2.75]));
            t.verifyEqual(q.Assays.MatchedScanTime,base+hours([1;2]));
            t.verifyEqual(r.Assays.Status(3),"unmatched scan");
        end
        function delayedReferenceAndInvalidChannelsCauseNoCall(t)
            [X,s,S,i,a] = fixture();
            X(6,2)=0;
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,ReferenceScanID="s2",MinAssays=2);
            g = r.Predictions(r.Predictions.Analyte=="G",:);
            t.verifyTrue(all(ismissing(g.ReferenceScanID(1:2))));
            t.verifyTrue(all(isnan(g.ReferenceTime(1:2))));
            t.verifyEqual(g.Status(1:3),["awaiting reference";"awaiting reference";"scored"]);
            t.verifyEqual(g.RawPrediction(3),1,AbsTol=1e-14);
            t.verifyTrue(isnan(g.Prediction(6)));
            t.verifyEqual(r.Scans.InvalidChannels{6},2);
            t.verifyEqual(r.Assays.Status(1),"unusable matched scan");
            t.verifyError(@()patworks.monitoring.replayReferenceRun(X,s,S,i,a,ReferenceScanID="s5"), ...
                'patworks:monitoring:RunReference');
        end
        function smoothingRestartsAfterUnusableScan(t)
            [X,s,S,i,a] = fixture(); X(6,1)=NaN;
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2,PredictionWindow=3);
            q = patworks.monitoring.traceRunPrediction(r,"s7","G");
            t.verifyEqual(q.Contributors.ScanID,"s7");
            t.verifyEqual(q.Prediction.Prediction,q.Prediction.RawPrediction);
            invalid = patworks.monitoring.traceRunPrediction(r,'s5',"G");
            t.verifyEmpty(invalid.Assays);
            t.verifyEmpty(invalid.Contributors);
        end
        function aSharedLabSampleKeepsAnalyteSpecificResults(t)
            [X,s,S,i,a] = fixture();
            other = a(1:2,:); other.Analyte(:)="L"; other.Value=[5;6];
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,[a;other],MinAssays=2);
            glucose = patworks.monitoring.traceRunPrediction(r,"s4","G");
            lactate = patworks.monitoring.traceRunPrediction(r,"s4","L");
            t.verifyEqual(glucose.Assays.Value,[4;8]);
            t.verifyEqual(lactate.Assays.Value,[5;6]);
            t.verifyEqual(lactate.Calibrations.Component,2);
            t.verifyError(@()patworks.monitoring.replayReferenceRun(X,s,S,i,[a;a(2,:)]),'patworks:monitoring:RunID');
        end
        function invalidUnusedChannelAndDurationClock(t)
            [X,s,S,i,a] = fixture();
            X(:,3)=NaN; s.ScanTime=hours(s.ScanTime);
            a.SampleTime=hours(a.SampleTime); a.AvailableTime=hours(a.AvailableTime);
            r = patworks.monitoring.replayReferenceRun(X,s,S(:,1:2),i,a, ...
                LibraryVariables=[1 2],ReferenceScanID='s1',MinAssays=2);
            t.verifyTrue(ismissing(r.Scans.ReferenceTime(1)));
            t.verifyEqual(r.Scans.ReferenceTime(2),hours(1));
            t.verifyEqual(r.Scans.Status(2:end),repmat("scored",7,1));
            t.verifyEqual(r.Assays.MatchedScanTime,hours([1;3;6]));
        end
        function equalScoresDoNotProduceAnUnidentifiedCalibration(t)
            [X,s,S,i,a] = fixture();
            X(4,:)=X(2,:);
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,a,MinAssays=2);
            t.verifyEqual(r.Updates.Status(end),"indistinguishable anchor scores");
            t.verifyEqual(r.Updates.ActiveVersion(end),0);
        end
        function axesAndReferenceClockAreChecked(t)
            [X,s,S,i,a] = fixture();
            r = patworks.monitoring.replayReferenceRun(X,s,S,i,table(), ...
                ScanAxis=[1200 1150 1100],LibraryAxis=[1200 1150 1100]);
            t.verifyEqual(r.Grid.Basis,"verified coordinates");
            t.verifyEqual(r.Calibrations.Version,[0;0]);
            t.verifyError(@()patworks.monitoring.replayReferenceRun(X,s,S,i,a, ...
                ScanAxis=[1 2 3],LibraryAxis=[2 3 4]),'patworks:monitoring:RunGrid');
            a.AvailableTime(1)=0;
            t.verifyError(@()patworks.monitoring.replayReferenceRun(X,s,S,i,a),'patworks:monitoring:RunClock');
            s.ScanID(2)=s.ScanID(1);
            t.verifyError(@()patworks.monitoring.replayReferenceRun(X,s,S,i,a),'patworks:monitoring:RunID');
        end
        function gradientAndChannelCropAgreeWithIndependentScanSolve(t)
            [~,s,~,i,~]=fixture();
            S=[1 2 6 0 3 1 0;4 1 3 5 2 0 7];
            z=.02*sin((1:8).'*(1:9));
            X=10.^(-z);
            r=patworks.monitoring.replayReferenceRun(X,s,S,i,table(), ...
                LibraryVariables=3:9,SpectralMethod="centered-gradient",SpectralWindow=3);
            % The library is embedded in the 9-channel grid (channels 1-2
            % hold its first value) and goes through the scan operator.
            sig=centeredGradient([repmat(S(:,1),1,2) S],3);
            sig=sig(:,3:9); sig=sig-mean(sig,2);
            change=-log10(X(7,:)./X(1,:));
            diff=gradient(smoothdata(change-mean(change),'loess',3));
            diff=smoothdata(diff,'loess',3); diff=diff(3:9);
            expected=sig.'\(diff-mean(diff)).';
            t.verifyEqual(r.ComponentScores(7,:),expected.',AbsTol=1e-12);
        end
        function nonContiguousLibraryRecoversScaledScores(t)
            % A scan whose differential absorbance is c1*s1 + c2*s2 on the
            % full grid (the library embedded by linear interpolation) must
            % give scores exactly [c1 c2]: the same operator acts on both.
            % Up to 0.20 the library was differentiated along its own
            % columns, so LibraryVariables=1:2:p halved every score, and
            % it was never smoothed, so a pure component leaked into the
            % other score.
            p=24; vars=[3 5 6 9 11 12 15 18 19 21];
            S=[sin(vars/3)+.2*vars/10; exp(-((vars-12)/4).^2)];
            full=zeros(2,p);
            for k=1:2
                full(k,:)=interp1(vars,S(k,:),1:p,'linear');
                full(k,1:vars(1)-1)=S(k,1); full(k,vars(end)+1:end)=S(k,end);
            end
            c=[0 0;.5 0;1 0;2 0;0 1;.7 -.3];
            X=10.^(-c*full);
            scans=table("s"+(1:6).',(0:5).',VariableNames=["ScanID","ScanTime"]);
            initial=table(["A";"B"],[1;2],[1;1],[0;0],VariableNames=["Analyte","Component","Slope","Intercept"]);
            for window=[1 3 5]
                r=patworks.monitoring.replayReferenceRun(X,scans,S,initial,table(), ...
                    LibraryVariables=vars,SpectralMethod="centered-gradient",SpectralWindow=window);
                t.verifyEqual(r.ComponentScores,c,AbsTol=1e-10);
            end
            % LibraryVariables=1:2:p: a scan that is c times the embedded
            % library scores c, not c/2.
            odd=1:2:p; s1=full(1,odd);
            embedded=interp1(odd,s1,1:p,'linear'); embedded(odd(end)+1:end)=s1(end);
            r=patworks.monitoring.replayReferenceRun(10.^(-c(:,1)*embedded),scans,s1, ...
                initial(1,:),table(),LibraryVariables=odd,SpectralMethod="centered-gradient");
            t.verifyEqual(r.ComponentScores,c(:,1),AbsTol=1e-10);
        end
    end
end

function d = centeredGradient(d,window)
    d=d-mean(d,2);
    if window>1, d=smoothdata(d,2,'loess',window); end
    d=gradient(d);
    if window>1, d=smoothdata(d,2,'loess',window); end
end

function [X,s,S,i,a] = fixture()
    time=(0:7).';
    s=table("s"+string(time),time,VariableNames=["ScanID","ScanTime"]);
    S=[1 0 0;0 1 0]; X=10.^(-[.1*time,.03*time,zeros(size(time))]);
    i=table(["G";"L"],[1;2],[10;20],[1;3],VariableNames=["Analyte","Component","Slope","Intercept"]);
    a=table(["a";"b";"eval"],["G";"G";"G"],[1;2;6],[1;3;6],[4;8;99], ...
        ["calibration";"calibration";"evaluation"],["s1";"s3";"s6"], ...
        VariableNames=["AssayID","Analyte","SampleTime","AvailableTime","Value","Role","AnchorScanID"]);
end

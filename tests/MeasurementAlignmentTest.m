classdef MeasurementAlignmentTest < matlab.unittest.TestCase
    %MeasurementAlignmentTest - Lag, window, weights and causal availability of alignMeasurements
    %   Expected values are hand calculations written next to each check
    %   (docs/design/MEASUREMENT_ALIGNMENT.md states the rules).
    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'Monitoring'})
        function impulseWithKnownLagAndBoundaryTies(t)
            % One scan per second; an impulse at 65 s upstream. Lag 35 s,
            % window 10 s: the sample at 100 s uses [60, 70) s.
            s = pointScans("r", (0:200).', "s");
            x = double(s.ScanTime == 65);
            a = sampleTable("r", ["at95"; "at100"; "at105"], [95; 100; 105]);
            R = patworks.monitoring.alignMeasurements(s, a, 10, Lag=35, Values=x);
            m = R.Matched;
            t.verifyEqual(m.CorrectedTime, [60; 65; 70]);
            t.verifyEqual(m.WindowStart, [55; 60; 65]);
            t.verifyEqual(m.WindowEnd, [65; 70; 75]);
            t.verifyEqual(m.NumScans, [10; 10; 10]);
            t.verifyEqual(m.Status, repmat("matched", 3, 1));
            t.verifyEqual(m.Reason, repmat("", 3, 1));
            t.verifyTrue(all(m.Adequate));
            t.verifyTrue(all(isnan(m.Coverage)));
            % 65 s is the end of [55, 65) (excluded) and the start of
            % [65, 75) (included).
            t.verifyEqual(R.Averaged, [0; 0.1; 0.1], "impulse weight 1/10", AbsTol=1e-15);
            at100 = R.Audit(R.Audit.SampleID == "at100", :);
            t.verifyEqual(at100.ScanID, "s" + string((60:69).'));
            t.verifyEqual(at100.ScanTime, (60:69).');
            t.verifyEqual(at100.Weight, repmat(0.1, 10, 1));
            t.verifyEqual(at100.Note, repmat("contributes", 10, 1));
            t.verifyEqual(R.Audit.Lag, repmat(35, 30, 1));
            t.verifyEqual(full(sum(R.Weights, 2)), ones(3, 1), "weights sum to 1", AbsTol=1e-14);
            t.verifyEqual(R.Settings.Lag, 35);
            t.verifyEqual(R.Settings.Window, 10);

            % Recover the lag: the impulse (65 s) is seen by samples whose
            % window [t-40, t-30) contains it, that is t in (95, 105].
            times = (60:130).';
            many = sampleTable("r", "t" + string(times), times);
            R = patworks.monitoring.alignMeasurements(s, many, 10, Lag=35, Values=x);
            t.verifyEqual(times(R.Averaged > 0), (96:105).');
        end

        function irregularTimestampsAndClockTypesAgree(t)
            times = [0 0.7 1.9 2 3.6 4.1 6.4 7 9.95 10 12].';
            s = pointScans("r", times, "s");
            a = sampleTable("r", ["a"; "b"], [4; 8]);
            R = patworks.monitoring.alignMeasurements(s, a, 4, Values=times);
            % [2, 6): 2, 3.6, 4.1 (1.9 and 6.4 outside); [6, 10): 6.4, 7, 9.95 (10 excluded)
            first = ["s2"; "s3.6"; "s4.1"];
            second = ["s6.4"; "s7"; "s9.95"];
            t.verifyEqual(R.Audit.ScanID(R.Audit.SampleID == "a"), first);
            t.verifyEqual(R.Audit.ScanID(R.Audit.SampleID == "b"), second);
            t.verifyEqual(R.Averaged, [9.7; 23.35] / 3, "mean of scan times", AbsTol=1e-12);
            t.verifyEqual(R.Settings.Clock, "numeric");

            sd = s; sd.ScanTime = seconds(times);
            ad = a; ad.SampleTime = seconds([4; 8]);
            D = patworks.monitoring.alignMeasurements(sd, ad, seconds(4));
            t.verifyEqual(D.Audit.ScanID, R.Audit.ScanID);
            t.verifyEqual(D.Matched.WindowStart, seconds([2; 6]));
            t.verifyEqual(D.Settings.Clock, "duration");

            base = datetime(2026, 3, 1, 8, 0, 0);
            st = s; st.ScanTime = base + seconds(times);
            at = a; at.SampleTime = base + seconds([4; 8]);
            T = patworks.monitoring.alignMeasurements(st, at, 4);
            t.verifyEqual(T.Audit.ScanID, R.Audit.ScanID);
            t.verifyEqual(seconds(T.Matched.WindowEnd - base), [6; 10], "window end", AbsTol=1e-9);
            t.verifyEqual(T.Settings.Clock, "datetime");

            % Numeric minutes with a duration window and lag.
            M = patworks.monitoring.alignMeasurements(s, sampleTable("r", ["a"; "b"], [5; 9]), ...
                minutes(4), Lag=minutes(1), TimeUnit="minutes");
            t.verifyEqual(M.Audit.ScanID, R.Audit.ScanID);
            t.verifyEqual(M.Settings.Lag, 1);
            t.verifyEqual(M.Settings.Window, 4);
        end

        function reversedClockAndDuplicatedTimestampsAreNamedErrors(t)
            dup = table(["r"; "r"; "r"], ["x"; "y"; "z"], [0; 5; 5], ...
                'VariableNames', {'RunID', 'ScanID', 'ScanTime'});
            a = sampleTable("r", "a", 3);
            t.verifyError(@() patworks.monitoring.alignMeasurements(dup, a, 2), ...
                'patworks:monitoring:AlignDuplicateTime');
            % The same time in two runs is not a duplicate.
            twoRuns = table(["r"; "q"], ["x"; "y"], [5; 5], ...
                'VariableNames', {'RunID', 'ScanID', 'ScanTime'});
            R = patworks.monitoring.alignMeasurements(twoRuns, sampleTable("r", "a", 5), 2);
            t.verifyEqual(R.Audit.ScanID, "x");

            reversed = table(["r"; "r"; "r"], ["x"; "y"; "z"], [0; 10; 5], [1; 2; 3], ...
                'VariableNames', {'RunID', 'ScanID', 'ScanTime', 'Sequence'});
            t.verifyError(@() patworks.monitoring.alignMeasurements(reversed, a, 2), ...
                'patworks:monitoring:AlignReversedClock');
            % Without Sequence the rows are ordered by time (documented).
            R = patworks.monitoring.alignMeasurements(removevars(reversed, 'Sequence'), ...
                sampleTable("r", "a", 5), 2);
            t.verifyEqual(R.Audit.ScanID, "z");

            gap = table(["r"; "r"], ["x"; "y"], [0; NaN], 'VariableNames', {'RunID', 'ScanID', 'ScanTime'});
            t.verifyError(@() patworks.monitoring.alignMeasurements(gap, a, 2), ...
                'patworks:monitoring:AlignClock');
            sameID = table(["r"; "r"], ["x"; "x"], [0; 1], 'VariableNames', {'RunID', 'ScanID', 'ScanTime'});
            t.verifyError(@() patworks.monitoring.alignMeasurements(sameID, a, 2), ...
                'patworks:monitoring:AlignID');
            mixed = a; mixed.SampleTime = seconds(3);
            t.verifyError(@() patworks.monitoring.alignMeasurements(twoRuns, mixed, 2), ...
                'patworks:monitoring:AlignClock');
            backwards = twoRuns;
            backwards.ExposureStart = [5; 4];
            backwards.ExposureEnd = [5; 5];
            t.verifyError(@() patworks.monitoring.alignMeasurements(backwards, a, 2), ...
                'patworks:monitoring:AlignExposure');
        end

        function unequalExposuresGiveOverlapWeights(t)
            % Window [60, 70) (sample 100 s, lag 35 s, width 10 s).
            %   e0 [52,60): touches the start, overlap 0, not a member
            %   e1 [59,61): overlap 1;  e2 [62,63): 1;  e3 [65,72): 5
            %   e4 [72,80): no overlap
            s = table(repmat("r", 5, 1), ["e0"; "e1"; "e2"; "e3"; "e4"], [60; 61; 63; 72; 80], ...
                [52; 59; 62; 65; 72], [60; 61; 63; 72; 80], ...
                'VariableNames', {'RunID', 'ScanID', 'ScanTime', 'ExposureStart', 'ExposureEnd'});
            v = [10; 20; 30; 40; 50];
            a = sampleTable("r", "a", 100);
            O = patworks.monitoring.alignMeasurements(s, a, 10, Lag=35, ...
                Aggregation="overlap", Values=v);
            t.verifyEqual(O.Audit.ScanID, ["e1"; "e2"; "e3"]);
            t.verifyEqual(O.Audit.Overlap, [1; 1; 5]);
            t.verifyEqual(O.Audit.Weight, [1; 1; 5] / 7, "overlap weights", AbsTol=1e-15);
            t.verifyEqual(O.Audit.ExposureStart, [59; 62; 65]);
            t.verifyEqual(O.Matched.Coverage, 0.7, "(1+1+5)/10", AbsTol=1e-15);
            t.verifyEqual(O.Averaged, 250 / 7, "(20+30+5*40)/7", AbsTol=1e-12);
            M = patworks.monitoring.alignMeasurements(s, a, 10, Lag=35, Values=v);
            t.verifyEqual(M.Audit.ScanID, ["e1"; "e2"; "e3"]);
            t.verifyEqual(M.Audit.Weight, [1; 1; 1] / 3, "equal weights", AbsTol=1e-15);
            t.verifyEqual(M.Averaged, 30, "(20+30+40)/3", AbsTol=1e-12);
            t.verifyEqual(M.Matched.Coverage, 0.7, "coverage does not depend on weights", AbsTol=1e-15);
            % Coverage 0.7 below MinCoverage 0.8 is flagged, not dropped.
            F = patworks.monitoring.alignMeasurements(s, a, 10, Lag=35, MinCoverage=0.8);
            t.verifyFalse(F.Matched.Adequate);
            t.verifyEqual(F.Matched.Status, "inadequate support");
            t.verifyEqual(F.Matched.Reason, "coverage below MinCoverage");
            t.verifyEqual(F.Matched.NumScans, 3);
        end

        function gapsExclusionsAndUnmatchedSamplesHaveReasons(t)
            times = [(0:20).'; (50:70).'];
            s = pointScans("r", times, "s");
            s.Excluded = s.ScanTime == 58;
            a = sampleTable(["r"; "r"; "r"; "r"; "r"; "r"; "r"; "q"], ...
                ["gap"; "thin"; "before"; "after"; "edge"; "ok"; "nan"; "elsewhere"], ...
                [35; 25; -10; 100; 3; 60; NaN; 10]);
            R = patworks.monitoring.alignMeasurements(s, a, 10, MinScans=3);
            m = R.Matched;
            t.verifyEqual(m.Status, ["unmatched"; "inadequate support"; "unmatched"; "unmatched"; ...
                "inadequate support"; "matched"; "unmatched"; "unmatched"]);
            t.verifyEqual(m.Reason, ["no scans in window (gap)"; "fewer scans than MinScans"; ...
                "window before the run's scans"; "window after the run's scans"; ...
                "window extends beyond the run's scans"; ""; "missing sample time"; "run has no scans"]);
            % [20,30): scan 20; [-2,8): scans 0..7; [55,65): 10 scans, 58 excluded
            t.verifyEqual(m.NumScans, [0; 1; 0; 0; 8; 9; 0; 0]);
            t.verifyEqual(m.Adequate, [false; false; false; false; false; true; false; false]);
            ok = R.Audit(R.Audit.SampleID == "ok", :);
            t.verifyEqual(height(ok), 10);
            t.verifyEqual(ok.ScanID(~ok.Included), "s58");
            t.verifyEqual(ok.Note(~ok.Included), "excluded scan");
            t.verifyEqual(ok.Weight(~ok.Included), 0);
            t.verifyEqual(ok.Weight(ok.Included), repmat(1/9, 9, 1), "1/9 each", AbsTol=1e-15);
            gap = R.Audit(R.Audit.SampleID == "gap", :);
            t.verifyEqual(height(gap), 1);
            t.verifyTrue(ismissing(gap.ScanID));
            t.verifyEqual(gap.Note, "no scans in window (gap)");
            t.verifyFalse(gap.Included);
            t.verifyTrue(isnan(gap.Weight));
            t.verifyEqual(nnz(R.Weights(6, :)), 9);
            t.verifyEqual(nnz(R.Weights([1 3 4 7 8], :)), 0);
        end

        function unavailableReferencesStayOutOfEarlierPredictions(t)
            s = pointScans("r", (0:10:300).', "s");
            a = sampleTable("r", ["a1"; "a2"; "a3"; "a4"], [100; 150; 160; 200]);
            a.AvailableTime = [180; NaN; 170; 200];
            a.Role = ["calibration"; "calibration"; "evaluation"; "calibration"];
            a.Value = [1; 2; 3; 4];
            when = table(repmat("r", 5, 1), [120; 180; 181; 200; 201], 'VariableNames', {'RunID', 'Time'});
            R = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true, PredictionTimes=when);
            % a1: scans 90, 100, result at 180 -> UsableFrom 180
            % a4: scans 190, 200, result at 200 -> UsableFrom 200
            % Usable only when UsableFrom < t (strictly earlier), as in
            % replayReferenceRun: the ties at 180 s and 200 s are pending.
            t.verifyEqual(R.Matched.UsableFrom, [180; NaN; NaN; 200]);
            t.verifyEqual(R.Matched.UpdateStatus, ["usable"; "unknown availability"; ...
                "evaluation only"; "usable"]);
            v = R.Availability;
            t.verifyEqual(v.NumAvailable, [0; 0; 1; 1; 2]);
            t.verifyEmpty(v.AvailableSampleIDs{1});
            t.verifyEmpty(v.AvailableSampleIDs{2}, "a result at 180 s is not usable at 180 s");
            t.verifyEqual(v.AvailableSampleIDs{3}, "a1");
            t.verifyEqual(v.AvailableSampleIDs{4}, "a1", "a4 ties at 200 s");
            t.verifyEqual(v.AvailableSampleIDs{5}, ["a1"; "a4"]);
            % Sampled at 100 s, reported at 180 s: pending at 120 s and 180 s.
            t.verifyEqual(v.PendingSampleIDs{1}, "a1");
            t.verifyEqual(v.PendingSampleIDs{2}, ["a1"; "a2"]);
            t.verifyEqual(v.PendingSampleIDs{3}, "a2");
            t.verifyEqual(v.PendingSampleIDs{4}, ["a2"; "a4"]);
            t.verifyEqual(v.PendingSampleIDs{5}, "a2");
            t.verifyEqual(v.NumPending, [1; 2; 1; 2; 1]);
            t.verifyTrue(all(ismissing(v.LatestSampleID(1:2))));
            % Review finding: a calibration sample that can never update
            % (here unmatched: taken at -100 s, before the first scan, so no
            % scans fall in [-110, -90)) is not pending, although it was
            % taken before every prediction time.
            far = sampleTable("r", "a5", -100);
            far.AvailableTime = -90;
            far.Role = "calibration";
            far.Value = 5;
            R = patworks.monitoring.alignMeasurements(s, [a; far], 20, Causal=true, PredictionTimes=when);
            t.verifyEqual(R.Matched.UpdateStatus(5), "unmatched");
            t.verifyEqual(R.Availability.NumPending, [1; 2; 1; 2; 1]);
            t.verifyEqual(v.LatestSampleID(3:5), ["a1"; "a1"; "a4"]);
            t.verifyEqual(v.LatestValue, [NaN; NaN; 1; 1; 4]);
            t.verifyTrue(all(ismissing(v.ScanID)));
            % Default prediction times: every scan. The scan at 180 s
            % does not see the result reported at 180 s; the next one does.
            D = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true);
            t.verifyEqual(height(D.Availability), 31);
            t.verifyEqual(D.Availability.ScanID(1:2), ["s0"; "s10"]);
            t.verifyEqual(D.Availability.NumAvailable(D.Availability.Time == 180), 0);
            t.verifyEqual(D.Availability.NumAvailable(D.Availability.Time == 190), 1);

            % Sensor downstream (Lag -30 s): the sample at 100 s is seen at
            % [120, 140); the result at 105 s waits for scan 130 and is
            % first usable after it.
            b = sampleTable("r", "b1", 100);
            b.AvailableTime = 105;
            B = patworks.monitoring.alignMeasurements(s, b, 20, Lag=-30, Causal=true);
            t.verifyEqual(B.Matched.CorrectedTime, 130);
            t.verifyEqual(B.Matched.UsableFrom, 130);
            byTime = B.Availability;
            t.verifyEqual(byTime.NumAvailable(byTime.Time == 130), 0);
            t.verifyEqual(byTime.NumAvailable(byTime.Time == 140), 1);
        end

        function changingFutureAssaysLeavesEarlierCausalOutputsUnchanged(t)
            s = pointScans("r", (0:10:400).', "s");
            a = sampleTable("r", ["a1"; "a2"; "a3"; "a4"; "a5"], [100; 150; 220; 300; 350]);
            a.AvailableTime = [180; 230; 260; 310; 400];
            a.Value = [1; 2; 3; 4; 5];
            before = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true, Values=s.ScanTime);
            cutoff = 200;
            future = a.SampleTime > cutoff;
            changed = a;
            changed.Value(future) = -7 * changed.Value(future);
            changed.SampleTime(future) = changed.SampleTime(future) + 5;
            changed.AvailableTime(future) = changed.AvailableTime(future) + 50;
            extra = sampleTable("r", "a6", 205);
            extra.AvailableTime = 206;
            extra.Value = 99;
            changed = [changed; extra];
            after = patworks.monitoring.alignMeasurements(s, changed, 20, Causal=true, Values=s.ScanTime);
            early = before.Availability.Time <= cutoff;
            t.verifyEqual(nnz(early), 21);
            t.verifyTrue(isequaln(before.Availability(early, :), after.Availability(early, :)), ...
                "Availability up to the cutoff changed");
            earlier = find(~future);
            t.verifyTrue(isequaln(before.Matched(earlier, :), after.Matched(earlier, :)), ...
                "Matched rows of earlier samples changed");
            t.verifyTrue(isequaln(before.Averaged(earlier, :), after.Averaged(earlier, :)));
            % Up to 200 s only a1 (usable from 180) is available; a2 is pending.
            last = before.Availability(before.Availability.Time == cutoff, :);
            t.verifyEqual(last.AvailableSampleIDs{1}, "a1");
            t.verifyEqual(last.PendingSampleIDs{1}, "a2");
            t.verifyEqual(last.LatestValue, 1);
        end

        function availabilityMatchesASortPerPredictionTime(t)
            % The calibration samples are sorted once. Here every prediction
            % time filters and sorts on its own, from the documented rules.
            s = [pointScans("r1", (0:10:400).', "s"); pointScans("r2", (5:10:405).', "s"); ...
                pointScans("r3", (0:20:400).', "s")];
            a = sampleTable( ...
                ["r1"; "r2"; "r1"; "r1"; "r2"; "r1"; "r1"; "r2"; "r1"; "r3"; "r1"; "r2"; "r1"], ...
                ["c"; "c"; "b"; "a"; "a"; "f"; "d"; "b"; "e"; "a"; "early"; "x"; "nan"], ...
                [100; 200; 100; 100; 200; 60; 250; 90; 150; 300; -100; 150; NaN]);
            a.AvailableTime = [180; 210; 120; 230; 260; 390; 255; NaN; 160; 320; -90; 170; 300];
            a.Role = repmat("calibration", 13, 1);
            a.Role(9) = "evaluation";
            a.Value = (1:13).';
            when = table(["r1"; "r2"; "r3"; "r4"; "r1"; "r1"], [180; 260; 321; 300; 181; 1000], ...
                'VariableNames', {'RunID', 'Time'});
            everyScan = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true);
            given = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true, PredictionTimes=when);
            t.verifyEqual(height(everyScan.Availability), 41 + 41 + 21);
            verifySortedPerTime(t, everyScan);
            verifySortedPerTime(t, given);
            % By hand at 1000 s in run r1: f (60 s), then a, b and c tied at
            % 100 s, then d; e is for evaluation, "early" is unmatched and
            % "nan" has no sample time. The latest is d, row 7.
            t.verifyEqual(given.Availability.AvailableSampleIDs{6}, ["f"; "a"; "b"; "c"; "d"]);
            t.verifyEqual(given.Availability.LatestSampleID(6), "d");
            t.verifyEqual(given.Availability.LatestValue(6), 7);
            % At 180 s only b is known; c is reported at 180 s exactly.
            t.verifyEqual(given.Availability.AvailableSampleIDs{1}, "b");
            t.verifyEqual(given.Availability.PendingSampleIDs{1}, ["f"; "a"; "c"]);
            t.verifyEqual(given.Availability.AvailableSampleIDs{5}, ["b"; "c"]);
            % Run r2 at 260 s: a is reported at 260 s and b never.
            t.verifyEqual(given.Availability.AvailableSampleIDs{2}, ["x"; "c"]);
            t.verifyEqual(given.Availability.PendingSampleIDs{2}, ["b"; "a"]);
            t.verifyEqual(given.Availability.AvailableSampleIDs{3}, "a");
            t.verifyEqual(given.Availability.NumAvailable(4), 0, "a run without samples");
        end

        function listsAreColumnsWithOneOrNoCalibrationSample(t)
            % A scalar indexed by a false mask is 0-by-0, which verifyEmpty
            % accepts; the lists are 0-by-1 strings for any number of samples.
            s = pointScans("r", (0:10:300).', "s");
            a = sampleTable("r", "a1", 100);
            a.AvailableTime = 180;
            a.Role = "calibration";
            a.Value = 4;
            when = table(repmat("r", 3, 1), [50; 120; 190], 'VariableNames', {'RunID', 'Time'});
            R = patworks.monitoring.alignMeasurements(s, a, 20, Causal=true, PredictionTimes=when);
            v = R.Availability;
            t.verifyEqual(cellfun(@(c) size(c, 1), v.AvailableSampleIDs), [0; 0; 1]);
            t.verifyEqual(cellfun(@(c) size(c, 1), v.PendingSampleIDs), [0; 1; 0]);
            t.verifyEqual(v.LatestValue, [NaN; NaN; 4]);
            none = a;
            none.Role = "evaluation";
            N = patworks.monitoring.alignMeasurements(s, none, 20, Causal=true, PredictionTimes=when);
            t.verifyEqual(N.Availability.NumAvailable, zeros(3, 1));
            t.verifyEqual(N.Availability.NumPending, zeros(3, 1));
            t.verifyTrue(all(ismissing(N.Availability.LatestSampleID)));
            for result = {R, N}
                lists = [result{1}.Availability.AvailableSampleIDs; result{1}.Availability.PendingSampleIDs];
                for k = 1:numel(lists)
                    t.verifyTrue(isstring(lists{k}));
                    t.verifyEqual(size(lists{k}, 2), 1, "list " + k + " is not a column");
                end
                verifySortedPerTime(t, result{1});
            end
        end

        function runsWithOverlappingLocalTimesNeverCrossMatch(t)
            s = [pointScans("A", (0:20).', "A-"); pointScans("B", (0.5:1:20.5).', "B-")];
            v = [ones(21, 1); 100 * ones(21, 1)];
            a = sampleTable(["A"; "B"; "C"], ["x"; "x"; "x"], [10; 10; 10]);
            R = patworks.monitoring.alignMeasurements(s, a, 4, Values=v);
            % [8, 12): A has 8, 9, 10, 11; B has 8.5, 9.5, 10.5, 11.5.
            t.verifyEqual(R.Audit.ScanID(R.Audit.RunID == "A" & R.Audit.SampleID == "x"), ...
                ["A-8"; "A-9"; "A-10"; "A-11"]);
            t.verifyEqual(R.Audit.ScanID(R.Audit.RunID == "B" & R.Audit.SampleID == "x"), ...
                ["B-8.5"; "B-9.5"; "B-10.5"; "B-11.5"]);
            t.verifyEqual(R.Averaged, [1; 100; NaN], "no cross-run mixing", AbsTol=1e-12);
            t.verifyEqual(nnz(R.Weights(1, 22:42)), 0);
            t.verifyEqual(nnz(R.Weights(2, 1:21)), 0);
            t.verifyEqual(R.Matched.Reason(3), "run has no scans");
        end

        function rowPermutationPreservesContributorIdentities(t)
            [s, a, v] = exposureFixture();
            R = patworks.monitoring.alignMeasurements(s, a, 8, Lag=5, ...
                Aggregation="overlap", Values=v, MinScans=2);
            n = height(s);
            cp = [2:2:n, 1:2:n];
            cp = cp(end:-1:1);
            sp = [3; 1; 5; 2; 4];
            P = patworks.monitoring.alignMeasurements(s(cp, :), a(sp, :), 8, Lag=5, ...
                Aggregation="overlap", Values=v(cp, :), MinScans=2);
            keep = ["RunID", "SampleID", "ScanID", "Included", "Weight", "Overlap", "Coverage", "Note"];
            for k = 1:height(a)
                id = a.SampleID(k);
                t.verifyTrue(isequaln(R.Audit(R.Audit.SampleID == id, keep), ...
                    P.Audit(P.Audit.SampleID == id, keep)), "contributors of " + id);
            end
            t.verifyTrue(isequaln(P.Matched, R.Matched(sp, :)));
            t.verifyTrue(isequaln(P.Averaged, R.Averaged(sp, :)));
            t.verifyEqual(P.Weights, R.Weights(sp, cp));
            t.verifyEqual(P.Audit.ScanRow, cpIndex(cp, P.Audit.ScanID, s.ScanID));
            t.verifyGreaterThan(nnz(R.Weights), 4);
        end

        function invalidSettingsAreNamedErrors(t)
            s = pointScans("r", (0:10).', "s");
            a = sampleTable("r", "a", 5);
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'Aggregation', "overlap"), ...
                'patworks:monitoring:AlignExposure');
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'MinCoverage', 0.5), ...
                'patworks:monitoring:AlignExposure');
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'Causal', true), ...
                'patworks:monitoring:AlignColumns');
            when = table("r", 3, 'VariableNames', {'RunID', 'Time'});
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'PredictionTimes', when), ...
                'patworks:monitoring:AlignCausal');
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'Values', ones(3, 2)), ...
                'patworks:monitoring:AlignValues');
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 0), ...
                'patworks:monitoring:AlignWindow');
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, a, 2, 'Lag', NaN), ...
                'patworks:monitoring:AlignWindow');
            late = a; late.AvailableTime = 4;
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, late, 2), ...
                'patworks:monitoring:AlignClock');
            badRole = a; badRole.Role = "training";
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, badRole, 2), ...
                'patworks:monitoring:AlignRole');
            clash = a; clash.Status = "x";
            t.verifyError(@() patworks.monitoring.alignMeasurements(s, clash, 2), ...
                'patworks:monitoring:AlignColumns');
            t.verifyError(@() patworks.monitoring.alignMeasurements(removevars(s, 'ScanID'), a, 2), ...
                'patworks:monitoring:AlignColumns');
        end

        function movingBlockSDCountsScansNotTime(t)
            % The limitation documented in docs/MONITORING.md: blocks are
            % consecutive rows, so a block spans the 98 s gap.
            stamps = [0 1 2 100 101 102 103].';
            x = ones(7, 1);
            r = patworks.monitoring.movingBlockSD(x, BlockSize=3, Threshold=0.1, ...
                Consecutive=2, Time=stamps);
            t.verifyEqual(r.EndPoint, 4);
            t.verifyEqual(r.EndPointTime, 100);
            restarted = patworks.monitoring.movingBlockSD(x(4:7), BlockSize=3, Threshold=0.1, ...
                Consecutive=2, Time=stamps(4:7));
            t.verifyEqual(restarted.EndPointTime, 103);
            % Time stamps are not checked.
            reversed = patworks.monitoring.movingBlockSD(x, BlockSize=3, Time=flipud(stamps));
            t.verifyEqual(reversed.Time, [101; 100; 2; 1; 0]);
        end

        function sampleColumnsAreKept(t)
            s = pointScans("r", (0:10).', "s");
            a = sampleTable("r", "a", 5);
            a.Value = 3.5;
            a.Operator = "JD";
            R = patworks.monitoring.alignMeasurements(s, a, 2);
            t.verifyEqual(R.Matched.Value, 3.5);
            t.verifyEqual(R.Matched.Operator, "JD");
            t.verifyEqual(R.Audit.ScanID, ["s4"; "s5"]);
            t.verifyEmpty(R.Averaged);
            t.verifyEqual(width(R.Availability), 0);
        end
    end
end

function s = pointScans(run, times, prefix)
    times = times(:);
    n = numel(times);
    s = table(repmat(string(run), n, 1), prefix + string(times), times, ...
        'VariableNames', {'RunID', 'ScanID', 'ScanTime'});
end

function a = sampleTable(run, id, times)
    id = string(id(:));
    run = string(run(:));
    if isscalar(run)
        run = repmat(run, numel(id), 1);
    end
    a = table(run, id, times(:), 'VariableNames', {'RunID', 'SampleID', 'SampleTime'});
end

function [s, a, v] = exposureFixture()
    % Two runs with irregular exposure lengths (1, 2 or 3 s every 3 s).
    startA = (0:3:60).';
    startB = (1:3:61).';
    lengths = mod((0:20).', 3) + 1;
    s = table([repmat("r1", 21, 1); repmat("r2", 21, 1)], ...
        ["r1-" + string(startA); "r2-" + string(startB)], ...
        [startA + lengths; startB + lengths], [startA; startB], [startA + lengths; startB + lengths], ...
        'VariableNames', {'RunID', 'ScanID', 'ScanTime', 'ExposureStart', 'ExposureEnd'});
    v = sin((1:42).') * [1 2];
    a = sampleTable(["r1"; "r1"; "r1"; "r2"; "r2"], ["a"; "b"; "c"; "d"; "e"], ...
        [20; 33; 47; 20; 40]);
end

function verifySortedPerTime(t, R)
    % Rebuild Availability from Matched, sorting once per prediction time.
    v = R.Availability;
    m = R.Matched;
    n = height(v);
    [available, pending] = deal(cell(n, 1));
    latest = strings(n, 1);
    latest(:) = missing;
    latestValue = nan(n, 1);
    never = ismember(m.UpdateStatus, ["unmatched", "inadequate support"]);
    for k = 1:n
        inRun = m.Role == "calibration" & m.RunID == v.RunID(k);
        known = inRun & m.UsableFrom < v.Time(k);
        taken = inRun & m.SampleTime <= v.Time(k) & ~known & ~never;
        sorted = byTimeThenID(m(known, :));
        available{k} = sorted.SampleID;
        if height(sorted) > 0
            latest(k) = sorted.SampleID(end);
            latestValue(k) = sorted.Value(end);
        end
        sorted = byTimeThenID(m(taken, :));
        pending{k} = sorted.SampleID;
    end
    t.verifyTrue(isequal(v.AvailableSampleIDs, available), "AvailableSampleIDs");
    t.verifyTrue(isequal(v.PendingSampleIDs, pending), "PendingSampleIDs");
    t.verifyEqual(v.NumAvailable, cellfun(@numel, available));
    t.verifyEqual(v.NumPending, cellfun(@numel, pending));
    t.verifyTrue(isequaln(v.LatestSampleID, latest), "LatestSampleID");
    t.verifyTrue(isequaln(v.LatestValue, latestValue), "LatestValue");
end

function sorted = byTimeThenID(rows)
    sorted = rows;
    if height(rows) > 1
        sorted = sortrows(rows, ["SampleTime", "SampleID"]);
    end
end

function rows = cpIndex(cp, ids, original)
    % Row of each audited scan in the permuted scan table.
    rows = nan(numel(ids), 1);
    for k = 1:numel(ids)
        rows(k) = find(original(cp) == ids(k));
    end
end

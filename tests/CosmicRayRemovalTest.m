classdef CosmicRayRemovalTest < matlab.unittest.TestCase
    %CosmicRayRemovalTest - patworks.preprocessing.removeCosmicRays across acquisitions
    %   Data and the UBS reference come from tests/fixtures/
    %   cosmic_ray_reference.json (make_cosmic_ray_fixture.py): Poisson draws
    %   (Gain 1, no read noise) of a synthetic Raman spectrum on 500 channels
    %   with a narrow band (FWHM 2.5 channels) at channel 420, and an
    %   independent NumPy search of the owner's UBS objective, checked on a
    %   dense grid. Spikes are injected here. Design:
    %   docs/design/COSMIC_RAY_REMOVAL.md.

    properties
        Ref
    end

    methods (TestClassSetup)
        function loadReference(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.Ref = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', ...
                'cosmic_ray_reference.json')));
        end
    end

    methods (Test)
        function ubsMatchesIndependentSearch(testCase)
            cases = testCase.Ref.UBS;
            for k = 1:numel(cases)
                c = cases(k);
                X = [row(c.A); row(c.B)];
                [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1], ...
                    Method="ubs", SigNu=c.SigNu);
                label = string(c.name);
                testCase.verifyEqual(info.Scale, [c.ScaleA; c.ScaleB], label, 'AbsTol', 1e-8);
                testCase.verifyEqual(info.Offset, [0; 0], label);
                testCase.verifyEqual(info.Flagged, logical([row(c.FlagA); row(c.FlagB)]), label);
                testCase.verifyEqual(info.Limit, [row(c.LimitA); row(c.LimitB)], label, 'RelTol', 1e-8);
                testCase.verifyEqual(Z, [row(c.CorrectedA); row(c.CorrectedB)], label, 'RelTol', 1e-8);
                testCase.verifyTrue(all(isnan(info.Score), 'all'), label);
            end
        end

        function ubsGainCounterexampleFlagsEveryChannel(testCase)
            % Handover counterexample: a clean 5 % gain change, no spike.
            X = [repmat(10500, 1, 50); repmat(10000, 1, 50)];
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1], Method="ubs", SigNu=25);
            testCase.verifyEqual(info.Scale(1), 1);
            testCase.verifyEqual(info.Limit(1, :), repmat(10000 + 3.5 * sqrt(10025), 1, 50), ...
                'AbsTol', 1e-9);
            testCase.verifyEqual(10000 + 3.5 * sqrt(10025), 10350.437226903763, 'AbsTol', 1e-9);
            testCase.verifyTrue(all(info.Flagged(1, :)));
            testCase.verifyFalse(any(info.Flagged(2, :)));
            testCase.verifyEqual(Z(1, :), repmat(10000, 1, 50));
            % The pair method scales instead and replaces nothing.
            [Zp, pair] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyEqual(pair.Scale, [1.05; 1 / 1.05], 'AbsTol', 1e-12);
            testCase.verifyFalse(any(pair.Flagged(:) | pair.Review(:)));
            testCase.verifyEqual(Zp, X);
        end

        function ubsGainScalesTheShotNoiseTerm(testCase)
            % upper = cB + 3.5*sqrt(Gain*min(A, cB) + SigNu); the scale c
            % does not depend on the noise terms.
            c = testCase.Ref.UBS(1);
            A = row(c.A);
            B = row(c.B);
            [~, unit] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ...
                Method="ubs", SigNu=c.SigNu);
            [~, explicit] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ...
                Method="ubs", SigNu=c.SigNu, Gain=1);
            testCase.verifyTrue(isequal(explicit.Limit, unit.Limit));
            testCase.verifyTrue(isequal(explicit.Flagged, unit.Flagged));
            [Z, info] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ...
                Method="ubs", SigNu=c.SigNu, Gain=2.5);
            testCase.verifyEqual(info.Scale, unit.Scale);
            testCase.verifyEqual(info.Scale(1), c.ScaleA, AbsTol=1e-8);
            cB = info.Scale(1) * B;
            upper = cB + 3.5 * sqrt(2.5 * min(A, cB) + c.SigNu);
            testCase.verifyEqual(info.Limit(1, :), upper, RelTol=1e-10);
            testCase.verifyEqual(info.Flagged(1, :), A > upper);
            testCase.verifyEqual(Z(1, info.Flagged(1, :)), cB(info.Flagged(1, :)), RelTol=1e-12);
            testCase.verifyEqual(info.Thresholds.Gain, 2.5);
            % Hand calculation: the clean 5 % gain change of the handover is
            % flagged with Gain 1 (limit 10350.44) but not with Gain 2.5:
            % 10000 + 3.5*sqrt(2.5*10000 + 25) = 10553.68 > 10500.
            X = [repmat(10500, 1, 50); repmat(10000, 1, 50)];
            [Zg, gained] = patworks.preprocessing.removeCosmicRays(X, [1 1], ...
                Method="ubs", SigNu=25, Gain=2.5);
            testCase.verifyEqual(gained.Scale(1), 1);
            testCase.verifyEqual(gained.Limit(1, :), repmat(10000 + 3.5 * sqrt(25025), 1, 50), ...
                AbsTol=1e-9);
            testCase.verifyEqual(10000 + 3.5 * sqrt(25025), 10553.675220684, AbsTol=1e-6);
            testCase.verifyFalse(any(gained.Flagged(1, :)));
            testCase.verifyEqual(Zg(1, :), X(1, :));
        end

        function readNoiseOptionsAreOneTerm(testCase)
            % ReadVariance, ReadNoise^2 and SigNu are the same term for
            % every method; at most one may be given.
            f = @patworks.preprocessing.removeCosmicRays;
            X = repmat(1000, 2, 40);
            X(1, 10) = 1500;
            [~, byVariance] = f(X, [1 1], Gain=2, ReadVariance=100);
            [~, bySD] = f(X, [1 1], Gain=2, ReadNoise=10);
            [~, bySigNu] = f(X, [1 1], Gain=2, SigNu=100);
            testCase.verifyEqual(byVariance.Limit(1, :), repmat(1000 + 5 * sqrt(4200), 1, 40), ...
                RelTol=1e-12);
            testCase.verifyTrue(isequal(bySD.Limit, byVariance.Limit));
            testCase.verifyTrue(isequal(bySigNu.Limit, byVariance.Limit));
            testCase.verifyEqual([byVariance.Thresholds.ReadVariance, byVariance.Thresholds.ReadNoise, ...
                byVariance.Thresholds.SigNu], [100 10 100]);
            testCase.verifyEqual(byVariance.Thresholds.NoiseSource, "options");
            [~, ubsVariance] = f(X, [1 1], Method="ubs", ReadVariance=25);
            [~, ubsSigNu] = f(X, [1 1], Method="ubs", SigNu=25);
            testCase.verifyTrue(isequal(ubsVariance.Limit, ubsSigNu.Limit));
            testCase.verifyError(@() f(X, [1 1], 'ReadNoise', 10, 'SigNu', 100), ...
                'patworks:preprocessing:CosmicRayNoiseConflict');
            testCase.verifyError(@() f(X, [1 1], 'ReadVariance', 100, 'ReadNoise', 10), ...
                'patworks:preprocessing:CosmicRayNoiseConflict');
        end

        function noiseModelSetsGainAndReadVariance(testCase)
            f = @patworks.preprocessing.removeCosmicRays;
            X = repmat(1000, 2, 40);
            X(1, 10) = 1500;
            model = struct('Method', "photonTransfer", 'Gain', 2, 'ReadVariance', 100);
            [Z, fromModel] = f(X, [1 1], NoiseModel=model);
            [Zo, fromOptions] = f(X, [1 1], Gain=2, ReadVariance=100);
            testCase.verifyTrue(isequal(fromModel.Limit, fromOptions.Limit));
            testCase.verifyTrue(isequal(Z, Zo));
            testCase.verifyEqual(fromModel.Thresholds.NoiseSource, "NoiseModel (photonTransfer)");
            % A darks-only model (Gain NaN) sets the read term; Gain may be given.
            darks = struct('Method', "darks", 'Gain', NaN, 'ReadVariance', 100);
            [~, mixed] = f(X, [1 1], NoiseModel=darks, Gain=2);
            testCase.verifyTrue(isequal(mixed.Limit, fromOptions.Limit));
            [~, unitGain] = f(X, [1 1], NoiseModel=darks);
            testCase.verifyEqual(unitGain.Thresholds.Gain, 1);
            testCase.verifyEqual(unitGain.Thresholds.ReadVariance, 100);
            % Conflicts and invalid models.
            testCase.verifyError(@() f(X, [1 1], 'NoiseModel', model, 'Gain', 2), ...
                'patworks:preprocessing:CosmicRayNoiseConflict');
            testCase.verifyError(@() f(X, [1 1], 'NoiseModel', darks, 'ReadNoise', 10), ...
                'patworks:preprocessing:CosmicRayNoiseConflict');
            testCase.verifyError(@() f(X, [1 1], 'NoiseModel', struct('Gain', 2)), ...
                'patworks:preprocessing:CosmicRayNoiseModel');
            negative = struct('Gain', 2, 'ReadVariance', -5);
            testCase.verifyError(@() f(X, [1 1], 'NoiseModel', negative), ...
                'patworks:preprocessing:CosmicRayNoiseModel');
            testCase.verifyError(@() f(X, [1 1], 'NoiseModel', struct('Gain', 0, 'ReadVariance', 1)), ...
                'patworks:preprocessing:CosmicRayNoiseModel');
        end

        function defaultScanOrderFollowsRows(testCase)
            % Rows 9 and 10 form a pair: with default ScanIDs row 9 is A
            % (text order would put "10" first).
            [A, B] = testCase.spikyPair();
            clean = testCase.Ref.Pair;
            X = [repmat(clean, 4, 1); A; B];
            groups = [1 1 2 2 3 3 4 4 5 5];
            [~, alone] = patworks.preprocessing.removeCosmicRays([A; B], [1 1]);
            for method = ["pair", "ubs"]
                [~, info] = patworks.preprocessing.removeCosmicRays(X, groups, Method=method);
                events = info.Events(info.Events.Group == "5", :);
                testCase.verifyEqual(events.OriginalRow(1), 9, method);
                testCase.verifyTrue(issorted(events.OriginalRow), method);
                testCase.verifyEqual(info.Scans.ScanID(9:10), ["9"; "10"], method);
            end
            [~, info] = patworks.preprocessing.removeCosmicRays(X, groups);
            events = info.Events(info.Events.Group == "5", :);
            testCase.verifyEqual(events.OriginalRow, [9; 9; 10; 10; 10]);
            testCase.verifyEqual(events.FirstChannel, [120; 340; 1; 200; 500]);
            testCase.verifyEqual(info.Scale(9:10), alone.Scale);
            testCase.verifyEqual(info.Limit(9:10, :), alone.Limit);
            % Numeric IDs order by value, text IDs as text.
            [~, numeric] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ScanIDs=[10 9]);
            testCase.verifyEqual(numeric.Events.OriginalRow(1), 2);
            [~, text] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ScanIDs=["10"; "9"]);
            testCase.verifyEqual(text.Events.OriginalRow(1), 1);
        end

        function pairRepairsInjectedSpikes(testCase)
            [A, B] = testCase.spikyPair();
            X = [A; B];
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, ["s1"; "s1"]);
            testCase.verifyEqual(find(info.Replaced(1, :)), [119:121, 339:343]);
            testCase.verifyEqual(find(info.Replaced(2, :)), [1 2 199:201 499 500]);
            testCase.verifyFalse(any(info.Review(:)));
            testCase.verifyEqual(info.Events.FirstChannel, [120; 340; 1; 200; 500]);
            testCase.verifyEqual(info.Events.Width, [1; 3; 1; 1; 1]);
            testCase.verifyEqual(info.Events.Action, repmat("replaced", 5, 1));
            % Unflagged data exactly unchanged, the input kept.
            testCase.verifyEqual(Z(~info.Replaced), X(~info.Replaced));
            testCase.verifyEqual(info.Original, X);
            testCase.verifyEqual(info.Corrected, Z);
            % Repaired values within noise of the clean expected counts.
            expected = testCase.Ref.PairGains .* row(testCase.Ref.Mean);
            deviation = abs(Z - expected) ./ sqrt(2 * expected);
            testCase.verifyLessThan(max(deviation(info.Replaced)), 5);
            testCase.verifyEqual(info.Donor(1, info.Replaced(1, :)), repmat(2, 1, 8));
            testCase.verifyEqual(info.Donor(2, info.Replaced(2, :)), ones(1, 7));
            testCase.verifyEqual(info.Changes.Original, X(sub2ind(size(X), ...
                info.Changes.OriginalRow, info.Changes.Channel)));
            testCase.verifyEqual(info.Changes.Replacement, Z(sub2ind(size(X), ...
                info.Changes.OriginalRow, info.Changes.Channel)));
            testCase.verifyEqual(info.Scans.Disposition, ["corrected"; "corrected"]);
            % Model noise matches the Poisson draws.
            testCase.verifyGreaterThan(info.Scans.NoiseRatio, [0.8; 0.8]);
            testCase.verifyLessThan(info.Scans.NoiseRatio, [1.25; 1.25]);
        end

        function pairLimitHasClosedForm(testCase)
            % Equal constant rows: c = 1, o = 0, both noises at level 1000.
            X = repmat(1000, 2, 40);
            X(1, 10) = 1500;
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyEqual(info.Scale, [1; 1], 'AbsTol', 1e-12);
            testCase.verifyEqual(info.Offset, [0; 0], 'AbsTol', 1e-9);
            testCase.verifyEqual(info.Limit(1, :), repmat(1000 + 5 * sqrt(2000), 1, 40), 'RelTol', 1e-12);
            testCase.verifyEqual(info.Score(1, 10), 500 / sqrt(2000), 'RelTol', 1e-12);
            testCase.verifyEqual(find(info.Replaced(1, :)), 9:11);
            testCase.verifyEqual(Z, repmat(1000, 2, 40), 'AbsTol', 1e-9);
            % Gain 2 counts per electron and 10 counts read noise:
            % variance 2*1000 + 10^2 for each acquisition.
            [~, info] = patworks.preprocessing.removeCosmicRays(X, [1 1], Gain=2, ReadNoise=10);
            testCase.verifyEqual(info.Limit(1, :), repmat(1000 + 5 * sqrt(4200), 1, 40), 'RelTol', 1e-12);
        end

        function pairReversalIsSymmetric(testCase)
            [A, B] = testCase.spikyPair();
            [Z1, one] = patworks.preprocessing.removeCosmicRays([A; B], [1 1]);
            [Z2, two] = patworks.preprocessing.removeCosmicRays([B; A], [1 1]);
            testCase.verifyEqual(Z2, flipud(Z1), 'RelTol', 1e-10);
            testCase.verifyEqual(two.Replaced, flipud(one.Replaced));
            testCase.verifyEqual(two.Review, flipud(one.Review));
            testCase.verifyEqual(two.Scale, flipud(one.Scale), 'RelTol', 1e-10);
            testCase.verifyEqual(two.Score, flipud(one.Score), 'AbsTol', 1e-8);
            testCase.verifyEqual(two.Donor, flipud(3 - one.Donor) .* flipud(one.Donor > 0));
        end

        function rowPermutationWithIDsGivesIdenticalResults(testCase)
            [A, B] = testCase.spikyPair();
            X = [A; B; testCase.spikyReplicates()];
            groups = ["pair"; "pair"; "rep"; "rep"; "rep"];
            ids = ["a"; "b"; "c"; "d"; "e"];
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, groups, ScanIDs=ids);
            order = [4 1 5 3 2];
            [Zp, permuted] = patworks.preprocessing.removeCosmicRays(X(order, :), groups(order), ...
                ScanIDs=ids(order));
            testCase.verifyEqual(Zp, Z(order, :));
            testCase.verifyEqual(permuted.Flagged, info.Flagged(order, :));
            testCase.verifyEqual(permuted.Replaced, info.Replaced(order, :));
            testCase.verifyEqual(permuted.Review, info.Review(order, :));
            testCase.verifyEqual(permuted.Scale, info.Scale(order));
            testCase.verifyEqual(permuted.Limit, info.Limit(order, :));
            donor = permuted.Donor;
            donor(donor > 0) = order(donor(donor > 0));
            testCase.verifyEqual(donor, info.Donor(order, :));
            testCase.verifyEqual(permuted.Scans.Method, info.Scans.Method(order));
            testCase.verifyEqual(info.Scans.Method, ["pair"; "pair"; "replicates"; "replicates"; "replicates"]);
        end

        function replayIsDeterministic(testCase)
            [A, B] = testCase.spikyPair();
            X = [A; B; testCase.spikyReplicates()];
            groups = [1; 1; 2; 2; 2];
            [Z1, one] = patworks.preprocessing.removeCosmicRays(X, groups);
            [Z2, two] = patworks.preprocessing.removeCosmicRays(X, groups);
            testCase.verifyTrue(isequal(Z1, Z2));
            testCase.verifyTrue(isequaln(one, two));
        end

        function narrowBandInBothAcquisitionsIsPreserved(testCase)
            % A genuine band of FWHM 2.5 channels at channel 420, in both rows.
            X = testCase.Ref.Pair;
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyFalse(any(info.Flagged(:) | info.Review(:)));
            testCase.verifyEqual(Z, X);
            window = 410:430;
            [height, at] = max(Z(:, window), [], 2);
            [heightRaw, atRaw] = max(X(:, window), [], 2);
            testCase.verifyEqual([height, at, sum(Z(:, window), 2)], ...
                [heightRaw, atRaw, sum(X(:, window), 2)]);
            testCase.verifyEqual(window(at(1)), 420);
            % The single-spectrum Hampel filter (default window 7, 3 robust
            % SDs) cuts the apex of the same band.
            hampel = fit(patworks.preprocessing.HampelFilter(), X);
            [H, details] = despike(hampel, X);
            testCase.verifyTrue(details.Replaced(1, 420));
            testCase.verifyLessThan(H(1, 420), X(1, 420) - 1000);
            testCase.verifyGreaterThan(nnz(details.Replaced(1, :)), 10);
        end

        function bandInOneAcquisitionGoesToReview(testCase)
            % A transient band (FWHM 7, height 600) in the first row only.
            X = testCase.Ref.Pair;
            X(1, :) = X(1, :) + row(testCase.Ref.Transient);
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyFalse(any(info.Replaced(:)));
            testCase.verifyEqual(Z, X);
            testCase.verifyTrue(all(info.Review(1, 247:253)));
            testCase.verifyEqual(info.Events.Reason, "BroadEvent");
            testCase.verifyEqual(info.Events.Action, "review");
            testCase.verifyGreaterThan(info.Events.Width, 5);
            testCase.verifyEqual(info.Scans.Disposition(1), "review");
        end

        function sharedHitInAPairIsNotDetected(testCase)
            % Documented limitation: a hit at the same channel of both
            % acquisitions looks like a genuine band.
            X = testCase.Ref.Pair;
            X(:, 60) = X(:, 60) + [3000; 2910];
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyFalse(any(info.Flagged(:, 60) | info.Review(:, 60)));
            testCase.verifyEqual(Z, X);
        end

        function broadMismatchIsRefused(testCase)
            X = testCase.Ref.Pair;
            X(2, :) = X(2, :) + row(testCase.Ref.Broad);
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyFalse(any(info.Replaced(:)));
            testCase.verifyEqual(Z, X);
            testCase.verifyEqual(info.Scans.Reason, ["GlobalMismatch"; "GlobalMismatch"]);
            testCase.verifyTrue(all(info.Events.Reason == "GlobalMismatch"));
        end

        function adjacentSpikesInBothRowsGoToReview(testCase)
            % Each spike's repair region overlaps the other row's spike.
            X = testCase.Ref.Pair;
            X(1, 250) = X(1, 250) + 4000;
            X(2, 251) = X(2, 251) + 4000;
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyFalse(any(info.Replaced(:)));
            testCase.verifyEqual(Z, X);
            testCase.verifyEqual(info.Events.Reason, ["DonorFlagged"; "DonorFlagged"]);
            testCase.verifyEqual(info.Events.FirstChannel, [250; 251]);
        end

        function saturatedDonorIsNotUsed(testCase)
            % The first acquisition is clipped at the apex of the band at
            % channel 300; the second is not.
            X = testCase.Ref.Clipped;
            level = testCase.Ref.ClipLevel;
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1], SaturationLevel=level);
            testCase.verifyFalse(any(info.Replaced(:)));
            testCase.verifyEqual(Z, X);
            testCase.verifyEqual(info.Events.OriginalRow, 2);
            testCase.verifyEqual(info.Events.Reason, "DonorSaturated");
            testCase.verifyTrue(info.Review(2, 300));
            % Without SaturationLevel the clipped row would "repair" the apex.
            [~, unaware] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            testCase.verifyTrue(unaware.Replaced(2, 300));
        end

        function detectOnlyChangesNothing(testCase)
            [A, B] = testCase.spikyPair();
            X = [A; B];
            [~, applied] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1], DetectOnly=true);
            testCase.verifyEqual(Z, X);
            testCase.verifyFalse(any(info.Replaced(:)));
            testCase.verifyEqual(info.Flagged, applied.Replaced);
            testCase.verifyEqual(info.ReplacementValue(info.Flagged), applied.Corrected(applied.Replaced));
            testCase.verifyEqual(info.Events.Action, repmat("flagged", 5, 1));
            testCase.verifyEqual(info.Scans.Disposition, ["flagged"; "flagged"]);
            testCase.verifyFalse(any(info.Changes.Replaced));
        end

        function replicatesRepairEachRowSeparately(testCase)
            X = testCase.spikyReplicates();
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [7 7 7]);
            testCase.verifyEqual(info.Scans.Method, repmat("replicates", 3, 1));
            testCase.verifyEqual(find(info.Replaced(1, :)), 99:101);
            testCase.verifyEqual(find(info.Replaced(2, :)), [59:61, 309:312]);
            testCase.verifyEqual(find(info.Replaced(3, :)), [59:61, 449:451]);
            testCase.verifyFalse(any(info.Review(:)));
            testCase.verifyEqual(Z(~info.Replaced), X(~info.Replaced));
            expected = testCase.Ref.ReplicateGains .* row(testCase.Ref.Mean);
            deviation = abs(Z - expected) ./ sqrt(2 * expected);
            testCase.verifyLessThan(max(deviation(info.Replaced)), 5);
            % The hit shared by rows 2 and 3 at channel 60 is repaired from
            % row 1 alone; elsewhere both clean peers are used.
            testCase.verifyEqual(info.Donor(2:3, 60), [1; 1]);
            testCase.verifyEqual(info.DonorCount(2:3, 60), [1; 1]);
            testCase.verifyEqual(info.DonorCount(1, 100), 2);
            % The median aggregate is reported, not substituted.
            testCase.verifyEqual(info.Aggregate, median(X, 1));
            testCase.verifyEqual(info.AggregateGroups, "7");
        end

        function incompleteGroupIsKept(testCase)
            [A, B] = testCase.spikyPair();
            X = [A; B; A];
            [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1 2]);
            testCase.verifyEqual(Z(3, :), A);
            testCase.verifyEqual(info.Scans.Disposition(3), "incomplete");
            testCase.verifyEqual(info.Scans.Reason(3), "IncompleteGroup");
            testCase.verifyTrue(all(isnan(info.Limit(3, :))));
        end

        function spectralDataInputKeepsAxis(testCase)
            [A, B] = testCase.spikyPair();
            shift = linspace(200, 1800, 500);
            samples = table(["m1"; "m1"], 'VariableNames', {'Material'});
            d = patworks.SpectralData([A; B], Axis=shift, Samples=samples);
            [Zd, infoD] = patworks.preprocessing.removeCosmicRays(d, "Material");
            [Z, info] = patworks.preprocessing.removeCosmicRays([A; B], [1 1]);
            testCase.verifyClass(Zd, 'patworks.SpectralData');
            testCase.verifyEqual(Zd.X, Z);
            testCase.verifyEqual(Zd.Axis, shift);
            testCase.verifyEqual(infoD.XAxis, shift);
            testCase.verifyEqual(infoD.Replaced, info.Replaced);
            testCase.verifyEqual(infoD.Events.PeakAxis(1), shift(120));
            testCase.verifyError(@() patworks.preprocessing.removeCosmicRays(d, "Material", ...
                'XAxis', 1:500), 'patworks:preprocessing:CosmicRayAxis');
        end

        function invalidInputsHaveNamedErrors(testCase)
            f = @patworks.preprocessing.removeCosmicRays;
            X = testCase.Ref.Pair;
            testCase.verifyError(@() f(X, [1 1 1]), 'patworks:preprocessing:CosmicRayGroups');
            testCase.verifyError(@() f(X, [1 NaN]), 'patworks:preprocessing:CosmicRayGroups');
            testCase.verifyError(@() f(X, {struct(), 1}), 'patworks:preprocessing:CosmicRayGroups');
            bad = X;
            bad(1, 5) = NaN;
            testCase.verifyError(@() f(bad, [1 1]), 'patworks:preprocessing:CosmicRayNonFinite');
            testCase.verifyError(@() f("spectra", [1 1]), 'patworks:preprocessing:CosmicRayInput');
            testCase.verifyError(@() f(X(:, 1:2), [1 1]), 'patworks:preprocessing:CosmicRayChannels');
            three = [X; X(1, :)];
            testCase.verifyError(@() f(three, [1 1 1], 'Method', "pair"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(three, [1 1 1], 'Method', "ubs"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(X, [1 1], 'Method', "replicates"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(X, [1 1], 'XAxis', 1:10), 'patworks:preprocessing:CosmicRayAxis');
            testCase.verifyError(@() f(X, [1 1], 'ScanIDs', ["a"; "a"]), ...
                'patworks:preprocessing:CosmicRayScanIDs');
            negative = [repmat(-100, 1, 10); ones(1, 10)];
            testCase.verifyError(@() f(negative, [1 1], 'Method', "ubs"), ...
                'patworks:preprocessing:CosmicRayNegativeVariance');
            % The pair method accepts negative dark-corrected values; the
            % subtracted dark level appears as read noise.
            shifted = X - 1000;
            [Z, info] = f(shifted, [1 1], ReadNoise=sqrt(1000));
            testCase.verifyTrue(any(shifted(:) < 0));
            testCase.verifyTrue(all(isfinite(info.Score), 'all'));
            testCase.verifyFalse(any(info.Flagged(:) | info.Review(:)));
            testCase.verifyEqual(Z, shifted);
        end

        function ubsNeverUsesASaturatedDonor(testCase)
            % Review finding: Method="ubs" used saturated donor channels.
            % Channel 10 of A is a spike; the donor B is saturated there.
            A = repmat(1000, 1, 40); B = A;
            A(10) = 5000; B(10) = 4000;
            [Z, info] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ...
                Method="ubs", SigNu=25, SaturationLevel=3900);
            testCase.verifyFalse(info.Flagged(1, 10));
            testCase.verifyTrue(info.Review(1, 10));
            testCase.verifyEqual(Z(1, 10), 5000);
            testCase.verifyTrue(any(info.Events.Reason == "DonorSaturated"));
            % Without a saturation level the historical rule replaces it.
            [Z, info] = patworks.preprocessing.removeCosmicRays([A; B], [1 1], ...
                Method="ubs", SigNu=25);
            testCase.verifyTrue(info.Flagged(1, 10));
            testCase.verifyEqual(Z(1, 10), info.Scale(1) * 4000, "replaced by cB", RelTol=1e-12);
        end

        function replicateDropoutIsAGlobalMismatch(testCase)
            % Review finding: the replicates mismatch fraction counted only
            % positive excursions. A row with a third of its channels 40 %
            % low (partial occlusion) is a global mismatch, not a donor.
            base = linspace(500, 1500, 60);
            X = [base; base; base];
            X(3, 1:20) = 0.6 * base(1:20);
            [~, info] = patworks.preprocessing.removeCosmicRays(X, [1 1 1], Method="replicates");
            testCase.verifyEqual(info.Scans.Reason(3), "GlobalMismatch");
            testCase.verifyEqual(info.Scans.Disposition(3), "review");
        end
    end

    methods (Access = private)
        function [A, B] = spikyPair(testCase)
            % The fixture pair with single, multi-pixel and edge spikes.
            A = testCase.Ref.Pair(1, :);
            B = testCase.Ref.Pair(2, :);
            A(120) = A(120) + 4000;
            A(340:342) = A(340:342) + [1500 6000 900];
            B(200) = B(200) + 3000;
            B(1) = B(1) + 3000;
            B(500) = B(500) + 2500;
        end

        function X = spikyReplicates(testCase)
            % Three acquisitions; rows 2 and 3 share a hit at channel 60.
            X = testCase.Ref.Replicates;
            X(1, 100) = X(1, 100) + 5000;
            X(2, 310:311) = X(2, 310:311) + [2500 2000];
            X(3, 450) = X(3, 450) + 3000;
            X(2:3, 60) = X(2:3, 60) + 3000;
        end
    end
end

function v = row(v)
    v = reshape(v, 1, []);
end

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
                testCase.verifyEqual(info.Scale, [c.ScaleA; c.ScaleB], 'AbsTol', 1e-8, label);
                testCase.verifyEqual(info.Offset, [0; 0], label);
                testCase.verifyEqual(info.Flagged, logical([row(c.FlagA); row(c.FlagB)]), label);
                testCase.verifyEqual(info.Limit, [row(c.LimitA); row(c.LimitB)], 'RelTol', 1e-8, label);
                testCase.verifyEqual(Z, [row(c.CorrectedA); row(c.CorrectedB)], 'RelTol', 1e-8, label);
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
                XAxis=1:500), 'patworks:preprocessing:CosmicRayAxis');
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
            testCase.verifyError(@() f(three, [1 1 1], Method="pair"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(three, [1 1 1], Method="ubs"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(X, [1 1], Method="replicates"), ...
                'patworks:preprocessing:CosmicRayGroupSize');
            testCase.verifyError(@() f(X, [1 1], XAxis=1:10), 'patworks:preprocessing:CosmicRayAxis');
            testCase.verifyError(@() f(X, [1 1], ScanIDs=["a"; "a"]), ...
                'patworks:preprocessing:CosmicRayScanIDs');
            negative = [repmat(-100, 1, 10); ones(1, 10)];
            testCase.verifyError(@() f(negative, [1 1], Method="ubs"), ...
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

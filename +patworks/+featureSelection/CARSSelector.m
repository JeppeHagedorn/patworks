classdef CARSSelector < patworks.featureSelection.internal.Selector
    %CARSSelector - Select wavelengths by competitive adaptive reweighted sampling (CARS)
    %   OBJ = patworks.featureSelection.CARSSelector(NumIterations=N,StopIteration=K)
    %   runs the first K rounds of an N-round CARS schedule. Each round draws a
    %   subset of the training samples, fits a mean-centred PLS model on the
    %   surviving wavelengths, keeps the wavelengths with the largest absolute
    %   coefficients (an exponentially shrinking number) and then samples among
    %   them in proportion to those coefficients. FITTED = fit(OBJ,X,Y) returns
    %   the wavelengths surviving round K. Use it when a few wavelengths may
    %   carry the signal of one response; tune StopIteration inside CV
    %   (gridSearch), and compare against the full spectrum.
    %
    %   Options:
    %       StopIteration  - round whose survivors are returned (default 1, which
    %                        keeps most wavelengths; at most NumIterations)
    %       NumIterations  - length N of the schedule (default 50, at least 2);
    %                        round k keeps at most round(p*(2/p)^((k-1)/(N-1)))
    %       NumComponents  - LVs of each round's PLS model (default 2; fewer when
    %                        the data allow fewer)
    %       SampleFraction - share of samples (or groups) drawn per round (default 0.8)
    %       Seed           - seed of the private random stream (default 2300)
    %       GroupField     - Metadata field with a group per row (default "": rows);
    %                        draws whole groups, e.g. replicate scans of one specimen
    %       ReturnSamples  - keep the rows drawn in each round (default false)
    %
    %   Properties:
    %       Path        - table, one row per round: Iteration, EDFTarget,
    %                     NumEligible, NumSelected, ComponentsUsed, SelectedIndices
    %       SampleRows  - rows drawn per round (ReturnSamples=true)
    %       SupportMask - kept wavelengths; getSupport(FITTED) returns it
    %
    %   Notes:
    %       The same Seed gives the same first K rounds, so StopIteration can be
    %       tuned like any setting. Wavelengths are drawn with replacement, so a
    %       round can keep fewer than its target. One response only.
    %       MATLAB's global random stream is not used.
    %       Li, Liang, Xu and Cao (2009), Anal. Chim. Acta 648, 77-84.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       cars = fit(patworks.featureSelection.CARSSelector(NumIterations=20, StopIteration=10), cal);
    %       cars.Path(:, ["Iteration" "NumSelected"])
    %       patworks.plot.regions(cars, cal);
    %
    %   See also MCUVESelector, FoldPLSSelector, CovSelSelector,
    %   patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumIterations
        StopIteration
        NumComponents
        SampleFraction
        Seed
        GroupField
        ReturnSamples
        Path = table()
        SampleRows = {}
    end

    methods
        function obj = CARSSelector(options)
            arguments
                options.NumIterations (1,1) double {mustBeInteger, mustBeFinite, mustBeGreaterThanOrEqual(options.NumIterations, 2)} = 50
                options.StopIteration (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 1
                options.NumComponents (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 2
                options.SampleFraction (1,1) double {mustBeGreaterThan(options.SampleFraction, 0), mustBeLessThanOrEqual(options.SampleFraction, 1)} = 0.8
                options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.GroupField (1,1) string = ""
                options.ReturnSamples (1,1) logical = false
            end
            if options.StopIteration > options.NumIterations
                error('patworks:selection:CARSSchedule', ...
                    'StopIteration must be at most NumIterations.');
            end
            patworks.featureSelection.internal.resolveGroupUnits( ...
                0, struct(), options.GroupField, 'patworks:selection:CARSGroups');
            obj.NumIterations = options.NumIterations;
            obj.StopIteration = options.StopIteration;
            obj.NumComponents = options.NumComponents;
            obj.SampleFraction = options.SampleFraction;
            obj.Seed = options.Seed;
            obj.GroupField = options.GroupField;
            obj.ReturnSamples = options.ReturnSamples;
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            [n, p] = size(X);
            y = patworks.regression.internal.responseMatrix(y, n);
            if size(y, 2) ~= 1 || all(y == y(1))
                error('patworks:selection:CARSResponse', ...
                    'CARS requires one varying calibration response.');
            end
            if p < 2
                error('patworks:selection:CARSPredictors', ...
                    'The exponential schedule requires at least two input columns.');
            end

            [unit, unitCount] = patworks.featureSelection.internal.resolveGroupUnits( ...
                n, metadata, obj.GroupField, 'patworks:selection:CARSGroups');
            drawCount = round(unitCount * obj.SampleFraction);
            if drawCount < 2
                error('patworks:selection:CARSSamples', ...
                    'Each draw requires at least two independent training units.');
            end

            stream = RandStream('mt19937ar', 'Seed', obj.Seed);
            iteration = (1:obj.StopIteration)';
            target = round(p * (2 / p).^((iteration - 1) / (obj.NumIterations - 1)));
            components = zeros(size(iteration));
            eligibleCount = zeros(size(iteration));
            selected = cell(size(iteration));
            active = 1:p;
            if obj.ReturnSamples
                obj.SampleRows = cell(size(iteration));
            end

            for k = 1:obj.StopIteration
                rows = patworks.featureSelection.internal.sampleUnitRows( ...
                    stream, unit, unitCount, drawCount);
                block = X(rows, active);
                varying = any(block ~= block(1, :), 1);
                response = y(rows);
                rankCap = min([obj.NumComponents, numel(rows) - 1, nnz(varying)]);
                if rankCap == 0 || all(response == response(1))
                    error('patworks:selection:CARSDraw', ...
                        'Round %d has constant predictors or response.', k);
                end

                pls = patworks.regression.PLS(NumComponents=rankCap, Scale=false);
                pls = fit(pls, block(:, varying), response);
                components(k) = pls.MaxStableComponents;
                [slopes, order] = sort(abs(pls.Coef), 'descend');
                if any(~isfinite(slopes)) || ~any(slopes > 0)
                    error('patworks:selection:CARSDraw', ...
                        'Round %d has no finite usable slope vector.', k);
                end

                eligibleCount(k) = min(target(k), nnz(slopes > 0));
                keep = 1:eligibleCount(k);
                columns = active(varying);
                eligible = columns(order(keep));
                active = sampleWavelengths(stream, eligible, slopes(keep), p);
                selected{k} = active;
                if obj.ReturnSamples
                    obj.SampleRows{k} = rows;
                end
            end

            obj.Path = table(iteration, target, eligibleCount, cellfun(@numel, selected), ...
                components, selected, 'VariableNames', ...
                {'Iteration', 'EDFTarget', 'NumEligible', 'NumSelected', 'ComponentsUsed', 'SelectedIndices'});
            mask = false(1, p);
            mask(active) = true;
            obj = obj.setMask(mask);
        end
    end
end

function selected = sampleWavelengths(stream, columns, weights, p)
    % Draw with replacement from the truncated slope CDF; ignore zero-width bins.
    upper = cumsum(weights / max(weights));
    upper = upper / upper(end);
    representable = diff([0, upper]) > 0;
    columns = columns(representable);
    hits = histcounts(rand(stream, p, 1), [0, upper(representable)]);
    selected = sort(columns(hits > 0));
end

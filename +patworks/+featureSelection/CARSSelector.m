classdef CARSSelector < patworks.featureSelection.internal.Selector
    %CARSSelector - Select wavelengths by competitive adaptive reweighted sampling (CARS)
    %   OBJ = patworks.featureSelection.CARSSelector(NumIterations=N) runs the
    %   N-round CARS schedule and keeps the wavelength subset with the lowest
    %   cross-validated RMSE, as in Li et al. (2009). Each round draws a subset
    %   of the training samples, fits a mean-centred PLS model on the
    %   surviving wavelengths, keeps the wavelengths with the largest absolute
    %   coefficients (an exponentially shrinking number) and then samples among
    %   them in proportion to those coefficients. FITTED = fit(OBJ,X,Y)
    %   returns the chosen subset. Use it when a few wavelengths may carry the
    %   signal of one response, and compare against the full spectrum.
    %   CARSSelector(StopIteration=K) skips the internal CV and returns the
    %   survivors of round K (tune K with gridSearch).
    %
    %   Options:
    %       StopIteration  - round whose survivors are returned (default []:
    %                        run all NumIterations rounds and return the round
    %                        with the lowest RMSECV; at most NumIterations)
    %       NumIterations  - length N of the schedule (default 50, at least 2);
    %                        round k keeps at most round(p*(2/p)^((k-1)/(N-1)))
    %       NumComponents  - LVs of each round's PLS model, and most LVs tried
    %                        in the internal CV (default 2; fewer when the data
    %                        allow fewer)
    %       NumFolds       - folds of the internal CV (default 5; venetian
    %                        blinds over rows, or over groups with GroupField)
    %       SampleFraction - share of samples (or groups) drawn per round (default 0.8)
    %       Seed           - seed of the private random stream (default 2300)
    %       GroupField     - Metadata field with a group per row (default "": rows);
    %                        draws whole groups, e.g. replicate scans of one specimen
    %       ReturnSamples  - keep the rows drawn in each round (default false)
    %
    %   Properties:
    %       Path          - table, one row per round: Iteration, EDFTarget,
    %                       NumEligible, NumSelected, ComponentsUsed,
    %                       SelectedIndices, RMSECV (NaN with StopIteration)
    %       BestIteration - round returned (StopIteration, or the lowest RMSECV)
    %       SampleRows    - rows drawn per round (ReturnSamples=true)
    %       SupportMask   - kept wavelengths; getSupport(FITTED) returns it
    %
    %   Notes:
    %       The internal CV uses only the data given to fit, so inside a
    %       Pipeline it never sees the outer test folds. Each round's RMSECV
    %       is the lowest over 1..NumComponents LVs. Without StopIteration the
    %       schedule stops early when a late round has no usable draw.
    %       Up to 0.18 the default was StopIteration=1 (round 1 only, which
    %       keeps most wavelengths). The same Seed gives the same rounds.
    %       Wavelengths are drawn with replacement, so a round can keep fewer
    %       than its target. One response only. MATLAB's global random
    %       stream is not used.
    %       The round RMSECVs share per-fold Gram matrices where the cost
    %       model of the batched PLS1 engine predicts a clear win
    %       (docs/PERFORMANCE.md); they then agree with per-fold fits to
    %       about 1e-12 relative, and collinear rounds are refitted.
    %       Li, Liang, Xu and Cao (2009), Anal. Chim. Acta 648, 77-84.
    %       Guide: docs/MODEL_SELECTION.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       cars = fit(patworks.featureSelection.CARSSelector(NumIterations=20), cal);
    %       cars.Path(:, ["Iteration" "NumSelected" "RMSECV"])
    %       patworks.plot.regions(cars, cal);
    %
    %   See also MCUVESelector, FoldPLSSelector, CovSelSelector,
    %   patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumIterations
        StopIteration
        NumComponents
        NumFolds
        SampleFraction
        Seed
        GroupField
        ReturnSamples
        Path = table()
        BestIteration = []
        SampleRows = {}
    end

    methods
        function obj = CARSSelector(options)
            arguments
                options.NumIterations (1,1) double {mustBeInteger, mustBeFinite, mustBeGreaterThanOrEqual(options.NumIterations, 2)} = 50
                options.StopIteration double {mustBeInteger, mustBePositive, mustBeFinite} = []
                options.NumComponents (1,1) double {mustBeInteger, mustBePositive, mustBeFinite} = 2
                options.NumFolds (1,1) double {mustBeInteger, mustBeFinite, mustBeGreaterThanOrEqual(options.NumFolds, 2)} = 5
                options.SampleFraction (1,1) double {mustBeGreaterThan(options.SampleFraction, 0), mustBeLessThanOrEqual(options.SampleFraction, 1)} = 0.8
                options.Seed (1,1) double {mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
                options.GroupField (1,1) string = ""
                options.ReturnSamples (1,1) logical = false
            end
            if ~isempty(options.StopIteration) && ~isscalar(options.StopIteration)
                error('patworks:featureSelection:CARSSchedule', ...
                    'StopIteration must be empty or one round number.');
            end
            if ~isempty(options.StopIteration) && options.StopIteration > options.NumIterations
                error('patworks:featureSelection:CARSSchedule', ...
                    'StopIteration must be at most NumIterations.');
            end
            patworks.featureSelection.internal.resolveGroupUnits( ...
                0, struct(), options.GroupField, 'patworks:featureSelection:CARSGroups');
            obj.NumIterations = options.NumIterations;
            obj.StopIteration = options.StopIteration;
            obj.NumComponents = options.NumComponents;
            obj.NumFolds = options.NumFolds;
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
                error('patworks:featureSelection:CARSResponse', ...
                    'CARS requires one varying calibration response.');
            end
            if p < 2
                error('patworks:featureSelection:CARSPredictors', ...
                    'The exponential schedule requires at least two input columns.');
            end

            [unit, unitCount] = patworks.featureSelection.internal.resolveGroupUnits( ...
                n, metadata, obj.GroupField, 'patworks:featureSelection:CARSGroups');
            drawCount = round(unitCount * obj.SampleFraction);
            if drawCount < 2
                error('patworks:featureSelection:CARSSamples', ...
                    'Each draw requires at least two independent training units.');
            end

            stream = RandStream('mt19937ar', 'Seed', obj.Seed);
            chooseByCV = isempty(obj.StopIteration);
            rounds = obj.StopIteration;
            if chooseByCV
                rounds = obj.NumIterations;
            end
            iteration = (1:rounds)';
            target = round(p * (2 / p).^((iteration - 1) / (obj.NumIterations - 1)));
            components = zeros(size(iteration));
            eligibleCount = zeros(size(iteration));
            selected = cell(size(iteration));
            active = 1:p;
            if obj.ReturnSamples
                obj.SampleRows = cell(size(iteration));
            end

            completed = 0;
            for k = 1:rounds
                rows = patworks.featureSelection.internal.sampleUnitRows( ...
                    stream, unit, unitCount, drawCount);
                block = X(rows, active);
                varying = any(block ~= block(1, :), 1);
                response = y(rows);
                rankCap = min([obj.NumComponents, numel(rows) - 1, nnz(varying)]);
                if rankCap == 0 || all(response == response(1))
                    if chooseByCV && k > 1
                        break   % keep the rounds that could be drawn
                    end
                    error('patworks:featureSelection:CARSDraw', ...
                        'Round %d has constant predictors or response.', k);
                end

                pls = patworks.regression.PLS(NumComponents=rankCap, Scale=false);
                pls = fit(pls, block(:, varying), response);
                components(k) = pls.MaxStableComponents;
                [slopes, order] = sort(abs(pls.Coef), 'descend');
                if any(~isfinite(slopes)) || ~any(slopes > 0)
                    if chooseByCV && k > 1
                        break
                    end
                    error('patworks:featureSelection:CARSDraw', ...
                        'Round %d has no finite usable slope vector.', k);
                end

                eligibleCount(k) = min(target(k), nnz(slopes > 0));
                keep = 1:eligibleCount(k);
                columns = active(varying);
                eligible = columns(order(keep));
                active = sampleWavelengths(stream, eligible, slopes(keep), p);
                selected{k} = active;
                completed = k;
                if obj.ReturnSamples
                    obj.SampleRows{k} = rows;
                end
            end

            keepRounds = 1:completed;
            iteration = iteration(keepRounds);
            selected = selected(keepRounds);
            rmsecv = NaN(completed, 1);
            if chooseByCV
                folds = mod(unit - 1, min(obj.NumFolds, unitCount)) + 1;
                % Every round shares one fold vector: one set of fold Gram
                % matrices (engine B) serves all of them when the batched
                % PLS1 engine applies (docs/PERFORMANCE.md).
                engine = subsetEngine(X, y, folds, obj.NumComponents, cellfun(@numel, selected));
                for k = keepRounds
                    rmsecv(k) = subsetRMSECV(X(:, selected{k}), y, folds, obj.NumComponents, ...
                        engine, selected{k});
                end
                [~, best] = min(rmsecv);   % first minimum: the larger subset on ties
            else
                best = completed;
            end
            if obj.ReturnSamples
                obj.SampleRows = obj.SampleRows(keepRounds);
            end
            obj.BestIteration = best;
            obj.Path = table(iteration, target(keepRounds), eligibleCount(keepRounds), ...
                cellfun(@numel, selected), components(keepRounds), selected, rmsecv, ...
                'VariableNames', {'Iteration', 'EDFTarget', 'NumEligible', 'NumSelected', ...
                'ComponentsUsed', 'SelectedIndices', 'RMSECV'});
            mask = false(1, p);
            mask(selected{best}) = true;
            obj = obj.setMask(mask);
        end
    end
end

function engine = subsetEngine(X, y, folds, maxComponents, widths)
    % Fold Gram matrices of all columns for the batched subset RMSECV, or
    % [] when the batched PLS1 engine does not apply (switched off, data not
    % finite doubles), the matrices would need more than 512 MiB, or the
    % cost model does not predict a clear win over the per-fold fits of the
    % rounds' subsets (WIDTHS variables each; foldGramWorthwhile).
    engine = [];
    plan = patworks.regression.internal.fastPLS1Template( ...
        patworks.regression.PLS(NumComponents=maxComponents, Scale=false), X, y);
    foldCount = max(folds);
    if ~plan.Eligible || patworks.regression.internal.FoldGram.bytes( ...
            size(X, 2), foldCount, true) > 512 * 2^20
        return
    end
    train = arrayfun(@(f) find(folds ~= f), 1:foldCount, UniformOutput=false);
    test = arrayfun(@(f) find(folds == f), 1:foldCount, UniformOutput=false);
    % the global Gram matrix, one downdate and one held-out matrix per fold
    if ~patworks.regression.internal.foldGramWorthwhile(cellfun(@numel, train), size(X, 2), ...
            widths, maxComponents, 3 * size(X, 1), 2 * foldCount)
        return
    end
    engine = patworks.regression.internal.FoldGram.fromSplits(X, train, test, true);
    engine = engine.setResponse(y);
end

function value = subsetRMSECV(X, y, folds, maxComponents, engine, columns)
    % Lowest RMSECV over 1..maxComponents LVs of mean-centred PLS on the
    % given wavelengths; FOLDS holds the fold of every row. With ENGINE
    % (fold Gram matrices of all columns) the held-out errors come from
    % PRESS = yy - 2 b'sh + b'Gh b per fold; a fold the engine flags
    % (rank, stability limit) is refitted exactly.
    n = size(X, 1);
    foldCount = max(folds);
    limit = min(maxComponents, size(X, 2));
    for fold = 1:foldCount
        limit = min(limit, nnz(folds ~= fold) - 1);
    end
    if limit < 1
        value = Inf;
        return
    end
    % Collinear subsets are expected late in the schedule; the stable
    % components are used and the PLS warning is not repeated per fold.
    previousState = warning('off', 'patworks:regression:UnstableComponents');
    restoreWarning = onCleanup(@() warning(previousState)); %#ok<NASGU>
    if ~isempty(engine)
        [press, info] = engine.press(columns, limit, false, 1:limit, ...
            patworks.regression.internal.fastPLS1Tuning("GramTolerance"));
        press = reshape(press, foldCount, limit);
        for fold = find(info.Doubtful(:).' | info.Stable(:).' < limit)
            test = folds == fold;
            train = ~test;
            model = fit(patworks.regression.PLS(NumComponents=limit, Scale=false), ...
                X(train, :), y(train));
            residuals = predictAllComponents(model, X(test, :)).' - y(test);
            press(fold, :) = sum(residuals.^2, 1);
        end
        errors = sqrt(sum(press, 1) / n);
    else
        predictions = NaN(n, limit);
        for fold = 1:foldCount
            test = folds == fold;
            train = ~test;
            model = fit(patworks.regression.PLS(NumComponents=limit, Scale=false), ...
                X(train, :), y(train));
            predictions(test, :) = predictAllComponents(model, X(test, :)).';
        end
        errors = sqrt(mean((predictions - y).^2, 1));
    end
    errors(~isfinite(errors)) = Inf;
    value = min(errors);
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

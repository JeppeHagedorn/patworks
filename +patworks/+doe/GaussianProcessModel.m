classdef GaussianProcessModel
    %GaussianProcessModel - Smooth model of an experiment, without a stated formula
    %   OBJ = patworks.doe.GaussianProcessModel(SCHEMA, RUNS, Y) fits a Gaussian
    %   process to every column of the results Y. RUNS is the table of physical
    %   settings, one row per run and one column per factor of SCHEMA. The model
    %   says that similar settings give similar results; how fast a response
    %   changes along each factor, and how much a single run scatters, is
    %   estimated. Use it when runs come in small rounds and a second-order
    %   model may not fit: with ridges, plateaus or several peaks. For effects,
    %   tests and a formula use fitResponseSurface.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %       RUNS   - table of the settings that were made. A setting may lie
    %                outside a bound by a tenth of the range of the factor, but
    %                a mixture part never below 0 or above 1. The parts of a
    %                blend may add up to one within 0.01
    %       Y      - one row per run and one column per response. NaN where there
    %                is no result: every response is fitted to its own runs. Each
    %                needs at least 5 results, or one more than there are factors
    %                (a mixture counts as its parts minus one) if that is more
    %
    %   Options:
    %       Blocks        - one label per run: the day or batch in which it was
    %                       made (default [], all in one). With two or more
    %                       labels the blocks get random shifts, as
    %                       BlockEffects="random" does in fitResponseSurface
    %       ResponseNames - one name per response (default "Y1", "Y2", ...)
    %
    %   predict:
    %       [YHAT, LOWER, UPPER, DETAILS] = predict(OBJ, RUNS, Confidence=C,
    %       Interval=I, NumNewRuns=M) predicts at a table of physical settings,
    %       with the inputs and outputs of ResponseSurfaceModel. See
    %       help patworks.doe.GaussianProcessModel.predict.
    %
    %   Properties:
    %       Schema, Runs, Y, ResponseNames, Blocks - as given
    %       LengthScales     - table with Response, Factor and LengthScale, a
    %                          share of the range of the factor: over a much
    %                          shorter distance the response hardly changes. A
    %                          value well above 1 means that the factor matters
    %                          little or acts almost in a straight line
    %       LabelCorrelation - table with Response, Factor and Correlation: how
    %                          alike the response is for two labels of a
    %                          category, from 0 (unrelated) to 1 (the same)
    %       RunSD            - standard deviation of a single run, per response
    %       BlockSD          - standard deviation of the shifts between blocks;
    %                          NaN without blocks
    %       LeaveOneOut      - struct: how well each run is predicted from the
    %                          others. Residuals (result minus prediction) and
    %                          Standardized (in standard deviations), one row per
    %                          run and one column per response; Error, the root
    %                          mean square of the residuals, and R2, the share of
    %                          the variation that these predictions explain
    %                          (below 0: worse than the average)
    %       ErrorStructure   - as in ResponseSurfaceModel: Type "independent" or
    %                          "mixed", BlockEffects "none" or "random", and
    %                          Blocks numbered in order of first appearance
    %   A response that is the same in all runs is taken as that value: its
    %   LengthScale, Correlation, RunSD, R2 and ranges are NaN.
    %
    %   Notes:
    %       Method. A constant mean plus a Gaussian process with the Matern
    %       covariance of parameter 5/2, one length per numeric factor and one
    %       correlation per category. All variances and lengths have prior
    %       distributions, because a few runs say little about them. The
    %       prediction is an average over 16 parameter sets around the best one,
    %       weighted by how well they agree with the results. No random number
    %       is drawn from your session: the same data give the same model.
    %       Coordinates. Continuous factors and mixture parts are measured as a
    %       share of their range, a mixture part over the range that the other
    %       parts leave it. The labels of a category have no order.
    %       Repeated runs count as single runs and tell the model how much runs
    %       scatter. Do not average them first.
    %       Blocks. A shift is the same for all settings of its block. With a
    %       single block it cannot be estimated, and no range contains it.
    %       What it does not promise. With few and noisy runs the ranges are
    %       somewhat too narrow: in simulations a range of 95 % held the result
    %       of a new run in 86 to 92 % of the cases. The scatter is taken to be
    %       the same everywhere. Simulated were 2 to 6 factors, 5 to 36 runs and one
    %       category with three labels; more is allowed but not tested. The
    %       model is no evidence for a design space, and designSpaceMC does not
    %       take it.
    %
    %   Errors:
    %       patworks:doe:TooFewResults - a response has too few results
    %       patworks:doe:FactorBounds  - a run lies farther outside the bounds
    %       patworks:doe:MixtureSum    - the parts of a blend miss one by more
    %                                    than 0.01
    %       patworks:doe:FactorNames, patworks:doe:FactorLevel - RUNS has other
    %                                    factors or labels than SCHEMA
    %       patworks:doe:Blocks        - not one valid label per run
    %       patworks:doe:ResponseSize  - Y or ResponseNames does not fit
    %
    %   References:
    %       Rasmussen, C.E. and Williams, C.K.I. (2006). Gaussian Processes for
    %         Machine Learning. MIT Press.
    %       Dubrule, O. (1983). Cross validation of kriging in a unique
    %         neighborhood. J. Int. Assoc. Math. Geol. 15, 687-699.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[40 80; 5 8]);
    %       runs = table([40; 47; 53; 60; 67; 73; 80; 60], ...
    %           [6.3; 7.6; 5.4; 6.7; 8; 5; 7.1; 6.7], VariableNames=["Temperature","pH"]);
    %       yield = [52; 61; 70; 88; 74; 66; 60; 86];
    %       model = patworks.doe.GaussianProcessModel(factors, runs, yield, ...
    %           ResponseNames="Yield");
    %       model.LengthScales
    %       model.LeaveOneOut.R2
    %       new = table([62; 45], [6.5; 6.5], VariableNames=["Temperature","pH"]);
    %       [yhat, lower, upper] = model.predict(new, Interval="prediction")
    %       best = patworks.doe.findBestSetting(model, Goals="maximize");
    %       best.Setting
    %
    %   See also fitResponseSurface, findBestSetting, confirmRuns, patworks.doe.ResponseSurfaceModel
    properties (SetAccess = private)
        Schema % Physical factor declaration
        Runs % Physical settings of the runs, in the order of the factors
        Y % Results, NaN where there is none
        ResponseNames % One name per response
        Blocks % Block label of every run, as given; [] without
        LengthScales % Length per response and numeric factor, as a share of its range
        LabelCorrelation % Correlation between two labels, per response and category
        RunSD % Standard deviation of a single run, per response
        BlockSD % Standard deviation of the shift between blocks, per response
        LeaveOneOut % Errors of predicting each run from the others
        ErrorStructure % Blocks as in ResponseSurfaceModel
    end
    properties (Hidden, SetAccess = private)
        CodedRuns % Runs in the coding of FactorSchema.encode; see codeMadeRuns
        Processes % Struct array with the fit of every response; see fitProcess
    end
    methods
        function obj = GaussianProcessModel(schema, runs, y, options)
            arguments
                schema (1,1) patworks.doe.FactorSchema
                runs {mustBeA(runs, 'table')}
                y {mustBeNumeric, mustBeReal}
                options.Blocks = []
                options.ResponseNames {mustBeText} = strings(1, 0)
            end
            numRuns = height(runs);
            if isvector(y) && numel(y) == numRuns, y = y(:); end
            if ~ismatrix(y) || size(y, 1) ~= numRuns || size(y, 2) == 0 || any(isinf(y), 'all')
                error('patworks:doe:ResponseSize', ...
                    'Y needs one row per run (%d), with NaN where there is no result.', numRuns);
            end
            y = double(y);
            numResponses = size(y, 2);
            names = reshape(string(options.ResponseNames), 1, []);
            if isempty(names), names = "Y" + (1:numResponses); end
            if numel(names) ~= numResponses || any(ismissing(names))
                error('patworks:doe:ResponseSize', ...
                    'ResponseNames needs one name per response (%d).', numResponses);
            end
            coded = patworks.doe.internal.codeMadeRuns(schema, runs);
            [unit, labels, space] = patworks.doe.internal.processCoordinates(schema, coded);
            numResults = sum(~isnan(y), 1);
            short = find(numResults < space.MinRuns, 1);
            if ~isempty(short)
                error('patworks:doe:TooFewResults', ...
                    '%s has %d results; a model of these factors needs at least %d.', ...
                    names(short), numResults(short), space.MinRuns);
            end
            block = ones(numRuns, 1);
            if ~isempty(options.Blocks)
                block = patworks.doe.internal.runLabels(options.Blocks, numRuns, "Blocks");
                obj.Blocks = reshape(options.Blocks, [], 1);
            end

            obj.Schema = schema;
            obj.Runs = runs(:, cellstr(schema.Names));
            obj.Y = y;
            obj.ResponseNames = names;
            obj.CodedRuns = coded;
            obj.ErrorStructure = struct('Type', "independent", 'WholePlots', zeros(0, 1), ...
                'Blocks', zeros(0, 1), 'BlockEffects', "none");
            if ~isempty(obj.Blocks), obj.ErrorStructure.Blocks = block; end
            if max(block) > 1
                obj.ErrorStructure.Type = "mixed";
                obj.ErrorStructure.BlockEffects = "random";
            end
            fits = cell(1, numResponses);
            for k = 1:numResponses
                rows = ~isnan(y(:, k));
                fits{k} = patworks.doe.internal.fitProcess(unit(rows, :), labels(rows, :), ...
                    block(rows), y(rows, k), space.FreeDimension);
            end
            obj.Processes = [fits{:}];
            obj = describe(obj, space);
        end

        function [prediction, lower, upper, details] = predict(obj, runs, options)
            %PREDICT - Predict the responses and their ranges at physical settings
            %   Y = PREDICT(OBJ,RUNS) predicts at the settings in the table RUNS:
            %   one row per setting and one column per response.
            %
            %   [Y,LOWER,UPPER] = PREDICT(OBJ,RUNS,Confidence=C,Interval=I) also
            %   returns a range per response. I is "mean" (default) for the true
            %   mean or "prediction" for a new run; C defaults to 0.95.
            %
            %   [...] = PREDICT(...,Interval="prediction",NumNewRuns=M) returns
            %   the range for the average of M new runs at each setting (default
            %   1). Use it to judge confirmation runs. M above 1 needs
            %   Interval="prediction".
            %
            %   With blocks, Y is for a block without a shift, and new runs lie
            %   in a new block: their range contains the shift, and the M runs
            %   share it. With a single block the shift is not known and not in
            %   the range.
            %
            %   A setting may lie outside a bound by a tenth of the range of the
            %   factor, as for the runs of the fit, but a mixture part never
            %   below 0 or above 1. The parts of a blend may add up to one within
            %   0.01.
            %
            %   [Y,LOWER,UPPER,DETAILS] = PREDICT(...) also returns
            %       StandardError      - per setting and response
            %       UncertaintyDefined - per response: false when it was the
            %                            same in all runs; its range is NaN
            %       CriticalValue      - normal quantile behind the ranges
            %       Confidence, Alpha, Interval, Assumptions
            %
            %   See also findBestSetting, confirmRuns
            arguments
                obj (1,1) patworks.doe.GaussianProcessModel
                runs {mustBeA(runs, 'table')}
                options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence, 0), ...
                    mustBeLessThan(options.Confidence, 1)} = 0.95
                options.Interval {mustBeTextScalar, mustBeMember(options.Interval, ...
                    ["mean", "prediction"])} = "mean"
                options.NumNewRuns (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
                    mustBeInteger, mustBePositive} = 1
            end
            numNewRuns = double(options.NumNewRuns);
            if string(options.Interval) == "mean"
                if numNewRuns > 1
                    error('patworks:doe:NewRuns', ...
                        ['NumNewRuns needs Interval="prediction": the range of the true mean ' ...
                        'does not depend on new runs.']);
                end
                numNewRuns = 0;
            end
            coded = patworks.doe.internal.codeMadeRuns(obj.Schema, runs);
            [unit, labels] = patworks.doe.internal.processCoordinates(obj.Schema, coded);
            if nargout < 2
                prediction = patworks.doe.internal.processPrediction(obj.Processes, unit, labels, 0);
                return
            end
            [prediction, standardError] = patworks.doe.internal.processPrediction( ...
                obj.Processes, unit, labels, numNewRuns);
            confidence = double(options.Confidence);
            critical = sqrt(2)*erfinv(confidence);
            lower = prediction - critical*standardError;
            upper = prediction + critical*standardError;
            assumptions = "Smooth response; normal scatter, the same everywhere; ranges for " + ...
                "each response by itself";
            if obj.ErrorStructure.Type == "mixed"
                assumptions = assumptions + "; random shifts between blocks";
            end
            details = struct('UncertaintyDefined', ~[obj.Processes.IsConstant], ...
                'Alpha', 1 - confidence, 'Confidence', confidence, ...
                'Interval', string(options.Interval), 'CriticalValue', critical, ...
                'Assumptions', assumptions, 'StandardError', standardError);
        end
    end

    methods (Hidden)
        function [average, covariance] = jointPrediction(obj, runs, options)
            %jointPrediction - Mean and covariance of several new runs together
            %   [AVERAGE, COVARIANCE] = jointPrediction(OBJ, RUNS) predicts the
            %   results of one new run at each setting in the table RUNS, all in
            %   one new block. AVERAGE has one row per run and one column per
            %   response; COVARIANCE is runs-by-runs-by-responses. It holds the
            %   uncertainty of the true mean, the scatter of the runs and the
            %   shift that runs of one block share. It is NaN for a response that
            %   was the same in all runs.
            %
            %   [...] = jointPrediction(OBJ, RUNS, Blocks=B) takes one block
            %   label per run, or one for all. A label that is among OBJ.Blocks
            %   (compared as text) is that block: what the model knows about its
            %   shift is used. Every other label is a new block.
            %
            %   See also predict, patworks.doe.confirmRuns
            arguments
                obj (1,1) patworks.doe.GaussianProcessModel
                runs {mustBeA(runs, 'table')}
                options.Blocks = []
            end
            numRuns = height(runs);
            block = repmat(max([obj.ErrorStructure.Blocks; 1]) + 1, numRuns, 1);
            given = options.Blocks;
            if ~isempty(given)
                if ischar(given), given = string(given); end
                if isscalar(given), given = repmat(given, numRuns, 1); end
                number = patworks.doe.internal.runLabels(given, numRuns, "Blocks");
                block = block - 1 + number;
                if ~isempty(obj.Blocks)
                    [isOld, place] = ismember(string(given(:)), string(obj.Blocks));
                    block(isOld) = obj.ErrorStructure.Blocks(place(isOld));
                end
            end
            coded = patworks.doe.internal.codeMadeRuns(obj.Schema, runs);
            [unit, labels] = patworks.doe.internal.processCoordinates(obj.Schema, coded);
            numResponses = numel(obj.Processes);
            average = zeros(numRuns, numResponses);
            covariance = zeros(numRuns, numRuns, numResponses);
            for k = 1:numResponses
                [average(:, k), covariance(:, :, k)] = patworks.doe.internal.processJoint( ...
                    obj.Processes(k), unit, labels, block);
            end
        end

        function check = secondOrderCheck(obj)
            %secondOrderCheck - Leave-one-out errors of a second-order model
            %   CHECK = secondOrderCheck(OBJ) predicts each run of OBJ from the
            %   others with a full second-order model (Model="quadratic" of
            %   fitResponseSurface) and with the scatter and the shifts between
            %   blocks that OBJ has estimated. It can be compared with
            %   OBJ.LeaveOneOut and has its fields Residuals, Standardized, Error
            %   and R2, and
            %       NumTerms   - number of terms of the second-order model
            %       NumRuns    - results per response
            %       AllDefined - per response: can every run be left out? False
            %                    when a term depends on a single run. Residuals
            %                    is NaN for such a run, and Error and R2 leave it
            %                    out
            %   Residuals is NaN for a response that was the same in all runs.
            %
            %   See also leaveOneOut, patworks.doe.fitResponseSurface
            schema = obj.Schema;
            none = schema.decode(array2table(zeros(0, numel(schema.Names)), ...
                VariableNames=cellstr(schema.Names)));
            [~, info] = patworks.doe.modelMatrix(schema, none, Model="quadratic");
            % The runs can lie just outside the bounds, which modelMatrix refuses.
            matrix = patworks.doe.internal.expandTerms(schema, obj.CodedRuns, info.Terms);
            [residuals, standardized] = deal(NaN(size(obj.Y)));
            for k = 1:numel(obj.Processes)
                fit = obj.Processes(k);
                if fit.IsConstant, continue; end
                rows = runsOfFit(obj, k);
                covariance = (fit.Weight.'*fit.Noise)*eye(numel(rows)) + ...
                    (fit.Weight.'*fit.BlockVariance)*double(fit.Block == fit.Block.');
                inverseRoot = chol(covariance)\eye(numel(rows));
                [each, scaled] = patworks.doe.internal.leaveOneOut( ...
                    inverseRoot, matrix(rows, :), (fit.Y - fit.Center)/fit.Scale);
                residuals(rows, k) = fit.Scale*each;
                standardized(rows, k) = scaled;
            end
            check = summaryOf(residuals, standardized, obj.Y);
            check.NumTerms = size(info.Terms, 1);
            check.NumRuns = sum(~isnan(obj.Y), 1);
            check.AllDefined = sum(~isnan(residuals), 1) == check.NumRuns;
        end
    end

    methods (Access = private)
        function rows = runsOfFit(obj, k)
            % Rows of the runs in the order in which fit K keeps them.
            rows = find(~isnan(obj.Y(:, k)));
            rows = rows(obj.Processes(k).Order);
        end

        function obj = describe(obj, space)
            % The properties that sum up the fits of all responses.
            fits = obj.Processes;
            numResponses = numel(fits);
            [obj.RunSD, obj.BlockSD] = deal(NaN(1, numResponses));
            numLengths = numel(space.UnitFactors);
            numCategories = numel(space.LabelFactors);
            lengths = NaN(numLengths, numResponses);
            correlations = NaN(numCategories, numResponses);
            [residuals, standardized] = deal(NaN(size(obj.Y)));
            for k = 1:numResponses
                fit = fits(k);
                rows = runsOfFit(obj, k);
                if fit.IsConstant
                    residuals(rows, k) = 0;
                    continue
                end
                obj.RunSD(k) = fit.Scale*sqrt(fit.Weight.'*fit.Noise);
                if fit.HasBlocks
                    obj.BlockSD(k) = fit.Scale*sqrt(fit.Weight.'*fit.BlockVariance);
                end
                lengths(:, k) = exp(fit.Weight.'*fit.Theta(:, fit.Layout.Length)).';
                correlations(:, k) = ...
                    (fit.Weight.'*(1./(1 + exp(-fit.Theta(:, fit.Layout.Correlation))))).';
                [each, scaled] = deal(zeros(numel(rows), 1));
                for s = reshape(find(fit.Weight > 0), 1, [])
                    [plain, inErrors] = patworks.doe.internal.leaveOneOut( ...
                        fit.InverseRoot(:, :, s), ones(numel(rows), 1), ...
                        (fit.Y - fit.Center)/fit.Scale);
                    each = each + fit.Weight(s)*plain;
                    scaled = scaled + fit.Weight(s)*inErrors;
                end
                residuals(rows, k) = fit.Scale*each;
                standardized(rows, k) = scaled;
            end
            obj.LengthScales = longTable(obj, space.UnitFactors, lengths, "LengthScale");
            obj.LabelCorrelation = longTable(obj, space.LabelFactors, correlations, "Correlation");
            obj.LeaveOneOut = summaryOf(residuals, standardized, obj.Y);
            obj.LeaveOneOut.R2([fits.IsConstant]) = NaN;
        end

        function result = longTable(obj, factors, values, name)
            % One row per response and factor.
            number = numel(factors);
            responses = repelem(obj.ResponseNames(:), number, 1);
            names = repmat(reshape(obj.Schema.Names(factors), [], 1), numel(obj.ResponseNames), 1);
            result = table(responses, names, values(:), VariableNames=["Response", "Factor", name]);
        end
    end
end

function summary = summaryOf(residuals, standardized, y)
    % Root mean square error and explained share, per response.
    apart = y - mean(y, 1, 'omitnan');
    total = sum(residuals.^2, 1, 'omitnan');
    number = sum(~isnan(residuals), 1);
    share = 1 - total./sum(apart.^2, 1, 'omitnan');
    share(number == 0) = NaN;
    summary = struct('Residuals', residuals, 'Standardized', standardized, ...
        'Error', sqrt(total./number), 'R2', share);
end

classdef ConsistencyRegressor < patworks.regression.internal.PairedRegressor
    %ConsistencyRegressor - Linear regression that also learns from unassayed paired spectra
    %   OBJ = patworks.regression.ConsistencyRegressor() creates an unfitted
    %   model. FITTED = fitPaired(OBJ,X1,X2,Y) takes two views of the same
    %   specimens (rows paired: two instruments, two humidity states) and a
    %   response with NaN for specimens without a reference value. It fits a
    %   ridge regression on the assayed rows and uses every pair to make
    %   predictions agree between the views (semi-supervised).
    %   predict(FITTED,X) predicts either view. Use it when many specimens
    %   are measured in both views but few are assayed; use PLS when all
    %   specimens have references, and PairedBarlowRegressor for a learned
    %   low-dimensional encoder.
    %
    %   Options:
    %       Method            - "paired" (default): penalise differences
    %                           between view predictions; "teacher": refit on
    %                           pseudo-labels predicted from the first view
    %       Regularization    - ridge penalty on the coefficients (1e-4)
    %       ConsistencyWeight - weight of the agreement term (1; 0 = ridge only)
    %       TeacherUpdates    - pseudo-label rounds, "teacher" only (8)
    %       MaxDisagreement   - accept a pseudo-label only when the views
    %                           agree within this, in response units (Inf)
    %       SyntheticCount    - extra synthetic pairs from a small generative
    %                           adversarial network, "teacher" only (0)
    %       GANEpochs         - training epochs of that network (100)
    %       Seed              - random seed for the synthetic pairs (271)
    %
    %   Properties (after fit):
    %       Coefficients, Intercept, Center - y = Intercept + (X - Center)*Coefficients
    %       LabeledCount, PairCount - assayed and total pairs
    %       PseudoLabelCounts       - accepted pseudo-labels per round ("teacher")
    %       SyntheticCountUsed
    %
    %   Notes:
    %       One response only; X is centred on the assayed rows, not scaled.
    %       Not a Pipeline step for fitting: call fitPaired, not fit.
    %       Ridge (option and property) is a deprecated alias of Regularization.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       a = d.role("test").where("Instrument", 1);
    %       b = d.role("test").where("Instrument", 2);   % same tablets, same order
    %       y = a.Y;
    %       y(41:end) = NaN;                             % only 40 tablets assayed
    %       model = fitPaired(patworks.regression.ConsistencyRegressor(), a.X, b.X, y);
    %       fprintf("RMSEP %.2f mg\n", patworks.metrics.rmse(b.Y(41:end), predict(model, b.X(41:end, :))));
    %
    %   See also patworks.regression.PairedBarlowRegressor, patworks.regression.PLS,
    %   patworks.regression.DomainInvariantPLS

    properties (SetAccess = private)
        Regularization
        ConsistencyWeight
        Method
        TeacherUpdates
        MaxDisagreement
        SyntheticCount
        GANEpochs
        Seed
        SyntheticCountUsed = 0
        PseudoLabelCounts = []
    end

    methods
        function obj = ConsistencyRegressor(opts)
            arguments
                opts.Regularization (1,1) double {mustBePositive,mustBeFinite} = 1e-4
                opts.Ridge (1,1) double {mustBePositive,mustBeFinite}   % deprecated alias of Regularization
                opts.ConsistencyWeight (1,1) double {mustBeNonnegative,mustBeFinite} = 1
                opts.Method (1,1) string {mustBeMember(opts.Method,["paired","teacher"])} = "paired"
                opts.TeacherUpdates (1,1) double {mustBeInteger,mustBePositive} = 8
                opts.MaxDisagreement (1,1) double {mustBePositive} = Inf
                opts.SyntheticCount (1,1) double {mustBeInteger,mustBeNonnegative} = 0
                opts.GANEpochs (1,1) double {mustBeInteger,mustBePositive} = 100
                opts.Seed (1,1) double {mustBeInteger,mustBeNonnegative} = 271
            end
            opts = patworks.internal.deprecatedOption(opts, "Ridge", "Regularization", "patworks.regression.ConsistencyRegressor", 1e-4);
            if opts.SyntheticCount > 0 && opts.Method ~= "teacher"
                error('patworks:regression:Generator', ...
                    'Synthetic training pairs require the teacher method.');
            end
            obj.Regularization = opts.Regularization;
            obj.ConsistencyWeight = opts.ConsistencyWeight;
            obj.Method = opts.Method;
            obj.TeacherUpdates = opts.TeacherUpdates;
            obj.MaxDisagreement = opts.MaxDisagreement;
            obj.SyntheticCount = opts.SyntheticCount;
            obj.GANEpochs = opts.GANEpochs;
            obj.Seed = opts.Seed;
        end
    end

    methods (Access = protected)
        function obj = trainPaired(obj, x, v, y)
            lab = isfinite(y);
            obj.Center = mean(x(lab, :), 1);
            obj.Intercept = mean(y(lab));
            x = x - obj.Center;
            v = v - obj.Center;
            y = y - obj.Intercept;

            if size(x, 2) > 2 * size(x, 1)
                [~, ~, basis] = svd([x; v], 'econ');
                x = x * basis;
                v = v * basis;
            else
                basis = [];
            end

            train = x(lab, :);
            target = y(lab);
            n = nnz(lab);
            dim = size(x, 2);
            A = (train' * train) / n + obj.Regularization * eye(dim);
            rhs = (train' * target) / n;

            obj.PseudoLabelCounts = [];
            obj.SyntheticCountUsed = 0;
            offset = 0;

            if obj.Method == "paired"
                delta = x - v;
                coef = (A + obj.ConsistencyWeight * (delta' * delta) / size(delta, 1)) \ rhs;
            else
                weak = x(~lab, :);
                strong = v(~lab, :);
                if obj.SyntheticCount > 0
                    [sw, ss] = patworks.regression.internal.syntheticScorePairs( ...
                        x, v, obj.SyntheticCount, obj.GANEpochs, obj.Seed);
                    weak = [weak; sw];
                    strong = [strong; ss];
                    obj.SyntheticCountUsed = size(sw, 1);
                end
                coef = A \ rhs;
                obj.PseudoLabelCounts = zeros(obj.TeacherUpdates, 1);
                base = blkdiag(A, 1);
                for step = 1:obj.TeacherUpdates
                    pseudo = weak * coef + offset;
                    accepted = abs(pseudo - (strong * coef + offset)) <= obj.MaxDisagreement;
                    m = nnz(accepted);
                    obj.PseudoLabelCounts(step) = m;
                    if m == 0 || obj.ConsistencyWeight == 0
                        break
                    end
                    U = strong(accepted, :);
                    w = obj.ConsistencyWeight / m;
                    aug = [U, ones(m, 1)];
                    params = (base + w * (aug' * aug)) \ ([rhs; 0] + w * (aug' * pseudo(accepted)));
                    coef = params(1:end-1);
                    offset = params(end);
                end
            end

            if ~isempty(basis)
                coef = basis * coef;
            end
            obj.Coefficients = coef;
            obj.Intercept = obj.Intercept + offset;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Ridge % deprecated: use Regularization
    end

    methods
        function value = get.Ridge(obj)
            value = obj.Regularization;
        end

        function obj = set.Ridge(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Regularization = value;
        end
    end
end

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
    %   Objectives (n assayed rows, N pairs, lambda = Regularization,
    %   w = ConsistencyWeight; X centred on the assayed rows, y on their mean):
    %       "paired"  - one closed-form ridge solve of
    %                   (1/n)||X_l b - y_l||^2 + lambda||b||^2 + (w/N)||(X1 - X2) b||^2,
    %                   a co-regularisation penalty on the disagreement of
    %                   the two views' predictions (Sindhwani, Niyogi and
    %                   Belkin 2005; Brefeld et al. 2006).
    %       "teacher" - self-training with pseudo-labels (Lee 2013): start
    %                   from the ridge fit, then for each round minimise
    %                   (1/n)||X_l b - y_l||^2 + lambda(||b||^2 + c^2)
    %                     + (w/m) sum_i (x2_i b + c - yhat_i)^2
    %                   over the m accepted unassayed pairs, where
    %                   yhat_i = x1_i b_prev is the first view's prediction
    %                   from the previous round (the teacher) and c is the
    %                   offset of the second view (ViewOffset).
    %
    %   Properties (after fit):
    %       Coefficients, Intercept, Center - y = Intercept + (X - Center)*Coefficients
    %                                 for first-view spectra (both views, "paired")
    %       ViewOffset              - "teacher": constant added to predictions
    %                                 of second-view spectra (0 for "paired")
    %       LabeledCount, PairCount - assayed and total pairs
    %       PseudoLabelCounts       - accepted pseudo-labels per round ("teacher")
    %       SyntheticCountUsed
    %
    %   Notes:
    %       One response only; X is centred on the assayed rows, not scaled.
    %       Not a Pipeline step for fitting: call fitPaired, not fit.
    %       With Method="teacher", predict second-view spectra as
    %       predict(FITTED,X2) + FITTED.ViewOffset.
    %
    %   References:
    %       Sindhwani V, Niyogi P, Belkin M (2005). A co-regularization
    %       approach to semi-supervised learning with multiple views. ICML
    %       Workshop on Learning with Multiple Views.
    %       Brefeld U, Gaertner T, Scheffer T, Wrobel S (2006). Efficient
    %       co-regularised least squares regression. ICML, 137-144.
    %       Lee D-H (2013). Pseudo-label: the simple and efficient
    %       semi-supervised learning method for deep neural networks. ICML
    %       Workshop on Challenges in Representation Learning.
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
        ViewOffset = 0
    end

    methods
        function obj = ConsistencyRegressor(opts)
            arguments
                opts.Regularization (1,1) double {mustBePositive,mustBeFinite} = 1e-4
                opts.ConsistencyWeight (1,1) double {mustBeNonnegative,mustBeFinite} = 1
                opts.Method (1,1) string {mustBeMember(opts.Method,["paired","teacher"])} = "paired"
                opts.TeacherUpdates (1,1) double {mustBeInteger,mustBePositive} = 8
                opts.MaxDisagreement (1,1) double {mustBePositive} = Inf
                opts.SyntheticCount (1,1) double {mustBeInteger,mustBeNonnegative} = 0
                opts.GANEpochs (1,1) double {mustBeInteger,mustBePositive} = 100
                opts.Seed (1,1) double {mustBeInteger,mustBeNonnegative} = 271
            end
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

            % Every term of both objectives depends on b only through
            % [x; v]*b, and the ridge penalty is minimised by the component
            % of b in the row space of [x; v]. With p > 2n columns, solve
            % in that row-space basis (exact, 2n unknowns instead of p) and
            % map back at the end.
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
            % Normal equations of the labelled ridge part:
            % (1/n)||X_l b - y_l||^2 + lambda||b||^2.
            A = (train' * train) / n + obj.Regularization * eye(dim);
            rhs = (train' * target) / n;

            obj.PseudoLabelCounts = [];
            obj.SyntheticCountUsed = 0;
            offset = 0;

            if obj.Method == "paired"
                % Co-regularisation: add (w/N)||(x - v) b||^2 over all N
                % pairs; one linear solve.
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
                % Self-training. Parameters [b; c]: c is the offset of the
                % second view only, so the labelled (first-view) rows get
                % no c (rhs row 0) and the teacher's pseudo-labels are the
                % first-view predictions x1*b without c. The offset carries
                % the same ridge lambda as b, which keeps the system
                % positive definite and leaves c essentially unshrunk.
                coef = A \ rhs;
                obj.PseudoLabelCounts = zeros(obj.TeacherUpdates, 1);
                base = blkdiag(A, obj.Regularization);
                for step = 1:obj.TeacherUpdates
                    pseudo = weak * coef;
                    % Accept pairs whose two views agree within
                    % MaxDisagreement once the view offset is applied.
                    accepted = abs(pseudo - (strong * coef + offset)) <= obj.MaxDisagreement;
                    m = nnz(accepted);
                    obj.PseudoLabelCounts(step) = m;
                    if m == 0 || obj.ConsistencyWeight == 0
                        break
                    end
                    U = strong(accepted, :);
                    % 1/m: the pseudo-label term is a mean over the accepted
                    % pairs, as the labelled term is over the n assayed rows,
                    % so ConsistencyWeight weighs two average losses whatever
                    % the number of pairs the gate accepts.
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
            % The labelled loss fits the first view with no offset, so the
            % intercept stays the assayed mean; c applies to second-view
            % spectra only (up to 0.20 it was added to Intercept, which
            % shifted first-view predictions, and the pseudo-labels carried
            % it, so it compounded over the rounds).
            obj.ViewOffset = offset;
        end
    end
end

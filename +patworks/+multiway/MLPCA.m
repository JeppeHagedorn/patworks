classdef MLPCA
    %MLPCA - PCA that weights each entry by its known measurement uncertainty
    %   OBJ = patworks.multiway.MLPCA(NumComponents=R) creates an unfitted
    %   model; FITTED = fit(OBJ,X,StandardDeviations=S) finds the rank-R
    %   model T*Loadings' that minimises sum(((X - T*Loadings')./S).^2),
    %   so noisy entries count less (maximum likelihood PCA, Wentzell et al.
    %   1997). transform(FITTED,XNEW,StandardDeviations=SNEW) gives scores of
    %   new rows. Use it when the noise differs strongly between entries
    %   (detector-dependent, signal-proportional) and you know it; use PCA
    %   when the noise is about the same everywhere (MLPCA then equals an
    %   uncentred PCA).
    %
    %   Options:
    %       NumComponents - rank R (2), smaller than both matrix dimensions
    %       MaxIterations - alternating weighted least-squares sweeps (1000)
    %       Tolerance     - relative decrease of the objective to stop (1e-10)
    %       NJobs         - parallel workers for row and column solves ("auto")
    %   StandardDeviations (an argument of fit, transform, fitTransform,
    %   reconstruct and diagnostics) is required: one positive value per
    %   entry of X.
    %
    %   Properties (after fit):
    %       Loadings          - p-by-R loadings
    %       TrainingScores    - n-by-R scores
    %       Objective         - final weighted sum of squares
    %       Converged, TerminationReason, NumIterations, ObjectiveHistory,
    %       SingularValues, InputRank, Execution
    %
    %   Methods: transform ([T,DETAILS]), fitTransform, inverseTransform
    %   (T*Loadings'), reconstruct (training rows, or new rows with their
    %   StandardDeviations), diagnostics (WeightedResiduals per row).
    %
    %   Notes:
    %       No centring: the model passes through zero. Subtracting a mean
    %       first changes the error structure; see the references.
    %       Guide: docs/MODELS.md (multiway).
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %       XLoadings is the same as Loadings (the name of the other two-way models).
    %
    %   Example:
    %       X = rand(20, 2)*rand(2, 50);
    %       S = 0.01 + 0.05*X;                      % noise grows with signal
    %       model = fit(patworks.multiway.MLPCA(NumComponents=2, NJobs=1), X + S.*randn(20, 50), StandardDeviations=S);
    %       fprintf("Relative error %.3f\n", norm(X - reconstruct(model), "fro")/norm(X, "fro"));
    %
    %   References:
    %       Wentzell, P.D., Andrews, D.T., Hamilton, D.C., Faber, K. and
    %       Kowalski, B.R. (1997) J. Chemometrics 11, 339-366.
    %       Andrews, D.T. and Wentzell, P.D. (1997) Anal. Chim. Acta 350, 341-352.
    %
    %   See also patworks.decomposition.PCA, patworks.multiway.MultiwayPCA,
    %   patworks.multiway.PARAFAC

    properties (SetAccess = private)
        NumComponents = 2
        MaxIterations = 1000
        Tolerance = 1e-10
        NJobs = "auto"
        IsFitted = false
        NumSamples = 0
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumComponentsFitted = 0
        NumResponses = 0
        InputRank = 0
        Loadings = []
        TrainingScores = []
        SingularValues = []
        Objective = NaN
        ObjectiveHistory = []
        NormalizedObjectiveHistory = []
        LogObjectiveHistory = []
        LogObjective = NaN
        Converged = false
        ExitFlag = NaN
        NumIterations = 0
        TerminationReason = "not-fitted"
        Execution = struct()
    end

    methods
        function obj = MLPCA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1000
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive, mustBeLessThan(options.Tolerance, 1)} = 1e-10
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.NumComponents = double(options.NumComponents);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, options)
            %FIT - Fit the maximum-likelihood subspace for known entrywise errors
            %   MODEL = MODEL.fit(X, StandardDeviations=S) requires one
            %   strictly positive standard deviation per entry of X.
            arguments
                obj
                X
                options.StandardDeviations = []
            end
            X = patworks.internal.unwrapData(X);
            [X, S] = patworks.multiway.internal.checkUncertainMatrix(X, options.StandardDeviations);
            [n, p] = size(X);
            R = obj.NumComponents;
            if R >= min(n, p)
                error('patworks:multiway:Ranks', ...
                    'NumComponents must be smaller than both matrix dimensions (%d-by-%d).', n, p);
            end
            result = patworks.multiway.internal.fitWeightedPCA( ...
                X, S, R, obj.MaxIterations, obj.Tolerance, obj.NJobs);
            obj.NumSamples = n;
            obj.NumFeaturesIn = p;
            obj.NumFeaturesOut = R;
            obj.NumComponentsFitted = R;
            obj.NumResponses = 0;
            obj.InputRank = result.InputRank;
            obj.Loadings = result.Loadings;
            obj.TrainingScores = result.Scores;
            obj.SingularValues = result.SingularValues;
            obj.Objective = result.Objective;
            obj.LogObjective = result.LogObjective;
            obj.ObjectiveHistory = result.ObjectiveHistory;
            obj.NormalizedObjectiveHistory = result.NormalizedObjectiveHistory;
            obj.LogObjectiveHistory = result.LogObjectiveHistory;
            obj.Converged = result.Converged;
            obj.ExitFlag = result.ExitFlag;
            obj.NumIterations = result.NumIterations;
            obj.TerminationReason = result.TerminationReason;
            obj.Execution = result.Execution;
            obj.IsFitted = true;
        end

        function [scores, details] = transform(obj, X, options)
            %TRANSFORM - Weighted least-squares scores of new rows
            %   [T, DETAILS] = MODEL.transform(X, StandardDeviations=S)
            %   projects each row with its own uncertainties onto the
            %   fitted loadings. DETAILS reports PatternCount,
            %   QRFactorizations and the Execution plan.
            arguments
                obj
                X
                options.StandardDeviations = []
            end
            X = patworks.internal.unwrapData(X);
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, "MLPCA");
            [X, S] = patworks.multiway.internal.checkUncertainMatrix(X, options.StandardDeviations);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:multiway:ShapeMismatch', ...
                    'New observations need %d columns.', obj.NumFeaturesIn);
            end
            [scores, details] = patworks.multiway.internal.projectWeightedRows( ...
                X, S, obj.Loadings, obj.NJobs);
        end

        function [scores, obj] = fitTransform(obj, X, options)
            %fitTransform - Fit once and return the training weighted scores
            arguments
                obj
                X
                options.StandardDeviations = []
            end
            obj = obj.fit(X, StandardDeviations=options.StandardDeviations);
            scores = obj.TrainingScores;
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Reconstruct uncentered rows from ML scores
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, "MLPCA");
            if ~isnumeric(scores) || ~isreal(scores) || ~ismatrix(scores) || ...
                    issparse(scores) || size(scores, 2) ~= obj.NumComponentsFitted || ...
                    any(~isfinite(scores), 'all')
                error('patworks:multiway:Scores', ...
                    'Supply finite real dense scores with NumComponentsFitted columns.');
            end
            X = double(scores) * obj.Loadings.';
            if any(~isfinite(X), 'all')
                error('patworks:multiway:MLPCARange', ...
                    'The reconstruction exceeds the finite double-precision range.');
            end
        end

        function X = reconstruct(obj, observations, options)
            %RECONSTRUCT - Restore the training or newly projected rows
            arguments
                obj
                observations = []
                options.StandardDeviations = []
            end
            patworks.multiway.internal.TensorOps.requireFitted(obj.IsFitted, "MLPCA");
            if isempty(observations)
                if ~isempty(options.StandardDeviations)
                    error('patworks:multiway:Uncertainties', ...
                        'Provide observations with new uncertainties.');
                end
                scores = obj.TrainingScores;
            else
                scores = obj.transform(observations, StandardDeviations=options.StandardDeviations);
            end
            X = obj.inverseTransform(scores);
        end

        function data = diagnostics(obj, X, options)
            %DIAGNOSTICS - Return independent-error weighted row residuals
            arguments
                obj
                X
                options.StandardDeviations = []
            end
            X = patworks.internal.unwrapData(X);
            [scores, details] = obj.transform(X, StandardDeviations=options.StandardDeviations);
            reconstructed = obj.inverseTransform(scores);
            [X, deviations] = patworks.multiway.internal.checkUncertainMatrix(X, options.StandardDeviations);
            weighted = sum(((X - reconstructed) ./ deviations).^2, 2);
            if any(~isfinite(weighted))
                error('patworks:multiway:MLPCARange', ...
                    'The diagnostic objective exceeds the finite double-precision range.');
            end
            data = struct( ...
                'Scores', scores, 'Reconstruction', reconstructed, ...
                'WeightedResiduals', weighted, 'Converged', obj.Converged, ...
                'ExitFlag', obj.ExitFlag, 'NumIterations', obj.NumIterations, ...
                'TerminationReason', obj.TerminationReason, 'Projection', details);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end

    properties (Dependent)
        XLoadings
    end

    methods
        function value = get.XLoadings(obj)
            value = obj.Loadings;
        end
    end

end

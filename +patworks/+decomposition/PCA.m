classdef PCA < patworks.Transformer
    %PCA - Principal component analysis: summarise spectra by a few scores
    %   OBJ = patworks.decomposition.PCA(NumComponents=A) creates an unfitted
    %   model; FITTED = fit(OBJ,X) (or fit(OBJ,D) for SpectralData D) centres
    %   the calibration spectra and finds the A directions of largest
    %   variance; transform(FITTED,XNEW) returns the scores of new samples.
    %   Use it to explore data, spot groups, trends and outliers, and as a
    %   step before a classifier or limit (T², Q). Use RobustPCA when
    %   outliers would pull the components, SparsePCA for loadings with few
    %   nonzero variables, and UMAP/TSNE for nonlinear maps.
    %
    %   Options:
    %       NumComponents   - a count, a fraction in (0,1) (keep the fewest
    %                         components explaining more than that share of
    %                         variance), or [] for all (default)
    %       Whiten          - transform returns scores with unit variance (false)
    %       Solver          - "full" (default; SVD), "covariance_eigh"
    %                         (eigendecomposition of X'X; fast for few
    %                         variables) or "randomized" (approximate, for
    %                         large data; needs an integer count)
    %       Seed            - seed of the randomized solver (0)
    %       Oversamples     - extra random directions, randomized solver (10)
    %       PowerIterations - power iterations, randomized solver (2)
    %       StoreCovariance - keep a compact factor of the calibration
    %                         covariance (CovarianceFactor), needed by
    %                         MissingX="tsr" (false)
    %       MissingX        - calibration data with missing values (NaN):
    %                         "error" (default; NaN is an error, as before)
    %                         or "em" (iterative imputation, see below)
    %       MaxIterations   - imputation iterations of MissingX="em" (500)
    %       Tolerance       - MissingX="em" stops when the imputed values
    %                         change by less than this, relative (1e-8)
    %
    %   Properties (after fit):
    %       XScores                - n-by-A calibration scores (never whitened)
    %       XLoadings              - p-by-A loadings (Components is A-by-p)
    %       ExplainedVarianceRatio - A-by-1 share of total variance
    %       ExplainedVariance      - A-by-1 score variances (n-1 divisor)
    %       SingularValues         - A-by-1 singular values of the centred X
    %       Mean, NoiseVariance (mean discarded variance),
    %       NumComponentsFitted, SolverFitted
    %       CovarianceFactor       - p-by-r F with F*F' the covariance of the
    %                                centred calibration X (StoreCovariance=true
    %                                or MissingX="em"; r <= min(n-1,p)), else []
    %       NumIterations, TerminationReason - imputation iterations and why
    %                                they stopped ("relative-change",
    %                                "maximum-iterations", or "complete-data"
    %                                when the calibration X had no NaN)
    %       NumMissing, MissingFraction - count and share of NaN entries in
    %                                the calibration X
    %       MissingIndices, ImputedValues - linear indices of those entries
    %                                and their imputed values: X(MissingIndices)
    %                                = ImputedValues gives the completed data
    %       Converged              - false when unfitted or when the
    %                                imputation stopped at MaxIterations
    %                                ("maximum-iterations"), else true
    %       LastRelativeChange     - relative update of the imputed values in
    %                                the last iteration (0 when nothing was
    %                                imputed)
    %       MaxAbsImputed, MaxAbsObserved - largest |imputed value| and
    %                                largest |observed value| of the variables
    %                                with gaps (0 when nothing was imputed;
    %                                LastRelativeChange and MaxAbsObserved
    %                                are NaN for a model saved by PATworks
    %                                1.1.0 or earlier that imputed gaps)
    %
    %   Methods: transform (scores; whitened when Whiten=true),
    %   transformLatent (raw scores), inverseTransform (rebuild spectra from
    %   scores), diagnostics (Scores, Reconstruction, Residuals, QResiduals,
    %   HotellingT2), fitTransform. All take SpectralData or a matrix;
    %   transform takes Metadata=M like other steps.
    %   transform, transformLatent and diagnostics take MissingX=M for new
    %   samples with missing variables (NaN):
    %       "error" - (default, unless fitted with MissingX="em") NaN is an
    %                 error, as before
    %       "tsr"   - trimmed score regression (Arteaga & Ferrer 2002;
    %                 recommended; the default for input with NaN when the
    %                 model was fitted with MissingX="em"); needs
    %                 StoreCovariance=true (or MissingX="em") at fit
    %       "pmp"   - projection to the model plane: least-squares fit of the
    %                 observed variables to the loadings (Nelson et al. 1996)
    %   Rows without NaN give exactly the scores of MissingX="error". A row
    %   with every variable missing is an error
    %   (patworks:missing:AllVariablesMissing). For rows with gaps,
    %   diagnostics computes QResiduals over the observed variables only (so
    %   Q is smaller than for a complete row), fills Reconstruction at the
    %   missing variables from the model, leaves Residuals NaN there, and
    %   computes HotellingT2 from the estimated scores.
    %
    %   Missing calibration values: with MissingX="em", fit accepts NaN in X
    %   and imputes it by iterative PCA (EM-PCA; Walczak and Massart 2001):
    %   gaps start at their column means, then a model with NumComponents
    %   components is fitted to the completed data (centring re-estimated
    %   each time) and the gaps are replaced by its reconstruction, until the
    %   imputed values change by less than Tolerance or MaxIterations is
    %   reached (warning patworks:missing:NotConverged, which states the last
    %   relative update and the largest imputed and observed magnitudes).
    %   The stored model (scores, loadings, variances) is the fit to the last
    %   completed matrix, also after that warning: check Converged (false
    %   when TerminationReason is "maximum-iterations"), LastRelativeChange,
    %   MaxAbsImputed against MaxAbsObserved, and ImputedValues before using
    %   it. A non-converged imputation can diverge, so a higher MaxIterations
    %   is no remedy: validate another way to fill the gaps inside each
    %   training fold. gridSearch and randomSearch count such a fit as a
    %   failed candidate (AllowNonconvergedEM=true to rank it anyway).
    %   NumComponents must leave fewer than min(n-1,p) components
    %   (patworks:missing:TooManyComponents); a variable missing in every
    %   sample (patworks:missing:AllSamplesMissing) or a sample with every
    %   variable missing (patworks:missing:AllVariablesMissing) is an error.
    %   Data without NaN give exactly the MissingX="error" model. The
    %   covariance factor of the completed data is always stored, and
    %   transform, transformLatent and diagnostics of such a model default
    %   to MissingX="tsr" for input with NaN; diagnostics of calibration rows
    %   with gaps therefore re-estimate their scores by TSR and sum Q over
    %   the observed variables only, as for new samples.
    %
    %   Notes:
    %       PCA centres internally but does not scale; put a StandardScaler
    %       first (in a Pipeline) when variables have different units.
    %       Each component's sign is fixed so that its largest loading is
    %       positive.
    %       Guide: docs/MODELS.md (explore).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=4), cal);
    %       patworks.plot.scores(model, cal, ColorBy="API");
    %       X = cal.X;
    %       X = X(1:5, :);
    %       X(2, 10:40) = NaN;                       % a gap in one spectrum
    %       t = transform(model, X, MissingX="pmp");  % scores of all 5 rows
    %       Xcal = cal.X;
    %       Xcal(3:5, 100:120) = NaN;                 % gaps in the calibration
    %       em = fit(patworks.decomposition.PCA(NumComponents=4, MissingX="em"), Xcal);
    %       fprintf("%d iterations (%s)\n", em.NumIterations, em.TerminationReason);
    %
    %   See also patworks.decomposition.RobustPCA, patworks.decomposition.SparsePCA,
    %   patworks.regression.PCR, patworks.plot.scores, patworks.plot.scree

    properties (SetAccess = private)
        NumComponents = []
        NumComponentsFitted = 0
        Components = []
        Mean = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        SingularValues = []
        NoiseVariance = []
        XScores = []
        NumSamples = 0
        Whiten = false
        Solver = "full"
        SolverFitted = ""
        Seed = 0
        Oversamples = 10
        PowerIterations = 2
        StoreCovariance = false
        CovarianceFactor = []
        MissingX = "error"
        MaxIterations = 500
        Tolerance = 1e-8
        NumIterations = 0
        TerminationReason = "unfitted"
        NumMissing = 0
        MissingFraction = 0
        MissingIndices = zeros(0, 1)
        ImputedValues = zeros(0, 1)
    end

    properties (SetAccess = private, Hidden)
        % Set by fit; a model saved by PATworks 1.1.0 or earlier loads
        % with the defaults, and its EM diagnostics then read NaN.
        EMDiagnosticsRecorded = false
        StoredLastRelativeChange = 0
        StoredMaxAbsObserved = 0
    end

    properties (Dependent, SetAccess = private)
        Converged % False when unfitted or the imputation stopped at MaxIterations
        LastRelativeChange % Relative update of the imputed values in the last iteration
        MaxAbsImputed % Largest absolute imputed value (0 without gaps)
        MaxAbsObserved % Largest absolute observed value of the variables with gaps
        XLoadings
    end

    methods
        function obj = PCA(options)
            arguments
                options.NumComponents {mustBeNumeric, mustBeReal, mustBeFinite} = []
                options.Whiten (1,1) {mustBeA(options.Whiten, 'logical')} = false
                options.Solver {mustBeTextScalar} = "full"
                options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
                options.Oversamples (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 10
                options.PowerIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 2
                options.StoreCovariance (1,1) {mustBeA(options.StoreCovariance, 'logical')} = false
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "em"])} = "error"
                options.MaxIterations (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 500
                options.Tolerance (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBePositive} = 1e-8
            end
            count = options.NumComponents;
            if ~isempty(count) && ...
                    (~isscalar(count) || count <= 0 || (count >= 1 && fix(count) ~= count))
                error('patworks:decomposition:InvalidComponentCount', ...
                    'NumComponents must be empty, a positive integer, or a variance fraction.');
            end
            solver = string(options.Solver);
            mustBeMember(solver, ["full", "randomized", "covariance_eigh"]);
            if solver == "randomized" && (isempty(count) || count < 1)
                error('patworks:decomposition:InvalidComponentCount', ...
                    'The randomized solver requires an integer component count.');
            end
            if options.Seed > 2^32 - 1
                error('patworks:decomposition:InvalidSeed', ...
                    'Seed must not exceed 2^32-1.');
            end
            obj.NumComponents = double(count);
            obj.Whiten = options.Whiten;
            obj.Solver = solver;
            obj.Seed = double(options.Seed);
            obj.Oversamples = double(options.Oversamples);
            obj.PowerIterations = double(options.PowerIterations);
            obj.StoreCovariance = options.StoreCovariance;
            obj.MissingX = string(options.MissingX);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
        end

        function Y = transform(obj, X, options)
            %TRANSFORM - Scores of new samples; MissingX="tsr"/"pmp" accepts NaN gaps
            arguments
                obj (1,1) patworks.decomposition.PCA
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "tsr", "pmp"])}
            end
            method = obj.missingMethod(options, X);
            if method == "error"
                Y = transform@patworks.Transformer(obj, X, Metadata=options.Metadata);
                return
            end
            [X, ~, metadata, source] = patworks.internal.unwrapData(X, [], options.Metadata);
            Y = obj.latentWithMissing(X, method);
            if obj.Whiten
                Y = whitenScores(Y, obj.ExplainedVariance);
            end
            if ~isempty(source)
                Y = patworks.internal.wrapOutput(Y, source, obj.transformMetadata(metadata));
            end
        end

        function loadings = get.XLoadings(obj)
            obj.requireFitted();
            loadings = obj.Components.';
        end

        function X = inverseTransform(obj, scores)
            %inverseTransform - Reconstruct predictors from retained scores
            arguments
                obj (1,1) {mustBeA(obj, 'patworks.decomposition.PCA')}
                scores {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
            end
            obj.requireFitted();
            scores = patworks.internal.matrix(scores);
            if size(scores, 2) ~= obj.NumComponentsFitted
                error('patworks:decomposition:ScoreSize', ...
                    'Scores must have one column per retained component.');
            end
            if obj.Whiten
                scores = scores .* sqrt(obj.ExplainedVariance).';
            end
            X = scores * obj.Components + obj.Mean;
        end

        function scores = transformLatent(obj, X, options)
            %transformLatent - Project raw scores independently of whitening
            %   Takes MissingX="error", "tsr" or "pmp" as transform.
            arguments
                obj (1,1) patworks.decomposition.PCA
                X {mustBeNumeric, mustBeReal, mustBeNonempty}
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "tsr", "pmp"])}
            end
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
                X = obj.validateTransformInput(X);
                scores = X * obj.Components.' - obj.Mean * obj.Components.';
            else
                scores = obj.latentWithMissing(X, method);
            end
        end

        function data = diagnostics(obj, X, options)
            %DIAGNOSTICS - Scores, reconstruction, Q residuals and Hotelling T²
            %   DATA = diagnostics(FITTED,X) returns Scores (raw), Reconstruction,
            %   Residuals, QResiduals (sum of squared residuals) and HotellingT2
            %   (sum of scores² over ExplainedVariance). MissingX="tsr"/"pmp"
            %   accepts NaN gaps; Q then sums over the observed variables only.
            arguments
                obj (1,1) patworks.decomposition.PCA
                X {patworks.internal.mustBeDataInput}
                options.MissingX {mustBeTextScalar, mustBeMember(options.MissingX, ["error", "tsr", "pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            if method == "error"
                X = obj.validateTransformInput(X);
                scores = X * obj.Components.' - obj.Mean * obj.Components.';
            else
                [scores, X] = obj.latentWithMissing(X, method);
            end
            reconstruction = scores * obj.Components + obj.Mean;
            residuals = X - reconstruction;
            variances = reshape(obj.ExplainedVariance, 1, []);
            informative = informativeComponents(variances);
            data = struct( ...
                'Scores', scores, ...
                'Reconstruction', reconstruction, ...
                'Residuals', residuals, ...
                'QResiduals', sum(residuals.^2, 2, 'omitnan'), ...
                'HotellingT2', sum(scores(:, informative).^2 ./ variances(informative), 2));
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of retained principal components
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.Transformer(obj, inputFeatures);
            names = patworks.decomposition.internal.componentNames("pca", obj.NumComponentsFitted);
        end

        function metadata = transformMetadata(obj, metadata)
            %transformMetadata - Replace spectral axes with component names
            arguments
                obj (1,1) {mustBeA(obj, 'patworks.decomposition.PCA')}
                metadata (1,1) {mustBeA(metadata, 'struct')}
            end
            obj.requireFitted();
            metadata = patworks.decomposition.internal.stripAxisMetadata( ...
                metadata, obj.getFeatureNamesOut());
        end
    end

    methods (Hidden)
        function tf = acceptsMissingX(obj)
            %acceptsMissingX - True when fit imputes NaN (MissingX="em")
            tf = obj.MissingX == "em";
        end

        function obj = withoutEMDiagnostics(obj)
            %withoutEMDiagnostics - The model as loaded from PATworks 1.1.0 or earlier
            %   Resets the stored EM diagnostics to their defaults, as load
            %   does for a model saved before they existed (for tests).
            obj.EMDiagnosticsRecorded = false;
            obj.StoredLastRelativeChange = 0;
            obj.StoredMaxAbsObserved = 0;
        end
    end

    methods
        function value = get.Converged(obj)
            value = ~any(string(obj.TerminationReason) == ["unfitted", "maximum-iterations"]);
        end

        function value = get.LastRelativeChange(obj)
            value = patworks.internal.emStoredDiagnostic(obj.TerminationReason, ...
                obj.EMDiagnosticsRecorded, obj.StoredLastRelativeChange);
        end

        function value = get.MaxAbsImputed(obj)
            value = 0;
            if ~isempty(obj.ImputedValues)
                value = max(abs(double(obj.ImputedValues)));
            end
        end

        function value = get.MaxAbsObserved(obj)
            value = patworks.internal.emStoredDiagnostic(obj.TerminationReason, ...
                obj.EMDiagnosticsRecorded, obj.StoredMaxAbsObserved);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            obj.NumIterations = 0;
            obj.TerminationReason = "complete-data";
            obj.NumMissing = 0;
            obj.MissingFraction = 0;
            obj.MissingIndices = zeros(0, 1);
            obj.ImputedValues = zeros(0, 1);
            obj.EMDiagnosticsRecorded = true;
            obj.StoredLastRelativeChange = 0;
            obj.StoredMaxAbsObserved = 0;
            if obj.MissingX == "em"
                gaps = isnan(X);
                if any(gaps, 'all')
                    observed = double(X(:, any(gaps, 1)));
                    observed = observed(~isnan(observed));
                    [X, iterations, reason, change] = obj.imputeCalibration(X);
                    obj.NumIterations = iterations;
                    obj.TerminationReason = reason;
                    obj.NumMissing = nnz(gaps);
                    obj.MissingFraction = nnz(gaps) / numel(gaps);
                    obj.MissingIndices = find(gaps);
                    obj.ImputedValues = X(gaps);
                    obj.StoredLastRelativeChange = double(change);
                    obj.StoredMaxAbsObserved = max([0; abs(observed)]);
                end
            end
            obj = obj.fitComplete(X);
            if ~obj.Converged
                warning('patworks:missing:NotConverged', ...
                    patworks.internal.emNotConvergedMessage( ...
                    patworks.internal.emConvergenceReport(obj), ""));
            end
        end

        function scores = transformCore(obj, X)
            scores = X * obj.Components.' - obj.Mean * obj.Components.';
            if obj.Whiten
                scores = whitenScores(scores, obj.ExplainedVariance);
            end
        end
    end

    methods (Access = private)
        function [filled, iterations, reason, change] = imputeCalibration(obj, X)
            % EM-PCA (Walczak and Massart 2001): alternate an A-component fit
            % of the completed data and replacing the gaps by its
            % reconstruction, until the imputed values stop changing.
            [n, p] = size(X);
            [filled, gaps] = patworks.internal.missingStart(X);
            work = obj;
            work.MissingX = "error";
            work.StoreCovariance = false;
            previous = filled(gaps);
            reason = "maximum-iterations";
            iterations = 0;
            change = 0;
            for iteration = 1:obj.MaxIterations
                work = work.fitComplete(filled);
                if iteration == 1 && work.NumComponentsFitted >= min(n - 1, p)
                    error('patworks:missing:TooManyComponents', ...
                        ['MissingX="em" needs fewer than min(samples-1, variables) = %d ' ...
                         'components; with %d the model reproduces the mean-filled ' ...
                         'data and cannot impute.'], min(n - 1, p), work.NumComponentsFitted);
                end
                rebuilt = work.XScores * work.Components + work.Mean;
                current = rebuilt(gaps);
                change = norm(current - previous) / max(norm(current), realmin);
                filled(gaps) = current;
                previous = current;
                iterations = iteration;
                if change <= obj.Tolerance
                    reason = "relative-change";
                    break
                end
            end
        end

        function obj = fitComplete(obj, X)
            [n, p] = size(X);
            if n < 2
                error('patworks:decomposition:TooFewSamples', ...
                    'PCA requires at least two calibration samples.');
            end
            maxRank = min(n, p);
            count = obj.NumComponents;
            if isempty(count)
                count = maxRank;
            elseif count >= 1 && count > maxRank
                error('patworks:decomposition:TooManyComponents', ...
                    'NumComponents must not exceed min(samples,features).');
            end

            obj.Mean = mean(X, 1);
            centered = X - obj.Mean;
            obj.SolverFitted = obj.Solver;
            [left, values, right, variances, totalVariance] = obj.decompose(X, centered, count);

            [~, positions] = max(abs(right), [], 1);
            signs = sign(right(sub2ind(size(right), positions, 1:size(right, 2))));
            signs(signs == 0) = 1;
            right = right .* signs;
            if ~isempty(left)
                left = left .* signs;
            end

            if count < 1
                if totalVariance <= 0
                    error('patworks:decomposition:ZeroVariance', ...
                        'A variance-fraction component count requires varying data.');
                end
                count = find(cumsum(variances) / totalVariance > count, 1);
                if isempty(count)
                    count = numel(variances);
                end
            end

            obj.NumSamples = n;
            obj.NumComponentsFitted = count;
            obj.NumFeaturesOut = count;
            obj.Components = right(:, 1:count).';
            obj.SingularValues = values(1:count);
            obj.ExplainedVariance = variances(1:count);
            obj.ExplainedVarianceRatio = variances(1:count) / totalVariance;

            obj.CovarianceFactor = [];
            if obj.StoreCovariance || obj.MissingX == "em"
                if obj.Solver == "randomized"
                    obj.CovarianceFactor = patworks.internal.covarianceFactor(centered);
                else
                    obj.CovarianceFactor = patworks.internal.covarianceFactor(right, values, n);
                end
            end

            obj.NoiseVariance = 0;
            if obj.Solver == "randomized" && count < maxRank
                discarded = max(totalVariance - sum(variances(1:count)), 0);
                obj.NoiseVariance = discarded / (maxRank - count);
            elseif count < numel(variances)
                obj.NoiseVariance = mean(variances(count + 1:end));
            end

            if isempty(left)
                obj.XScores = centered * right(:, 1:count);
            else
                obj.XScores = left(:, 1:count) .* values(1:count).';
            end
        end

        function method = missingMethod(obj, options, X)
            % MissingX of transform, transformLatent and diagnostics: as
            % given, else "tsr" for input with NaN and a model fitted with
            % MissingX="em", else "error".
            if isfield(options, 'MissingX')
                method = string(options.MissingX);
                return
            end
            method = "error";
            if obj.MissingX == "em"
                if isa(X, 'patworks.SpectralData')
                    X = X.X;
                end
                if isnumeric(X) && any(isnan(X), 'all')
                    method = "tsr";
                end
            end
        end

        function [scores, X] = latentWithMissing(obj, X, method)
            % Raw scores of rows that may contain NaN. Complete rows go
            % through the ordinary projection on a matrix of the same size
            % (NaN entries zero-filled), so they match MissingX="error" exactly.
            X = patworks.preprocessing.internal.missingMatrix(X);
            obj.requireFitted();
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', ...
                    'Expected %d variables, received %d.', obj.NumFeaturesIn, size(X, 2));
            end
            gaps = isnan(X);
            filled = X;
            filled(gaps) = 0;
            scores = filled * obj.Components.' - obj.Mean * obj.Components.';
            incomplete = any(gaps, 2);
            if any(incomplete)
                loadings = obj.Components.';
                scores(incomplete, :) = patworks.internal.missingScores( ...
                    X(incomplete, :) - obj.Mean, method, loadings, loadings, ...
                    obj.CovarianceFactor);
            end
        end

        function [left, values, right, variances, totalVariance] = decompose(obj, X, centered, count)
            [n, p] = size(centered);
            maxRank = min(n, p);
            if obj.Solver == "covariance_eigh"
                covariance = (centered.' * centered) / (n - 1);
                [right, variances] = eig((covariance + covariance.') / 2, 'vector');
                [variances, order] = sort(max(real(variances), 0), 'descend');
                right = real(right(:, order(1:maxRank)));
                variances = variances(1:maxRank);
                values = sqrt(variances * (n - 1));
                left = [];
                totalVariance = sum(variances);
                return
            end
            if obj.Solver == "randomized"
                totalVariance = sum(var(X, 0, 1));
                [left, values, right] = randomizedSVD(centered, count, ...
                    obj.Oversamples, obj.PowerIterations, obj.Seed);
            else
                [left, singular, right] = svd(centered, 'econ');
                values = diag(singular);
            end
            nValues = numel(values);
            right = right(:, 1:nValues);
            left = left(:, 1:nValues);
            variances = values.^2 / (n - 1);
            if obj.Solver ~= "randomized"
                totalVariance = sum(variances);
            end
        end

        function requireFitted(obj)
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', ...
                    'Fit the PCA model and retain its returned value first.');
            end
        end
    end
end

function [left, values, right] = randomizedSVD(X, count, oversamples, iterations, seed)
    transposed = size(X, 1) < size(X, 2);
    if transposed
        X = X.';
    end
    directions = min(count + oversamples, min(size(X)));
    stream = RandStream('mt19937ar', 'Seed', seed);
    [basis, ~] = qr(X * randn(stream, size(X, 2), directions), 0);
    for index = 1:iterations
        [dual, ~] = qr(X.' * basis, 0);
        [basis, ~] = qr(X * dual, 0);
    end
    [smallLeft, singular, right] = svd(basis.' * X, 'econ');
    left = basis * smallLeft;
    values = diag(singular);
    if transposed
        temporary = left;
        left = right;
        right = temporary;
    end
end

function mask = informativeComponents(variances)
    % Components above the numerical rank of the centred data. A count above
    % that rank (the default keeps min(n, p), one more than n rows support)
    % adds directions with variance near zero; dividing by it turned the
    % rounding noise of a new sample into scores and T2 of 1e15 and beyond.
    scale = sqrt(reshape(variances, 1, []));
    mask = scale > 1e-12 * max([scale, 0]);
end

function scores = whitenScores(scores, variances)
    % Unit-variance scores; numerically null components are set to zero.
    informative = informativeComponents(variances);
    scale = sqrt(reshape(variances, 1, []));
    scores(:, informative) = scores(:, informative) ./ scale(informative);
    scores(:, ~informative) = 0;
end

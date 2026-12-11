function S = sampleDiagnosticsSupport(model)
    %sampleDiagnosticsSupport - Which sampleDiagnostics columns a model has, and why not the others
    %   S = patworks.diagnostics.sampleDiagnosticsSupport(MODEL) tells,
    %   without computing anything and without raising an error, whether
    %   patworks.diagnostics.sampleDiagnostics accepts MODEL and which of
    %   its columns hold numbers for it. Use it to build a view (which
    %   columns to plot, which to grey out with a reason) before calling
    %   sampleDiagnostics. MODEL may be fitted or not: the answer depends
    %   only on the model type, its options and the Pipeline steps before it.
    %
    %   Inputs:
    %       MODEL - an estimator, or a Pipeline ending in one (any value is
    %               accepted; an unsupported one gives Supported=false)
    %
    %   Result S (struct):
    %       Supported   - true when sampleDiagnostics accepts MODEL
    %       ModelKind   - "pls", "pcr", "plsda", "robustpls", "kernelpls",
    %                     or "" when not supported
    %       Estimator   - class of the final estimator (text)
    %       Reason      - why MODEL is not supported ("" when supported);
    %                     the message of patworks:diagnostics:UnsupportedModel
    %       Columns     - every column of the result table, in order
    %       Available   - the columns that hold numbers for MODEL
    %       Unavailable - table (Column, Reason): columns that are NaN (or
    %                     "not-assessed") for every row, with the reason
    %       TrainingOnly - table (Column, Reason): columns that hold numbers
    %                     for the training rows only (NaN for other rows)
    %       Limits      - names of the fields of the LIMITS output
    %       References  - the papers behind the statistics (text)
    %
    %   Per model (details in docs/DIAGNOSTICS.md):
    %       PLS       - everything (T², Q, leverage, studentized residual,
    %                   Cook's distance; Cook's for training rows only, see
    %                   TrainingOnly).
    %       PCR       - everything; T² and Q of the principal-component
    %                   (PCA) part, residuals and Cook's distance of the
    %                   regression on the scores. FitIntercept=false is not
    %                   supported (uncentred scores have no T²).
    %       PLSDA     - T², Q and leverage of its latent space; the residual
    %                   of the class indicator of class Response (the
    %                   per-class score residual); Class and PredictedClass.
    %                   No studentized residual and no Cook's distance.
    %       RobustPLS - robust score and orthogonal distances with the
    %                   cutoffs of Hubert & Vanden Branden (2003), also as
    %                   T2 (squared score distance) and Q (squared orthogonal
    %                   distance); standardized residual; archetypes from
    %                   the robust outlier maps. No leverage,
    %                   studentized residual or Cook's distance.
    %       KernelPLS - exact feature-space leverage and the studentized
    %                   residual. No T², Q or Cook's distance.
    %
    %   The answer is about the model; the data can still be refused:
    %   spectra with NaN or Inf (patworks:diagnostics:MissingValues, also
    %   for a model fitted with MissingX="em") and training rows that are
    %   not the model's calibration samples
    %   (patworks:diagnostics:InfluenceCalibrationOnly).
    %
    %   Example:
    %       S = patworks.diagnostics.sampleDiagnosticsSupport(patworks.classification.PLSDA());
    %       disp(S.Available)
    %       disp(S.Unavailable)
    %
    %   See also patworks.diagnostics.sampleDiagnostics,
    %   patworks.diagnostics.regressionInfluence
    arguments
        model
    end
    common = ["Row" "SampleID" "Occurrence" "Cohort" "Training" "Reference" ...
        "Predicted" "Residual" "Leverage" "StudentizedResidual" "T2" "Q" ...
        "CooksDistance" "ReducedT2" "ReducedQ" "NormalizedCooksD" ...
        "AbsStudentizedY" "Archetype"];
    commonLimits = ["T2Critical" "T2CalibrationLimit" "T2PredictionLimit" "QCritical" "CooksDCutoff" ...
        "Confidence" "StudentizedCutoff" "Response" "Method" "NumTraining" "NumComponents" ...
        "ModelKind" "Unavailable" "TrainingOnly" "References" "StableComponents"];
    S = struct('Supported', false, 'ModelKind', "", 'Estimator', "", 'Reason', "", ...
        'Columns', common, 'Available', strings(1, 0), ...
        'Unavailable', table(strings(0, 1), strings(0, 1), 'VariableNames', {'Column', 'Reason'}), ...
        'TrainingOnly', table(strings(0, 1), strings(0, 1), 'VariableNames', {'Column', 'Reason'}), ...
        'Limits', commonLimits, 'References', strings(1, 0));

    [estimator, prefix] = splitModel(model);
    if isempty(estimator)
        S.Reason = "sampleDiagnostics needs a model object (an estimator or a Pipeline ending in one).";
        return
    end
    S.Estimator = string(class(estimator));
    cook = "Cook (1977), Technometrics 19(1), 15-18, DOI 10.1080/00401706.1977.10489493";
    hotelling = "Jackson (1991), A User's Guide to Principal Components, Wiley (Hotelling T²); " + ...
        "Tracy, Young & Mason (1992), J. Quality Technology 24(2), 88-95 (exact T² limits of calibration and new rows)";
    jackson = "Jackson & Mudholkar (1979), Technometrics 21(3), 341-349 (Q limit)";
    hat = "Hoaglin & Welsch (1978), The American Statistician 32(1), 17-22 (hat values)";
    switch S.Estimator
        case "patworks.regression.PLS"
            kind = "pls";
            S.References = [hotelling jackson hat cook];
        case "patworks.regression.PCR"
            kind = "pcr";
            if ~estimator.FitIntercept
                S.Reason = "sampleDiagnostics supports PCR with FitIntercept=true only: " + ...
                    "without centring the scores are not centred, so Hotelling T² and the " + ...
                    "1/N term of the leverage are undefined. Refit with FitIntercept=true or use " + ...
                    "patworks.diagnostics.regressionInfluence.";
                return
            end
            S.References = [hotelling jackson hat cook];
        case "patworks.classification.PLSDA"
            kind = "plsda";
            S.Columns = [common "Class" "PredictedClass"];
            S.Limits = [commonLimits "Classes" "Class"];
            S.References = [hotelling jackson hat ...
                "Barker & Rayens (2003), J. Chemometrics 17(3), 166-173 (PLS-DA as PLS on class indicators)"];
            S.Unavailable = unavailable( ...
                "StudentizedResidual", "PLS-DA responses are 0/1 class indicators: there is no Gaussian error model, so the residual is not studentized.", ...
                "CooksDistance", "No published Cook's distance applies to PLS-DA: Cook (1977) is a least-squares deletion statistic, and the nearest-centroid decision of PLS-DA is not a least-squares fit.", ...
                "NormalizedCooksD", "Cook's distance is not defined for PLS-DA.", ...
                "AbsStudentizedY", "The residual of PLS-DA is not studentized.");
        case "patworks.regression.RobustPLS"
            kind = "robustpls";
            S.Columns = [common "ScoreDistance" "OrthogonalDistance" "StandardizedResidual"];
            S.Limits = [commonLimits "ScoreCutoff" "OrthogonalCutoff" "StandardizedResidualCutoff"];
            S.References = ["Hubert & Vanden Branden (2003), J. Chemometrics 17(10), 537-549, sec. 5 (score and orthogonal distances, cutoffs, standardized residuals)" ...
                "Hubert, Rousseeuw & Vanden Branden (2005), Technometrics 47(1), 64-79, sec. 4 (orthogonal-distance cutoff)"];
            robust = "RobustPLS is a reweighted robust fit: the least-squares hat matrix does not describe it.";
            S.Unavailable = unavailable( ...
                "Leverage", robust + " Use ScoreDistance (Hubert & Vanden Branden 2003).", ...
                "StudentizedResidual", robust + " Use StandardizedResidual (residual over the robust residual scale).", ...
                "CooksDistance", robust + " Cook's distance is a least-squares deletion statistic; no robust Cook's distance is published for RSIMPLS.", ...
                "NormalizedCooksD", "Cook's distance is not defined for RobustPLS.", ...
                "AbsStudentizedY", "The residual of RobustPLS is standardized, not studentized (see StandardizedResidual).");
        case "patworks.regression.KernelPLS"
            kind = "kernelpls";
            S.References = ["Rosipal & Trejo (2001), J. Mach. Learn. Res. 2, 97-123, eq. for Y-hat = T*T'*Y (feature-space hat matrix)" hat];
            S.Unavailable = unavailable( ...
                "T2", "Kernel PLS scores live in an implicit feature space; PATworks reports only what is exact there (the leverage), not a T² limit that assumes Gaussian scores.", ...
                "Q", "The feature-space X residual of kernel PLS has no limit that PATworks can compute exactly.", ...
                "CooksDistance", "No published Cook's distance applies to kernel PLS.", ...
                "ReducedT2", "T² is not computed for kernel PLS.", ...
                "ReducedQ", "Q is not computed for kernel PLS.", ...
                "NormalizedCooksD", "Cook's distance is not defined for kernel PLS.", ...
                "Archetype", "The triage archetype needs T² and Q, which kernel PLS does not have ('not-assessed').");
        otherwise
            S.Reason = unsupportedReason(S.Estimator);
            return
    end
    prefixReason = checkPrefix(prefix);
    if prefixReason ~= ""
        S.Reason = prefixReason;
        return
    end
    if kind == "pls" || kind == "pcr"
        S.TrainingOnly = unavailable( ...
            "CooksDistance", "Cook's distance is a deletion statistic (Cook 1977): a row outside the fit has no deletion influence, so it is NaN for non-training rows.", ...
            "NormalizedCooksD", "Cook's distance is defined for training rows only.");
    end
    S.Supported = true;
    S.ModelKind = kind;
    S.Available = setdiff(S.Columns, S.Unavailable.Column, 'stable');
end

function T = unavailable(varargin)
    columns = string(varargin(1:2:end)).';
    reasons = string(varargin(2:2:end)).';
    T = table(columns, reasons, 'VariableNames', {'Column', 'Reason'});
end

function [estimator, prefix] = splitModel(model)
    estimator = [];
    prefix = {};
    if ~isscalar(model) || ~isobject(model)
        return
    end
    steps = flatten(model, 0);
    if isempty(steps)
        return
    end
    estimator = steps{end};
    prefix = steps(1:end-1);
end

function steps = flatten(model, depth)
    if isa(model, 'patworks.Pipeline') && depth < 16
        steps = {};
        for k = 1:numel(model.Steps)
            steps = [steps, flatten(model.Steps{k}, depth + 1)]; %#ok<AGROW>
        end
    else
        steps = {model};
    end
end

function reason = checkPrefix(prefix)
    reason = "";
    for k = 1:numel(prefix)
        step = prefix{k};
        name = string(class(step));
        if ~isa(step, 'patworks.Transformer') || isa(step, 'handle') || ...
                startsWith(name, "patworks.augmentation.")
            reason = "sampleDiagnostics needs a deterministic, row-preserving preprocessing " + ...
                "prefix; step " + k + " of the Pipeline (" + name + ") is not one.";
            return
        end
    end
end

function reason = unsupportedReason(name)
    base = "sampleDiagnostics supports PLS, PCR, PLSDA, RobustPLS and KernelPLS " + ...
        "(alone or at the end of a Pipeline), not " + name + ". ";
    switch name
        case "patworks.regression.MLR"
            reason = base + "For MLR use patworks.diagnostics.regressionInfluence (leverage and Cook's distance).";
        case {"patworks.decomposition.PCA", "patworks.decomposition.RotatedPCA", "patworks.decomposition.SparsePCA"}
            reason = base + "A PCA model has no response: use patworks.outliers.HotellingT2 and QResiduals.";
        case "patworks.regression.HuberPLS"
            reason = base + "HuberPLS reweights samples by their residuals; no hat matrix or Cook's distance is defined for it.";
        case "patworks.regression.LocallyWeightedPLS"
            reason = base + "LocallyWeightedPLS fits a separate local model for every prediction, so there is no single latent space for T², Q or leverage.";
        case "patworks.classification.SIMCA"
            reason = base + "SIMCA has one PCA model per class: use patworks.outliers.HotellingT2 and QResiduals on each class model.";
        otherwise
            reason = base + "It has no latent space with defined T², Q or leverage; use its residuals.";
    end
end

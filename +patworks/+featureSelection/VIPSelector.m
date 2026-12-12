classdef VIPSelector < patworks.featureSelection.internal.Selector
    %VIPSelector - Keep the variables with high VIP in an already fitted PLS model
    %   OBJ = patworks.featureSelection.VIPSelector(MODEL,Threshold=T) computes
    %   the Variable Importance in Projection (VIP) of every variable from the
    %   fitted PLS or PLSDA MODEL (or a Pipeline ending in one), without
    %   refitting it, and keeps the variables with VIP above T.
    %   FITTED = fit(OBJ,X) computes the scores; transform(FITTED,X) keeps the
    %   selected columns. Use it to inspect or reuse the selection of a final
    %   model; use FoldPLSSelector inside a Pipeline that is cross-validated or
    %   searched, so that the selection is refitted on every training fold.
    %
    %   Options:
    %       Threshold - keep variables with VIP strictly above it (default 1, the
    %                   usual "above average" rule)
    %
    %   Properties:
    %       FeatureScores - 1-by-p VIP of each variable
    %       Model         - MODEL as given; Estimator - its final PLS step
    %       SupportMask   - kept variables; getSupport(FITTED) returns it
    %                       (Indices=true: the variable numbers)
    %
    %   Notes:
    %       X must have the width of the data the final PLS saw (after the
    %       pipeline's preprocessing); VIP itself uses only the model.
    %       VIP_j = sqrt(p * sum_a SSY_a w_ja^2 / sum_a SSY_a), with w_a the
    %       unit NIPALS weights (XWeights, for every PLS Algorithm) and
    %       SSY_a = ||q_a||^2 t_a't_a the response sum of squares the LV
    %       explains, which does not depend on the score scale; for one
    %       response VIP is the same for all four algorithms. With several
    %       responses (PLS2, PLS-DA) SSY_a is pooled over the responses
    %       (sum_k q_ak^2 t_a't_a), so there is one VIP per variable, the
    %       definition of Wold, Johansson & Cocchi (1993); bootstrapPLS
    %       instead reports one VIP per response (SSY_ak = q_ak^2 t_a't_a,
    %       the single-response form of Chong & Jun 2005), so for several
    %       responses its VIP.Original does not equal FeatureScores.
    %       MODEL was fitted on all its data, so CV of a pipeline containing
    %       this selector leaks; searches reject it.
    %       transform warns (patworks:featureSelection:NoFeaturesSelected) when nothing is kept.
    %
    %   References:
    %       Wold, S., Johansson, E. and Cocchi, M. (1993). PLS - partial
    %         least-squares projections to latent structures. In: Kubinyi, H.
    %         (ed.), 3D QSAR in Drug Design, ESCOM, Leiden, 523-550.
    %       Chong, I.-G. and Jun, C.-H. (2005). Performance of some variable
    %         selection methods when multicollinearity is present. Chemom. Intell.
    %         Lab. Syst. 78, 103-112.
    %       With several responses each LV is weighted by the sum of its squared
    %       Y loadings times its score sum of squares (pooled VIP; see Notes).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       vip = fit(patworks.featureSelection.VIPSelector(model), cal);
    %       patworks.plot.regions(vip, cal);
    %
    %   See also FoldPLSSelector, SRSelector, patworks.plot.importance,
    %   patworks.plot.regions

    properties (SetAccess = private)
        Model
        Estimator
        Threshold = 1
        FeatureScores = []
    end

    methods
        function obj = VIPSelector(model,options)
            arguments
                model
                options.Threshold (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative} = 1
            end
            if isnan(options.Threshold)
                error('patworks:featureSelection:InvalidThreshold','Threshold must be nonnegative.');
            end
            obj.Estimator = patworks.featureSelection.internal.fittedPLS(model);
            obj.Model = model;
            obj.Threshold = double(options.Threshold);
        end
    end

    methods (Access=protected)
        function obj = fitCore(obj,X)
            model = obj.Estimator;
            if size(X,2)~=model.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch','X must have the final PLS model predictor width.');
            end
            responseSS = vecnorm(double(model.YLoadings),2,1).^2;
            scoreSS = vecnorm(double(model.XScores),2,1).^2;
            componentSS = responseSS.*scoreSS;
            numerator = model.NumFeaturesIn * ...
                sum(componentSS.*double(model.XWeights).^2,2);
            obj.FeatureScores = reshape(sqrt(numerator/sum(componentSS)),1,[]);
            obj = obj.setMask(obj.FeatureScores>obj.Threshold);
        end
    end
end

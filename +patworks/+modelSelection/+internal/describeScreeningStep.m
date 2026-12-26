function [label, kind, isRowStateless] = describeScreeningStep(step, metadata)
    %describeScreeningStep - Format concise recipe labels and classify step locality
    %   [LABEL, KIND, ROWSTATELESS] = describeScreeningStep(STEP, METADATA)
    %   produces a concise human-readable token for STEP, classifies its role
    %   ("none", "preprocessing", "selection"), and determines whether STEP
    %   is strictly row-independent (safe to hoist across CV splits with zero
    %   cross-sample data leakage).

    if nargin < 2
        metadata = struct();
    end
    if isempty(step) || (isstring(step) || ischar(step)) && strcmpi(string(step), "none")
        label = "None";
        kind = "none";
        isRowStateless = true;
        return
    end

    if isa(step, 'patworks.Pipeline')
        % A Pipeline is one option: label its steps in order, hoist it only
        % when every step is row-wise, and call it a selection only when
        % every step selects variables.
        inner = step.Steps;
        labels = strings(1, numel(inner));
        kinds = strings(1, numel(inner));
        stateless = false(1, numel(inner));
        for k = 1:numel(inner)
            [labels(k), kinds(k), stateless(k)] = ...
                patworks.modelSelection.internal.describeScreeningStep(inner{k}, metadata);
        end
        label = strjoin(labels, "+");
        kind = "preprocessing";
        if all(kinds == "selection")
            kind = "selection";
        end
        isRowStateless = all(stateless) && ~step.IsFitted;
        return
    end

    cls = string(class(step));
    short = extractAfter(cls, asManyOfPattern(wildcardPattern + "."));
    if strlength(short) == 0
        short = cls;
    end

    % Row-stateless transformers depend ONLY on each row independently or fixed parameters.
    % AsLS, ArPLS and AirPLS correct every spectrum from unit weights since
    % 1.0 (up to 0.20 they warm-started from the first fitted spectrum and
    % were wrongly listed here). tests/RowWiseStepsTest.m checks every class
    % named here: a fit on other rows must change nothing. A class that does
    % so only for some option values gets a condition below, not an entry.
    rowStatelessClasses = [ ...
        "patworks.preprocessing.SavGol", ...
        "patworks.preprocessing.MeanFilter", ...
        "patworks.preprocessing.MedianFilter", ...
        "patworks.preprocessing.HampelFilter", ...
        "patworks.preprocessing.ModifiedSincFilter", ...
        "patworks.preprocessing.NorrisWilliamsDerivative", ...
        "patworks.preprocessing.SIMCADerivative", ...
        "patworks.preprocessing.SNV", ...
        "patworks.preprocessing.RNV", ...
        "patworks.preprocessing.SubsetSNV", ...
        "patworks.preprocessing.VectorNormalizer", ...
        "patworks.preprocessing.RangeNormalizer", ...
        "patworks.preprocessing.BandNormalizer", ...
        "patworks.preprocessing.PeakNormalizer", ...
        "patworks.preprocessing.CenteredVectorNormalizer", ...
        "patworks.preprocessing.AirPLS", ...
        "patworks.preprocessing.ArPLS", ...
        "patworks.preprocessing.AsLS", ...
        "patworks.preprocessing.ConstantBaseline", ...
        "patworks.preprocessing.SplineBaseline", ...
        "patworks.preprocessing.LinearBaseline", ...
        "patworks.preprocessing.PolynomialBaseline", ...
        "patworks.preprocessing.RubberbandBaseline", ...
        "patworks.preprocessing.IModPolyBaseline", ...
        "patworks.preprocessing.SNIPBaseline", ...
        "patworks.preprocessing.TopHatBaseline", ...
        "patworks.preprocessing.ReferenceBaseline", ...
        "patworks.preprocessing.BackgroundFit", ...
        "patworks.preprocessing.BEADS", ...
        "patworks.preprocessing.GaussianSmoother", ...
        "patworks.preprocessing.LOWESSSmoother", ...
        "patworks.preprocessing.WaveletDenoiser", ...
        "patworks.preprocessing.NonNegativeClip", ...
        "patworks.preprocessing.IntensityConverter", ...
        "patworks.preprocessing.RangeSelector", ...
        "patworks.preprocessing.IndexSelector"];
    isRowStateless = ismember(cls, rowStatelessClasses);
    if ismember(cls, ["patworks.preprocessing.WhittakerFilter", "patworks.preprocessing.PSplineSmoother"])
        % A given Lambda is a fixed smoother. "gcv" and "cv" choose lambda
        % from the spectra (LambdaScope="calibration": from all calibration
        % rows), so they stay per fold. So does Lambda=0 of the P-spline:
        % its system can be singular, and rounding is then not bounded.
        isRowStateless = isnumeric(step.Lambda) && step.Lambda > 0;
    end
    if isRowStateless && isprop(step, 'Dimension') && ~isequal(step.Dimension, 2)
        % SavGol and ModifiedSincFilter with Dimension=1 filter each
        % variable across neighbouring samples (as linearFilterMatrix).
        isRowStateless = false;
    end
    if ~isRowStateless && isa(step, 'patworks.Transformer')
        % Steps outside PATworks opt in through the isRowWise hook.
        isRowStateless = isequal(step.isRowWise(), true) && ~step.IsFitted;
    end

    if startsWith(cls, "patworks.featureSelection.") || ...
            ismember(cls, ["patworks.preprocessing.IndexSelector", "patworks.preprocessing.RangeSelector"])
        kind = "selection";
    else
        kind = "preprocessing";
    end

    label = formatShortLabel(step, short, metadata);
end

function label = formatShortLabel(step, short, metadata)
    switch short
        case "SavGol"
            label = sprintf("SavGol(W=%d,P=%d,D=%d)", step.Window, step.PolyOrder, step.Derivative);
        case {"MeanFilter", "MedianFilter", "HampelFilter", "ModifiedSincFilter", "SIMCADerivative"}
            label = sprintf("%s(W=%d)", short, step.Window);
        case "NorrisWilliamsDerivative"
            label = sprintf("NorrisWilliams(W=%d,G=%d,D=%d)", step.Window, step.GapSize, step.Derivative);
        case "WhittakerFilter"
            label = sprintf("Whittaker(%.0e)", step.Lambda);
        case "AsLS"
            label = sprintf("AsLS(%.0e,p=%.3g)", step.Lambda, step.Asymmetry);
        case {"AirPLS", "ArPLS"}
            label = sprintf("%s(%.0e)", short, step.Lambda);
        case "EMSC"
            label = sprintf("EMSC(Ord=%d)", step.Order);
        case "StandardScaler"
            if step.WithMean && step.WithStd
                label = "AutoScale";
            elseif step.WithMean
                label = "MeanCenter";
            elseif step.WithStd
                label = "UnitVar";
            else
                label = "IdentityScale";
            end
        case "VectorNormalizer"
            label = sprintf("VecNorm(L%g)", step.LNorm);
        case "PolynomialBaseline"
            label = sprintf("PolyBase(Ord=%d)", step.Order);
        case "IndexSelector"
            feats = step.Features;
            if isnumeric(feats) && ~isempty(feats)
                if numel(feats) > 1 && all(diff(feats(:)) == 1)
                    if isfield(metadata, 'XAxis') && isnumeric(metadata.XAxis) && ...
                            max(feats) <= numel(metadata.XAxis)
                        ax = metadata.XAxis;
                        label = sprintf("Interval[%.4g..%.4g](%d)", ax(feats(1)), ax(feats(end)), numel(feats));
                    else
                        label = sprintf("Interval[%d:%d]", feats(1), feats(end));
                    end
                else
                    label = sprintf("IndexSel(%d vars)", numel(feats));
                end
            else
                label = "IndexSel";
            end
        case "RangeSelector"
            if isprop(step, 'Ranges') && ~isempty(step.Ranges)
                bounds = compose("%.4g..%.4g", min(step.Ranges, [], 2), max(step.Ranges, [], 2));
                label = sprintf("Ranges[%s]", strjoin(reshape(bounds, 1, []), ","));
            else
                label = sprintf("Range[%s..%s]", boundText(step.Start, "first"), ...
                    boundText(step.End, "end"));
            end
        case "FoldPLSSelector"
            if ~isempty(step.TopK)
                label = sprintf("%s(TopK=%d)", upper(step.Method), step.TopK);
            else
                label = sprintf("%s(>%.3g)", upper(step.Method), step.Threshold);
            end
        case {"VIPSelector", "SRSelector"}
            label = sprintf("%s(>%.3g)", erase(short, "Selector"), step.Threshold);
        case "IntervalPLSSelector"
            switch step.Strategy
                case "single"
                    label = sprintf("iPLS(W=%d)", step.Width);
                case "forward"
                    label = sprintf("fwd-iPLS(W=%d)", step.Width);
                    if ~isempty(step.MaxIntervals)
                        label = sprintf("fwd-iPLS(W=%d,max=%d)", step.Width, step.MaxIntervals);
                    end
                otherwise
                    label = sprintf("bwd-iPLS(W=%d,min=%d)", step.Width, step.MinIntervals);
            end
        case "SPASelector"
            label = sprintf("SPA(%d)", step.NumVariables);
        case "CovSelSelector"
            label = sprintf("CovSel(%d)", step.TopK);
        case "CARSSelector"
            label = sprintf("CARS(%d)", step.NumIterations);
        case "MCUVESelector"
            if ~isempty(step.TopK)
                label = sprintf("MCUVE(TopK=%d)", step.TopK);
            else
                label = sprintf("MCUVE(>%.3g)", step.Threshold);
            end
        case {"OSC", "OPLSFilter", "DirectOrthogonalization", "EPO"}
            label = sprintf("%s(%d)", short, step.NumComponents);
        case "GLSW"
            label = sprintf("GLSW(a=%.2g)", step.Alpha);
        otherwise
            label = short;
    end
end

function text = boundText(value, fallback)
    % An omitted RangeSelector limit is shown by name, e.g. Range[1100..end].
    if isempty(value)
        text = fallback;
    else
        text = sprintf("%.4g", value);
    end
end

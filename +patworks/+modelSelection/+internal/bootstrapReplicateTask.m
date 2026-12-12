function out = bootstrapReplicateTask(context, index, rows, offset, wildMult, precomputed)
    %bootstrapReplicateTask - Fit one native bootstrap draw with worker-local cleanup
    %   OUT = bootstrapReplicateTask(CONTEXT, INDEX, ROWS, OFFSET, WILD) returns
    %   aligned latent quantities, optional OOB/query predictions, or a
    %   recorded failure without mutating caller RNG state.
    %   OUT = bootstrapReplicateTask(..., PRECOMPUTED) skips the fit and uses
    %   the replicate's quantities from the batched PLS1 engine: a struct
    %   with Values (RegressionCoefficients, Loadings, Weights, VIP; Scores
    %   empty), OOBRows, OOBPred and QueryPred. Alignment and pruning are the
    %   same as for a fitted replicate.
    %
    %   See also patworks.modelSelection.bootstrapPCA, patworks.modelSelection.bootstrapPLS

    if nargin < 5
        wildMult = [];
    end
    if nargin < 6
        precomputed = [];
    end
    k = context.NumComponents;
    emptyAlignment = struct( ...
        'CorrelationsBefore', nan(1, k), 'CorrelationsAfter', nan(1, k), ...
        'RotationMagnitude', NaN, 'ComponentsAvailable', NaN, 'Reflection', false, ...
        'RotationDeterminant', NaN, 'AlignmentObjectiveBefore', NaN, ...
        'AlignmentObjectiveAfter', NaN);
    out = struct( ...
        'Success', false, 'Values', struct(), 'Alignment', emptyAlignment, ...
        'OOBRows', zeros(0, 1), 'OOBPred', [], 'QueryPred', [], ...
        'ErrorIdentifier', "", 'Message', "");

    try
        originalStream = RandStream.getGlobalStream();
        state = originalStream.State;
        restoreRep = onCleanup(@() restoreRandom(originalStream, state));
        stream = RandStream('mrg32k3a', 'Seed', double(context.Seed));
        stream.Substream = offset + index;
        RandStream.setGlobalStream(stream);
        innerScope = patworks.internal.serialExecutionScope(1); %#ok<NASGU>

        if isempty(precomputed)
            current = context.Template;
            if context.Kind == "pca"
                count = min([k + context.ExtraComponents, numel(rows) - 1, context.NumFeatures]);
                if count < k
                    error('patworks:modelSelection:RankDeficient', ...
                        'A resample has too few rows for retained axes.');
                end
                current = rebuildPCAComponents(context.Template, count);
            end

            yr = [];
            if context.Kind == "pls"
                % Wild bootstrap: y* = yhat + v.*e with the raw residuals e
                % of the full model (no leverage or HC rescaling), X fixed.
                % Raw residuals are slightly too small on average (by the
                % model's degrees of freedom); for PLS those have no simple
                % closed form, so no correction is applied.
                if ~isempty(wildMult)
                    yr = context.YHat + wildMult .* context.YResiduals;
                else
                    yr = context.Y(rows, :);
                end
            end

            sampleNames = fieldnames(context.SampleMetadata);
            metadata = patworks.modelSelection.internal.sliceMetadata( ...
                context.Metadata, context.SampleMetadata, rows, sampleNames);
            [repModel, value, fmeta] = patworks.modelSelection.internal.fitBootstrapModel( ...
                context.Kind, current, context.X(rows, :), yr, metadata, k);
            if ~isequal(fmeta.FeatureNames, context.ExpectedFeatures)
                error('patworks:modelSelection:FeatureIdentity', ...
                    ['A replicate modelled different variables than the full fit. A step ' ...
                    'that selects variables from the data (e.g. FoldPLSSelector) chooses ' ...
                    'different variables in each replicate; bootstrapPLS needs the same ' ...
                    'variables in every replicate.']);
            end

            if context.CollectOOB
                nTotal = size(context.X, 1);
                inBag = false(nTotal, 1);
                inBag(rows) = true;
                oobRows = find(~inBag);
                if ~isempty(oobRows)
                    oobMeta = patworks.modelSelection.internal.sliceMetadata( ...
                        context.Metadata, context.SampleMetadata, oobRows, sampleNames);
                    out.OOBRows = oobRows;
                    out.OOBPred = double(repModel.predict(context.X(oobRows, :), Metadata=oobMeta));
                end
                if ~isempty(context.QueryX)
                    out.QueryPred = double(repModel.predict( ...
                        context.QueryX, Metadata=context.QueryMetadata));
                end
            end
        else
            value = precomputed.Values;
            if context.CollectOOB
                out.OOBRows = precomputed.OOBRows;
                out.OOBPred = precomputed.OOBPred;
                out.QueryPred = precomputed.QueryPred;
            end
        end

        % Each row's first appearance in the draw: duplicates carry the same
        % score, and the full-model scores of the same samples are the
        % target of a scores-based Procrustes alignment.
        [~, uniquePosition] = unique(rows, 'stable');
        referenceScores = [];
        replicateScores = [];
        if ~isempty(value.Scores)
            referenceScores = context.ReferenceScores(rows(uniquePosition), :);
            replicateScores = value.Scores(uniquePosition, :);
        end
        [Q, alignment] = alignLatentFactors( ...
            context.ReferenceLoadings, value.Loadings, context.Alignment, ...
            referenceScores, replicateScores, ...
            context.ProcrustesMode, context.AllowReflection);
        value.Loadings = value.Loadings * Q;
        if ~isempty(value.Scores)
            value.Scores = value.Scores * Q;
        end
        if isfield(value, 'Weights')
            value.Weights = value.Weights * Q;
        end

        fields = fieldnames(value);
        for field = 1:numel(fields)
            if ~ismember(string(fields{field}), context.Desired)
                value = rmfield(value, fields{field});
            end
        end
        out.Values = value;
        out.Alignment = alignment;
        out.Success = true;
    catch problem
        out.ErrorIdentifier = string(problem.identifier);
        out.Message = string(problem.message);
    end
    clear restoreRep
end

function template = rebuildPCAComponents(template, count)
    latent = template;
    if isa(template, 'patworks.Pipeline')
        latent = template.Steps{end};
    end
    current = patworks.decomposition.PCA( ...
        NumComponents=count, Whiten=latent.Whiten, Solver=latent.Solver, ...
        Seed=latent.Seed, Oversamples=latent.Oversamples, ...
        PowerIterations=latent.PowerIterations);
    if isa(template, 'patworks.Pipeline')
        steps = template.Steps;
        steps{end} = current;
        template = patworks.Pipeline(steps);
    else
        template = current;
    end
end

function [Q, info] = alignLatentFactors( ...
        reference, replicate, method, Treference, Treplicate, mode, allowReflection)
    % Align the replicate's latent vectors to the full model's. The order
    % and sign of PCA and PLS components are arbitrary (a component and its
    % negative fit equally well, and near-equal components can swap), so
    % without alignment the replicate spread of a loading would mix those
    % arbitrary choices into every interval. Returns the k-by-k (or m-by-k)
    % matrix Q applied as Loadings*Q, Weights*Q and Scores*Q.
    %   METHOD = "correlation": greedy matching. For reference component
    %     1, 2, ..., k in turn, take the unused replicate component with the
    %     largest |Pearson correlation| of the loading vectors (over
    %     variables) and give it the sign of that correlation. Greedy rather
    %     than an optimal (Hungarian) assignment: the components are ordered
    %     by importance, so the leading, best-determined ones choose first,
    %     and k is small. Q is a signed permutation, so each aligned
    %     loading is still one of the replicate's own loadings.
    %   METHOD = "procrustes": orthogonal Procrustes rotation (Schönemann
    %     1966), Q = argmin ||B*Q - A||_F over orthogonal Q, with A the
    %     reference and B the replicate block (scores, loadings, or both
    %     stacked: MODE). Solution: B'*A = U*S*V', Q = U*V'. With
    %     ALLOWREFLECTION false, Q is restricted to rotations (det Q = +1)
    %     by flipping the last singular direction, U*diag(1,..,1,-1)*V'.
    %     This is the bootstrap PCA alignment discussed by Babamoradi, van
    %     den Berg & Rinnan (2013). The rotation mixes components, so an
    %     aligned loading is a combination of the replicate's loadings; the
    %     intervals then describe the subspace more than single components.
    %     If the replicate has extra components (m > k, PCA
    %     ExtraComponents), the greedy matching first picks k of them;
    %     with m = k there is no matching and Q alone must absorb order and
    %     sign. A single flipped sign is a reflection (det -1), so with
    %     ALLOWREFLECTION false it cannot be undone and is absorbed by
    %     flipping the weakest common direction instead.
    %     There is no translation term: replicate and reference scores are
    %     each centred on their own calibration means.
    %   METHOD = "none": Q = I.
    % Regression coefficients and VIP do not depend on the sign or rotation
    % of the components and are never aligned.
    %
    % References: Schönemann, P.H. (1966). A generalized solution of the
    % orthogonal Procrustes problem. Psychometrika 31, 1-10. Babamoradi,
    % H., van den Berg, F., Rinnan, Å. (2013). Bootstrap based confidence
    % limits in principal component analysis - a case study. Chemometrics
    % and Intelligent Laboratory Systems 120, 97-105.
    k = size(reference, 2);
    m = size(replicate, 2);
    C = columnCorrelations(reference, replicate);
    selection = zeros(m, k);
    info = struct( ...
        'CorrelationsBefore', diag(C(:, 1:k)).', 'CorrelationsAfter', nan(1, k), ...
        'ComponentsAvailable', m, 'RotationMagnitude', 0, 'Reflection', false, ...
        'RotationDeterminant', 1, 'AlignmentObjectiveBefore', NaN, ...
        'AlignmentObjectiveAfter', NaN);

    if method == "correlation" || (method == "procrustes" && m > k)
        available = true(1, m);
        for component = 1:k
            values = abs(C(component, :));
            values(~available) = -Inf;
            [~, chosen] = max(values);
            available(chosen) = false;
            orientation = sign(C(component, chosen));
            if orientation == 0
                orientation = 1;
            end
            selection(chosen, component) = orientation;
        end
    else
        selection(1:k, :) = eye(k);
    end

    matched = replicate * selection;
    matchedScores = [];
    if ~isempty(Treplicate)
        matchedScores = Treplicate * selection;
    end
    rotation = eye(k);
    if method == "procrustes"
        % Each block is scaled to unit Frobenius norm. For one block this
        % does not change Q (only the reported objective); for "both" it
        % weighs scores (n-by-k, units of the scores) and loadings (p-by-k)
        % equally whatever their sizes and units.
        switch mode
            case "scores"
                A = normalizeBlock(Treference);
                B = normalizeBlock(matchedScores);
            case "loadings"
                A = normalizeBlock(reference);
                B = normalizeBlock(matched);
            otherwise
                A = [normalizeBlock(Treference); normalizeBlock(reference)];
                B = [normalizeBlock(matchedScores); normalizeBlock(matched)];
        end
        [U, ~, V] = svd(B.' * A, 'econ');
        rotation = U * V.';
        if ~allowReflection && det(rotation) < 0
            D = eye(k);
            D(end, end) = -1;
            rotation = U * D * V.';
        end
        info.AlignmentObjectiveBefore = norm(B - A, 'fro')^2;
        info.AlignmentObjectiveAfter = norm(B * rotation - A, 'fro')^2;
        info.RotationMagnitude = norm(rotation - eye(k), 'fro');
        info.RotationDeterminant = det(rotation);
    end

    Q = selection * rotation;
    if m == k
        info.Reflection = det(Q) < 0;
    else
        info.Reflection = any(selection(selection ~= 0) < 0);
    end
    info.CorrelationsAfter = diag(columnCorrelations(reference, replicate * Q)).';
end

function C = columnCorrelations(A, B)
    % Pearson correlations between the columns of A and B (centred over
    % rows); a zero column gets correlation 0 instead of NaN.
    A = A - mean(A, 1);
    B = B - mean(B, 1);
    na = sqrt(sum(A.^2, 1));
    nb = sqrt(sum(B.^2, 1));
    na(na == 0) = 1;
    nb(nb == 0) = 1;
    C = (A ./ na).' * (B ./ nb);
end

function X = normalizeBlock(X)
    scale = norm(X, 'fro');
    if ~(isfinite(scale) && scale > 0)
        error('patworks:modelSelection:DegenerateAlignment', ...
            'A requested Procrustes block has zero or nonfinite norm.');
    end
    X = X / scale;
end

function restoreRandom(stream, state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
end

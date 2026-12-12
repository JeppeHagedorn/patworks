function report = classificationReport(yTrue, predicted, options)
    %classificationReport - Per-class sensitivity, specificity, precision, F1 and MCC
    %   R = patworks.metrics.classificationReport(TRUE, PREDICTED) compares
    %   one predicted class per sample with the true class and returns, for
    %   every class, its support (true members), sensitivity (recall: share
    %   of its members assigned to it), specificity (share of the other
    %   samples not assigned to it), precision (share of the samples
    %   assigned to it that are members), F1 and MCC (the class against the
    %   rest), with the overall accuracy, balanced accuracy, macro F1 and
    %   Matthews correlation coefficient. Use it to see how well each class
    %   is recognised by a discriminant model (PLS-DA, SVM-DA, k-NN, ...).
    %   A prediction "" or missing (NaN for numbers) is "not assigned" (a
    %   strict SIMCA model that accepts no class or several): it counts
    %   against the sensitivity of the sample's class and as assigned to no
    %   class.
    %
    %   R = classificationReport(TRUE, MEMBERSHIP, Classes=C) takes instead
    %   an n-by-K logical acceptance matrix, one column per class model in
    %   the order of C (SIMCA: diagnostics(MODEL, X).Membership with
    %   C = MODEL.Classes). Every class model is judged on its own, as in
    %   authentication: its sensitivity is the share of its own members it
    %   accepts, its specificity the share of all other samples (members of
    %   other classes and of classes outside C) it rejects. A sample may be
    %   accepted by several class models or by none.
    %
    %   Options:
    %       Classes - class order of the report; with a membership matrix the
    %                 class of each column (required). With labels it must
    %                 contain every true and assigned label (default: the
    %                 sorted union of the labels)
    %
    %   Result:
    %       PerClass        - table, one row per class: Class, Support (true
    %                         members), Assigned (samples assigned to or
    %                         accepted by the class), TP, FN, FP, TN,
    %                         Sensitivity, Specificity, Precision, F1,
    %                         MCC (one-vs-rest Matthews correlation of the
    %                         class's TP, FN, FP, TN), NotAssigned (members assigned to no class) and
    %                         Multiple (members accepted by several classes;
    %                         membership only)
    %       Accuracy        - share of samples assigned to their own class
    %                         only (not assigned and multiple count as wrong)
    %       BalancedAccuracy - mean Sensitivity over classes with members
    %       MacroF1         - mean F1 over classes with members
    %       MCC             - Matthews correlation coefficient of the labels
    %                         (Gorodkin's R_K for several classes; see
    %                         matthewsCorrelation). "Not assigned" counts as
    %                         one more predicted class with no members. NaN
    %                         with a membership matrix (no single assigned
    %                         class per sample) and when undefined (all
    %                         assignments in one class)
    %       NumSamples, NumNotAssigned, NumMultiple
    %       NumOutside      - samples whose true class is not in Classes
    %                         (membership only: unknown classes)
    %       Counts          - true classes (rows, RowClasses) by assigned
    %                         classes (columns, ColumnClasses, the last one
    %                         "Not assigned"); with a membership matrix the
    %                         acceptance counts, so a row can sum to more than
    %                         its support
    %       RowClasses, ColumnClasses, Classes, Mode ("labels" or "membership")
    %
    %   Notes:
    %       Labels are compared as text (string(TRUE) and string(PREDICTED)),
    %       so numeric true classes match the text labels of a strict SIMCA
    %       model. A ratio without samples to count is NaN (a class with no
    %       members has NaN sensitivity, a class never assigned NaN
    %       precision). F1 = 2TP/(2TP+FP+FN), so a class with members that
    %       is never assigned has F1 0 (and counts in MacroF1); F1 is NaN
    %       only for a class with no members that is never assigned.
    %       Logical labels (an n-by-1 logical PREDICTED with two or more
    %       Classes, or logical Classes) are labels, not a membership
    %       matrix. With labels, Accuracy and BalancedAccuracy equal
    %       patworks.metrics.accuracy and balancedAccuracy of the same labels,
    %       and MCC equals patworks.metrics.matthewsCorrelation when every
    %       sample is assigned. A per-class MCC is NaN when a factor of its
    %       denominator is zero (the class is never assigned, or every sample
    %       is assigned to it); scikit-learn reports 0 there.
    %       See docs/VALIDATION.md (classification).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       labels = string(d.classLabels());
    %       model = fit(patworks.classification.PLSDA(NumComponents=2), d.X, labels);
    %       r = patworks.metrics.classificationReport(labels, predict(model, d.X));
    %       disp(r.PerClass(:, ["Class" "Support" "Sensitivity" "Specificity" "Precision" "F1"]))
    %       simca = fit(patworks.classification.SIMCA(NumComponents=2, NJobs=1), d.X, labels);
    %       details = diagnostics(simca, d.X);
    %       s = patworks.metrics.classificationReport(labels, details.Membership, Classes=simca.Classes);
    %
    %   See also confusionMatrix, balancedAccuracy, accuracy, matthewsCorrelation,
    %       detectionPerformance, patworks.classification.SIMCA
    arguments
        yTrue
        predicted
        options.Classes = []
    end
    truth = textLabels(yTrue, 'TRUE');
    if any(ismissing(truth) | strlength(truth) == 0)
        error('patworks:metrics:InvalidLabels', 'Every sample needs a true class (no missing or empty labels).');
    end
    count = numel(truth);
    % A logical column with several classes (or logical Classes) is a set of
    % true/false labels, not an acceptance matrix.
    classCount = numel(options.Classes);
    if ischar(options.Classes)
        classCount = 1;
    end
    membershipMode = islogical(predicted) && ~isempty(options.Classes) && ...
        ~islogical(options.Classes) && ~(size(predicted, 2) == 1 && classCount > 1);
    if membershipMode
        classes = textLabels(options.Classes, 'Classes');
        if ~ismatrix(predicted) || size(predicted, 1) ~= count || size(predicted, 2) ~= numel(classes)
            error('patworks:metrics:InvalidLabels', ...
                'MEMBERSHIP must be %d-by-%d: one row per sample and one column per class in Classes.', ...
                count, numel(classes));
        end
        accepted = predicted;
    else
        if ~isvector(predicted) || numel(predicted) ~= count
            error('patworks:metrics:InvalidLabels', ...
                'PREDICTED must hold one label per sample (%d), or be a logical membership matrix with Classes.', count);
        end
        labels = textLabels(predicted, 'PREDICTED', true);
        unassigned = notAssigned(predicted);
        labels(unassigned) = "";
        if isempty(options.Classes)
            classes = defaultClasses(yTrue, predicted, truth, labels(~unassigned));
        else
            classes = textLabels(options.Classes, 'Classes');
            if ~all(ismember(truth, classes)) || ~all(ismember(labels(~unassigned), classes))
                error('patworks:metrics:UnknownClass', 'Classes must include every true and assigned label.');
            end
        end
        accepted = labels == reshape(classes, 1, []);
    end
    if numel(unique(classes)) ~= numel(classes)
        error('patworks:metrics:ClassOrder', 'Classes must contain unique labels.');
    end
    classes = reshape(classes, [], 1);
    member = truth == reshape(classes, 1, []);          % n-by-K: true class
    acceptedCount = sum(accepted, 2);
    none = acceptedCount == 0;
    several = acceptedCount > 1;

    support = sum(member, 1).';
    assigned = sum(accepted, 1).';
    tp = sum(member & accepted, 1).';
    fn = support - tp;
    fp = assigned - tp;
    tn = count - tp - fn - fp;
    sensitivity = ratio(tp, support);
    specificity = ratio(tn, tn + fp);
    precision = ratio(tp, assigned);
    f1 = ratio(2 * tp, 2 * tp + fp + fn);                % 0 for a class never assigned
    mcc = patworks.metrics.internal.oneVsRestMatthews(tp, fn, fp, tn);
    perClass = table(classes, support, assigned, tp, fn, fp, tn, sensitivity, specificity, ...
        precision, f1, mcc, sum(member & none, 1).', sum(member & several, 1).', ...
        'VariableNames', {'Class', 'Support', 'Assigned', 'TP', 'FN', 'FP', 'TN', 'Sensitivity', ...
        'Specificity', 'Precision', 'F1', 'MCC', 'NotAssigned', 'Multiple'});

    correct = any(member & accepted, 2) & acceptedCount == 1;
    present = support > 0;
    outside = ~any(member, 2);
    rowClasses = classes;
    rowMember = member;
    if any(outside)
        extra = unique(truth(outside));
        rowClasses = [rowClasses; extra];
        rowMember = [rowMember, truth == reshape(extra, 1, [])];
    end
    counts = double(rowMember.') * double([accepted, none]);
    kind = "labels";
    overallMCC = NaN;
    if membershipMode
        kind = "membership";
    else
        % Square table: the "Not assigned" column becomes a class without
        % members (an empty last row).
        square = [counts; zeros(1, size(counts, 2))];
        overallMCC = patworks.metrics.internal.matthewsFromCounts(square);
    end
    report = struct('PerClass', perClass, ...
        'Accuracy', mean(correct), ...
        'BalancedAccuracy', mean(sensitivity(present)), ...
        'MacroF1', mean(f1(present)), ...
        'MCC', overallMCC, ...
        'NumSamples', count, ...
        'NumNotAssigned', nnz(none), ...
        'NumMultiple', nnz(several), ...
        'NumOutside', nnz(outside), ...
        'Counts', counts, ...
        'RowClasses', rowClasses, ...
        'ColumnClasses', [classes; "Not assigned"], ...
        'Classes', classes, ...
        'Mode', kind);
end

function labels = textLabels(value, name, allowMissing)
    if nargin < 3
        allowMissing = false;
    end
    if isempty(value) || ~isvector(value)
        error('patworks:metrics:InvalidLabels', '%s must be a nonempty vector of class labels.', name);
    end
    if isnumeric(value) || islogical(value)
        if ~isreal(value) || (~allowMissing && any(~isfinite(value)))
            error('patworks:metrics:InvalidLabels', 'Numeric class labels in %s must be finite and real.', name);
        end
        labels = string(value(:));
    elseif isstring(value) || iscellstr(value) || ischar(value) || iscategorical(value)
        if ischar(value)
            value = string(value);
        end
        labels = string(value(:));
    else
        error('patworks:metrics:InvalidLabels', ...
            'Use numeric/logical, string, cell-string or categorical class labels in %s.', name);
    end
end

function tf = notAssigned(predicted)
    if isnumeric(predicted)
        tf = isnan(predicted(:));
    elseif islogical(predicted)
        tf = false(numel(predicted), 1);
    else
        text = string(predicted(:));
        tf = ismissing(text) | strlength(text) == 0;
    end
end

function classes = defaultClasses(yTrue, predicted, truth, labels)
    % Sorted union of the labels; numerically sorted when both are numbers.
    if (isnumeric(yTrue) || islogical(yTrue)) && (isnumeric(predicted) || islogical(predicted))
        values = unique([double(yTrue(:)); double(predicted(~isnan(double(predicted(:)))))]);
        classes = string(values);
    else
        classes = unique([truth; labels(:)], 'sorted');
    end
end

function value = ratio(numerator, denominator)
    value = numerator ./ denominator;
    value(denominator == 0) = NaN;
end

function [report, files] = classification(model, cal, test, options)
    %classification - Report a fitted classifier in one call: confusion, class metrics
    %   R = patworks.report.classification(MODEL,CAL,TEST) builds a
    %   patworks.report.Report for a fitted PLSDA, SIMCA or SVMDA (or another
    %   classifier, or a Pipeline ending in one) with its calibration
    %   SpectralData CAL and an optional test SpectralData TEST ([] for
    %   none). True classes are read from CAL's class column (see
    %   ClassColumn). The model is never refitted.
    %   Use patworks.report.calibration for regression models.
    %
    %   [R,FILES] = patworks.report.classification(...,OutputFile="cls.html")
    %   also saves it (see Report/save for FILES).
    %
    %   Sections (each opens with one line on how to read it):
    %       summary       - accuracy per set, checks that raise flags
    %       data          - spectra coloured by class; samples per class and set
    %       performance   - confusion matrices (calibration, CV, test) and
    %                       sensitivity, specificity and precision per class
    %       distances     - class distances (Coomans plot) of the first two
    %                       classes (SIMCA and PLSDA)
    %       scores        - latent-variable scores coloured by class
    %       misclassified - every sample whose predicted class is wrong
    %       provenance    - versions, data, the constructor options of
    %                       every step and their values, seeds
    %
    %   Options:
    %       CrossValidation - crossValidate result of the classifier; its
    %                         OutOfFoldPredictions give the CV confusion
    %                         matrix. A result without one prediction per
    %                         sample (a repeated or partial design) is not
    %                         scored, and the report says so
    %       ClassColumn     - Samples column with the true classes (default "":
    %                         CAL.ClassColumn if set, else "Class")
    %       GroupColumn     - Samples column that groups the samples, e.g.
    %                         batches (default "": Batch, BatchID or Group
    %                         when CAL has one, else repeated SampleIDs as
    %                         replicate scans, else no grouping)
    %       Title           - report title (default "Classification report")
    %       Author          - author line (default none)
    %       Notes           - free text added to the summary (markdown-light)
    %       Sections        - subset of the section names above (default all)
    %       OutputFile      - save to this file (.html: one self-contained file)
    %       OutputFolder    - save to this new or empty folder, whatever its name
    %       Format          - formats to write: "html", "json", "md", "pdf"
    %       Overwrite       - replace existing output files (default false)
    %       Resolution      - figure resolution in dpi (default 150)
    %       KeepFigures     - leave the figures open (default false)
    %
    %   Sensitivity = TP/(TP+FN) (the share of a class that is found),
    %   specificity = TN/(TN+FP), precision = TP/(TP+FP), all from
    %   patworks.metrics.confusionMatrix. Samples a strict SIMCA model
    %   assigns to no class or to several count as "Not assigned" (a miss
    %   for their class); the report says how many of each.
    %
    %   Notes:
    %       Samples without a true class (missing or empty ClassColumn) are
    %       left out of accuracy, the confusion matrices, the class metrics,
    %       the misclassified list and the checks; the checks say how many.
    %       A test set without the class column, or without any true class,
    %       is predicted but not scored, and the report says so.
    %       A plot or table that does not apply to the model (class
    %       distances of an SVMDA, scores of a model without them) is
    %       replaced by one line with the reason. Any other failing plot or
    %       table is replaced by a line naming the error identifier, listed
    %       in R.NotShown with Expected false, and the function warns
    %       (patworks:report:BlockFailed): the report is still written.
    %       The checks state how batches or replicate scans (GroupColumn)
    %       are spread over calibration, test and the cross-validation
    %       folds, or that the samples were treated as independent.
    %       Guide: docs/REPORTS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       cal = d.rows(1:2:150);
    %       test = d.rows(2:2:150);
    %       model = fit(patworks.classification.PLSDA(NumComponents=3), cal);
    %       [r, files] = patworks.report.classification(model, cal, test, ...
    %           OutputFile=fullfile(tempname, "iris.html"));
    %       disp(files.HTMLFile)
    %
    %   See also patworks.report.calibration, patworks.report.Report,
    %       patworks.plot.confusion, patworks.metrics.confusionMatrix
    arguments
        model
        cal (1,1) patworks.SpectralData
        test = []
        options.CrossValidation = []
        options.ClassColumn (1,1) string = ""
        options.GroupColumn (1,1) string = ""
        options.Title (1,1) string = "Classification report"
        options.Author (1,1) string = ""
        options.Notes string = strings(0, 1)
        options.Sections string {mustBeMember(options.Sections, ["summary", "data", "performance", ...
            "distances", "scores", "misclassified", "provenance"])} = ["summary", "data", ...
            "performance", "distances", "scores", "misclassified", "provenance"]
        options.OutputFile (1,1) string = ""
        options.OutputFolder (1,1) string = ""
        options.Format string {mustBeMember(options.Format, ["html", "pdf", "json", "md"])} = strings(1, 0)
        options.Overwrite (1,1) logical = false
        options.Resolution (1,1) double {mustBePositive} = 150
        options.KeepFigures (1,1) logical = false
    end
    before = findall(groot, 'Type', 'figure');
    if ~options.KeepFigures
        closer = onCleanup(@() patworks.report.internal.closeNewFigures(before)); %#ok<NASGU>
    end

    % --- Check the inputs -------------------------------------------------
    if ~isobject(model) || ~ismethod(model, 'predict')
        error('patworks:report:Model', 'Supply a fitted classifier or a Pipeline ending in one.');
    end
    if isprop(model, 'IsFitted') && ~model.IsFitted
        error('patworks:report:NotFitted', 'Fit the model first and pass the fitted copy.');
    end
    [modelText, estimator] = patworks.plot.internal.describeModel(model);
    if ~isprop(estimator, 'Classes')
        error('patworks:report:NotClassifier', ...
            'The model is not a classifier; use patworks.report.calibration.');
    end
    if strlength(options.OutputFile) > 0 && strlength(options.OutputFolder) > 0
        error('patworks:report:Output', 'Give OutputFile or OutputFolder, not both.');
    end
    [target, targetKind] = deal(options.OutputFile, "file");
    if strlength(options.OutputFolder) > 0
        [target, targetKind] = deal(options.OutputFolder, "folder");
    end
    if strlength(target) > 0   % refuse a wrong target before anything is computed
        patworks.report.internal.checkTarget(target, targetKind, options.Format, options.Overwrite);
    end
    if isempty(test)
        test = [];
    elseif ~isa(test, 'patworks.SpectralData') || ~isscalar(test)
        error('patworks:report:Data', 'TEST must be a patworks.SpectralData or [].');
    elseif test.NumVariables ~= cal.NumVariables
        error('patworks:report:Data', 'TEST has %d variables; CAL has %d.', ...
            test.NumVariables, cal.NumVariables);
    end
    for name = ["Title", "Author", "GroupColumn", "ClassColumn"]
        if ismissing(options.(name))
            options.(name) = "";
        end
    end
    if strlength(options.Title) == 0
        options.Title = "Classification report";
    end
    options.Notes = options.Notes(~ismissing(options.Notes));
    column = options.ClassColumn;
    if column == ""
        column = cal.ClassColumn;
    end
    if column == ""
        column = "Class";
    end
    calTruth = trueClasses(cal, column, "CAL");
    if ~any(isLabelled(calTruth))
        error('patworks:report:NoClasses', 'CAL has no true class in Samples.%s (all are missing or empty).', ...
            column);
    end
    % A test set without the class column is predicted but not scored.
    testTruth = strings(0, 1);
    testNote = "";
    if ~isempty(test)
        if ismember(column, test.Samples.Properties.VariableNames)
            testTruth = trueClasses(test, column, "TEST");
            if ~any(isLabelled(testTruth))
                testNote = "none of its " + test.NumSamples + " samples has a true class in Samples." + column;
            end
        else
            testTruth = repmat(string(missing), test.NumSamples, 1);
            testNote = "it has no Samples." + column + " column with the true classes";
        end
    end
    cal = patworks.report.internal.defaultLabels(cal);    % "Variable index", "row k"
    test = patworks.report.internal.defaultLabels(test);
    keep = options.KeepFigures;
    include = @(name) any(options.Sections == name);
    distancesDrawn = false;   % set by the Class distances section

    % --- Predictions, confusion and class metrics ---------------------------
    sets = struct('Name', "calibration", 'Data', cal, 'Truth', calTruth, ...
        'Predicted', predictClasses(model, cal));
    cvPredicted = crossValidatedClasses(options.CrossValidation, cal);
    hasCV = ~isempty(cvPredicted);
    if hasCV
        sets(end+1) = struct('Name', "cross-validation", 'Data', cal, 'Truth', calTruth, ...
            'Predicted', cvPredicted);
    end
    cvUnused = ~isempty(options.CrossValidation) && ~hasCV;
    cvReason = "the supplied cross-validation result has no single out-of-fold prediction per " + ...
        "calibration sample (a repeated or partial design)";
    if ~isempty(test)
        sets(end+1) = struct('Name', "test", 'Data', test, 'Truth', testTruth, ...
            'Predicted', predictClasses(model, test));
    end
    classes = reshape(string(estimator.Classes), [], 1);
    perClass = table();
    accuracy = NaN(numel(sets), 1);
    for k = 1:numel(sets)
        % Unlabelled samples (no true class) cannot be right or wrong.
        sets(k).Labelled = isLabelled(sets(k).Truth);
        truth = sets(k).Truth(sets(k).Labelled);
        predicted = sets(k).Predicted(sets(k).Labelled);
        if isempty(truth)
            order = classes;
            counts = zeros(numel(order));
        else
            [counts, order] = confusionCounts(truth, predicted, classes);
            accuracy(k) = patworks.metrics.accuracy(truth, predicted);
            perClass = [perClass; classMetrics(sets(k).Name, counts, order, classes)]; %#ok<AGROW>
        end
        sets(k).Counts = counts;
        sets(k).Order = order;
    end
    scored = arrayfun(@(s) any(s.Labelled), sets);
    [detail, detailProblem] = assignmentDetail(model, sets);

    combined = patworks.report.internal.combineSets(cal, test);
    roles = string(combined.Samples.Role);
    colourTruth = [calTruth; testTruth];
    colourTruth(~isLabelled(colourTruth)) = "No true class";
    groups = patworks.report.internal.groupSummary(cal, test, options.GroupColumn, ...
        patworks.report.internal.recordedSplits([], options.CrossValidation), hasCV);
    words = dataWords(cal);

    % --- The report ----------------------------------------------------------
    subtitleParts = [modelText, cal.Name];
    subtitleParts = subtitleParts(~ismissing(subtitleParts));
    report = patworks.report.Report(options.Title, ...
        Subtitle=strjoin(subtitleParts(strlength(subtitleParts) > 0), "  ·  "), ...
        Author=options.Author, Resolution=options.Resolution);

    if include("summary")
        report.addSection("Summary");
        report.addText("How to read: " + accuracyGuide(sets, scored, cvUnused) + " Check per-class " + ...
            "sensitivity in Performance: a high overall accuracy can hide a class that is missed.", ...
            Style="note");
        if cvUnused
            report.addText("Cross-validation: " + cvReason + ", so no cross-validated confusion " + ...
                "matrix or accuracy is reported.", Style="note");
        end
        card = struct('NumCalibration', cal.NumSamples);
        labels = "n calibration";
        if ~isempty(test)
            card.NumTest = test.NumSamples;
            labels(end+1) = "n test";
        end
        card.NumClasses = numel(classes);
        labels(end+1) = "Classes";
        for k = find(reshape(scored, 1, []))
            field = matlab.lang.makeValidName("Accuracy_" + sets(k).Name);
            card.(field) = accuracy(k);
            labels(end+1) = "Accuracy (" + sets(k).Name + ")"; %#ok<AGROW>
        end
        report.addMetrics(card, Caption="Classification performance", Labels=labels);
        report.addKeyValue(["Model", "Classes", "Calibration data", "Test data"], ...
            [modelText, strjoin(reshape(classes, 1, []), ", "), describeSet(cal), describeSet(test)]);
        report.addText([classChecks(sets, classes, testNote, detail, cvUnused); groups.Bullets]);
        if ~isempty(options.Notes)
            report.addText(["**Notes**"; ""; options.Notes(:)]);
        end
    end

    if include("data")
        report.addSection("Data");
        report.addText("How to read: " + words.Many + " are coloured by their true class; the table gives " + ...
            "the number of samples per class in each set.", Style="note");
        addPlot(report, keep, words.Title + " coloured by class", 100, ...
            @() patworks.plot.spectra(combined, ColorBy=colourTruth, Visible="off"));
        patworks.report.internal.guarded(report, "Samples per class and set", ...
            @() report.addTable(classCounts(sets, classes), Caption="Samples per class and set"));
        if groups.Kind == "column"
            report.addTable(groups.Table, Caption="Samples per group (Samples." + groups.Column + ...
                ") and set", MaxRows=60);
        end
    end

    if include("performance")
        report.addSection("Performance");
        report.addText("How to read: rows are true classes and columns predicted classes; the " + ...
            "diagonal holds the correct assignments. Sensitivity is the share of a class that is " + ...
            "found, precision the share of a predicted class that is correct.", Style="note");
        calLabelled = sets(1).Labelled;
        addPlot(report, keep, "Confusion matrix: calibration", 60, ...
            @() patworks.plot.confusion(model, cal.rows(calLabelled), ...
            Truth=calTruth(calLabelled), Visible="off"));
        if cvUnused
            report.addNotShown("Confusion matrix: cross-validation", cvReason, Expected=true);
        end
        for k = 2:numel(sets)
            labelled = sets(k).Labelled;
            if sets(k).Name == "test"
                if any(labelled)
                    addPlot(report, keep, "Confusion matrix: test", 60, ...
                        @() patworks.plot.confusion(model, test.rows(labelled), ...
                        Truth=sets(k).Truth(labelled), Visible="off"));
                else
                    report.addNotShown("Confusion matrix: test", "the test set is predicted but not " + ...
                        "scored: " + testNote + ". Add the true classes to TEST.Samples." + column + ...
                        " to score it.");
                    patworks.report.internal.guarded(report, "Predicted classes of the test set", ...
                        @() report.addTable(predictedCounts(sets(k).Predicted), ...
                        Caption="Predicted classes of the test set (no true classes to compare with)"));
                end
            else
                patworks.report.internal.guarded(report, "Confusion matrix: cross-validation", ...
                    @() report.addTable(confusionTable(sets(k).Counts, sets(k).Order, classes, ...
                    sets(k).Truth(labelled)), ...
                    Caption="Confusion matrix: cross-validation (rows true, columns predicted)"));
            end
        end
        report.addMetrics(perClass, Caption="Sensitivity, specificity and precision per class and set");
        if ~isempty(detail)
            report.addTable(detail, Caption="Assignments per set: samples assigned to one class, " + ...
                "to no class and to several classes (not assigned samples count as misses)");
        end
        if ~isempty(detailProblem)
            [reason, expected, identifier] = patworks.report.internal.failureReason(detailProblem);
            report.addNotShown("Assignments per set", reason, Identifier=identifier, Expected=expected);
        end
    end

    if include("distances")
        report.addSection("Class distances");
        caption = "Class distances (Coomans plot)";
        [h, problem, identifier, expected] = patworks.report.internal.tryPlot( ...
            @() patworks.plot.classScores(model, combined, Truth=colourTruth, Visible="off"));
        distancesDrawn = ~isempty(h);
        if isempty(h)
            report.addText("How to read: class distances are drawn for SIMCA and PLS-DA models " + ...
                "with at least two classes; this report has none, for the reason below.", Style="note");
            report.addNotShown(caption, problem, Identifier=identifier, Expected=expected);
        else
            report.addText("How to read: each sample's distance to the first two class models; for " + ...
                "SIMCA a sample is accepted by a class below its limit of 1, for PLS-DA it is assigned " + ...
                "to the nearer class centroid (the 1:1 line is the boundary).", Style="note");
            patworks.report.internal.addFigures(report, keep, caption, 60, h);
        end
    end

    if include("scores")
        report.addSection("Scores");
        caption = "Scores coloured by class";
        [h, problem, identifier, expected] = patworks.report.internal.tryPlot( ...
            @() patworks.plot.scores(model, combined, ColorBy=colourTruth, Visible="off"));
        if isempty(h) && expected && isa(estimator, 'patworks.classification.SIMCA')
            % One PCA per class: there is no score plot of all samples, and
            % the class distances are the plot that takes its place.
            reason = "a SIMCA model has one principal component model per class, so there is no " + ...
                "common score space to draw all samples in";
            if distancesDrawn
                reason = reason + "; see Class distances for the distance of each sample to the class models.";
            else
                reason = reason + "; the section ""distances"" shows the distance of each sample " + ...
                    "to the class models.";
            end
            report.addText("How to read: scores are drawn for models with one set of latent " + ...
                "variables or principal components for all classes; a SIMCA model has one set per " + ...
                "class, so this report shows the distances to the class models instead.", Style="note");
            report.addNotShown(caption, reason, Identifier=identifier, Expected=true);
        elseif isempty(h)
            report.addText("How to read: scores are drawn for models with latent variables or " + ...
                "principal components; this report has none, for the reason below.", Style="note");
            report.addNotShown(caption, problem, Identifier=identifier, Expected=expected);
        else
            scoresHint = "How to read: samples of one class should form a group separated from the others";
            if isempty(test)
                scoresHint = scoresHint + ".";
            else
                scoresHint = scoresHint + "; test samples should fall among the calibration " + ...
                    "samples of their class.";
            end
            report.addText(scoresHint, Style="note");
            patworks.report.internal.addFigures(report, keep, caption, 60, h);
        end
    end

    if include("misclassified")
        report.addSection("Misclassified samples");
        report.addText("How to read: every sample whose predicted class differs from its true " + ...
            "class; check these for labelling errors, unusual " + words.Many + " or overlapping classes.", ...
            Style="note");
        wrong = misclassified(sets);
        if height(wrong) == 0
            report.addText("No sample is misclassified.");
        end
        report.addTable(wrong, Caption="Misclassified samples", MaxRows=100);
    end

    if include("provenance")
        report.addSection("Provenance");
        report.addText("How to read: what produced this report, so that it can be reproduced.", ...
            Style="note");
        seeds = patworks.report.internal.recordedSeeds(struct('CrossValidation', {options.CrossValidation}));
        if cvUnused
            ofCV = startsWith(seeds, "CrossValidation:");
            seeds(ofCV) = seeds(ofCV) + " (result not used: no out-of-fold prediction per sample)";
        end
        seedText = "none recorded in the supplied results";
        if ~isempty(seeds)
            seedText = strjoin(reshape(seeds, 1, []), "; ");
        end
        report.addKeyValue(["PATworks version"; "MATLAB version"; "Calibration data"; "Test data"; ...
            "True classes from"; "Model class"; "Final classifier"; "Model refitted"; "Random seeds"], ...
            [patworks.report.internal.toolboxVersion(); string(version); describeSet(cal); ...
            describeSet(test); "Samples." + column; string(class(model)); string(class(estimator)); ...
            "no: predictions use the supplied fitted model"; seedText], Caption="Software, data and model");
        patworks.report.internal.guarded(report, "Settings of every step", ...
            @() patworks.report.internal.addSettings(report, model));
    end
    report.Provenance = struct('PATworksVersion', patworks.report.internal.toolboxVersion(), ...
        'MATLABVersion', string(version), 'ModelClass', string(class(model)), ...
        'EstimatorClass', string(class(estimator)), 'CalibrationData', describeSet(cal), ...
        'TestData', describeSet(test), 'ModelRefitted', false, 'DataProvenance', cal.Provenance, ...
        'Roles', {unique(roles).'});

    files = struct();
    if strlength(target) > 0
        files = report.save(target, TargetKind=targetKind, Format=options.Format, ...
            Overwrite=options.Overwrite, Resolution=options.Resolution);
    end
    patworks.report.internal.warnIfFailed(report);
end

% ---------------------------------------------------------------------------

function truth = trueClasses(d, column, label)
    % One text label per sample; missing for samples without a true class
    % (missing, <undefined>, NaN or empty text).
    if ~ismember(column, d.Samples.Properties.VariableNames)
        error('patworks:report:NoClasses', ['%s has no Samples column "%s" with the true classes; ' ...
            'add one, or name the column with ClassColumn=.'], label, column);
    end
    raw = d.Samples.(column);
    if ischar(raw)
        raw = string(cellstr(raw));
    end
    if ~(isstring(raw) || iscategorical(raw) || iscellstr(raw) || isnumeric(raw) || islogical(raw)) ...
            || ~iscolumn(raw) || numel(raw) ~= d.NumSamples
        error('patworks:report:NoClasses', ['%s: Samples.%s must hold one class label per sample ' ...
            '(text, categorical or numeric).'], label, column);
    end
    absent = reshape(ismissing(raw), [], 1);
    truth = reshape(string(raw), [], 1);
    truth(absent) = missing;
end

function labelled = isLabelled(truth)
    blank = ismissing(truth);
    shown = truth;
    shown(blank) = "";
    labelled = ~(blank | strlength(strip(shown)) == 0);
end

function predicted = predictClasses(model, d)
    % The same predictions as patworks.plot.confusion: the final classifier
    % on the spectra after the pipeline's preprocessing.
    [estimator, Xp] = patworks.plot.internal.cClassifierInput(model, d);
    predicted = labelsAsText(estimator.predict(Xp));
end

function predicted = crossValidatedClasses(cv, cal)
    predicted = [];
    if isempty(cv)
        return
    end
    if ~isstruct(cv) || ~isfield(cv, 'OutOfFoldPredictions')
        error('patworks:report:CrossValidation', 'CrossValidation must be a crossValidate result.');
    end
    outOfFold = cv.OutOfFoldPredictions;
    if isempty(outOfFold)
        return
    end
    if size(outOfFold, 1) ~= cal.NumSamples
        error('patworks:report:CrossValidation', ...
            'The cross-validation result has %d predictions for %d calibration samples.', ...
            size(outOfFold, 1), cal.NumSamples);
    end
    predicted = labelsAsText(outOfFold(:, 1));
end

function labels = labelsAsText(labels)
    absent = reshape(ismissing(labels), [], 1);
    labels = reshape(string(labels), [], 1);
    labels(absent | ismissing(labels)) = "";
    labels(strlength(strip(labels)) == 0) = "Not assigned";
end

function [detail, problem] = assignmentDetail(model, sets)
    % For a classifier that can leave samples unassigned: per set, how many
    % samples got one class, no class and several classes. The split of "not
    % assigned" needs the model's diagnostics (SIMCA) and is unknown (NaN)
    % for cross-validated predictions. DETAIL is empty when every sample of
    % every set is assigned; PROBLEM holds an error of the diagnostics.
    detail = table();
    problem = [];
    numSets = numel(sets);
    [total, oneClass, noClass, severalClasses] = deal(NaN(numSets, 1));
    names = strings(numSets, 1);
    for k = 1:numSets
        names(k) = sets(k).Name;
        total(k) = numel(sets(k).Predicted);
        unassigned = sets(k).Predicted == "Not assigned";
        oneClass(k) = nnz(~unassigned);
        if ~any(unassigned)
            noClass(k) = 0;
            severalClasses(k) = 0;
        elseif sets(k).Name ~= "cross-validation"
            try
                [estimator, Xp] = patworks.plot.internal.cClassifierInput(model, sets(k).Data);
                if ismethod(estimator, 'diagnostics')
                    result = estimator.diagnostics(Xp);
                    noClass(k) = nnz(result.IsRejected);
                    severalClasses(k) = nnz(result.IsAmbiguous);
                end
            catch problem
            end
        end
    end
    if any(oneClass < total)
        detail = table(names, total, oneClass, noClass, severalClasses, ...
            'VariableNames', {'Set', 'N', 'OneClass', 'NoClass', 'SeveralClasses'});
    end
end

function [counts, order] = confusionCounts(truth, predicted, classes)
    extraClasses = setdiff(unique([truth; predicted], 'stable'), [classes; "Not assigned"], 'stable');
    order = [classes; extraClasses(:)];
    if any(predicted == "Not assigned")
        order(end+1, 1) = "Not assigned";
    end
    counts = patworks.metrics.confusionMatrix(truth, predicted, ClassOrder=order);
end

function metrics = classMetrics(setName, counts, order, classes)
    % One row per model class: N (true samples), sensitivity, specificity, precision.
    total = sum(counts, 'all');
    n = numel(classes);
    [numTrue, sensitivity, specificity, precision] = deal(NaN(n, 1));
    for k = 1:n
        c = find(order == classes(k), 1);
        truePositive = counts(c, c);
        falseNegative = sum(counts(c, :)) - truePositive;
        falsePositive = sum(counts(:, c)) - truePositive;
        trueNegative = total - truePositive - falseNegative - falsePositive;
        numTrue(k) = truePositive + falseNegative;
        sensitivity(k) = ratio(truePositive, truePositive + falseNegative);
        specificity(k) = ratio(trueNegative, trueNegative + falsePositive);
        precision(k) = ratio(truePositive, truePositive + falsePositive);
    end
    metrics = table(repmat(string(setName), n, 1), classes, numTrue, sensitivity, specificity, precision, ...
        'VariableNames', {'Set', 'Class', 'N', 'Sensitivity', 'Specificity', 'Precision'});
end

function value = ratio(numerator, denominator)
    value = NaN;
    if denominator > 0
        value = numerator / denominator;
    end
end

function counts = classCounts(sets, classes)
    % Samples per true class and set: the model classes, then classes the
    % model does not know, then the samples without a true class.
    present = strings(0, 1);
    unlabelled = false;
    for k = 1:numel(sets)
        present = [present; sets(k).Truth(sets(k).Labelled)]; %#ok<AGROW>
        unlabelled = unlabelled || any(~sets(k).Labelled);
    end
    extraClasses = setdiff(unique(present, 'stable'), classes, 'stable');
    listed = [classes; extraClasses(:)];
    names = strings(0, 1);
    columns = zeros(numel(listed) + double(unlabelled), 0);
    for k = 1:numel(sets)
        if sets(k).Name == "cross-validation"
            continue
        end
        truth = sets(k).Truth(sets(k).Labelled);
        column = sum(truth == listed.', 1).';
        if unlabelled
            column(end+1, 1) = nnz(~sets(k).Labelled); %#ok<AGROW>
        end
        names(end+1, 1) = sets(k).Name; %#ok<AGROW>
        columns(:, end+1) = column; %#ok<AGROW>
    end
    if unlabelled
        listed(end+1, 1) = "No true class";
    end
    counts = array2table(columns, 'VariableNames', cellstr(matlab.lang.makeValidName(names)));
    counts = addvars(counts, listed, 'Before', 1, 'NewVariableNames', 'Class');
end

function counts = predictedCounts(predicted)
    names = unique(predicted, 'stable');
    number = sum(predicted == names.', 1).';
    counts = table(names, number, 'VariableNames', {'PredictedClass', 'N'});
end

function tbl = confusionTable(counts, order, classes, truth)
    % Rows: true classes present; columns: every class in ORDER, headed
    % "Predicted <class>" (table variable names: at most 63 characters, unique).
    shown = ismember(order, truth) | ismember(order, classes);
    shown = shown & order ~= "Not assigned";
    headers = "Predicted " + order;
    long = strlength(headers) > 60;
    headers(long) = extractBefore(headers(long), 60) + "…";
    headers = matlab.lang.makeUniqueStrings(headers, "TrueClass", 63);
    tbl = array2table(counts(shown, :), 'VariableNames', cellstr(headers));
    tbl = addvars(tbl, order(shown), 'Before', 1, 'NewVariableNames', 'TrueClass');
end

function wrong = misclassified(sets)
    ids = strings(0, 1);
    setNames = strings(0, 1);
    truth = strings(0, 1);
    predicted = strings(0, 1);
    for k = 1:numel(sets)
        bad = sets(k).Labelled;
        bad(bad) = sets(k).Truth(bad) ~= sets(k).Predicted(bad);
        ids = [ids; reshape(string(sets(k).Data.SampleID(bad)), [], 1)]; %#ok<AGROW>
        setNames = [setNames; repmat(sets(k).Name, nnz(bad), 1)]; %#ok<AGROW>
        truth = [truth; sets(k).Truth(bad)]; %#ok<AGROW>
        predicted = [predicted; sets(k).Predicted(bad)]; %#ok<AGROW>
    end
    wrong = table(ids, setNames, truth, predicted, ...
        'VariableNames', {'SampleID', 'Set', 'TrueClass', 'PredictedClass'});
end

function bullets = classChecks(sets, classes, testNote, detail, cvUnused)
    % Stated rules only: samples that are not scored, classes without test
    % samples, classes never predicted correctly, classes the model does not
    % know, samples left unassigned and the number of misclassified samples.
    % CVUNUSED: a cross-validation result was supplied but cannot be scored.
    bullets = ["**Checks**"; ""];
    if strlength(testNote) > 0
        bullets(end+1) = "- The test set is predicted but not scored: " + testNote + ".";
    end
    for k = 1:numel(sets)
        unlabelled = nnz(~sets(k).Labelled);
        if unlabelled > 0 && unlabelled < numel(sets(k).Labelled) && sets(k).Name ~= "cross-validation"
            leftOut = " samples have no true class and are left out";
            if unlabelled == 1
                leftOut = " samples has no true class and is left out";
            end
            bullets(end+1) = "- " + unlabelled + " of " + numel(sets(k).Labelled) + " " + ...
                sets(k).Name + leftOut + " of the accuracy, the confusion matrices and these checks."; %#ok<AGROW>
        end
    end
    % The most honest set that can be scored: test, else cross-validation,
    % else calibration (CAL always has true classes).
    last = find(arrayfun(@(s) any(s.Labelled), sets), 1, 'last');
    final = sets(last);
    final.Truth = final.Truth(final.Labelled);
    final.Predicted = final.Predicted(final.Labelled);
    if final.Name == "calibration" && cvUnused
        bullets(end+1) = "- Accuracy is from the calibration set only: the supplied cross-validation " + ...
            "result is not used (see the note above). Add a test set with true classes, or a " + ...
            "cross-validation that tests every sample once, for an honest estimate.";
    elseif final.Name == "calibration"
        bullets(end+1) = "- Accuracy is from the calibration set only; add a test set with true " + ...
            "classes or cross-validation for an honest estimate.";
    end
    wrongCount = nnz(final.Truth ~= final.Predicted);
    if wrongCount > 0
        bullets(end+1) = "- **Flag:** " + wrongCount + " of " + numel(final.Truth) + " " + final.Name + ...
            " samples " + isAre(wrongCount) + " misclassified (listed under Misclassified samples).";
    else
        bullets(end+1) = "- Every " + final.Name + " sample is classified correctly.";
    end
    unassigned = nnz(final.Predicted == "Not assigned");
    if unassigned > 0
        sentence = "- " + unassigned + " of " + numel(final.Truth) + " " + final.Name + ...
            " samples are assigned to no single class and count as misclassified";
        if unassigned == 1
            sentence = "- 1 of " + numel(final.Truth) + " " + final.Name + ...
                " samples is assigned to no single class and counts as misclassified";
        end
        if ~isempty(detail)
            row = detail(detail.Set == final.Name, :);
            if height(row) == 1 && isfinite(row.NoClass) && isfinite(row.SeveralClasses)
                sentence = sentence + " (in the whole set: " + row.NoClass + " accepted by no class, " + ...
                    row.SeveralClasses + " by several)";
            end
        end
        bullets(end+1) = sentence + ".";
    end
    unknown = setdiff(unique(final.Truth, 'stable'), classes, 'stable');
    if ~isempty(unknown)
        numUnknown = nnz(ismember(final.Truth, unknown));
        whichClasses = "classes the model was not trained on (";
        if isscalar(unknown)
            whichClasses = "a class the model was not trained on (";
        end
        if numUnknown == 1
            bullets(end+1) = "- **Flag:** 1 " + final.Name + " sample belongs to " + whichClasses + ...
                strjoin(reshape(unknown, 1, []), ", ") + "): it cannot be classified correctly.";
        else
            bullets(end+1) = "- **Flag:** " + numUnknown + " " + final.Name + " samples belong to " + ...
                whichClasses + strjoin(reshape(unknown, 1, []), ", ") + ...
                "): they cannot be classified correctly.";
        end
    end
    missingClasses = classes(~ismember(classes, final.Truth));
    if ~isempty(missingClasses) && final.Name ~= "calibration"
        whose = "their";
        if isscalar(missingClasses)
            whose = "its";
        end
        bullets(end+1) = "- **Flag:** the " + final.Name + " set has no samples of " + ...
            strjoin(reshape(missingClasses, 1, []), ", ") + ", so " + whose + ...
            " sensitivity is not tested.";
    end
    for k = 1:numel(classes)
        isClass = final.Truth == classes(k);
        if any(isClass) && ~any(final.Predicted(isClass) == classes(k))
            bullets(end+1) = "- **Flag:** no " + final.Name + " sample of class " + classes(k) + ...
                " is assigned to it (sensitivity 0)."; %#ok<AGROW>
        end
    end
end

function verb = isAre(n)
    verb = "are";
    if n == 1
        verb = "is";
    end
end

function guide = accuracyGuide(sets, scored, cvUnused)
    % Which accuracy estimates performance on future samples, naming only
    % the sets that are scored in this report.
    names = [sets(reshape(scored, 1, [])).Name];
    if any(names == "test")
        guide = "accuracy on the test set estimates performance on future samples; " + ...
            "calibration accuracy is optimistic.";
    elseif any(names == "cross-validation")
        guide = "cross-validated accuracy estimates performance on future samples of the kind " + ...
            "in the calibration set (it is not an independent test); calibration accuracy is optimistic.";
    else
        absent = "no scored test set or cross-validation";
        if cvUnused
            absent = "no scored test set and no cross-validation it can use";
        end
        guide = "calibration accuracy is optimistic because the model was fitted to these " + ...
            "samples, and this report has " + absent + " to estimate performance on future samples.";
    end
end

function words = dataWords(cal)
    % "spectra", or plain words for a few unnamed variables.
    words = struct('Many', "spectra", 'Title', "Spectra");
    if cal.NumVariables <= 20 && cal.AxisName == "Variable index"
        words = struct('Many', "variable profiles", 'Title', "Variable profiles");
    end
end

function h = addPlot(report, keep, caption, widthPercent, draw)
    h = patworks.report.internal.addPlot(report, keep, caption, widthPercent, draw);
end

function description = describeSet(d)
    if isempty(d)
        description = "none";
        return
    end
    description = "n = " + d.NumSamples;
    if ~ismissing(d.Name) && strlength(d.Name) > 0
        description = d.Name + " (" + description + ")";
    end
end

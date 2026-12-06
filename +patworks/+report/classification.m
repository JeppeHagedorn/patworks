function [report, files] = classification(model, cal, test, options)
    %classification - Report a fitted classifier in one call: confusion, class metrics
    %   R = patworks.report.classification(MODEL,CAL,TEST) builds a
    %   patworks.report.Report for a fitted PLSDA, SIMCA or SVMDA (or a
    %   Pipeline ending in one) with its calibration SpectralData CAL and an
    %   optional test SpectralData TEST ([] for none). True classes are read
    %   from CAL's class column (see ClassColumn). The model is never refitted.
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
    %       distances     - class distances (Coomans plot) of the first two classes
    %       scores        - latent-variable scores coloured by class
    %       misclassified - every sample whose predicted class is wrong
    %       provenance    - versions, data, model settings, seeds
    %
    %   Options:
    %       CrossValidation - crossValidate result of the classifier; its
    %                         OutOfFoldPredictions give the CV confusion matrix
    %       ClassColumn     - Samples column with the true classes (default "":
    %                         CAL.ClassColumn if set, else "Class")
    %       Title           - report title (default "Classification report")
    %       Author          - author line (default none)
    %       Notes           - free text added to the summary (markdown-light)
    %       Sections        - subset of the section names above (default all)
    %       OutputFile      - save to this file (.html: one self-contained file)
    %       OutputFolder    - save to this new or empty folder
    %       Format          - formats to write: "html", "json", "md", "pdf"
    %       Overwrite       - replace existing output files (default false)
    %       Resolution      - figure resolution in dpi (default 150)
    %       KeepFigures     - leave the figures open (default false)
    %
    %   Sensitivity = TP/(TP+FN) (the share of a class that is found),
    %   specificity = TN/(TN+FP), precision = TP/(TP+FP), all from
    %   patworks.metrics.confusionMatrix. Samples a strict SIMCA model
    %   assigns to no class count as "Not assigned" (a miss for their class).
    %
    %   Notes:
    %       Samples without a true class (missing or empty ClassColumn) are
    %       left out of accuracy, the confusion matrices, the class metrics,
    %       the misclassified list and the checks; the checks say how many.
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
    if isempty(test)
        test = [];
    elseif ~isa(test, 'patworks.SpectralData') || ~isscalar(test)
        error('patworks:report:Data', 'TEST must be a patworks.SpectralData or [].');
    end
    column = options.ClassColumn;
    if column == ""
        column = cal.ClassColumn;
    end
    if column == ""
        column = "Class";
    end
    calTruth = trueClasses(cal, column, "CAL");
    keep = options.KeepFigures;
    include = @(name) any(options.Sections == name);

    % --- Predictions, confusion and class metrics ---------------------------
    sets = struct('Name', "calibration", 'Data', cal, 'Truth', calTruth, ...
        'Predicted', predictClasses(model, cal));
    cvPredicted = crossValidatedClasses(options.CrossValidation, cal);
    if ~isempty(cvPredicted)
        sets(end+1) = struct('Name', "cross-validation", 'Data', cal, 'Truth', calTruth, ...
            'Predicted', cvPredicted);
    end
    if ~isempty(test)
        sets(end+1) = struct('Name', "test", 'Data', test, 'Truth', trueClasses(test, column, "TEST"), ...
            'Predicted', predictClasses(model, test));
    end
    classes = reshape(string(estimator.Classes), [], 1);
    perClass = table();
    accuracy = NaN(numel(sets), 1);
    for k = 1:numel(sets)
        % Unlabelled samples (no true class) cannot be right or wrong.
        sets(k).Labelled = ~(ismissing(sets(k).Truth) | strlength(strip(sets(k).Truth)) == 0);
        truth = sets(k).Truth(sets(k).Labelled);
        predicted = sets(k).Predicted(sets(k).Labelled);
        if isempty(truth)
            order = classes;
            counts = zeros(numel(order));
        else
            [counts, order] = confusionCounts(truth, predicted, classes);
            accuracy(k) = patworks.metrics.accuracy(truth, predicted);
        end
        sets(k).Counts = counts;
        sets(k).Order = order;
        perClass = [perClass; classMetrics(sets(k).Name, counts, order, classes)]; %#ok<AGROW>
    end

    combined = patworks.report.internal.combineSets(cal, test);
    roles = string(combined.Samples.Role);

    % --- The report ----------------------------------------------------------
    subtitleParts = [modelText, cal.Name];
    report = patworks.report.Report(options.Title, ...
        Subtitle=strjoin(subtitleParts(strlength(subtitleParts) > 0), "  ·  "), ...
        Author=options.Author, Resolution=options.Resolution);

    if include("summary")
        report.addSection("Summary");
        report.addText("How to read: accuracy on the test set (or in cross-validation) estimates " + ...
            "performance on future samples; calibration accuracy is optimistic. Check per-class " + ...
            "sensitivity in Performance: a high overall accuracy can hide a class that is missed.", ...
            Style="note");
        card = struct('NumCalibration', cal.NumSamples);
        labels = "n calibration";
        if ~isempty(test)
            card.NumTest = test.NumSamples;
            labels(end+1) = "n test";
        end
        card.NumClasses = numel(classes);
        labels(end+1) = "Classes";
        for k = 1:numel(sets)
            field = matlab.lang.makeValidName("Accuracy_" + sets(k).Name);
            card.(field) = accuracy(k);
            labels(end+1) = "Accuracy (" + sets(k).Name + ")"; %#ok<AGROW>
        end
        report.addMetrics(card, Caption="Classification performance", Labels=labels);
        report.addKeyValue(["Model", "Classes", "Calibration data", "Test data"], ...
            [modelText, strjoin(reshape(classes, 1, []), ", "), describeSet(cal), describeSet(test)]);
        report.addText(classChecks(sets, classes));
        if ~isempty(options.Notes)
            report.addText(["**Notes**"; ""; options.Notes(:)]);
        end
    end

    if include("data")
        report.addSection("Data");
        report.addText("How to read: spectra are coloured by their true class; the table gives " + ...
            "the number of samples per class in each set.", Style="note");
        classColour = string(combined.Samples.(column));
        addPlot(report, keep, "Spectra coloured by class", 100, ...
            @() patworks.plot.spectra(combined, ColorBy=classColour, Visible="off"));
        report.addTable(classCounts(sets, classes), Caption="Samples per class and set");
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
        for k = 2:numel(sets)
            labelled = sets(k).Labelled;
            if sets(k).Name == "test"
                addPlot(report, keep, "Confusion matrix: test", 60, ...
                    @() patworks.plot.confusion(model, test.rows(labelled), ...
                    Truth=sets(k).Truth(labelled), Visible="off"));
            else
                report.addTable(confusionTable(sets(k).Counts, sets(k).Order, classes, ...
                    sets(k).Truth(labelled)), ...
                    Caption="Confusion matrix: cross-validation (rows true, columns predicted)");
            end
        end
        report.addMetrics(perClass, Caption="Sensitivity, specificity and precision per class and set");
    end

    if include("distances")
        report.addSection("Class distances");
        report.addText("How to read: each sample's distance to the first two class models; for " + ...
            "SIMCA a sample is accepted by a class below its limit of 1, for PLS-DA it is assigned " + ...
            "to the nearer class centroid (the 1:1 line is the boundary).", Style="note");
        reference = combined;
        addPlot(report, keep, "Class distances (Coomans plot)", 60, ...
            @() patworks.plot.classScores(model, reference, Truth=string(reference.Samples.(column)), ...
            Visible="off"));
    end

    if include("scores")
        report.addSection("Scores");
        report.addText("How to read: samples of one class should form a group separated from the " + ...
            "others; test samples should fall among the calibration samples of their class.", ...
            Style="note");
        addPlot(report, keep, "Scores coloured by class", 60, ...
            @() patworks.plot.scores(model, combined, ColorBy=string(combined.Samples.(column)), ...
            Visible="off"));
    end

    if include("misclassified")
        report.addSection("Misclassified samples");
        report.addText("How to read: every sample whose predicted class differs from its true " + ...
            "class; check these for labelling errors, unusual spectra or overlapping classes.", ...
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
        seedText = "none recorded in the supplied results";
        if ~isempty(seeds)
            seedText = strjoin(reshape(seeds, 1, []), "; ");
        end
        report.addKeyValue(["PATworks version"; "MATLAB version"; "Calibration data"; "Test data"; ...
            "Model class"; "Final classifier"; "Model refitted"; "Random seeds"], ...
            [patworks.report.internal.toolboxVersion(); string(version); describeSet(cal); ...
            describeSet(test); string(class(model)); string(class(estimator)); ...
            "no: predictions use the supplied fitted model"; seedText], Caption="Software, data and model");
        report.addTable(patworks.report.internal.modelSettings(model), ...
            Caption="Settings of every step (short public properties)", MaxRows=80);
    end
    report.Provenance = struct('PATworksVersion', patworks.report.internal.toolboxVersion(), ...
        'MATLABVersion', string(version), 'ModelClass', string(class(model)), ...
        'EstimatorClass', string(class(estimator)), 'CalibrationData', describeSet(cal), ...
        'TestData', describeSet(test), 'ModelRefitted', false, 'DataProvenance', cal.Provenance, ...
        'Roles', {unique(roles).'});

    files = struct();
    target = options.OutputFile;
    if strlength(options.OutputFolder) > 0
        target = options.OutputFolder;
    end
    if strlength(target) > 0
        files = report.save(target, Format=options.Format, Overwrite=options.Overwrite, ...
            Resolution=options.Resolution);
    end
end

% ---------------------------------------------------------------------------

function truth = trueClasses(d, column, label)
    if ~ismember(column, d.Samples.Properties.VariableNames)
        error('patworks:report:NoClasses', '%s has no Samples column "%s" with the true classes.', ...
            label, column);
    end
    truth = reshape(string(d.Samples.(column)), [], 1);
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
    labels = reshape(string(labels), [], 1);
    labels(ismissing(labels) | labels == "") = "Not assigned";
end

function [counts, order] = confusionCounts(truth, predicted, classes)
    order = [classes; setdiff(unique([truth; predicted], 'stable'), [classes; "Not assigned"], 'stable')];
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
    names = strings(0, 1);
    columns = zeros(numel(classes), 0);
    for k = 1:numel(sets)
        if sets(k).Name == "cross-validation"
            continue
        end
        names(end+1, 1) = sets(k).Name; %#ok<AGROW>
        columns(:, end+1) = sum(sets(k).Truth == classes.', 1).'; %#ok<AGROW>
    end
    counts = array2table(columns, 'VariableNames', cellstr(matlab.lang.makeValidName(names)));
    counts = addvars(counts, classes, 'Before', 1, 'NewVariableNames', 'Class');
end

function tbl = confusionTable(counts, order, classes, truth)
    % Rows: true classes present; columns: every class in ORDER.
    rows = ismember(order, truth) | ismember(order, classes);
    rows = rows & order ~= "Not assigned";
    tbl = array2table(counts(rows, :), 'VariableNames', ...
        cellstr(matlab.lang.makeUniqueStrings(matlab.lang.makeValidName("Predicted_" + order))));
    tbl = addvars(tbl, order(rows), 'Before', 1, 'NewVariableNames', 'TrueClass');
end

function wrong = misclassified(sets)
    ids = strings(0, 1);
    setNames = strings(0, 1);
    truth = strings(0, 1);
    predicted = strings(0, 1);
    for k = 1:numel(sets)
        bad = sets(k).Labelled & sets(k).Truth ~= sets(k).Predicted;
        ids = [ids; string(sets(k).Data.SampleID(bad))]; %#ok<AGROW>
        setNames = [setNames; repmat(sets(k).Name, nnz(bad), 1)]; %#ok<AGROW>
        truth = [truth; sets(k).Truth(bad)]; %#ok<AGROW>
        predicted = [predicted; sets(k).Predicted(bad)]; %#ok<AGROW>
    end
    wrong = table(ids, setNames, truth, predicted, ...
        'VariableNames', {'SampleID', 'Set', 'TrueClass', 'PredictedClass'});
end

function bullets = classChecks(sets, classes)
    % Stated rules only: classes without test samples, classes never
    % predicted correctly, and the number of misclassified test samples.
    bullets = ["**Checks**"; ""];
    for k = 1:numel(sets)
        unlabelled = nnz(~sets(k).Labelled);
        if unlabelled > 0 && sets(k).Name ~= "cross-validation"
            bullets(end+1) = "- " + unlabelled + " of " + numel(sets(k).Labelled) + " " + ...
                sets(k).Name + " samples have no true class and are left out of the accuracy, " + ...
                "the confusion matrices and these checks."; %#ok<AGROW>
        end
    end
    final = sets(end);
    final.Truth = final.Truth(final.Labelled);
    final.Predicted = final.Predicted(final.Labelled);
    if final.Name == "calibration"
        bullets(end+1) = "- Accuracy is from the calibration set only; add a test set or " + ...
            "cross-validation for an honest estimate.";
    end
    wrongCount = nnz(final.Truth ~= final.Predicted);
    if wrongCount > 0
        bullets(end+1) = "- **Flag:** " + wrongCount + " of " + numel(final.Truth) + " " + final.Name + ...
            " samples are misclassified (listed under Misclassified samples).";
    else
        bullets(end+1) = "- Every " + final.Name + " sample is classified correctly.";
    end
    missingClasses = classes(~ismember(classes, final.Truth));
    if ~isempty(missingClasses) && final.Name ~= "calibration"
        bullets(end+1) = "- **Flag:** the " + final.Name + " set has no samples of " + ...
            strjoin(reshape(missingClasses, 1, []), ", ") + ", so their sensitivity is not tested.";
    end
    for k = 1:numel(classes)
        isClass = final.Truth == classes(k);
        if any(isClass) && ~any(final.Predicted(isClass) == classes(k))
            bullets(end+1) = "- **Flag:** no " + final.Name + " sample of class " + classes(k) + ...
                " is assigned to it (sensitivity 0)."; %#ok<AGROW>
        end
    end
end

function h = addPlot(report, keep, caption, widthPercent, draw)
    [h, problem] = patworks.report.internal.tryPlot(draw);
    if isempty(h)
        report.addText("Not shown (" + caption + "): " + problem, Style="note");
        return
    end
    report.addFigure(h, Caption=caption, Width=widthPercent, Close=~keep);
end

function description = describeSet(d)
    if isempty(d)
        description = "none";
        return
    end
    description = "n = " + d.NumSamples;
    if strlength(d.Name) > 0
        description = d.Name + " (" + description + ")";
    end
end

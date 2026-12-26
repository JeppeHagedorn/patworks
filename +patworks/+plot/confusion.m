function h = confusion(model, data, options)
    %confusion - Plot the confusion matrix of a classifier
    %   H = patworks.plot.confusion(MODEL,D) answers "which classes does the
    %   classifier confuse?". MODEL is a fitted PLSDA, SIMCA or SVMDA (or a
    %   pipeline ending in one); D is SpectralData whose class column
    %   (D.classLabels(): Samples.Class, or the column named by ClassColumn)
    %   holds the true classes. Rows are true classes, columns predicted classes;
    %   each cell shows the count and the row percentage (the share of that
    %   true class), coloured by row percentage on viridis. A share that only
    %   rounds to 0 or 100 reads "<1 %" or ">99 %". Samples that a
    %   strict SIMCA model assigns to no class appear in a "Not assigned"
    %   column.
    %
    %   Options:
    %       Truth   - true labels (one per sample) instead of D's class labels
    %       Classes - class order (default the model's classes)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per cell (TrueClass, PredictedClass, Count,
    %   RowPercent); H.Info holds the Counts matrix, the class orders,
    %   Accuracy and NumNotAssigned.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.PLSDA(NumComponents=3), d);
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.metrics.confusionMatrix, patworks.plot.classScores
    arguments
        model
        data
        options.Truth = []
        options.Classes = []
        options.Title (1,1) string = "Confusion matrix"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    [estimator, Xp, modelText, truth] = patworks.plot.internal.cClassifierInput(model, d, options.Truth);
    if isempty(truth)
        error('patworks:plot:NoClass', 'Supply Truth= or SpectralData with class labels (a Samples.Class column or ClassColumn).');
    end
    predicted = estimator.predict(Xp);
    predicted = reshape(string(predicted), [], 1);
    notAssigned = ismissing(predicted) | predicted == "";
    predicted(notAssigned) = "Not assigned";

    classes = options.Classes;
    if isempty(classes)
        classes = estimator.Classes;
    end
    classes = reshape(string(classes), [], 1);
    extraClasses = setdiff(unique([truth; predicted(~notAssigned)], 'stable'), classes, 'stable');
    classes = [classes; extraClasses(:)];
    order = classes;
    if any(notAssigned)
        order(end+1, 1) = "Not assigned";
    end
    counts = patworks.metrics.confusionMatrix(truth, predicted, ClassOrder=order);
    rowClasses = classes(ismember(classes, truth));
    counts = counts(ismember(order, rowClasses), :);
    columnClasses = order;
    rowTotals = sum(counts, 2);
    percent = 100 * counts ./ max(rowTotals, 1);
    accuracy = patworks.metrics.accuracy(truth, predicted);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    nRows = numel(rowClasses); nCols = numel(columnClasses);
    graphics = struct();
    graphics.Image = imagesc(ax, 1:nCols, 1:nRows, percent);
    colormap(ax, patworks.plotting.internal.colorMap('viridis'));
    clim(ax, [0 100]);
    graphics.Colorbar = colorbar(ax);
    graphics.Colorbar.Label.String = "Share of true class (%)";
    graphics.Colorbar.FontSize = S.ColorbarFontSize;
    set(ax, 'YDir', 'reverse', 'XTick', 1:nCols, 'YTick', 1:nRows, ...
        'XTickLabel', cellstr(columnClasses), 'YTickLabel', cellstr(rowClasses), ...
        'TickLabelInterpreter', 'none', 'TickLength', [0 0]);
    xlim(ax, [0.5 nCols + 0.5]); ylim(ax, [0.5 nRows + 0.5]);
    grid(ax, 'off');
    graphics.Text = gobjects(nRows, nCols);
    for i = 1:nRows
        for j = 1:nCols
            color = [1 1 1];
            if percent(i, j) > 60
                color = [0.1 0.1 0.1];   % viridis is light at the top end
            end
            graphics.Text(i, j) = text(ax, j, i, {sprintf('%d', round(counts(i, j))), ...
                shareText(percent(i, j))}, ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'Color', color, 'FontName', S.FontName, 'FontSize', S.AnnotationFontSize + 1, ...
                'Interpreter', 'none');
        end
    end
    patworks.plotting.internal.attachDataTips(graphics.Image, {}, XLabel="Predicted", YLabel="True");

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + patworks.plot.internal.describeData(d) + ...
            "  ·  accuracy " + patworks.plot.internal.formatValue(accuracy);
        if any(notAssigned)
            subtitleText = subtitleText + sprintf("  ·  %d not assigned", nnz(notAssigned));
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, "Predicted class", "True class");

    [jj, ii] = meshgrid(1:nCols, 1:nRows);
    data = table(rowClasses(ii(:)), columnClasses(jj(:)), counts(:), percent(:), ...
        'VariableNames', {'TrueClass','PredictedClass','Count','RowPercent'});
    info = struct('Counts', counts, 'TrueClasses', rowClasses, 'PredictedClasses', columnClasses, ...
        'Accuracy', accuracy, 'NumNotAssigned', nnz(notAssigned), 'NumSamples', numel(truth));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function text = shareText(percent)
    % Whole percent; "0 %" and "100 %" are kept for exactly none and all.
    whole = round(percent);
    if percent > 0 && whole == 0
        text = '<1 %';
    elseif percent < 100 && whole == 100
        text = '>99 %';
    else
        text = sprintf('%d %%', whole);
    end
end

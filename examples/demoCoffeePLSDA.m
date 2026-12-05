function result = demoCoffeePLSDA(options)
    %demoCoffeePLSDA - Classify bundled coffee spectra with class-aware folds
    %   RESULT = demoCoffeePLSDA retains an untouched class-aware test split
    %   and learns preprocessing separately inside each calibration fold.
    %
    %   RESULT = demoCoffeePLSDA(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.datasets.loadCoffee
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Classify bundled coffee spectra with class-aware folds", ...
        "Inspect four coffee calibration scans in their original channel order. Which intensity differences might SNV reduce before class discrimination?");
    % @demo 1
    [X,y] = patworks.datasets.loadCoffee(Output='matrix');
    classes = unique(y,'sorted'); n = size(X,1); test = false(n,1);
    % @end
    %% Fixed within-class splitting uses labels only to define the partition
    % @demo 1
    for k=1:numel(classes)
        rows = find(y==classes(k)); test(rows(4:4:end)) = true;
    end
    Xcal = X(~test,:); ycal = y(~test); Xtest = X(test,:); ytest = y(test);
    % @end
    folds = zeros(size(ycal));
    for k=1:numel(classes)
        rows = find(ycal==classes(k)); folds(rows) = mod((0:numel(rows)-1).',3)+1;
    end
    for fold=1:3
        assert(numel(unique(ycal(folds~=fold)))==numel(classes), ...
            'demo:MissingTrainingClass','Every training fold must contain all classes.');
    end
    % @demo 1
    inputFigure = demoSupport.plotInput(1:size(Xcal,2),Xcal(1:4,:), ...
        "Coffee calibration scans before SNV and PLS-DA","Spectral channel","Spectral intensity",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the unseen coffees", ...
        "Read the confusion counts and the score display. A class score describes the fitted decision.");
    % @demo 2
    template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.classification.PLSDA(NumComponents=2)});
    cv = patworks.modelSelection.crossValidate(template,Xcal,ycal,FoldIDs=folds);
    fitted = template.fit(Xcal,ycal); predicted = fitted.predict(Xtest);
    prefix = patworks.Pipeline.fromFittedSteps(fitted.Steps(1:end-1));
    classifier = fitted.Steps{end}; probabilities = classifier.predictProba(prefix.transform(Xtest));
    % @end
    [~,actualIndex] = ismember(ytest,classes); [~,predictedIndex] = ismember(predicted,classes);
    confusion = accumarray([actualIndex predictedIndex],1,[numel(classes) numel(classes)]);
    f = demoSupport.newFigure('Coffee origin: PLSDA',Visible=options.Visible);
    layout = tiledlayout(f,1,2,'TileSpacing','compact');
    ax = nexttile(layout); imagesc(ax,confusion); axis(ax,'image');
    scale = colorbar(ax); scale.Ticks = 0:max(confusion,[],'all');
    scale.Label.String = 'Spectra';
    ax.XTick = 1:numel(classes); ax.YTick = ax.XTick;
    ax.XTickLabel = classes; ax.YTickLabel = classes;
    xlabel(ax,'Predicted origin'); ylabel(ax,'Observed origin'); title(ax,'Held-out confusion counts');
    for row=1:numel(classes)
        for column=1:numel(classes)
            textColor = 'white';
            if confusion(row,column)>=max(confusion,[],'all')/2
                textColor = 'black';
            end
            text(ax,column,row,string(confusion(row,column)), ...
                'HorizontalAlignment','center','FontWeight','bold','Color',textColor);
        end
    end
    ax = nexttile(layout); bar(ax,probabilities,'stacked');
    xlabel(ax,'Held-out spectrum'); ylabel(ax,'Centroid softmax score'); ylim(ax,[0 1]);
    legend(ax,cellstr(classifier.Classes),'Location','best'); title(ax,'Scores are not calibrated probabilities');
    metrics = struct('CalibrationRows',size(Xcal,1),'TestRows',size(Xtest,1), ...
        'CalibrationCVAccuracy',mean(cv.OutOfFoldPredictions==ycal), ...
        'TestAccuracy',mean(predicted==ytest));
    metrics.ConfusionCounts = confusion; metrics.Classes = classes;
    result = demoSupport.result(mfilename,f,metrics, ...
        'This fixed split illustrates the API, not an optimized classification study. Class-aware folds are explicit; PLSDA softmax scores are not calibrated posterior probabilities.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

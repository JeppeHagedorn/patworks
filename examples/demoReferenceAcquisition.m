function result = demoReferenceAcquisition(options)
    %demoReferenceAcquisition - Replay selection of beers for reference assay
    %   R = demoReferenceAcquisition starts from eight assayed beers,
    %   acquires one reference at a time, and compares iGS, predictor-only
    %   GSx and random sampling on the same 20 external beers. Eight fixed
    %   starting panels show the sensitivity of each learning curve.
    %
    %   R = demoReferenceAcquisition(Visible="off") hides the plots. Inspect
    %   R.AssayedRows for the exact calibration rows in acquisition order.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCARSSelection, patworks.modelSelection.nextReferenceSample
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Replay selection of beers for reference assay", ...
        "The assay budget starts at eight calibration beers. Given the remaining unlabelled spectra, what would make a ninth assay informative?");
    % @demo 1
    beer = patworks.datasets.load("beer");
    cal = beer.role("calibration");
    test = beer.role("test");
    methods = ["igs","gsx","random"];
    budgets = (8:20)';
    trials = 8;
    n = cal.NumSamples;
    inputPlot = patworks.plot.spectra(cal,Title="The calibration pool before any assay selection", ...
        Visible=options.Visible);
    % @end
    rmseByTrial = zeros(numel(budgets),numel(methods),trials);
    assayedRows = cell(trials,numel(methods));
    model = patworks.regression.PLS(NumComponents=3,Scale=false);
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare the assay-budget curves", ...
        "Inspect which specimens were selected and what the resulting models predict on the same test set.");
    for trial = 1:trials
        % @demo 2
        stream = RandStream('mt19937ar','Seed',2300+trial);
        initial = randperm(stream,n,budgets(1))';
        % @end
        for method = 1:numel(methods)
            assayed = initial;
            for b = 1:numel(budgets)
                fitted = fit(model,cal.X(assayed,:),cal.Y(assayed));
                rmseByTrial(b,method,trial) = patworks.metrics.rmse(test.Y,fitted.predict(test.X));
                if b==numel(budgets), break; end
                % @demo 2
                pool = setdiff((1:n)',assayed,'stable');
                if methods(method)=="random"
                    chosen = randi(stream,numel(pool));
                else
                    predictions = fitted.predict(cal.X(pool,:));
                    chosen = patworks.modelSelection.nextReferenceSample( ...
                        cal.X(assayed,:),cal.Y(assayed),cal.X(pool,:),predictions,Method=methods(method));
                end
                % @end
                % Only this chosen reference becomes visible at the next fit.
                assayed(end+1,1) = pool(chosen); %#ok<AGROW>
            end
            assayedRows{trial,method} = assayed;
        end
    end
    middle = median(rmseByTrial,3);
    labels = ["iGS","GSx","Random"];
    fig = plotLearningCurves(budgets,rmseByTrial,middle,labels,test,options.Visible);
    demoSupport.observe(options.PauseBetweenSteps,fig);
    metrics = struct('StartingPanels',trials,'InitialAssays',budgets(1),'FinalAssays',budgets(end), ...
        'MedianFinalIGS',middle(end,1),'MedianFinalGSx',middle(end,2),'MedianFinalRandom',middle(end,3));
    result = demoSupport.result(mfilename,[fig inputPlot.Figure],metrics, ...
        'Each strategy starts with the same eight assayed specimens in each replay.');
    result.Methods = methods;
    result.Budgets = budgets;
    result.HoldoutRMSE = rmseByTrial;
    result.AssayedRows = assayedRows;
    result.Citation = beer.Provenance.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function fig = plotLearningCurves(budgets,rmseByTrial,middle,labels,test,visible)
    % Faint lines: each starting panel. Bold lines: the median over panels.
    % No patworks.plot function draws learning curves, so draw them directly.
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible, ...
        XLabel="Reference assays",YLabel="Test RMSE ("+test.ResponseUnits(1)+")");
    hold(ax,'on');
    colors = patworks.plotting.internal.colorMap('tab10');
    medians = gobjects(numel(labels),1);
    for method = 1:numel(labels)
        panels = reshape(rmseByTrial(:,method,:),numel(budgets),[]);
        plot(ax,budgets,panels,'Color',[colors(method,:) 0.25],'LineWidth',0.8,'HandleVisibility','off');
        medians(method) = plot(ax,budgets,middle(:,method),'Color',colors(method,:),'LineWidth',2.2, ...
            'Marker','.','MarkerSize',14);
    end
    patworks.plotting.internal.enableInteractiveLegend(ax,medians,cellstr(labels),'Location','northeast');
    [~,detail] = title(ax,"Learning curves", ...
        sprintf("PLS · 3 LV · median of %d starting panels · %s (test, n = %d)", ...
        size(rmseByTrial,3),test.Name,test.NumSamples));
    detail.Color = [0.38 0.38 0.38];
    detail.FontWeight = 'normal';
    ax.TitleHorizontalAlignment = 'left';
end

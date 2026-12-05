function result = demoReferenceAcquisition(options)
    %demoReferenceAcquisition - Replay selection of beers for reference assay
    %   R = demoReferenceAcquisition starts from eight assayed beers,
    %   acquires one reference at a time, and compares iGS, predictor-only
    %   GSx and random sampling on the same 20 external beers. Eight fixed
    %   starting panels show the sensitivity of each learning curve.
    %
    %   R = demoReferenceAcquisition(Visible="off") hides the plot. Inspect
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
    beer = patworks.datasets.loadStudy("beer");
    methods = ["igs","gsx","random"];
    budgets = (8:20)';
    trials = 8;
    n = size(beer.X,1);
    % @end
    rmseByTrial = zeros(numel(budgets),numel(methods),trials);
    assayedRows = cell(trials,numel(methods));
    model = patworks.regression.PLS(NumComponents=3,Scale=false);
    % @demo 1
    inputFigure = demoSupport.plotInput(beer.XAxis,beer.X(1:4,:), ...
        "The calibration pool before any assay selection","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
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
                fitted = fit(model,beer.X(assayed,:),beer.y(assayed));
                rmseByTrial(b,method,trial) = patworks.metrics.rmse(beer.yTest,fitted.predict(beer.XTest));
                if b==numel(budgets), break; end
                % @demo 2
                pool = setdiff((1:n)',assayed,'stable');
                if methods(method)=="random"
                    chosen = randi(stream,numel(pool));
                else
                    predictions = fitted.predict(beer.X(pool,:));
                    chosen = patworks.modelSelection.nextReferenceSample( ...
                        beer.X(assayed,:),beer.y(assayed),beer.X(pool,:),predictions,Method=methods(method));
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
    fig = demoSupport.newFigure("Reference acquisition on beer spectra",Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact');
    ax = nexttile(layout);
    plot(ax,budgets,middle,'LineWidth',1.8,'Marker','.');
    xlabel(ax,'Reference assays'); ylabel(ax,'Median holdout RMSE (°Plato)');
    title(ax,sprintf('Learning curves across %d starting panels',trials));
    legend(ax,labels,'Location','best'); grid(ax,'on');
    ax = nexttile(layout);
    final = reshape(rmseByTrial(end,:,:),numel(methods),trials);
    plot(ax,1:numel(methods),final,'-o','Color',[.65 .65 .65]);
    hold(ax,'on'); plot(ax,1:numel(methods),middle(end,:),'k-o','LineWidth',2);
    xlim(ax,[.8 numel(methods)+.2]); xticks(ax,1:numel(methods)); xticklabels(ax,labels);
    ylabel(ax,'Holdout RMSE (°Plato)'); title(ax,sprintf('Each starting panel at %d assays',budgets(end)));
    grid(ax,'on');
    metrics = struct('StartingPanels',trials,'InitialAssays',budgets(1),'FinalAssays',budgets(end), ...
        'MedianFinalIGS',middle(end,1),'MedianFinalGSx',middle(end,2),'MedianFinalRandom',middle(end,3));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Each strategy starts with the same eight assayed specimens in each replay.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Methods = methods;
    result.Budgets = budgets;
    result.HoldoutRMSE = rmseByTrial;
    result.AssayedRows = assayedRows;
    result.Citation = beer.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function result = demoCovSelSelection(options)
    %demoCovSelSelection - Select a common wavelength panel for four analytes
    %   R = demoCovSelSelection fits two six-component PLS2 models on 60
    %   public corn specimens. One uses all M5 wavelengths and the other
    %   uses twelve channels chosen jointly for moisture, oil, protein
    %   and starch. R.Comparison reports original-unit RMSEP on the
    %   remaining 20 specimens for each response separately.
    %
    %   R = demoCovSelSelection(Visible="off") hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCARSSelection, patworks.featureSelection.CovSelSelector
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Select a common wavelength panel for four analytes", ...
        "These corn spectra carry four reference responses. Could a shared panel of twelve wavelengths serve all four equally well?");
    % @demo 1
    corn = patworks.datasets.loadStudy("corn");
    x = corn.Blocks.m5;
    y = corn.Responses;
    train = 1:60;
    holdout = 61:80;
    wavelengths = 12;
    % @end
    components = 6;
    model = patworks.regression.PLS(NumComponents=components,Scale=true);
    % @demo 1
    inputFigure = demoSupport.plotInput(corn.XAxis,x(train(1:4),:), ...
        "Full M5 calibration spectra before selecting a common panel","Wavelength (nm)","Spectral intensity",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the full and shared-panel models", ...
        "Keep the response scaling and wavelength selection inside calibration.");
    % @demo 2
    full = fit(model,x(train,:),y(train,:));
    joint = patworks.Pipeline({patworks.featureSelection.CovSelSelector(TopK=wavelengths),model});
    joint = fit(joint,x(train,:),y(train,:),Metadata=struct('XAxis',corn.XAxis));
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(joint.Steps{1}.SelectionOrder(:),VariableNames="SelectedChannelInOrder"));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the panel and response-specific errors", ...
        "Check which analytes gain or lose accuracy when the same panel is used for all responses.");
    % @demo 3
    basePrediction = predict(full,x(holdout,:));
    prediction = predict(joint,x(holdout,:),Metadata=struct('XAxis',corn.XAxis));
    baseError = sqrt(mean((basePrediction-y(holdout,:)).^2,1));
    selectedError = sqrt(mean((prediction-y(holdout,:)).^2,1));
    comparison = table(corn.ResponseNames(:),baseError(:),selectedError(:), ...
        'VariableNames',{'Response','FullRMSEP','CovSelRMSEP'});
    % @end
    selector = joint.Steps{1};
    order = selector.SelectionOrder;
    fig = demoSupport.newFigure("Multi-response CovSel on corn spectra",Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact');
    ax = nexttile(layout);
    meanSpectrum = mean(x(train,:),1);
    plot(ax,corn.XAxis,meanSpectrum,'Color',[.5 .5 .5]);
    hold(ax,'on');
    scatter(ax,corn.XAxis(order),meanSpectrum(order),22,'filled');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Mean M5 absorbance');
    title(ax,sprintf('%d channels shared by four responses',numel(order)));
    ax = nexttile(layout);
    bar(ax,[baseError(:) selectedError(:)]); grid(ax,'on');
    xticks(ax,1:height(comparison)); xticklabels(ax,comparison.Response);
    ylabel(ax,'RMSEP (original response units)'); title(ax,'Errors on 20 held-out specimens');
    legend(ax,{'Full-spectrum PLS2','CovSel-PLS2'},'Location','best');
    metrics = struct('SelectedWavelengths',numel(order),'Components',components, ...
        'HoldoutSamples',numel(holdout),'InputWavelengths',size(x,2), ...
        'FullRMSEP',baseError,'CovSelRMSEP',selectedError);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'The wavelength budget and PLS2 rank are fixed before fitting on the first 60 corn specimens.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Comparison = comparison;
    result.SupportMask = selector.getSupport();
    result.Selection = table((1:numel(order))',order(:),reshape(corn.XAxis(order),[],1), ...
        selector.Contributions,'VariableNames',{'Step','InputColumn','Wavelength','WeightedSquaredCovariances'});
    result.HoldoutSpecimens = corn.SampleIDs(holdout);
    result.Citation = corn.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

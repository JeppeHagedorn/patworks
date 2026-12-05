function result = demoCovSelSelection(options)
    %demoCovSelSelection - Select a common wavelength panel for four analytes
    %   R = demoCovSelSelection fits two six-component PLS2 models on 60
    %   public corn specimens. One uses all M5 wavelengths and the other
    %   uses twelve channels chosen jointly for moisture, oil, protein
    %   and starch. R.Comparison reports original-unit RMSEP on the
    %   remaining 20 specimens for each response separately.
    %
    %   R = demoCovSelSelection(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoCARSSelection, patworks.featureSelection.CovSelSelector,
    %       patworks.plot.regions
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Select a common wavelength panel for four analytes", ...
        "These corn spectra carry four reference responses. Could a shared panel of twelve wavelengths serve all four equally well?");
    % @demo 1
    corn = patworks.datasets.load("corn");
    m5 = corn.where("Instrument","m5");
    train = m5.rows(1:60);
    holdout = m5.rows(61:80);
    wavelengths = 12;
    inputPlot = patworks.plot.spectra(train,ColorBy="moisture", ...
        Title="M5 calibration spectra before selecting a common panel",Visible=options.Visible);
    % @end
    components = 6;
    model = patworks.regression.PLS(NumComponents=components,Scale=true);
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the full and shared-panel models", ...
        "Keep the response scaling and wavelength selection inside calibration.");
    % @demo 2
    fullSpectrum = fit(model,train);
    joint = fit(patworks.Pipeline({patworks.featureSelection.CovSelSelector(TopK=wavelengths),model}),train);
    % @end
    selector = joint.Steps{1};
    order = selector.SelectionOrder;
    demoSupport.observe(options.PauseBetweenSteps,table(order(:),VariableNames="SelectedChannelInOrder"));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal the panel and response-specific errors", ...
        "Check which analytes gain or lose accuracy when the same panel is used for all responses.");
    % @demo 3
    baseError = sqrt(mean((predict(fullSpectrum,holdout)-holdout.Y).^2,1));
    selectedError = sqrt(mean((predict(joint,holdout)-holdout.Y).^2,1));
    comparison = table(holdout.ResponseNames(:),baseError(:),selectedError(:), ...
        'VariableNames',{'Response','FullRMSEP','CovSelRMSEP'});
    panelPlot = patworks.plot.regions(joint,train, ...
        Title=sprintf("%d channels shared by four responses",numel(order)),Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,comparison);
    errorFigure = plotErrors(comparison,holdout.NumSamples,options.Visible);

    metrics = struct('SelectedWavelengths',numel(order),'Components',components, ...
        'HoldoutSamples',holdout.NumSamples,'InputWavelengths',train.NumVariables, ...
        'FullRMSEP',baseError,'CovSelRMSEP',selectedError);
    figures = [panelPlot.Figure errorFigure inputPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'The wavelength budget and PLS2 rank are fixed before fitting on the first 60 corn specimens.');
    result.Comparison = comparison;
    result.SupportMask = selector.getSupport();
    result.Selection = table((1:numel(order))',order(:),reshape(train.Axis(order),[],1), ...
        selector.Contributions,'VariableNames',{'Step','InputColumn','Wavelength','WeightedSquaredCovariances'});
    result.HoldoutSpecimens = holdout.SampleID;
    result.Citation = corn.Provenance.Citation;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function fig = plotErrors(comparison,numHoldout,visible)
    % One bar pair per response: no patworks.plot function compares
    % several responses of two models, so draw it directly.
    [fig,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible,Mode="bar", ...
        YLabel="RMSEP (response units)");
    bars = bar(ax,[comparison.FullRMSEP comparison.CovSelRMSEP]);
    xticks(ax,1:height(comparison));
    xticklabels(ax,comparison.Response);
    patworks.plotting.internal.enableInteractiveLegend(ax,bars,{'Full-spectrum PLS2','CovSel-PLS2'}, ...
        'Location','northwest');
    [~,detail] = title(ax,"Prediction error per response", ...
        "PLS2 · 6 LV · corn M5 (held out, n = "+numHoldout+")");
    detail.Color = [0.38 0.38 0.38];
    detail.FontWeight = 'normal';
    ax.TitleHorizontalAlignment = 'left';
end

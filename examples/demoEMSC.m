function result = demoEMSC(options)
    %demoEMSC - Remove polynomial baseline and a known interference spectrum
    %   RESULT = demoEMSC compares fitted EMSC variants on unseen spectra.
    %
    %   RESULT = demoEMSC(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoMSC, demoVSN
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Remove polynomial baseline and a known interference spectrum", ...
        "Look for a shoulder around the simulated interference band at 1235 nm. Could a smooth polynomial baseline account for a localized band?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    % A known clean calibration reference isolates the interference effect.
    % The ordinary estimator default instead learns the observed training mean.
    fig = demoSupport.newFigure('EMSC: reference, baseline and interference',Visible=options.Visible);
    patworks.plotting.internal.lightFigure(fig);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    axObs = nexttile(layout);
    patworks.plotting.internal.styleAxes(axObs,Mode="spectral");
    % @demo 1
    plot(axObs,d.Axis,d.Test.Observed(1:4,:).');
    % @end
    xlabel(axObs,'Wavelength (nm)'); ylabel(axObs,'Intensity'); title(axObs,'Held-out observations');
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Apply three fitted EMSC recipes", ...
        "Inspect the corrected version of the same held-out spectrum under linear, quadratic, and interferent-aware correction.");
    % @demo 2
    reference = mean(d.Cal.Clean,1);
    variants = {patworks.preprocessing.EMSC(Order=1,Reference=reference), ...
        patworks.preprocessing.EMSC(Order=2,Reference=reference), ...
        patworks.preprocessing.EMSC( ...
            Order=2,Reference=reference,Interferences=d.InterferenceSpectrum)};
    % @end
    labels = {'Linear baseline','Quadratic baseline','Quadratic + interferent'};
    ax = nexttile(layout);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral");
    hold(ax,'on');
    residualProjection = zeros(1,3);
    for index=1:3
        % @demo 2
        [~,fitted] = variants{index}.fitTransform(d.Cal.Observed);
        corrected = fitted.transform(d.Test.Observed);
        plot(ax,d.Axis,corrected(1,:),'DisplayName',labels{index});
        % @end
        residualProjection(index) = norm(corrected*d.InterferenceSpectrum.');
    end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Corrected intensity');
    title(ax,'Same held-out spectrum, three models');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'show','Location','best'));
    result = demoSupport.result(mfilename,fig,struct('InterferentProjectionNorm',residualProjection), ...
        'A known clean calibration reference is supplied for this controlled illustration. The default learns the observed training mean, which can contain mean interference. Projections are descriptive, not prediction scores.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

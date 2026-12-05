function result = demoMSC(options)
    %demoMSC - Compare fitted mean and median scatter references
    %   RESULT = demoMSC learns two calibration references and applies each
    %   to the same unseen spectra without refitting.
    %
    %   RESULT = demoMSC(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, demoEMSC
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare fitted mean and median scatter references", ...
        "Compare baseline height and peak amplitude in the held-out scans. What reference spectrum would you use to put them on a common scale?");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,d.Test.Scatter(1:4,:), ...
        "First four held-out scans before MSC","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Learn mean and median reference spectra", ...
        "Both references use calibration scans. Inspect the bands where the choice of reference changes the curve.");
    fig = demoSupport.newFigure('MSC calibration references and held-out correction',Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    refs = nexttile(layout);
    hold(refs,'on');
    % @demo 2
    methods = {'mean','median'};
    models = cell(1,2);
    for index = 1:2
        step = patworks.preprocessing.MSC(Method=methods{index});
        models{index} = step.fit(d.Cal.Scatter);
        plot(refs,d.Axis,models{index}.ReferenceSpectrum,'DisplayName',methods{index});
    end
    % @end
    patworks.plotting.internal.styleAxes(refs,Mode="spectral");
    xlabel(refs,'Wavelength (nm)'); ylabel(refs,'Reference intensity'); title(refs,'Training references');
    patworks.plotting.internal.enableInteractiveLegend(legend(refs,'show','Location','best'));
    demoSupport.observe(options.PauseBetweenSteps,fig);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Correct one held-out scan with each reference", ...
        "Compare both corrected curves with the same original scan. The correction retains the scale of its fitted reference.");
    spectra = nexttile(layout);
    plot(spectra,d.Axis,d.Test.Scatter(1,:),'--','Color',[.45 .45 .45],'DisplayName','Raw');
    hold(spectra,'on');
    % @demo 3
    for index = 1:2
        corrected = models{index}.transform(d.Test.Scatter);
        plot(spectra,d.Axis,corrected(1,:),'DisplayName',methods{index});
    end
    % @end
    patworks.plotting.internal.styleAxes(spectra,Mode="spectral");
    xlabel(spectra,'Wavelength (nm)'); ylabel(spectra,'Intensity'); title(spectra,'One held-out scan');
    patworks.plotting.internal.enableInteractiveLegend(legend(spectra,'show','Location','best'));
    norms = cellfun(@(model)norm(model.ReferenceSpectrum),models);
    result = demoSupport.result(mfilename,fig,struct('ReferenceNorms',norms), ...
        'MSC retains a calibration reference; prediction data must not be used to relearn it.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function result=demoVSN(options)
    %demoVSN - Learn native VSN weights and reuse them on new spectra
    %   RESULT = demoVSN compares constant and linear baseline effect
    %   models using native variable sorting for normalization. All data
    %   are generated; no PLS_Toolbox installation is needed.
    %
    %   RESULT = demoVSN(Visible="off",NJobs=1) hides the figure and uses
    %   serial fitting. Optional NJobs forwards to the native scheduler.
    %   The example uses a fixed random seed and a small RANSAC budget.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, patworks.preprocessing.VSN
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Learn native VSN weights and reuse them on new spectra", ...
        "Compare the calibration scans and the held-out scan. Which wavelength regions would you trust to estimate scatter when chemical bands can vary?");
    originalStream=RandStream.getGlobalStream();originalState=originalStream.State;
    cleanup=onCleanup(@()restoreStream(originalStream,originalState)); %#ok<NASGU>
    % @demo 1
    d=demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,[d.Cal.Scatter(1:2,:);d.Test.Scatter(1,:)], ...
        "Calibration scans and the held-out scan before VSN","Wavelength (nm)","Intensity (a.u.)", ...
        options.Visible,["Calibration 1","Calibration 2","Held-out 1"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Learn the wavelength weights", ...
        "Compare the weights from a constant-baseline model and a linear-baseline model. Which bands contribute to normalization?");
    fig=demoSupport.newFigure('Native VSN weights and held-out reuse',Visible=options.Visible);
    layout=tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    weightAxes=nexttile(layout); hold(weightAxes,'on');
    palette=patworks.plotting.internal.colorMap('tab10');
    models=[2 3];
    fits=cell(1,2);
    for index=1:2
        % @demo 2
        template=patworks.preprocessing.VSN(NumParameters=models(index), ...
            Tolerance=.05,NumIterations=40,NumCouples=10,RandomState=2300,NJobs=options.NJobs);
        fits{index}=template.fit(d.Cal.Scatter);
        % @end
        plot(weightAxes,d.Axis,fits{index}.Weights,'Color',palette(index,:), ...
            'DisplayName',sprintf('%d parameters',models(index)));
    end
    patworks.plotting.internal.styleAxes(weightAxes,Mode="spectral");
    xlabel(weightAxes,'Wavelength (nm)'); ylabel(weightAxes,'Squared inlier probability');
    ylim(weightAxes,[0 1.05]); title(weightAxes,'Weights learned on calibration scans');
    patworks.plotting.internal.enableInteractiveLegend(legend(weightAxes,'show','Location','best'));
    demoSupport.observe(options.PauseBetweenSteps,fig);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Apply the stored weights to a held-out scan", ...
        "Compare the two normalized versions of the same held-out scan. Check that the fitted weights survive prediction.");
    spectraAxes=nexttile(layout); hold(spectraAxes,'on');
    weightSums=zeros(1,2); validCouples=zeros(1,2); rowsFinite=false(1,2);
    for index=1:2
        % @demo 3
        fitted=fits{index};
        before=fitted.Weights;
        corrected=fitted.transform(d.Test.Scatter);
        % @end
        weightSums(index)=sum(fitted.Weights);
        validCouples(index)=fitted.Result.valid_couples;
        rowsFinite(index)=all(isfinite(corrected),'all') && isequal(before,fitted.Weights);
        plot(spectraAxes,d.Axis,corrected(1,:),'Color',palette(index,:), ...
            'DisplayName',sprintf('%d parameters',models(index)));
    end
    patworks.plotting.internal.styleAxes(spectraAxes,Mode="spectral");
    xlabel(spectraAxes,'Wavelength (nm)'); ylabel(spectraAxes,'Normalized intensity');
    title(spectraAxes,'Same scan under both corrections');
    patworks.plotting.internal.enableInteractiveLegend(legend(spectraAxes,'show','Location','best'));
    metrics=struct('ParameterCounts',models,'WeightSums',weightSums,'ValidCouples',validCouples, ...
        'HeldoutFiniteAndWeightsPreserved',rowsFinite,'Native',true,'VendorDependencyUsed',false, ...
        'CalibrationRows',size(d.Cal.Scatter,1),'HeldoutRows',size(d.Test.Scatter,1), ...
        'NJobsRequested',options.NJobs);
    result=demoSupport.result(mfilename,fig,metrics, ...
        ['Native VSN learns calibration weights and reuses them unchanged on new spectra. ', ...
        'Two parameters remove a constant baseline; three allow a linear baseline. ', ...
        'Small RANSAC budgets illustrate the API and are not recommended calibration settings. ', ...
        'Cleaner spectra alone do not establish better predictive performance.']);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function restoreStream(stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
end

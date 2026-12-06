function result=demoVSN(options)
    %demoVSN - Learn native VSN weights and reuse them on new spectra
    %   RESULT = demoVSN compares constant and linear baseline effect
    %   models using native variable sorting for normalization. All data
    %   are generated; no PLS_Toolbox installation is needed.
    %
    %   RESULT = demoVSN(Visible="off",NJobs=1) hides the figures and uses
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
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Learn native VSN weights and reuse them on new spectra", ...
        "Compare the calibration scans and the held-out scan. Which wavelength regions would you trust to estimate scatter when chemical bands can vary?");
    originalStream=RandStream.getGlobalStream();originalState=originalStream.State;
    cleanup=onCleanup(@()restoreStream(originalStream,originalState)); %#ok<NASGU>
    % @demo 1
    d = demoSupport.makeSpectra();
    scans = wavelengthData(d.Axis,[d.Cal.Scatter(1:2,:); d.Test.Scatter(1,:)]);
    inputPlot = patworks.plot.spectra(scans, ColorBy=["calibration" "calibration" "test"], ...
        Title="Calibration scans and a held-out scan before VSN", ...
        Subtitle="Calibration scans 1-2 and held-out scan 1", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Learn the wavelength weights", ...
        "Compare the weights from a constant-baseline model and a linear-baseline model. Which bands contribute to normalization?");
    models = [2 3];
    labels = compose("%d parameters",models);
    fits = cell(1,2);
    weights = zeros(2,numel(d.Axis));
    for index = 1:2
        % @demo 2
        template = patworks.preprocessing.VSN(NumParameters=models(index), ...
            ResidualTolerance=.05,NumIterations=40,NumCouples=10,Seed=2300,NJobs=options.NJobs);
        fits{index} = template.fit(d.Cal.Scatter);
        % @end
        weights(index,:) = reshape(fits{index}.Weights,1,[]);
    end
    weightPlot = patworks.plot.spectra(wavelengthData(d.Axis,weights), ColorBy=labels, ...
        YLabel="Squared inlier probability", Title="Weights learned on calibration scans", ...
        Subtitle="VSN with constant (2) and linear (3) baseline models", Visible=options.Visible);
    ylim(weightPlot.Axes,[0 1.05]);
    demoSupport.observe(mode,weightPlot.Figure);

    demoSupport.reviewStep(mode,3,"Apply the stored weights to a held-out scan", ...
        "Compare the two normalized versions of the same held-out scan. Check that the fitted weights survive prediction.");
    weightSums=zeros(1,2); validCouples=zeros(1,2); rowsFinite=false(1,2);
    normalized = zeros(2,numel(d.Axis));
    for index = 1:2
        % @demo 3
        fitted = fits{index};
        before = fitted.Weights;
        corrected = fitted.transform(d.Test.Scatter);
        % @end
        weightSums(index)=sum(fitted.Weights);
        validCouples(index)=fitted.Result.valid_couples;
        rowsFinite(index)=all(isfinite(corrected),'all') && isequal(before,fitted.Weights);
        normalized(index,:) = corrected(1,:);
    end
    correctedPlot = patworks.plot.spectra(wavelengthData(d.Axis,normalized), ColorBy=labels, ...
        YLabel="Normalized intensity", Title="Same held-out scan under both corrections", ...
        Subtitle="Held-out scan 1  ·  weights reused unchanged from calibration", Visible=options.Visible);
    metrics=struct('ParameterCounts',models,'WeightSums',weightSums,'ValidCouples',validCouples, ...
        'HeldoutFiniteAndWeightsPreserved',rowsFinite,'Native',true,'VendorDependencyUsed',false, ...
        'CalibrationRows',size(d.Cal.Scatter,1),'HeldoutRows',size(d.Test.Scatter,1), ...
        'NJobsRequested',options.NJobs);
    result=demoSupport.result(mfilename,[inputPlot.Figure weightPlot.Figure correctedPlot.Figure],metrics, ...
        ['Native VSN learns calibration weights and reuses them unchanged on new spectra. ', ...
        'Two parameters remove a constant baseline; three allow a linear baseline. ', ...
        'Small RANSAC budgets illustrate the API and are not recommended calibration settings. ', ...
        'Cleaner spectra alone do not establish better predictive performance.']);
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function restoreStream(stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end

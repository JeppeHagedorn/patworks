function result = demoOutliers(options)
    %demoOutliers - Contrast spectral residuals and leverage diagnostics
    %   RESULT = demoOutliers adds one spectral and one response outlier to
    %   a held-out batch, retaining independently calibrated model limits.
    %
    %   RESULT = demoOutliers(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPCAInspection, patworks.outliers.StudentizedResiduals
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Contrast spectral residuals and leverage diagnostics", ...
        "Find the artificial peak in the first test scan. The second test case has only an assay error. Which diagnostics can distinguish the two?");
    % @demo 1
    d = demoSupport.makeSpectra();
    Xtest = d.Test.Noisy; ytest = d.Test.y;
    extraPeak = .5*exp(-((d.Axis-mean(d.Axis))/8).^2);
    Xtest(1,:) = Xtest(1,:)+extraPeak; ytest(2) = ytest(2)+.5;
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Noisy(1,:);Xtest(1,:)], ...
        "The scan before and after the narrow-band perturbation","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Original","Injected peak"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare what each diagnostic responds to", ...
        "Separate modeled-space leverage from unexplained spectral residuals and signed prediction residuals.");
    % @demo 2
    pca = fit(patworks.decomposition.PCA(NumComponents=2),d.Cal.Noisy);
    pls = fit(patworks.regression.PLS(NumComponents=2),d.Cal.Noisy,d.Cal.y);
    methods = {patworks.outliers.QResiduals(pca),patworks.outliers.HotellingT2(pca), ...
        patworks.outliers.DModX(pca),patworks.outliers.Leverage(pls), ...
        patworks.outliers.StudentizedResiduals(pls)};
    % @end
    names = ["Q residuals","Hotelling T2","DModX","Leverage","Signed Studentized residual"];
    f = demoSupport.newFigure('Model diagnostics and controlled outliers',Visible=options.Visible);
    f.Position(4) = 8;
    layout = tiledlayout(f,3,2,'TileSpacing','compact');
    counts = zeros(1,5); limits = zeros(1,5);
    for k=1:numel(methods)
        if k==5
            detector = methods{k}.fit(d.Cal.Noisy,d.Cal.y);
            scores = detector.predictResiduals(Xtest,ytest);
        else
            detector = methods{k}.fit(d.Cal.Noisy);
            scores = detector.predictResiduals(Xtest);
        end
        limits(k) = detector.CriticalValue;
        counts(k) = sum(scores>limits(k));
        ax = nexttile(layout); stem(ax,1:numel(scores),scores,'filled');
        yline(ax,limits(k),'--','Fitted upper limit','Color','#D62728');
        xlabel(ax,'Test sample'); ylabel(ax,'Statistic'); title(ax,names(k));
    end
    ax = nexttile(layout); plot(ax,d.Axis,d.Test.Noisy(1,:),'k--'); hold(ax,'on');
    plot(ax,d.Axis,Xtest(1,:)); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity');
    title(ax,'Sample 1: added spectral peak'); legend(ax,{'Original','Perturbed'},'Location','best');
    metrics = struct; metrics.Methods = names; metrics.UpperLimits = limits;
    metrics.AboveUpperLimit = counts;
    result = demoSupport.result(mfilename,f,metrics, ...
        'Leverage and Studentized statistics depend on the prediction batch. Studentized values are signed with an upper cutoff. Definitions follow PATworks and need not equal similarly named vendor diagnostics.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

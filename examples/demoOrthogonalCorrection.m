function result = demoOrthogonalCorrection(options)
    %demoOrthogonalCorrection - Remove supervised or external nuisance axes
    %   RESULT = demoOrthogonalCorrection compares four fitted corrections.
    %   Held-out responses are never used to learn the correction.
    %
    %   RESULT = demoOrthogonalCorrection(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.preprocessing.OPLSFilter
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Remove supervised or external nuisance axes", ...
        "Compare the external nuisance spectrum with the observed and clean curves. Which region should change most if the nuisance direction is removed?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    methods = {patworks.preprocessing.DirectOrthogonalization(NumComponents=1), ...
        patworks.preprocessing.OPLSFilter(NumComponents=1), ...
        patworks.preprocessing.OSC(NumComponents=1,Method='fearn'), ...
        patworks.preprocessing.EPO(NumComponents=1)};
    names = ["Direct orthogonalization","OPLS","OSC: Fearn","EPO"];
    %% Independent external spectra describe a nuisance direction for EPO
    external = [-1;-.5;0;.5;1]*d.InterferenceSpectrum;
    metadata = struct('XExternal',external);
    % @demo 1
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Observed(1,:);d.Test.Clean(1,:);external(end,:)], ...
        "Observed chemistry and the external nuisance direction","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Observed","Clean truth","External nuisance"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Apply trained nuisance projections", ...
        "Compare the corrected held-out spectrum with known chemistry and inspect which structure each method keeps.");
    f = demoSupport.newFigure('Orthogonal correction',Visible=options.Visible);
    f.Position(4) = 7;
    layout = tiledlayout(f,2,2,'TileSpacing','compact');
    title(layout,'Only fitted directions are removed; clean chemistry is a reference');
    errors = zeros(1,4);
    for k=1:numel(methods)
        % @demo 2
        if k==4
            fitted = methods{k}.fit(d.Cal.Observed,Metadata=metadata);
        else
            fitted = methods{k}.fit(d.Cal.Observed,d.Cal.y);
        end
        corrected = fitted.transform(d.Test.Observed);
        errors(k) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        % @end
        ax = nexttile(layout);
        plot(ax,d.Axis,d.Test.Observed(1,:),'Color',[.7 .7 .7]); hold(ax,'on');
        plot(ax,d.Axis,d.Test.Clean(1,:),'k--',d.Axis,corrected(1,:),'LineWidth',1.1);
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,names(k));
        legend(ax,{'Observed','Chemical reference','Corrected'},'Location','best');
    end
    metrics = struct; metrics.Methods = names; metrics.TestRMSEToClean = errors;
    result = demoSupport.result(mfilename,f,metrics, ...
        'DO/OPLS/OSC use calibration responses; EPO uses independent external references. Corrections retain the training mean and are not universal baseline/scatter removal. RMSE to clean chemistry is descriptive; assess prediction inside validation folds.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

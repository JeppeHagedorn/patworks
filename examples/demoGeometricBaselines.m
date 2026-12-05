function result = demoGeometricBaselines(options)
    %demoGeometricBaselines - Compare anchors, references and clipping
    %   RESULT = demoGeometricBaselines illustrates six baseline estimators
    %   and a separate nonnegative postprocessing step on held-out spectra.
    %
    %   RESULT = demoGeometricBaselines(Visible="off") hides both figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAirPls, patworks.preprocessing.PolynomialBaseline
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare anchors, references and clipping", ...
        "Compare the observed scan with its known clean counterpart. Which wavelengths could serve as baseline anchors without cutting through a band?");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Baseline(1,:);d.Test.Clean(1,:)], ...
        "Where can a baseline be anchored between bands?","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Observed","Clean truth"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    width = numel(d.Axis);
    % Known peak-free regions of this controlled synthetic spectrum.
    [~,anchors] = min(abs(d.Axis(:)-[900 980 1230 1640 1700]),[],1);
    anchors = unique(anchors);
    referenceBlank = mean(d.Cal.BaselineTerm,1);
    templates = {patworks.preprocessing.ConstantBaseline( ...
            Start=1,End=round(0.08*width)), ...
        patworks.preprocessing.LinearBaseline(), ...
        patworks.preprocessing.PolynomialBaseline(Order=2,Indices=anchors), ...
        patworks.preprocessing.SplineBaseline(Indices=anchors), ...
        patworks.preprocessing.RubberbandBaseline(), ...
        patworks.preprocessing.ReferenceBaseline(Reference=referenceBlank)};
    names = ["Constant","Linear","Polynomial","Spline","Rubberband","Reference"];
    errors = zeros(1,6);
    fitted = cell(1,8);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Apply each baseline assumption", ...
        "Compare the corrected bands under the same known background. Then inspect what clipping does to negative values.");
    f = demoSupport.newFigure('Baseline assumptions on one held-out spectrum', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,2,3,'TileSpacing','compact');
    for k = 1:6
        % @demo 2
        [~,fitted{k}] = templates{k}.fitTransform(d.Cal.Baseline);
        output = fitted{k}.transform(d.Test.Baseline);
        errors(k) = sqrt(mean((output-d.Test.Clean).^2,'all'));
        % @end
        ax = nexttile(tiles);
        plot(ax,d.Axis,d.Test.Baseline(1,:),'Color',[0.7 0.7 0.7]);
        hold(ax,'on');
        plot(ax,d.Axis,d.Test.Clean(1,:),'k--',d.Axis,output(1,:));
        title(ax,sprintf('%s; RMSE %.3g',names(k),errors(k)));
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
        if k==1
            legend(ax,{'Observed','Clean truth','Corrected'},'Location','best');
        end
    end

    % Clipping is a separate operation and does not estimate a baseline.
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare clipping with taking the absolute value", ...
        "What happens to negative excursions after column centering?");
    % @demo 3
    centeredCal = d.Cal.Noisy-mean(d.Cal.Noisy,1);
    centeredTest = d.Test.Noisy-mean(d.Cal.Noisy,1);
    clipTemplate = patworks.preprocessing.NonNegativeClip(Mode='zero');
    absoluteTemplate = patworks.preprocessing.NonNegativeClip(Mode='abs');
    [~,fitted{7}] = clipTemplate.fitTransform(centeredCal);
    [~,fitted{8}] = absoluteTemplate.fitTransform(centeredCal);
    clipped = fitted{7}.transform(centeredTest);
    absolute = fitted{8}.transform(centeredTest);
    % @end
    f2 = demoSupport.newFigure('NonNegative changes signed information', ...
        Visible=options.Visible);
    ax = axes(f2);
    plot(ax,d.Axis,centeredTest(1,:),d.Axis,clipped(1,:),d.Axis,absolute(1,:));
    title(ax,'Column-centered held-out spectrum');
    legend(ax,{'Signed input','Clip negatives','Absolute value'},'Location','best');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Centered absorbance');
    metrics = struct('Methods',names,'HeldOutRMSE',errors, ...
        'NegativeFractionBefore',mean(centeredTest<0,'all'), ...
        'NegativeFractionAfterClipping',mean(clipped<0,'all'));
    note = "Anchors are fixed illustrative regions; poor anchors can " + ...
        "remove chemical peaks. A mean calibration blank cannot track " + ...
        "every test baseline. NonNegative clips information, not baselines.";
    fprintf('Baseline-family held-out RMSE: %s\n',mat2str(errors,4));
    result = demoSupport.result(mfilename,[f f2],metrics,note);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

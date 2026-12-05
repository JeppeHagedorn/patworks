function result=demoExperimentalDesign(options)
    %demoExperimentalDesign - Explore a bounded native response surface
    %   RESULT = demoExperimentalDesign plans a replicated three-level
    %   factorial, fits a generated quadratic response and shows design
    %   leverage and fitted mean response. It needs no optional toolbox.
    %
    %   RESULT = demoExperimentalDesign(Visible="off") creates hidden
    %   figures for verification. No files, paths or caller RNG are changed.
    %   The generated residual fit is not independent model validation.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.doe.design, patworks.doe.fitResponseSurface
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Explore a bounded native response surface", ...
        "Inspect the physical factor settings and measured responses in the run sheet. Which settings would distinguish curvature from a linear trend?");
    % @demo 1
    schema=patworks.doe.FactorSchema(["Temperature","pH"], ...
        Bounds=[30 70;5 7],Levels={[30 50 70],[5 6 7]},Units=["degC",""]);
    plan=patworks.doe.design(schema,Family="full-factorial", ...
        Replicates=2,CenterPoints=2,Model="quadratic",Seed=712);
    z=plan.CodedRuns{:,:}; stream=RandStream('mt19937ar','Seed',713);
    response=10+2*z(:,1)-z(:,2)+1.5*z(:,1).*z(:,2) ...
        -2*z(:,1).^2-1.2*z(:,2).^2+.12*randn(stream,height(plan.PhysicalRuns),1);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,[plan.PhysicalRuns(1:6,:) table(response(1:6),VariableNames="MeasuredResponse")]);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the design and fitted response surface", ...
        "Locate the proposed setting inside the examined space and inspect the model terms and prediction variance.");
    % @demo 2
    model=patworks.doe.fitResponseSurface(schema,plan.PhysicalRuns,response, ...
        Model="quadratic");
    [temperature,acidity]=meshgrid(linspace(30,70,35),linspace(5,7,35));
    query=table(temperature(:),acidity(:),VariableNames={'Temperature','pH'});
    [prediction,lower,upper]=model.predict(query,Interval="mean");
    % @end
    figureHandle=demoSupport.newFigure('Experimental factors and response surface', ...
        Visible=options.Visible);
    figureHandle.Position(3:4)=[12 5];
    layout=tiledlayout(figureHandle,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);
    scatter(ax,plan.PhysicalRuns.Temperature,plan.PhysicalRuns.pH, ...
        65,plan.Diagnostics.Leverage,'filled');
    xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH');
    title(ax,'Replicated factor settings: model leverage');
    colormap(ax,patworks.plotting.internal.colorMap('viridis')); colorbar(ax);
    ax=nexttile(layout);
    surf(ax,temperature,acidity,reshape(prediction,size(temperature)), ...
        'EdgeColor','none','FaceAlpha',.85); hold(ax,'on');
    colors=patworks.plotting.internal.colorMap('tab10');
    scatter3(ax,plan.PhysicalRuns.Temperature,plan.PhysicalRuns.pH,response, ...
        28,colors(4,:),'filled');
    colormap(ax,patworks.plotting.internal.colorMap('viridis')); colorbar(ax);
    xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH'); zlabel(ax,'Generated response');
    title(ax,'Native quadratic mean surface and measured runs');
    metrics=struct('RunCount',height(plan.PhysicalRuns),'ModelRank',model.Rank, ...
        'ResidualDF',model.DFE,'ResidualRMSE',sqrt(mean(model.Residuals.^2)), ...
        'MeanIntervalWidth',mean(upper-lower));
    result=demoSupport.result(mfilename,figureHandle,metrics, ...
        'Generated responses illustrate native factor coding, planned replication and OLS assumptions; residual fit is not external validation.');
    result.Plan=plan; result.RunSheet=patworks.doe.planRunSheet(plan);
    result.Model=model; result.QueryRuns=query; result.Prediction=prediction;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

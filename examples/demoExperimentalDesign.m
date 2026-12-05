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
    % Design points over the fitted mean surface (filled contours).
    surfacePlot=patworks.plot.designSpace(plan,model,ResponseName="Generated response", ...
        Title="Native quadratic mean surface and design runs",Visible=options.Visible);
    % Leverage of each distinct factor setting under the quadratic model.
    [settings,first]=unique(plan.PhysicalRuns(:,["Temperature","pH"]));
    settings.Leverage=plan.Diagnostics.Leverage(first);
    demoSupport.observe(options.PauseBetweenSteps,settings);
    metrics=struct('RunCount',height(plan.PhysicalRuns),'ModelRank',model.Rank, ...
        'ResidualDF',model.DFE,'ResidualRMSE',sqrt(mean(model.Residuals.^2)), ...
        'MeanIntervalWidth',mean(upper-lower));
    result=demoSupport.result(mfilename,surfacePlot.Figure,metrics, ...
        'Generated responses illustrate native factor coding, planned replication and OLS assumptions; residual fit is not external validation.');
    result.Plan=plan; result.RunSheet=patworks.doe.planRunSheet(plan);
    result.Model=model; result.QueryRuns=query; result.Prediction=prediction;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

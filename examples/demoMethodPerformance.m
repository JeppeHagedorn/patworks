function result = demoMethodPerformance(options)
    %demoMethodPerformance - Investigate range, precision and routine checks
    %   D = demoMethodPerformance uses a generated concentration study in
    %   four laboratories. Its perfect overall slope hides curvature.
    %   D.Study contains the input rows and D.Assessment holds the evidence.
    %
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also patworks.validation.assessMethodPerformance,
    %       patworks.validation.methodPerformanceApp, patworks.app.Validation
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Define the reported result", ...
        "Average three scans per preparation. The study varies level, preparation, day and laboratory.");
    [scan,prep,day,lab,level] = ndgrid(1:3,1:2,1:3,1:4,1:5);
    reference = 5+5*level(:);
    curvature = [.36;-.18;-.36;-.18;.36];
    offset = curvature(level(:))+.16*(scan(:)-2)+.22*(prep(:)-1.5) ...
        +.24*(day(:)-2)+.3*(lab(:)-2.5);
    % @demo 1
    preparation = findgroups(level(:),lab(:),day(:),prep(:));
    study = table(reference,reference+offset,3*reference+.12*(scan(:)-2), ...
        "P"+preparation,"P"+preparation,"L"+lab(:)+"D"+day(:),"L"+lab(:), ...
        repmat("validation",numel(level),1),VariableNames=["Reference","Result","Signal", ...
        "Preparation","ReportID","Day","Lab","Role"]);
    % @end
    % Blanks are independently prepared in distinct laboratories. Low-level
    % materials and control checks are retained outside agreement fitting.
    roles = [repmat("blank",4,1);repmat("low-level",4,1);repmat("system-check",2,1)];
    refs = [zeros(4,1);ones(4,1);20;20];
    results = refs + [-.02;.01;-.01;.02;-.11;-.06;.06;.11;.08;.48];
    signals = 3*refs+[-.12;.08;-.08;.12;-.06;-.03;.03;.06;0;0];
    ids = "extra"+(1:10)';
    extra = table(refs,results,signals,ids,ids,"extra-day"+(1:10)', ...
        "L"+[1;2;3;4;1;2;3;4;1;2],roles,VariableNames=study.Properties.VariableNames);
    study = [study;extra];
    demoSupport.observe(options.PauseBetweenSteps,study(1:6,["Preparation","ReportID","Lab","Reference","Result"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Check agreement across the range", ...
        "Compare the overall slope with deviations at individual concentration levels.");
    % @demo 2
    a = patworks.validation.assessMethodPerformance(study,Units="mg/mL",SignalUnits="AU", ...
        Scope="intermediate",ScansPerResult=3,IndependentUnit="Lab", ...
        ProjectedErrorLimit=.9,BiasLimit=.3,LinearityLimit=.2,CheckLimit=.25);
    % @end
    if interactive
        fprintf("Agreement slope %.3f and maximum level departure %.3f mg/mL.\n", ...
            a.Agreement.Slope,a.Agreement.MaxDeparture);

    end
    demoSupport.observe(options.PauseBetweenSteps,a.TestedLevels);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Check precision and routine suitability", ...
        "Precision changes with the reporting conditions. Read routine checks separately.");
    % @demo 3
    demoSupport.observe(options.PauseBetweenSteps,a.Precision);
    demoSupport.observe(options.PauseBetweenSteps,a.SystemSuitability);
    % @end
    f = [];
    if options.CreateFigures
        f = patworks.validation.plotMethodPerformance(a,Visible=options.Visible);
    end
    metrics = struct('AgreementSlope',a.Agreement.Slope,'MaximumDeparture',a.Agreement.MaxDeparture, ...
        'MethodRepeatabilitySD',a.Precision.SD(2),'IntermediatePrecisionSD',a.Precision.SD(3));
    result = demoSupport.result(mfilename,f,metrics, ...
        'Four laboratories measure five levels. Inspect curvature, changes in precision and the failed routine check.');
    result.Study = study; result.Assessment = a;
end

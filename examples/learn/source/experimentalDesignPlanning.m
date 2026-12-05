%experimentalDesignPlanning - Plan experiments before fitting a surface
%   Declare physical factors, preserve randomized run identities, fit a
%   simulated quadratic response and inspect bounded candidate proposals.
%   The core lesson requires base MATLAB only.

%% The problem: learn a response surface within a physical operating region
% Imagine a pilot experiment studying temperature and pH. The response
% below
% is explicitly simulated for teaching; it is not beer or wine measurement
% data, a process claim, or a copied PLS_Toolbox experiment.
%
% Objectives: declare factor bounds and units, distinguish standard order
% from run order, plan replication, check model rank, fit a quadratic, and
% distinguish a predicted recommendation from a verified experimental
% optimum.
% Inspiration: installed PLS_Toolbox dems/factdesdemo.m and doptimaldemo.m.
% This is an independent native implementation; no vendor code is included.

designOriginalStream=RandStream.getGlobalStream();
designOriginalState=designOriginalStream.State;
designOriginalPath=path;
designCleanup=onCleanup(@() patworks.internal.learn.restoreSession( ...
    designOriginalPath,designOriginalStream,designOriginalState));
palette=patworks.plotting.internal.colorMap('tab10');
continuous=patworks.plotting.internal.colorMap('viridis');

%% Declare physical factors and an estimable quadratic model
% Temperature spans 30 to 70 degrees Celsius; pH spans 5 to 7. The supplied
% numeric levels specify a three-by-three candidate grid, not categorical
% identifiers. FactorSchema encodes these physical ranges to [-1,1].
% A two-factor quadratic contains six terms: an intercept, two linear
% effects, their interaction, and two squared effects.

Schema=patworks.doe.FactorSchema(["Temperature","pH"], ...
    Bounds=[30 70;5 7],Levels={[30 50 70],[5 6 7]},Units=["degC",""]);
Plan=patworks.doe.design(Schema,Family='full-factorial',Model='quadratic', ...
    Replicates=2,CenterPoints=2,Seed=7250,Randomize=true);
RunSheet=patworks.doe.planRunSheet(Plan);
assert(Plan.Diagnostics.IsFullRank && Plan.Diagnostics.NumTerms==6, ...
    'patworks:learn:DesignRank','The planned quadratic must be identifiable.');
disp(RunSheet(:,{'RunID','RunOrder','StandardOrder','Temperature','pH'}))

%% Keep stable run IDs separate from randomized execution order
% Nine grid points are replicated twice, with two additional center runs:
% 20 total observations at nine distinct settings. RunID identifies a run;
% RunOrder specifies execution position. StandardOrder maps back to the
% original Plan.PhysicalRuns row. Measurements should be joined by RunID,
% never assumed to match an independently sorted spreadsheet.

Coded=Plan.CodedRuns{:,:};
TruthMean=10+2*Coded(:,1)-Coded(:,2)+1.5*Coded(:,1).*Coded(:,2) ...
    -2*Coded(:,1).^2-1.2*Coded(:,2).^2;
simulationStream=RandStream('mt19937ar','Seed',7251);
Response=TruthMean+.12*randn(simulationStream,size(Coded,1),1);
RunSheet.SimulatedResponse=Response(RunSheet.StandardOrder);
ExecutionPosition=zeros(height(Plan.PhysicalRuns),1);
ExecutionPosition(RunSheet.StandardOrder)=RunSheet.RunOrder;

%% Inspect coverage, run order and planned replication
% The first panel shows the actual physical design settings, colored by
% randomized execution order. Repeated settings overlap spatially, so the
% second panel displays the execution sequence as well. Randomization does
% not automatically eliminate drift; record time and relevant block
% factors.

PlanFigure=patworks.internal.learn.newFigure( ...
    'Experimental design: physical settings and run identity',[120 120 1480 650]);
layout=tiledlayout(PlanFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
scatter(ax,RunSheet.Temperature,RunSheet.pH,80,RunSheet.RunOrder,'filled');
colormap(ax,continuous); cb=colorbar(ax); cb.Label.String='Execution position';
xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH');
title(ax,'Replicated three-level physical design');
ax=nexttile(layout); colororder(ax,palette);
plot(ax,RunSheet.RunOrder,RunSheet.Temperature,'o-',Color=palette(1,:),LineWidth=1.3);
ylabel(ax,'Temperature (degC)'); xlabel(ax,'Randomized execution position');
yyaxis(ax,'right');
plot(ax,RunSheet.RunOrder,RunSheet.pH,'s--',Color=palette(2,:),LineWidth=1.3);
ax.YAxis(1).Color=palette(1,:); ax.YAxis(2).Color=palette(2,:);
ylabel(ax,'pH'); title(ax,'Two factors; stable IDs in the run sheet');

%% Fit the declared quadratic and separate residual and pure-error counts
% Ordinary least squares is fitted to the simulated responses at the
% planned
% physical settings. Replication supplies pure-error degrees of freedom;
% that is distinct from adding more polynomial terms. The full model has
% 20-6=14 residual degrees of freedom. Nine distinct settings give 20-9=11
% pure-error degrees of freedom and 9-6=3 lack-of-fit degrees of freedom.
% These counts alone are not a test of adequacy or external validation.

Model=patworks.doe.fitResponseSurface(Schema,Plan.PhysicalRuns,Response,Model='quadratic');
[DistinctSettings,~,SettingGroup]=unique(Plan.PhysicalRuns{:,:},'rows');
SettingMean=accumarray(SettingGroup,Response,[],@mean);
PureErrorDF=numel(Response)-size(DistinctSettings,1);
PureErrorSS=sum((Response-SettingMean(SettingGroup)).^2);
LackOfFitDF=size(DistinctSettings,1)-Model.Rank;
TermTable=table(Model.TermNames(:),Model.Coefficients, ...
    VariableNames={'CodedModelTerm','EstimatedCoefficient'});
disp(TermTable)

%% Predict a physical grid and display mean-response uncertainty
% These are fitted predictions at a predeclared 25-by-25 grid inside the
% physical bounds. Mean intervals concern the fitted average response.
% A new-observation prediction interval would be wider. Both rely on
% independent homoscedastic Gaussian errors and the declared model form;
% they are marginal intervals, not simultaneous surface guarantees.

[temperatureGrid,pHGrid]=meshgrid(linspace(30,70,25),linspace(5,7,25));
QueryRuns=table(temperatureGrid(:),pHGrid(:),VariableNames={'Temperature','pH'});
[QueryPrediction,LowerMean,UpperMean]=Model.predict(QueryRuns,Interval='mean',Alpha=.05);
SurfaceFigure=patworks.internal.learn.newFigure( ...
    'Experimental design: simulated response and fitted mean',[120 120 1480 650]);
layout=tiledlayout(SurfaceFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
surf(ax,temperatureGrid,pHGrid,reshape(QueryPrediction,size(temperatureGrid)), ...
    EdgeColor='none',FaceAlpha=.85); hold(ax,'on');
scatter3(ax,Plan.PhysicalRuns.Temperature,Plan.PhysicalRuns.pH,Response, ...
    35,palette(2,:),'filled');
colormap(ax,continuous); colorbar(ax);
xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH'); zlabel(ax,'Simulated response');
title(ax,'Fitted quadratic and simulated observations');
ax=nexttile(layout);
imagesc(ax,linspace(30,70,25),linspace(5,7,25), ...
    reshape(UpperMean-LowerMean,size(temperatureGrid)));
set(ax,'YDir','normal'); colormap(ax,continuous);
cb=colorbar(ax); cb.Label.String='95% marginal mean-interval width';
xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH');
title(ax,'Precision depends on location and design geometry');

%% Rank bounded candidate proposals without claiming an observed optimum
% A finite 21-by-21 candidate grid is scored by a declared desirability
% increasing from response 0 to response 20. Those utility bounds are
% teaching choices, not acceptance criteria for a real process.
% No new response is measured here. The three returned proposals need new
% verification experiments; the function does not certify a global optimum.

[candidateTemperature,candidatePH]=meshgrid(linspace(30,70,21),linspace(5,7,21));
Candidates=table(candidateTemperature(:),candidatePH(:), ...
    VariableNames={'Temperature','pH'});
Recommendation=patworks.doe.optimizeCandidates(Model,Candidates, ...
    Goals='maximize',Bounds=[0 20],TopK=3,MaxCandidates=500);
disp(Recommendation.PhysicalRuns)

%% Optionally contrast a model-dependent D-optimal design
% The core factorial planning and OLS calculations need no optional
% product.
% If the installed Statistics engine is available, select 12 distinct runs
% from the same bounded physical candidate grid for the same quadratic.
% A D-optimal exchange search is model dependent and does not certify a
% global design optimum. Comparing its information does not validate a fit.

OptionalDOptimal=struct('Status',"skipped", ...
    'Reason',"Requires the installed Statistics candexch engine.",'Plan',[]);
if exist('candexch','file')==2 && license('test','Statistics_Toolbox')
    OptionalDOptimal.Plan=patworks.doe.design(Schema,Family='d-optimal', ...
        Candidates=Candidates,NumRuns=12,Model='quadratic',NumTries=3, ...
        MaxCandidates=500,Seed=7252);
    OptionalDOptimal.Status="passed"; OptionalDOptimal.Reason="";
end
DiagnosticsFigure=patworks.internal.learn.newFigure( ...
    'Experimental design: diagnostics and unverified proposals',[120 120 1480 650]);
layout=tiledlayout(DiagnosticsFigure,1,2,TileSpacing='compact',Padding='compact');
ax=nexttile(layout);
scatter(ax,Model.FittedResponse,Model.Residuals,55,ExecutionPosition,'filled');
yline(ax,0,'--',Color=palette(8,:)); colormap(ax,continuous);
cb=colorbar(ax); cb.Label.String='Execution position';
xlabel(ax,'Fitted simulated response'); ylabel(ax,'Residual');
title(ax,'Residual diagnostics use the fitted training observations');
ax=nexttile(layout); hold(ax,'on');
scatter(ax,Plan.PhysicalRuns.Temperature,Plan.PhysicalRuns.pH,65,palette(1,:),'filled');
scatter(ax,Recommendation.PhysicalRuns.Temperature,Recommendation.PhysicalRuns.pH, ...
    110,palette(2,:),'d',LineWidth=1.8);
xlabel(ax,'Temperature (degC)'); ylabel(ax,'pH'); xlim(ax,[28 72]); ylim(ax,[4.9 7.1]);
legend(ax,{'Planned factorial runs','Predicted proposals'},Location='best');
title(ax,'Proposals require independent verification runs');

%% Interpret the assumptions and retain a portable teaching result
% All responses in this sheet are simulated. Their known quadratic form is
% deliberately favorable to the model. Real experiments can have drift,
% missing runs, correlated errors and constraints absent from this example.
% Blocks and hard-to-change factors require a suitable analysis model;
% merely labeling blocks does not fit block effects or split-plot errors.

Metrics=struct('DataKind',"simulated teaching response", ...
    'RunCount',height(Plan.PhysicalRuns),'DistinctSettings',size(DistinctSettings,1), ...
    'ModelRank',Model.Rank,'ResidualDF',Model.DFE,'PureErrorDF',PureErrorDF, ...
    'LackOfFitDF',LackOfFitDF,'PureErrorSS',PureErrorSS, ...
    'ResidualRMSE',sqrt(mean(Model.Residuals.^2)), ...
    'MeanIntervalWidth',mean(UpperMean-LowerMean),'CandidateCount',height(Candidates), ...
    'GlobalOptimumCertified',Recommendation.GlobalOptimumCertified, ...
    'OptionalDOptimalStatus',OptionalDOptimal.Status);
study=struct('Plan',Plan,'RunSheet',RunSheet,'Model',Model,'Response',Response, ...
    'PureErrorDF',PureErrorDF,'QueryRuns',QueryRuns,'QueryPrediction',QueryPrediction, ...
    'LowerMean',LowerMean,'UpperMean',UpperMean,'Recommendation',Recommendation);
assert(isequal(RandStream.getGlobalStream(),designOriginalStream) && ...
    isequal(designOriginalStream.State,designOriginalState) && ...
    isequal(path,designOriginalPath),'patworks:learn:Environment', ...
    'The lesson must preserve the caller random stream and path.');
clear designCleanup
learnResult=struct('Name',"experimentalDesignPlanning",'Status',"passed", ...
    'Metrics',Metrics,'Figures',[PlanFigure SurfaceFigure DiagnosticsFigure], ...
    'Provenance',"Independent native lesson inspired by PLS_Toolbox dems/factdesdemo.m and doptimaldemo.m; simulated responses only.");
disp(learnResult.Metrics)

%% Exercises: plan the next experiment rather than overreading the fit
% 1. Generate independent responses at the proposed settings and compare
%    them
%    with both mean and prediction intervals. Preserve new run identities.
% 2. Add a physical feasibility constraint and reassess model rank before
%    fitting. A constrained grid may no longer identify every quadratic
% term.
% 3. Add a simulated time drift in randomized run order. Explain why a
%    small
%    residual RMSE alone cannot establish that the process model is
% adequate.

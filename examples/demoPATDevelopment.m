function result = demoPATDevelopment(options)
    %demoPATDevelopment - Follow a calibration through a future-lot check
    %   RESULT = demoPATDevelopment uses simulated spectra and shows how
    %   to define a reportable result, tune on earlier lots, and judge a
    %   selected model on later lots against stated example limits.
    %
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %
    %   See also patworks.io.FeatureSchema,
    %       patworks.modelSelection.plsPathSearch,
    %       patworks.validation.writeValidationReport
    arguments
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Define what one result means", ...
        "Predict concentration in g/L for one specimen from the mean of two scans.");
    % @demo 1
    limits = struct("RMSEP",0.25,"AbsoluteBias",0.15);
    % @end
    fprintf("Example limits per future lot are RMSEP <= %.2f and |bias| <= %.2f g/L.\n", ...
        limits.RMSEP,limits.AbsoluteBias);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Set aside future lots", ...
        "Build one row per specimen. Keep all specimens from the same lot together.");
    % @demo 2
    [spectra,specimens,metadata,seed] = exampleData;
    development = specimens.Lot<=7;
    holdout = ~development;
    disp(groupsummary(specimens,"Role"));
    groups = specimens.Lot(development);
    splits = patworks.modelSelection.makeSplits(nnz(development),Method="group-time", ...
        Groups=groups,NumFolds=3,InitialTrainSize=3,TestSize=1,Gap=1);
    % @end
    disp(describeSplits(splits,groups));

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Compare recipes on earlier lots", ...
        "Centering-only PLS is the baseline. Compare adding SNV and 1 to 3 components.");
    % Each fold fits its own prefix and PLS factors using its training lots.
    % FeatureSchema checks the physical axis before any transformation.
    % @demo 3
    candidates = struct("UseSNV",{false,true});
    search = patworks.modelSelection.plsPathSearch(@preprocessing,candidates,1:3, ...
        spectra(development,:),specimens.Reference(development), ...
        Splits=splits,Groups=groups,Metadata=metadata, ...
        ModelOptions=struct("Scale",false),Scoring="rmse", ...
        Aggregation="pooled",ErrorAction="error",Refit=true);
    % @end
    candidatesShown = search.Results;
    recipeNames = ["Centered PLS";"SNV + PLS"];
    recipe = recipeNames(candidatesShown.PreprocessingCandidate);
    candidateScores = table(recipe,candidatesShown.NumComponents, ...
        candidatesShown.PooledScore,candidatesShown.Rank, ...
        VariableNames=["Recipe","Components","DevelopmentRMSE_gL","Rank"]);
    disp(candidateScores);
    fitted = search.BestEstimator;
    fprintf("%s with %d components was refit on all seven development lots.\n", ...
        recipe(candidatesShown.Rank==1),fitted.Steps{end}.NumComponents);

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Show how the selected model performs on later lots", ...
        "Apply the fitted recipe to lots 8 and 9 and compare with the example limits.");
    % @demo 4
    predictions = specimens(holdout,:);
    predictions.Prediction = fitted.predict(spectra(holdout,:),Metadata=metadata);
    predictions.Error = predictions.Prediction-predictions.Reference;
    [g,lots] = findgroups(predictions.Lot);
    count = splitapply(@numel,predictions.Error,g);
    bias = splitapply(@mean,predictions.Error,g);
    rmsep = splitapply(@(err)sqrt(mean(err.^2)),predictions.Error,g);
    meetsLimits = rmsep<=limits.RMSEP & abs(bias)<=limits.AbsoluteBias;
    assessment = table(lots,count,bias,rmsep,meetsLimits, ...
        VariableNames=["Lot","Specimens","Bias_gL","RMSEP_gL","MeetsExampleLimits"]);
    % @end
    disp(assessment);
    fprintf("Lot 9 contains a simulated interferent that overlaps the analyte band.\n");
    fprintf("A failed lot calls for investigation and fresh validation before use.\n");

    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Challenge the prediction interface", ...
        "Reverse the spectrum and its wavelength metadata while keeping the width unchanged.");
    % @demo 5
    reversed = metadata;
    reversed.XAxis = fliplr(metadata.XAxis);
    sample = spectra(find(holdout,1),:);
    axisError = "";
    try
        fitted.predict(fliplr(sample),Metadata=reversed);
    catch exception
        if ~strcmp(exception.identifier,"patworks:integration:FeatureAxis")
            rethrow(exception)
        end
        axisError = string(exception.identifier);
    end
    fprintf("Reversed-axis rejection identifier %s\n",axisError);
    % @end
    assert(strlength(axisError)>0,"The fitted feature schema must reject the reversed input.");

    demoSupport.reviewStep(options.PauseBetweenSteps,6,"Keep the evidence behind the answer", ...
        "Save the fitted recipe, split membership, intended use, limits and per-specimen errors.");
    fprintf("The returned result has the data, split plan, selected recipe and future-lot evidence.\n");
    % @demo 6
    result = struct("Fitted",fitted,"Search",search,"Splits",splits,"Seed",seed, ...
        "Spectra",spectra,"Specimens",specimens,"Metadata",metadata, ...
        "Limits",limits,"Predictions",predictions,"Assessment",assessment, ...
        "ReversedAxisError",axisError);
    % @end
end

function [spectra,specimens,metadata,seed] = exampleData
    seed = 6210;
    stream = RandStream("mt19937ar",Seed=seed);
    wavelength = 1000:5:1400;
    metadata = struct("XAxis",wavelength,"XAxisUnits","nm");
    lot = repelem((1:9).',6);
    n = numel(lot);
    reference = repmat(linspace(1,5,6).',9,1)+0.06*randn(stream,n,1);
    analyteBand = exp(-((wavelength-1110)/27).^2);
    nuisanceBand = exp(-((wavelength-1270)/48).^2);
    % The last lot receives a signal with the same band shape as the analyte.
    % This tests a selectivity failure that an ordered axis alone cannot catch.
    apparentConcentration = reference+0.55*(lot==9);
    ySignal = (0.07*apparentConcentration)*analyteBand;
    nuisance = (0.10+0.03*sin(lot)+0.01*randn(stream,n,1))*nuisanceBand;
    baseline = 0.20+0.012*randn(stream,n,1);
    ideal = ySignal+nuisance+baseline;
    % Average only scans of the same specimen before assigning model rows.
    scan1 = ideal+0.002*randn(stream,size(ideal));
    scan2 = ideal+0.002*randn(stream,size(ideal));
    spectra = (scan1+scan2)/2;
    role = repmat("Development",n,1);
    role(lot>7) = "Future holdout";
    id = compose("lot%02d-s%02d",lot,repmat((1:6).',9,1));
    specimens = table(id,lot,role,reference, ...
        VariableNames=["SpecimenID","Lot","Role","Reference"]);
end

function template = preprocessing(candidate)
    steps = {patworks.io.FeatureSchema()};
    if candidate.UseSNV
        steps{end+1} = patworks.preprocessing.SNV();
    end
    template = patworks.Pipeline(steps);
end

function plan = describeSplits(splits,groups)
    n = numel(splits);
    training = strings(n,1);
    gap = zeros(n,1);
    test = zeros(n,1);
    for k = 1:n
        training(k) = join(string(unique(groups(splits(k).TrainIndices))),", ");
        gap(k) = unique(groups(splits(k).GapIndices));
        test(k) = unique(groups(splits(k).TestIndices));
    end
    plan = table((1:n).',training,gap,test, ...
        VariableNames=["Fold","TrainingLots","GapLot","ValidationLot"]);
end

function result = demoClassifierComparison(options)
    %demoClassifierComparison - Validate two coffee classifiers with MCC and McNemar's test
    %   R = demoClassifierComparison cross-validates two PLS-DA recipes on
    %   the bundled coffee spectra (three origins, 20 spectra each) on the
    %   same class-balanced venetian splits, scored by the Matthews
    %   correlation coefficient (Scoring="mcc"). It then pairs their
    %   held-out predictions sample by sample with
    %   patworks.metrics.pairedClassifierComparison: McNemar's test on the
    %   samples only one model classifies correctly, with accuracy,
    %   balanced accuracy and MCC of both. Step 1 shows on a small
    %   two-class example why MCC is reported next to accuracy.
    %
    %   R.Comparison is the paired comparison, R.CV the two cross-validation
    %   results. The demo makes no figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.metrics.matthewsCorrelation,
    %       patworks.metrics.pairedClassifierComparison, demoCoffeePLSDA,
    %       demoPairedModelComparison
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Why MCC and not only accuracy?", ...
        "Twenty units, two of them failed. A classifier that calls every unit good is 90 % accurate but has learned nothing; MCC is undefined (NaN) because all its predictions fall in one class. One that finds one of the two failures is 95 % accurate. What does its MCC say?");
    % @demo 1
    truth = [repmat("good",18,1); "failed"; "failed"];
    allGood = repmat("good",20,1);
    oneFound = [repmat("good",19,1); "failed"];
    toy = table(["all good"; "finds one failure"], ...
        [patworks.metrics.accuracy(truth,allGood); patworks.metrics.accuracy(truth,oneFound)], ...
        [patworks.metrics.matthewsCorrelation(truth,allGood); patworks.metrics.matthewsCorrelation(truth,oneFound)], ...
        'VariableNames',{'Classifier','Accuracy','MCC'});
    % @end
    demoSupport.observe(mode,toy);

    demoSupport.reviewStep(mode,2,"Cross-validate two coffee classifiers on the same splits", ...
        "Both recipes see exactly the same class-balanced venetian splits, so their held-out predictions can be paired. A: PLS-DA with one component on the raw spectra. B: SNV, then PLS-DA with two components. Scoring=""mcc"" makes the CV score the pooled MCC.");
    % @demo 2
    [X,origin] = patworks.datasets.loadCoffee(Output="matrix");
    splits = patworks.modelSelection.makeSplits(numel(origin),Method="venetian",NumFolds=5,Labels=origin);
    a = patworks.Pipeline({patworks.classification.PLSDA(NumComponents=1)});
    b = patworks.Pipeline({patworks.preprocessing.SNV(),patworks.classification.PLSDA(NumComponents=2)});
    cvA = patworks.modelSelection.crossValidate(a,X,origin,Splits=splits,Scoring="mcc",NJobs=1);
    cvB = patworks.modelSelection.crossValidate(b,X,origin,Splits=splits,Scoring="mcc",NJobs=1);
    % @end
    scores = table(["A: PLS-DA 1 LV"; "B: SNV + PLS-DA 2 LV"],[cvA.Score; cvB.Score], ...
        'VariableNames',{'Model','CrossValidatedMCC'});
    demoSupport.observe(mode,scores);

    demoSupport.reviewStep(mode,3,"Is B really better? McNemar's test on the paired predictions", ...
        "Only the discordant samples count: b classified correctly by A alone, c by B alone. Under equal error rates min(b,c) follows Binomial(b+c, 1/2). PValueMidP is the recommended mid-p test; a small value says the error rates differ, DeltaMCC and DeltaAccuracy say by how much.");
    % @demo 3
    comparison = patworks.metrics.pairedClassifierComparison(cvA,cvB, ...
        ModelNames=["PLS-DA 1 LV" "SNV + PLS-DA 2 LV"]);
    summary = comparison.Summary(:,["Units" "OnlyACorrect" "OnlyBCorrect" "PValueExact" "PValueMidP" ...
        "Accuracy_A" "Accuracy_B" "MCC_A" "MCC_B" "DeltaMCC"]);
    % @end
    demoSupport.observe(mode,summary);
    demoSupport.observe(mode,comparison.ConfusionB);

    metrics = struct('ToyAccuracyAllGood',toy.Accuracy(1),'ToyMCCOneFound',toy.MCC(2), ...
        'MCC_A',comparison.Summary.MCC_A,'MCC_B',comparison.Summary.MCC_B, ...
        'OnlyACorrect',comparison.Summary.OnlyACorrect,'OnlyBCorrect',comparison.Summary.OnlyBCorrect, ...
        'PValueMidP',comparison.Summary.PValueMidP);
    result = demoSupport.result(mfilename,gobjects(0),metrics, ...
        'Two classifiers were cross-validated on the same splits by MCC and compared sample by sample with McNemar''s test.');
    result.Toy = toy;
    result.CV = struct('A',cvA,'B',cvB);
    result.Comparison = comparison;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

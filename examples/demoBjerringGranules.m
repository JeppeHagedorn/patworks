function output=demoBjerringGranules(folder,opts)
%demoBjerringGranules - Compare calibrations on Mathias Bjerring's vials.
%   D = demoBjerringGranules(FOLDER) reads the four original UCPH MAT files.
%   All methods predict the same held-out moisture-controlled vials. Each
%   budget uses a nested set of assayed calibration vials. Candidate choice
%   uses calibration-only folds. Each test vial is scored once per method.
%   D.Comparison, D.Predictions and D.Splits expose the numerical evidence.
%   The demo pauses interactively and narrates in batch.
    arguments
        folder (1,1) string=fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))),"NIR_granules_MatthiasBjerring")
        opts.Visible (1,1) string {mustBeMember(opts.Visible,["on","off"])}="on"
        opts.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(opts.PauseBetweenSteps,1,"Identify paired vials and the supplied split", ...
        "Two moisture states refer to the same vial. Keep its spectra and reportable response together.");
    % @demo 1
    data=patworks.datasets.loadBjerringGranules(folder); v=data.Vials;
    inputFigure = demoSupport.newFigure('Paired moisture states of one vial',Visible=opts.Visible);
    panels = tiledlayout(inputFigure,1,2,'Padding','compact','TileSpacing','compact');
    rawAx = nexttile(panels);
    plot(rawAx,data.Wavenumber,[data.Controlled(1,:);data.Ambient(1,:)].');
    % @end
    patworks.plotting.internal.styleAxes(rawAx,Mode="spectral");
    xlabel(rawAx,'Wavenumber (cm^{-1})'); ylabel(rawAx,'Intensity'); title(rawAx,'Before SNV');
    legend(rawAx,{'Controlled','Ambient'}); set(rawAx,'XDir','reverse');
    demoSupport.observe(opts.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(opts.PauseBetweenSteps,2,"Normalize both moisture states", ...
        "Check whether the two spectra of the same vial retain local shape differences after SNV.");
    % @demo 2
    snv=patworks.preprocessing.SNV(); snv=snv.fit(data.Controlled(v.Role=="Cal",:));
    x=snv.transform(data.Controlled); paired=snv.transform(data.Ambient);
    snvAx = nexttile(panels);
    plot(snvAx,data.Wavenumber,[x(1,:);paired(1,:)].');
    % @end
    patworks.plotting.internal.styleAxes(snvAx,Mode="spectral");
    xlabel(snvAx,'Wavenumber (cm^{-1})'); ylabel(snvAx,'Normalized intensity'); title(snvAx,'After SNV');
    set(snvAx,'XDir','reverse'); linkaxes([rawAx snvAx],'x');
    demoSupport.observe(opts.PauseBetweenSteps,inputFigure);
    cal=v.Role=="Cal"; test=v.Role=="Test"; target=v.Reference;
    stream=RandStream('mt19937ar','Seed',160);
    % Nominal formulation levels are available from the experimental design.
    % Interleave six labels per level before using all 24 labels per level.
    priority=zeros(height(v),1); fold=zeros(height(v),1);
    for level=unique(target(cal))'
        rows=find(cal & target==level); rows=rows(randperm(stream,numel(rows)));
        priority(rows)=1:numel(rows); fold(rows)=1+mod(0:numel(rows)-1,3);
    end
    v.LabelOrderWithinLevel=priority; v.InnerFold=fold;
    methods=["PLS","Two-view PLS","rPLS + PLS","Predictor envelope","Paired Barlow","Consistency","Teacher + GAN"];
    % Entry order sets the tie break. For rPLS, tune both latent variables
    % and recursion depth. Tuned values are reported explicitly below.
    candidates={ [2 0;5 0;8 0], [2 0;5 0;8 0], [2 2;5 2;8 2;2 5;5 5;8 5], ...
        [1 0;2 0;4 0], [2 0;5 0], [.01 0;1 0], [.1 0;1 0]};
    summary=table(); predictions=table(); searches=table(); fitted=cell(2,numel(methods));
    budgets=[6,max(priority)];
    resample=randi(stream,nnz(test),nnz(test),1000);
    demoSupport.reviewStep(opts.PauseBetweenSteps,3,"Fit candidates under two label budgets", ...
        "Keep both moisture states of a vial together in the inner folds and use the same test vials for each method.");
    for b=1:numel(budgets)
        labels=cal & priority<=budgets(b); pred=zeros(nnz(test),numel(methods));
        for j=1:numel(methods)
            settings=candidates{j}; scores=zeros(size(settings,1),1);
            for candidate=1:size(settings,1)
                residual=nan(height(v),1);
                for f=1:3
                    assess=labels & fold==f;
                    % Neither view of inner-validation or external vials
                    % enters any fit, including the unlabeled training pool.
                    % @demo 3
                    train=cal & ~assess;
                    m=trainModel(methods(j),settings(candidate,:),x(train,:),paired(train,:), ...
                        target(train),labels(train));
                    residual(assess)=m.predict(x(assess,:))-target(assess);
                    % @end
                end
                scores(candidate)=sqrt(mean(residual(labels).^2));
            end
            % @demo 3
            [best,index]=min(scores); setting=settings(index,:);
            % @end
            records=table(repmat(nnz(labels),size(settings,1),1),repmat(methods(j),size(settings,1),1), ...
                settings(:,1),settings(:,2),scores,VariableNames=["Labels","Method","Parameter","Iterations","CVRMSE"]);
            searches=[searches;records]; %#ok<AGROW>
            m=trainModel(methods(j),setting,x(cal,:),paired(cal,:),target(cal),labels(cal));
            predicted=m.predict(x(test,:)); pred(:,j)=predicted; fitted{b,j}=m;
            err=predicted-target(test); baseline=pred(:,1)-target(test);
            delta=sqrt(mean(err(resample).^2,1))-sqrt(mean(baseline(resample).^2,1));
            bounds=quantile(delta,[.025 .975]); bands=size(x,2);
            if methods(j)=="rPLS + PLS", bands=nnz(m.Steps{1}.SupportMask); end
            row=table(nnz(labels),methods(j),setting(1),setting(2),bands,best, ...
                sqrt(mean(err.^2)),mean(err),sqrt(mean(err.^2))-sqrt(mean(baseline.^2)),bounds(1),bounds(2), ...
                VariableNames=["Labels","Method","Parameter","Iterations","Bands","CVRMSE","RMSEP","Bias","DeltaRMSEP","DeltaLower","DeltaUpper"]);
            summary=[summary;row]; %#ok<AGROW>
            predictions=[predictions;table(v.ID(test),target(test),predicted,err, ...
                repmat(nnz(labels),nnz(test),1),repmat(methods(j),nnz(test),1), ...
                VariableNames=["Vial","Reference","Prediction","Error","Labels","Method"])]; %#ok<AGROW>
        end
    end
    demoSupport.observe(opts.PauseBetweenSteps,searches(1:min(6,height(searches)),:));
    demoSupport.reviewStep(opts.PauseBetweenSteps,4,"Compare predictions on the same test vials", ...
        "Inspect paired errors, the retained wavelengths and the same-basis PLS control.");
    fig=demoSupport.newFigure('Bjerring granules',Visible=opts.Visible);
    fig.Units='pixels'; fig.Position=[60 60 1100 680];
    tiles=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    title(tiles,'Bjerring granules | held-out moisture-controlled vials');
    ax=nexttile(tiles,[1 2]);
    patworks.plotting.internal.styleAxes(ax,Mode="bar");
    % @demo 4
    counts=unique(summary.Labels,'stable');
    bar(ax,reshape(summary.RMSEP,numel(methods),[])'); set(ax,'XTick',1:2,'XTickLabel',string(counts));
    xlabel(ax,'Assayed calibration vials'); ylabel(ax,'RMSEP (API percentage points)');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,methods,'Location','northoutside','NumColumns',4));
    % @end
    ax=nexttile(tiles);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral");
    last=fitted{end,3}.Steps{1};
    plot(ax,data.Wavenumber,last.WeightPath(end,:)); set(ax,'XDir','reverse');
    xlabel(ax,'Wavenumber (cm^{-1})'); ylabel(ax,'Final rPLS weight'); title(ax,'Retained spectral information');
    ax=nexttile(tiles);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral");
    plot(ax,data.Wavenumber,fitted{end,4}.Coefficients); set(ax,'XDir','reverse');
    xlabel(ax,'Wavenumber (cm^{-1})'); ylabel(ax,'Coefficient'); title(ax,'Envelope regression on SNV spectra');
    output=struct('Comparison',summary,'Predictions',predictions,'Splits',v,'Search',searches, ...
        'Models',{fitted},'Figure',fig,'Wavenumber',data.Wavenumber);
    output.InputFigure = inputFigure;
    output.BasisControl=demoSupport.granuleBasisControl(x,v,summary);
    disp(summary(:,["Labels","Method","RMSEP","Bias","DeltaRMSEP","DeltaLower","DeltaUpper"]));
    disp(output.BasisControl);
end

function m=trainModel(method,setting,x,other,y,label)
    numeric=setting(1); pls=@(k)patworks.regression.PLS(NumComponents=k,Scale=false);
    switch method
        case "PLS"
            m=pls(numeric); m=m.fit(x(label,:),y(label));
        case "Two-view PLS"
            m=pls(numeric); m=m.fit([x(label,:);other(label,:)],[y(label);y(label)]);
        case "rPLS + PLS"
            sel=patworks.featureSelection.RecursivePLSSelector(NumComponents=numeric,MaxIterations=setting(2),Threshold=.02);
            sel=sel.fit(x(label,:),y(label)); k=min(numeric,nnz(sel.SupportMask));
            m=patworks.Pipeline({sel,pls(k)}); m=m.fit(x(label,:),y(label));
        case "Predictor envelope"
            m=patworks.regression.PredictorEnvelope(Dimension=numeric,NumBasis=32);
            m=m.fit(x(label,:),y(label));
        otherwise
            switch method
                case "Paired Barlow"
                    m=patworks.regression.PairedBarlowRegressor(Dimension=numeric,Epochs=35);
                case "Consistency"
                    m=patworks.regression.ConsistencyRegressor(ConsistencyWeight=numeric);
                case "Teacher + GAN"
                    m=patworks.regression.ConsistencyRegressor(Method="teacher",ConsistencyWeight=numeric, ...
                        MaxDisagreement=1,SyntheticCount=32,GANEpochs=40);
            end
            y(~label)=NaN; m=m.fitPaired(x,other,y);
    end
end

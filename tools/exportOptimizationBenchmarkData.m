function exportOptimizationBenchmarkData
    %exportOptimizationBenchmarkData - Export exact paired workflow inputs
    %   exportOptimizationBenchmarkData saves synthetic arrays, grouped
    %   splits and native candidate scores/predictions for the Python
    %   workflow benchmark. No licensed local dataset is exported.
    %
    %   See also benchmarkOptimization, patworks.modelSelection.plsPathSearch
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
    sizes = [20 250;100 1000;1000 3000];
    components = 1:8; cases = cell(1,size(sizes,1));
    settings = struct('Scatter',{"none","snv"});
    expanded = repmat(struct('Scatter',"none",'Components',1),1,16);
    for group=1:2
        for component=components
            row = 8*(group-1)+component;
            expanded(row) = struct('Scatter',settings(group).Scatter,'Components',component);
        end
    end
    for index=1:size(sizes,1)
        n = sizes(index,1); p = sizes(index,2);
        stream = RandStream('mt19937ar','Seed',2300);
        axis = linspace(900,1700,p);
        peaks = exp(-((axis-[1100;1370;1530])./[38;55;22]).^2);
        concentrations = .3+rand(stream,n,3);
        X = concentrations*peaks+.008*randn(stream,n,p);
        y = concentrations(:,1)+.2*concentrations(:,2)+.005*randn(stream,n,1);
        groups = repelem((1:n/2).',2);
        splits = patworks.modelSelection.makeSplits(n,Method='group',Groups=groups,NumFolds=3);
        generic = patworks.modelSelection.gridSearch(@buildModel,expanded,X,y, ...
            Splits=splits,Scoring='rmse');
        pathSearch = patworks.modelSelection.plsPathSearch(@buildPrefix,settings, ...
            components,X,y,Splits=splits,Scoring='rmse',ModelOptions=struct('Scale',true));
        assert(max(abs(generic.Results.MeanScore-pathSearch.Results.MeanScore))<1e-10);
        candidateOOF = zeros(n,16); foldScores = zeros(16,numel(splits));
        fullPaths = cell(1,2);
        for group=1:2
            for fold=1:numel(splits)
                training = splits(fold).TrainIndices; test = splits(fold).TestIndices;
                prefix = buildPrefix(settings(group));
                [trainX,fittedPrefix] = prefix.fitTransform(X(training,:),y(training));
                testX = fittedPrefix.transform(X(test,:));
                model = patworks.regression.PLS(NumComponents=8);
                model = model.fit(trainX,y(training));
                predicted = model.predictAllComponents(testX);
                for component=components
                    row = 8*(group-1)+component;
                    values = reshape(predicted(component,:,:),numel(test),1);
                    candidateOOF(test,row) = values;
                    foldScores(row,fold) = patworks.metrics.rmse(y(test),values);
                end
            end
            prefix = buildPrefix(settings(group));
            [trainX,~] = prefix.fitTransform(X,y);
            model = patworks.regression.PLS(NumComponents=8);
            model = model.fit(trainX,y);
            fullPaths{group} = model.predictAllComponents(trainX);
        end
        assert(max(abs(mean(foldScores,2)-generic.Results.MeanScore))<1e-10);
        cases{index} = struct('Samples',n,'Variables',p,'X',X,'y',y, ...
            'Groups',groups,'Splits',splits,'Components',components, ...
            'NativeGenericScores',generic.Results.MeanScore, ...
            'NativePathScores',pathSearch.Results.MeanScore, ...
            'NativeCandidateOOF',candidateOOF,'NativeFoldScores',foldScores, ...
            'NativeFullPathPredictions',{fullPaths}, ...
            'NativeBestIndex',generic.BestIndex, ...
            'NativeBestPrediction',generic.BestEstimator.predict(X));
        fprintf('Exported exact workflow inputs: %dx%d\n',n,p);
    end
    metadata = struct('Release',version('-release'),'Seed',2300,'Threads',maxNumCompThreads, ...
        'Formula','benchmarkOptimization.m exact arrays; two prefixes, components1:8, three grouped folds', ...
        'Prefix','optional SNV, SavGol window11/poly2/nearest, column mean centering', ...
        'Model','native IKPLS algorithm1, Scale=true, double');
    save(fullfile(root,'artifacts','optimization_workflow_inputs.mat'),'cases','metadata','-v7');
end

function prefix = buildPrefix(settings)
    steps = {};
    if settings.Scatter=="snv", steps{end+1}=patworks.preprocessing.SNV(); end
    steps = [steps {patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.StandardScaler(WithStd=false)}];
    prefix = patworks.Pipeline(steps);
end

function model = buildModel(settings)
    model = patworks.Pipeline({buildPrefix(settings), ...
        patworks.regression.PLS(NumComponents=settings.Components)});
end

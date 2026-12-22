function [steps,operation,width,outputs,schema,svm] = exportPlan(model)
    % Keep fitted transforms separate. Combining intercepts can lose small
    % offsets in spectra measured on top of a large baseline.
    if ~isobject(model) || ~isscalar(model) || ~isprop(model,'IsFitted')
        error('patworks:io:UnsupportedExport','Supply a supported scalar PATworks model.');
    end
    if ~model.IsFitted
        error('patworks:io:UnfittedExport','Fit the model before exporting it.');
    end
    if strcmp(class(model),'patworks.Pipeline')
        items = model.Steps;
    else
        items = {model};
    end
    schema = [];
    svm = [];
    width = model.NumFeaturesIn;
    outputs = width;
    steps = repmat(stage("snv",[],[],[]),0,1);
    operation = "transform";
    for k=1:numel(items)
        item = items{k};
        name = string(class(item));
        if ~isprop(item,'IsFitted') || ~item.IsFitted || ...
                ~isprop(item,'NumFeaturesIn') || item.NumFeaturesIn~=outputs
            error('patworks:io:UnsupportedExport','Step %d (%s) lacks compatible fitted inputs.',k,name);
        end
        switch name
            case "patworks.io.FeatureSchema"
                if k~=1
                    error('patworks:io:UnsupportedExport', ...
                        'FeatureSchema must be the first step for portable export.');
                end
                schema = item;
            case {"patworks.preprocessing.IndexSelector","patworks.preprocessing.RangeSelector", ...
                    "patworks.featureSelection.IntervalPLSSelector","patworks.featureSelection.CARSSelector", ...
                    "patworks.featureSelection.SPASelector","patworks.featureSelection.SRSelector", ...
                    "patworks.featureSelection.MCUVESelector","patworks.featureSelection.FoldPLSSelector", ...
                    "patworks.featureSelection.RecursivePLSSelector","patworks.featureSelection.CovSelSelector", ...
                    "patworks.featureSelection.VIPSelector"}
                kept = find(item.SupportMask);
                if isempty(kept) || numel(item.SupportMask)~=outputs
                    error('patworks:io:InvalidExportState','Step %d has an invalid wavelength mask.',k);
                end
                steps(end+1) = stage("select",kept-1,[],[]); %#ok<AGROW>
                outputs = numel(kept);
            case {"patworks.preprocessing.MSC","patworks.preprocessing.EMSC"}
                % Keep the same operator and weights, including zero-weight channels.
                op = item.fittedRegressionOperator();
                if name=="patworks.preprocessing.MSC"
                    basis = [item.ReferenceSpectrum(:),ones(outputs,1)];
                    ref = 1;
                else
                    basis = item.DesignMatrix;
                    ref = item.Order+2;
                end
                basis(:,ref) = 0;
                steps(end+1) = stage("scatter",item.FittedWeights,ref-1,[op.' basis]); %#ok<AGROW>
            case {"patworks.preprocessing.SavGol","patworks.preprocessing.NorrisWilliamsDerivative", ...
                    "patworks.preprocessing.MeanFilter","patworks.preprocessing.SIMCADerivative"}
                [indices,kernel,edges,ends] = patworks.io.internal.exportWindow(item,outputs);
                steps(end+1) = stage("window",indices,kernel,edges); %#ok<AGROW>
                if ~isempty(ends)
                    steps(end+1) = stage("zero",ends-1,[],[]); %#ok<AGROW>
                end
                outputs = numel(indices)-numel(kernel)+1;
            case {"patworks.preprocessing.MeanCenter","patworks.preprocessing.StandardScaler", ...
                    "patworks.preprocessing.ParetoScaler","patworks.preprocessing.VastScaler", ...
                    "patworks.preprocessing.BlockScaler"}
                steps(end+1) = stage("scale",item.CenterValues,item.Scale,[]); %#ok<AGROW>
            case "patworks.preprocessing.GroupCenter"
                if item.Mode~="centroid"
                    error('patworks:io:UnsupportedExport','Within-group centering requires a group ID for each row.');
                end
                steps(end+1) = stage("scale",item.Centroid,item.Scale,[]); %#ok<AGROW>
            case "patworks.preprocessing.SNV"
                steps(end+1) = stage("snv",[],[],[]); %#ok<AGROW>
            case "patworks.preprocessing.FittedImputer"
                % The imputer must see the raw row first. A leading
                % FeatureSchema adds no stage, so it may precede it.
                position = k;
                if isempty(steps)
                    position = 1;
                end
                steps(end+1) = patworks.io.internal.exportRowStage(item,position,outputs); %#ok<AGROW>
            case "patworks.decomposition.PCA"
                % Centre before projection to avoid cancelling two large products.
                steps(end+1) = stage("scale",item.Mean,ones(1,outputs),[]); %#ok<AGROW>
                matrix = item.Components.';
                gain = ones(1,size(matrix,2));
                if item.Whiten
                    sigma = sqrt(reshape(item.ExplainedVariance,1,[]));
                    keep = sigma > 1e-12*max([sigma,0]);
                    gain(~keep) = 0;
                    gain(keep) = 1./sigma(keep);
                end
                steps(end+1) = stage("linear",zeros(size(gain)),gain,matrix); %#ok<AGROW>
                outputs = size(matrix,2);
            case {"patworks.regression.SVR","patworks.regression.LSSVM","patworks.classification.SVMDA"}
                if k~=numel(items)
                    error('patworks:io:UnsupportedExport','The support vector machine must be the final step.');
                end
                [machine,scale,outputs,operation,svm] = patworks.io.internal.exportSVM(item);
                steps(end+1) = stage("scale",item.XMean,scale,[]); %#ok<AGROW>
                steps(end+1) = machine; %#ok<AGROW>
            case "patworks.regression.PLS"
                if item.DType~="double"
                    error('patworks:io:UnsupportedExport','Step %d uses single-precision PLS. Export requires double.',k);
                end
                matrix = reshape(item.ComponentCoefficients(item.NumComponents,:,:), ...
                    item.NumFeaturesIn,item.NumResponses);
                steps(end+1) = stage("scale",item.XMean,item.XStd,[]); %#ok<AGROW>
                steps(end+1) = stage("linear",item.YMean,item.YStd,matrix); %#ok<AGROW>
                outputs = item.NumResponses;
                operation = "predict";
            case {"patworks.regression.MLR","patworks.regression.PCR"}
                steps(end+1) = stage("scale",item.XMean,ones(1,outputs),[]); %#ok<AGROW>
                steps(end+1) = stage("linear",item.YMean,ones(1,item.NumResponses),item.Coef.'); %#ok<AGROW>
                outputs = item.NumResponses;
                operation = "predict";
            otherwise
                if name=="patworks.preprocessing.SpectralBandFeatures" && ...
                        (isempty(schema) || ~isfield(schema.Schema,'XAxis'))
                    error('patworks:io:UnsupportedExport','Band features need a leading FeatureSchema with an axis.');
                end
                steps(end+1) = patworks.io.internal.exportRowStage(item,k,outputs); %#ok<AGROW>
                if name=="patworks.preprocessing.SpectralBandFeatures"
                    outputs = item.NumFeaturesOut;
                end
        end
    end
end

function out = stage(kind,offset,scale,matrix)
    if ~isreal(offset) || ~isreal(scale) || ~isreal(matrix) || ...
            any(~isfinite(offset(:))) || any(~isfinite(scale(:))) || ...
            any(~isfinite(matrix(:))) || (kind=="scale" && any(scale(:)==0))
        error('patworks:io:InvalidExportState','Fitted values must be finite and divisors nonzero.');
    end
    out = struct('Kind',kind,'Offset',offset,'Scale',scale,'Matrix',matrix);
end

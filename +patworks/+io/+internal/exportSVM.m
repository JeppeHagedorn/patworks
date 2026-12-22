function [step,scale,outputs,op,detail] = exportSVM(item)
    % Keep nonlinear centres and dual coefficients in standardized space.
    % Collapse linear machines to weights, omitting all training centres.
    isClass = isa(item,'patworks.classification.SVMDA');
    isLS = isa(item,'patworks.regression.LSSVM');
    op = "predict";
    kernel = find(item.Kernel==["linear","rbf","polynomial","sigmoid"]);
    width = item.FittedKernelScale;
    scale = item.XScale;
    detail = struct('Kernel',item.Kernel,'ContainsFittedSpectra',kernel~=1);
    detail.DataIncluded = "linear weights";
    if kernel~=1
        detail.DataIncluded = "standardized support vectors";
        if isLS
            detail.DataIncluded = "all standardized training spectra";
        end
    end
    if ~isLS
        detail.Converged = item.Converged;
        if ~item.Converged
            error('patworks:io:UnconvergedSVM', ...
                'A fitted support vector machine did not converge. Resolve the solver warning before export.');
        end
    end
    if kernel==1
        width = 1;
    end
    nClasses = 0;
    if isClass
        op = "decision";
        count = size(item.ClassPairs,1);
        nClasses = numel(item.Classes);
        outputs = nClasses;
        detail.Classes = reshape(string(item.Classes),1,[]);
        if isnumeric(item.Classes) && isfloat(item.Classes)
            detail.Classes = reshape(compose("%.17g",double(item.Classes)),1,[]);
        end
        if numel(unique(detail.Classes))~=nClasses
            error('patworks:io:InvalidExportState','Class labels must be distinct when rendered as text.');
        end
        if kernel==1
            scale = ones(size(item.XScale));
        end
    else
        count = item.NumResponses;
        outputs = count;
    end
    params = zeros(6,count);
    data = cell(1,count);
    for j=1:count
        mu = 0; gain = 1; pair = [0;0];
        if isLS
            centers = item.TrainingX;
            beta = item.Alpha(:,j);
            bias = item.Bias(j);
        else
            if isClass
                m = item.BinaryModels{j};
                pair = item.ClassPairs(j,:).'-1;
            else
                m = item.Models{j};
                mu = item.YMean(j); gain = item.YScale(j);
            end
            centers = m.SupportVectors;
            beta = m.Coefficients(:);
            bias = m.Bias;
        end
        if kernel==1
            if isClass
                centers = item.PairwiseWeights(:,j).';
            else
                centers = (centers.'*beta).';
            end
            beta = 1;
        end
        params(:,j) = [numel(beta);bias;mu;gain;pair];
        data{j} = [centers.';beta.'];
    end
    a = [kernel;width;item.Degree;item.Coef0;count;nClasses;params(:)];
    b = [data{:}];
    if isempty(kernel) || isempty(width) || width<=0 || any(~isfinite(a)) || any(~isfinite(b),'all')
        error('patworks:io:InvalidExportState','Invalid fitted kernel model.');
    end
    step = struct('Kind',"row",'Offset',"kernel",'Scale',a,'Matrix',b);
end

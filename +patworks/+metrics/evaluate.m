function [value, details] = evaluate(yTrue,yPred,options)
    %EVALUATE - Calculate an explicitly named scalar prediction metric
    %   VALUE = EVALUATE(YTRUE,YPRED) calculates regression RMSE. Rows are
    %   samples; vector inputs, including row vectors, are single responses.
    %   Numeric regression matrices must have identical sizes.
    %
    %   VALUE = EVALUATE(...,Metric=NAME) chooses mse, rmse, mae, r2,
    %   accuracy or balancedAccuracy. Names are case insensitive. Regression
    %   metrics average per-response values uniformly. RMSE takes each
    %   response's square root before averaging, rather than pooling MSE.
    %   R2 maps a constant target to 1 for perfect prediction and 0 otherwise;
    %   fewer than two positive-weight samples returns NaN for R2.
    %
    %   VALUE = EVALUATE(...,VectorAsSamples=false) keeps the supplied
    %   matrix orientation, including a one-row multiple-response batch.
    %   The default true interprets vectors as samples of one response.
    %   Classification always interprets label vectors as sample labels.
    %
    %   VALUE = EVALUATE(...,SampleWeights=W,ClassOrder=C) supplies finite
    %   nonnegative row weights with a finite positive sum. ClassOrder is
    %   for classification only and must include all true/predicted labels.
    %   Balanced accuracy averages recalls of positive-weight true classes;
    %   supplied classes without such support do not change that average.
    %
    %   [VALUE,DETAILS] = EVALUATE(...) also returns metric/direction,
    %   PerOutput values and weight counts. Classification details include
    %   weighted ConfusionMatrix and ClassOrder, with true classes in rows.
    %
    %   See also definition, rmse, r2, confusionMatrix
    arguments
        yTrue
        yPred
        options.Metric {mustBeTextScalar} = "rmse"
        options.SampleWeights = []
        options.ClassOrder = []
        options.VectorAsSamples (1,1) {mustBeA(options.VectorAsSamples,'logical')} = true
    end
    info = patworks.metrics.definition(options.Metric);
    if info.Task=="regression"
        if ~isempty(options.ClassOrder)
            error('patworks:metrics:ClassOrder', ...
                'ClassOrder is available only for classification metrics.');
        end
        [truth,prediction] = patworks.metrics.internal.regressionInputs( ...
            yTrue,yPred,options.VectorAsSamples);
        sampleCount = size(truth,1);
        if isempty(options.SampleWeights)
            posCount = sampleCount;
            totalWeight = sampleCount;
            invN = 1/sampleCount;
            residual = prediction-truth;
            switch info.Name
                case "mse"
                    perOutput = sum(residual.^2,1)*invN;
                case "rmse"
                    perOutput = vecnorm(residual,2,1)*sqrt(invN);
                case "mae"
                    perOutput = sum(abs(residual),1)*invN;
                case "r2"
                    if sampleCount>1
                        numerator = sum(residual.^2,1);
                        center = sum(truth,1)*invN;
                        denominator = sum((truth-center).^2,1);
                        perOutput = 1-numerator./denominator;
                        constant = all(truth==truth(1,:),1);
                        perOutput(constant & numerator==0) = 1;
                        perOutput(constant & numerator~=0) = 0;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "sep"
                    if sampleCount>=2
                        perOutput = std(residual,0,1);
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "slope"
                    if sampleCount>=2
                        muY = sum(truth,1)*invN;
                        muP = sum(prediction,1)*invN;
                        dy = truth-muY;
                        perOutput = sum(dy.*(prediction-muP),1)./sum(dy.^2,1);
                        perOutput(all(truth==truth(1,:),1)) = NaN;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "syx"
                    if sampleCount>=3
                        muY = sum(truth,1)*invN;
                        muP = sum(prediction,1)*invN;
                        dy = truth-muY;
                        dp = prediction-muP;
                        slopeVals = sum(dy.*dp,1)./sum(dy.^2,1);
                        slopeVals(all(truth==truth(1,:),1)) = NaN;
                        perOutput = vecnorm(dp-slopeVals.*dy,2,1)/sqrt(sampleCount-2);
                        perOutput(~isfinite(slopeVals)) = NaN;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
            end
        else
            [weights,totalWeight] = patworks.metrics.internal.weights( ...
                options.SampleWeights,sampleCount);
            active = weights>0;
            posCount = nnz(weights);
            truth = truth(active,:);
            prediction = prediction(active,:);
            normalized = weights(active)/totalWeight;
            residual = prediction-truth;
            switch info.Name
                case "mse"
                    perOutput = sum(normalized.*residual.^2,1);
                case "rmse"
                    perOutput = vecnorm(sqrt(normalized).*residual,2,1);
                case "mae"
                    perOutput = sum(normalized.*abs(residual),1);
                case "r2"
                    if posCount>1
                        numerator = sum(normalized.*residual.^2,1);
                        center = sum(normalized.*truth,1);
                        denominator = sum(normalized.*(truth-center).^2,1);
                        perOutput = 1-numerator./denominator;
                        constant = all(truth==truth(1,:),1);
                        perOutput(constant & numerator==0) = 1;
                        perOutput(constant & numerator~=0) = 0;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "sep"
                    nEff = 1/sum(normalized.^2);
                    if posCount>=2 && nEff>1
                        bias = sum(normalized.*residual,1);
                        perOutput = sqrt((nEff/(nEff-1))*sum(normalized.*(residual-bias).^2,1));
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "slope"
                    if posCount>=2
                        muY = sum(normalized.*truth,1);
                        muP = sum(normalized.*prediction,1);
                        dy = truth-muY;
                        perOutput = sum(normalized.*dy.*(prediction-muP),1)./sum(normalized.*dy.^2,1);
                        perOutput(all(truth==truth(1,:),1)) = NaN;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
                case "syx"
                    nEff = 1/sum(normalized.^2);
                    if posCount>=3 && nEff>2
                        muY = sum(normalized.*truth,1);
                        muP = sum(normalized.*prediction,1);
                        dy = truth-muY;
                        dp = prediction-muP;
                        slopeVals = sum(normalized.*dy.*dp,1)./sum(normalized.*dy.^2,1);
                        slopeVals(all(truth==truth(1,:),1)) = NaN;
                        fitResid = dp-slopeVals.*dy;
                        perOutput = sqrt((nEff/(nEff-2))*sum(normalized.*fitResid.^2,1));
                        perOutput(~isfinite(slopeVals)) = NaN;
                    else
                        perOutput = NaN(1,size(truth,2));
                    end
            end
        end
        value = mean(perOutput);
        if nargout > 1
            details = struct('Metric',info.Name,'Direction',info.Direction, ...
                'PerOutput',perOutput,'SampleCount',sampleCount, ...
                'PositiveWeightCount',posCount,'TotalWeight',totalWeight);
        end
    else
        [counts,classes] = patworks.metrics.confusionMatrix( ...
            yTrue,yPred,SampleWeights=options.SampleWeights, ...
            ClassOrder=options.ClassOrder);
        sampleCount = numel(yTrue);
        [weights,totalWeight] = patworks.metrics.internal.weights( ...
            options.SampleWeights,sampleCount);
        support = sum(counts,2);
        recalls = diag(counts)./support;
        if info.Name=="accuracy"
            value = sum(diag(counts))/totalWeight;
        else
            value = mean(recalls(support>0));
        end
        details = struct('Metric',info.Name,'Direction',info.Direction, ...
            'PerOutput',value,'SampleCount',sampleCount, ...
            'PositiveWeightCount',nnz(weights),'TotalWeight',totalWeight, ...
            'ConfusionMatrix',counts,'ClassOrder',classes, ...
            'ClassRecall',recalls);
    end
end

function control=granuleBasisControl(x,s,primary)
%granuleBasisControl - Compare full-spectrum and cosine-basis PLS on fixed splits.
%   This explanatory control reuses the primary study's exact specimen
%   assignments. The three candidate LV counts are fixed before scoring.
    train=s.Role=="Cal"; test=s.Role=="Test"; y=s.Reference;
    p=size(x,2); basis=cos((.5:p-.5)'*((pi/p)*(0:31)))*sqrt(2/p); basis(:,1)=1/sqrt(p);
    control=table();
    for count=[6 24]
        labels=train & s.LabelOrderWithinLevel<=count;
        for width=[p 32]
            predictors=x;
            if width==32, predictors=x*basis; end
            cv=zeros(1,3); components=[2 5 8];
            for k=1:numel(components)
                estimator=patworks.regression.PLS(NumComponents=components(k),Scale=false);
                error=nan(height(s),1);
                for fold=1:3
                    fit=labels & s.InnerFold~=fold; assess=labels & s.InnerFold==fold;
                    model=estimator.fit(predictors(fit,:),y(fit));
                    error(assess)=model.predict(predictors(assess,:))-y(assess);
                end
                cv(k)=sqrt(mean(error(labels).^2));
            end
            [~,best]=min(cv);
            model=patworks.regression.PLS(NumComponents=components(best),Scale=false);
            model=model.fit(predictors(labels,:),y(labels));
            e=model.predict(predictors(test,:))-y(test); rmsep=sqrt(mean(e.^2));
            if width==p
                baseline=primary.RMSEP(primary.Method=="PLS" & primary.Labels==nnz(labels));
                assert(abs(rmsep-baseline)<1e-8);
            end
            control=[control;table(nnz(labels),width,components(best),rmsep,mean(e), ...
                VariableNames=["Labels","BasisWidth","Components","RMSEP","Bias"])]; %#ok<AGROW>
        end
    end
end

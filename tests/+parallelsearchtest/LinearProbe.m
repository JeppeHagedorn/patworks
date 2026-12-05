classdef LinearProbe
    %LinearProbe - Fit a cheap known regression for scheduler tests
    properties (SetAccess=private)
        Bias=0
        NJobs=1
        IsFitted=false
        NumFeaturesIn=0
        NumSamples=0
        Coefficients=[]
        CalibrationMean=[]
        FitWasClient=false
    end
    methods
        function obj=LinearProbe(options)
            arguments
                options.Bias=0
                options.NJobs=1
            end
            obj.Bias=options.Bias; obj.NJobs=options.NJobs;
        end
        function obj=fit(obj,X,y,options)
            arguments
                obj
                X
                y
                options.Metadata=struct()
            end
            obj.Coefficients=[ones(size(X,1),1),X(:,1)]\double(y);
            obj.NumFeaturesIn=size(X,2); obj.NumSamples=size(X,1);
            obj.CalibrationMean=mean(X,1); obj.IsFitted=true;
            obj.FitWasClient=true;
            if exist('getCurrentTask','file')==2 && ...
                    license('test','Distrib_Computing_Toolbox')
                try
                    obj.FitWasClient=isempty(getCurrentTask());
                catch problem
                    if strcmp(problem.identifier,'parallel:lang:pool:DisallowedParallelFeature')
                        obj.FitWasClient=false;
                    else
                        rethrow(problem)
                    end
                end
            end
        end
        function y=predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata=struct()
            end
            y=[ones(size(X,1),1),X(:,1)]*obj.Coefficients+obj.Bias;
        end
        function value=score(obj,X,y,options)
            arguments
                obj
                X
                y
                options.SampleWeight=[]
                options.Metadata=struct()
            end
            value=patworks.metrics.r2(y,obj.predict(X), ...
                SampleWeights=options.SampleWeight);
        end
    end
end

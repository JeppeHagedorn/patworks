classdef ResidualControlChart
    %ResidualControlChart - Monitor chronological prediction residuals
    %   CHART = fit(patworks.monitoring.ResidualControlChart(),R) learns
    %   a target mean and sample SD per response from a stable reference
    %   period. Each row is one independent monitoring unit. Residuals
    %   are predictions minus observations, in original response units.
    %
    %   FIT(...,Target=T) supplies fixed targets, e.g. zero for bias.
    %   Lambda and LimitMultiplier set the EWMA smoothing and limits.
    %   Allowance and DecisionInterval set the standardized two-sided
    %   tabular CUSUM reference value and decision threshold.
    %
    %   [R,NEXT] = update(CHART,NEW) processes rows in acquisition order.
    %   Use NEXT for the next chunk. Missing residuals produce NaNs and
    %   pause that response's clock. Signals do not reset the chart.
    %
    %   See also patworks.monitoring.BatchMonitor,
    %       patworks.metrics.regressionStatistics
    properties (SetAccess=private)
        Lambda = 0.2
        LimitMultiplier = 3
        Allowance = 0.5
        DecisionInterval = 5
        Target = []
        ReferenceScale = []
        CalibrationCount = []
        ValidCount = []
        RowsSeen = 0
        IsFitted = false
    end
    properties (Access=private)
        Smoothed = []
        EWMAVariance = []
        PositiveSum = []
        NegativeSum = []
    end
    methods
        function obj = ResidualControlChart(options)
            arguments
                options.Lambda (1,1) double {mustBeReal,mustBePositive,mustBeLessThanOrEqual(options.Lambda,1)} = 0.2
                options.LimitMultiplier (1,1) double {mustBeReal,mustBePositive,mustBeFinite} = 3
                options.Allowance (1,1) double {mustBeReal,mustBeNonnegative,mustBeFinite} = 0.5
                options.DecisionInterval (1,1) double {mustBeReal,mustBePositive,mustBeFinite} = 5
            end
            obj.Lambda = options.Lambda;
            obj.LimitMultiplier = options.LimitMultiplier;
            obj.Allowance = options.Allowance;
            obj.DecisionInterval = options.DecisionInterval;
        end

        function obj = fit(obj,residuals,options)
            %FIT - Learn control limits from reference residuals and restart
            arguments
                obj (1,1) patworks.monitoring.ResidualControlChart
                residuals {mustBeNumeric,mustBeReal,mustBeNonempty}
                options.Target double {mustBeReal,mustBeFinite} = []
            end
            residuals = checkResiduals(residuals);
            obj.CalibrationCount = sum(~isnan(residuals),1);
            obj.ReferenceScale = std(residuals,0,1,'omitnan');
            constant = min(residuals,[],1,'omitnan')==max(residuals,[],1,'omitnan');
            if any(obj.CalibrationCount<2 | constant | obj.ReferenceScale<=0 | ~isfinite(obj.ReferenceScale))
                error('patworks:monitoring:ReferenceScale', ...
                    'Each response needs two or more finite reference residuals with positive sample SD.');
            end
            p = size(residuals,2);
            if isempty(options.Target)
                obj.Target = mean(residuals,1,'omitnan');
            elseif isscalar(options.Target)
                obj.Target = repmat(options.Target,1,p);
            elseif isvector(options.Target) && numel(options.Target)==p
                obj.Target = reshape(options.Target,1,p);
            else
                error('patworks:monitoring:ChartTarget','Supply a scalar or one target per response.');
            end
            obj.Smoothed = zeros(1,p);
            obj.EWMAVariance = zeros(1,p);
            obj.PositiveSum = zeros(1,p);
            obj.NegativeSum = zeros(1,p);
            obj.ValidCount = zeros(1,p);
            obj.RowsSeen = 0;
            obj.IsFitted = true;
        end

        function [r,obj] = update(obj,residuals)
            %UPDATE - Return chart values and the state after the final row
            arguments
                obj (1,1) patworks.monitoring.ResidualControlChart
                residuals {mustBeNumeric,mustBeReal,mustBeNonempty}
            end
            if ~obj.IsFitted
                error('patworks:monitoring:UnfittedChart','Fit a chart to a stable reference period first.');
            end
            residuals = checkResiduals(residuals);
            [n,p] = size(residuals);
            if p~=numel(obj.Target)
                error('patworks:monitoring:ChartWidth','Supply one column per fitted response in its original order.');
            end
            missing = NaN(n,p);
            r = struct('Row',obj.RowsSeen+(1:n)','Residual',residuals,'Available',~isnan(residuals), ...
                'EWMA',missing,'LowerLimit',missing,'UpperLimit',missing, ...
                'CUSUMPositive',missing,'CUSUMNegative',missing,'EWMAAlarm',false(n,p), ...
                'CUSUMAlarm',false(n,p),'ValidCount',zeros(n,p),'Target',obj.Target, ...
                'ReferenceScale',obj.ReferenceScale,'DecisionInterval',obj.DecisionInterval);
            for i = 1:n
                valid = r.Available(i,:);
                z = (residuals(i,valid)-obj.Target(valid))./obj.ReferenceScale(valid);
                obj.Smoothed(valid) = (1-obj.Lambda)*obj.Smoothed(valid)+obj.Lambda*z;
                % Propagate startup variance on the standardized scale.
                obj.EWMAVariance(valid) = (1-obj.Lambda)^2*obj.EWMAVariance(valid)+obj.Lambda^2;
                width = obj.LimitMultiplier*sqrt(obj.EWMAVariance(valid));
                obj.PositiveSum(valid) = max(0,obj.PositiveSum(valid)+z-obj.Allowance);
                obj.NegativeSum(valid) = min(0,obj.NegativeSum(valid)+z+obj.Allowance);
                obj.ValidCount(valid) = obj.ValidCount(valid)+1;
                r.EWMA(i,valid) = obj.Target(valid)+obj.ReferenceScale(valid).*obj.Smoothed(valid);
                r.LowerLimit(i,valid) = obj.Target(valid)-obj.ReferenceScale(valid).*width;
                r.UpperLimit(i,valid) = obj.Target(valid)+obj.ReferenceScale(valid).*width;
                r.EWMAAlarm(i,valid) = abs(obj.Smoothed(valid))>width;
                r.CUSUMPositive(i,valid) = obj.PositiveSum(valid);
                r.CUSUMNegative(i,valid) = obj.NegativeSum(valid);
                r.CUSUMAlarm(i,valid) = obj.PositiveSum(valid)>obj.DecisionInterval | ...
                    obj.NegativeSum(valid)<-obj.DecisionInterval;
                r.ValidCount(i,:) = obj.ValidCount;
            end
            obj.RowsSeen = obj.RowsSeen+n;
        end
    end
end

function values = checkResiduals(values)
    if ~ismatrix(values) || issparse(values) || any(isinf(values),'all')
        error('patworks:monitoring:Residuals','Supply a dense matrix of finite residuals or NaNs.');
    end
    values = double(values);
end

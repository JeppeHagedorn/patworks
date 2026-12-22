classdef ResidualControlChart
    %ResidualControlChart - EWMA and CUSUM charts of prediction residuals over time
    %   CHART = fit(patworks.monitoring.ResidualControlChart(), R0) learns the
    %   target (mean) and sample SD of each response's residuals R0 from a
    %   stable reference period; [OUT, CHART] = update(CHART, R) then charts
    %   new residuals in acquisition order with an EWMA (exponentially
    %   weighted moving average) and a two-sided tabular CUSUM, and returns the
    %   chart state for the next chunk. Use it to detect a drifting bias in a
    %   running model as check results arrive; use patworks.plot.trajectory to
    %   draw such a chart for data you already have.
    %
    %   Inputs:
    %       R0, R - residuals (prediction minus reference, response units),
    %               one row per independent check and one column per response;
    %               NaN marks a missing check
    %
    %   Options:
    %       Lambda           - EWMA weight of the newest residual, in (0,1] (0.2)
    %       LimitMultiplier  - EWMA limit half-width in SDs of the EWMA (3)
    %       Allowance        - CUSUM reference value k, in reference SDs (0.5)
    %       DecisionInterval - CUSUM decision limit h, in reference SDs (5)
    %   Options of fit:
    %       Target           - fixed centre, scalar or one per response, e.g.
    %                          0 for unbiased prediction ([] = reference mean)
    %
    %   Result OUT of update (struct, rows = checks, columns = responses):
    %       EWMA, LowerLimit, UpperLimit - EWMA and its limits (response units)
    %       EWMAAlarm, CUSUMAlarm        - logical alarms
    %       CUSUMPositive, CUSUMNegative - CUSUM sums (reference SDs)
    %       Row, Residual, Available, ValidCount, Target, ReferenceScale,
    %       DecisionInterval
    %
    %   Properties: Target, ReferenceScale (sample SD), CalibrationCount,
    %   RowsSeen, IsFitted, and the options above.
    %
    %   Notes:
    %       fit restarts the chart. A missing residual pauses that response; an
    %       alarm does not reset the chart. Limits assume independent checks;
    %       serial correlation raises the real false-alarm rate. The rate per
    %       check is small, the chance of an alarm somewhere in a long run is
    %       not (about 0.5 % per check but 16 % over 60 checks in a simulation
    %       with 100 reference residuals).
    %       Guide: docs/MONITORING.md.
    %
    %   Example:
    %       rng(5); reference = 0.1*randn(30, 1);
    %       chart = fit(patworks.monitoring.ResidualControlChart(), reference, Target=0);
    %       newChecks = 0.1*randn(40, 1) + [zeros(20, 1); 0.15*ones(20, 1)];
    %       [out, chart] = update(chart, newChecks);
    %       fprintf("First CUSUM alarm at check %d (bias starts at 21)\n", out.Row(find(out.CUSUMAlarm, 1)));
    %       fig = patworks.plotting.plotResidualControlChart(out, Visible="off");
    %       close(fig);
    %
    %   See also patworks.plot.trajectory, patworks.plotting.plotResidualControlChart,
    %   patworks.monitoring.BatchMonitor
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

classdef ResidualControlChartTest < matlab.unittest.TestCase
    methods (Test)
        function recurrencesMatchHandCalculation(t)
            chart=patworks.monitoring.ResidualControlChart(Lambda=.5,LimitMultiplier=2, ...
                Allowance=.5,DecisionInterval=2).fit([-1;0;1]);
            [r,next]=chart.update([1;2;-2;-2]);
            t.verifyEqual(r.EWMA,[.5;1.25;-.375;-1.1875]);
            t.verifyEqual(r.UpperLimit,2*sqrt([.25;.3125;.328125;.33203125]));
            t.verifyEqual(r.CUSUMPositive,[.5;2;0;0]);
            t.verifyEqual(r.CUSUMNegative,[0;0;-1.5;-3]);
            t.verifyEqual(r.CUSUMAlarm,[false;false;false;true]);
            t.verifyEqual(r.EWMAAlarm,[false;true;false;true]);
            t.verifyEqual(next.RowsSeen,4);
            t.verifyEqual(chart.RowsSeen,0);
        end
        function chunksAndMissingResponsesHaveIndependentClocks(t)
            chart=patworks.monitoring.ResidualControlChart().fit([-1 9;0 10;1 11]);
            x=[0 NaN;1 11;NaN 12;2 10];
            full=chart.update(x);
            [~,continued]=chart.update(x(1:2,:));
            [tail,continued]=continued.update(x(3:4,:));
            t.verifyEqual(tail.Row,[3;4]);
            t.verifyEqual(tail.EWMA,full.EWMA(3:4,:));
            t.verifyEqual(tail.CUSUMPositive,full.CUSUMPositive(3:4,:));
            t.verifyEqual(tail.UpperLimit,full.UpperLimit(3:4,:));
            t.verifyEqual(continued.ValidCount,[3 3]);
            t.verifyEqual(tail.ValidCount(1,:),[2 2]);
            t.verifyFalse(tail.CUSUMAlarm(1,1));
        end
        function targetingZeroExposesBias(t)
            base=[1;2;3];
            template=patworks.monitoring.ResidualControlChart(Lambda=1,LimitMultiplier=1);
            r=template.fit(base,Target=0).update(2);
            t.verifyEqual(r.EWMA,2);
            t.verifyTrue(r.EWMAAlarm);
            t.verifyFalse(template.fit(base).update(2).EWMAAlarm);
        end
        function invalidBaselinesAndInputsFail(t)
            template=patworks.monitoring.ResidualControlChart();
            t.verifyError(@()template.fit(ones(5,1)),'patworks:monitoring:ReferenceScale');
            t.verifyError(@()template.fit([NaN;repmat(.1,30,1)]),'patworks:monitoring:ReferenceScale');
            t.verifyError(@()template.fit([NaN;2]),'patworks:monitoring:ReferenceScale');
            t.verifyError(@()template.update(1),'patworks:monitoring:UnfittedChart');
            chart=template.fit([0;1]);
            t.verifyError(@()chart.update([1 2]),'patworks:monitoring:ChartWidth');
            t.verifyError(@()chart.update(Inf),'patworks:monitoring:Residuals');
        end
    end
end

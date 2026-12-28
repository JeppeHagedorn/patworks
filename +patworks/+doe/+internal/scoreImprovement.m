function [score, gain] = scoreImprovement(task, unit, labels)
    %scoreImprovement - How much one more run at a setting is expected to improve
    %   SCORE = scoreImprovement(TASK, UNIT, LABELS) scores the settings with the
    %   coordinates UNIT and LABELS (see processCoordinates) as the next run. It
    %   is the logarithm of the expected improvement over the runs in TASK, the
    %   output of prepareImprovement; larger is better.
    %
    %   [SCORE, GAIN] = scoreImprovement(...) also returns the expected
    %   improvement itself: in the unit of the response with one goal, as a step
    %   of desirability with several goals, and as a share of the range of the
    %   response with limits only. A setting that breaks a limit counts here as
    %   the smallest value drawn at the runs. GAIN serves to compare runs, not to
    %   decide when to stop.
    %
    %   Method. One goal without limits: noisyImprovement. Everything else: one
    %   value of every response per draw, scored by scoreOfDraws. An improvement
    %   d over the best run of the draw, in steps of 1e-6, counts as
    %       log(1 + exp(d)) + 0.05/(1 + d^2)
    %   which is close to d for a real improvement and still has a slope far
    %   below it, where the plain value is zero in all draws. The step has to be
    %   this small: a setting that has been run gets d = 0 and so the value 0.74
    %   without any improvement. With steps of 0.01 a repeat of the best run beat
    %   every setting that promised less than 0.007 standard deviations.
    %
    %   Settings are taken 1000 at a time.
    %
    %   Reference:
    %       Ament, S., Daulton, S., Eriksson, D., Balandat, M. and Bakshy, E.
    %         (2023). Unexpected improvements to expected improvement for Bayesian
    %         optimization. Advances in Neural Information Processing Systems 36.
    %
    %   See also prepareImprovement, noisyImprovement, searchRuns
    goals = task.Goals;
    if task.IsClosed
        k = goals.Main;
        direction = 1;
        if goals.Kind(k) == "minimize", direction = -1; end
        score = patworks.doe.internal.noisyImprovement(task.Drawn{k}, direction, unit, labels);
        gain = exp(score);
        return
    end
    number = size(unit, 1);
    limit = 1000;
    numResponses = numel(task.Drawn);
    values = cell(1, numResponses);
    [score, gain] = deal(zeros(number, 1));
    for first = 1:limit:number
        rows = first:min(first + limit - 1, number);
        for k = 1:numResponses
            drawn = task.Drawn{k};
            if isempty(drawn)
                values{k} = zeros(numel(rows), numel(task.Reference));
                continue
            end
            [average, deviation] = patworks.doe.internal.givenDraws( ...
                drawn, unit(rows, :), labels(rows, :));
            values{k} = average + deviation(:, drawn.Column).*task.Normals(:, k).';
        end
        each = patworks.doe.internal.scoreOfDraws(goals, values);
        step = (each - task.Reference)/1e-6;
        smooth = max(step, 0) + log1p(exp(-abs(step))) + 0.05./(1 + step.^2);
        score(rows) = log(mean(smooth, 2));
        if nargout < 2, continue; end
        better = each - task.Reference;
        if task.CutsAtZero, better = max(each, 0) - max(task.Reference, 0); end
        gain(rows) = goals.Scale*mean(max(better, 0), 2);
    end
end

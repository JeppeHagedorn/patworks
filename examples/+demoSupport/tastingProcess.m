function process = tastingProcess()
    %tastingProcess - Simulated coffee brewing with a taste panel
    %   PROCESS = tastingProcess returns a made-up process for demonstrations of
    %   suggestRuns. NOTHING HERE WAS MEASURED: the equations and all numbers in
    %   this file are invented. They only follow the idea that a brew tastes
    %   best at a middle share of extracted coffee, and gets bitter beyond it.
    %
    %   PROCESS is a scalar structure:
    %       Factors       - FactorSchema: Temperature (degC), Time (min) and
    %                       Grind (particle size, um)
    %       ResponseNames - "Taste" (score 0 to 5, more is better) and
    %                       "Bitterness" (score 0 to 5)
    %       Goals, Limits - make Taste as high as possible with a Bitterness of
    %                       at most 2, as suggestRuns takes them
    %       Truth         - Truth(RUNS): the scores without scatter, one row per
    %                       row of the table RUNS and one column per response
    %       Taste         - Taste(RUNS,ROUND): scores of a panel, rounded to 0.1.
    %                       The panel scatters with a standard deviation of 0.2,
    %                       and every round is shifted by its mood (0.15). The
    %                       same ROUND (whole number) and table give the same
    %                       scores; the global random stream does not move
    %
    %   The high scores lie along a curved ridge: hot and coarse tastes as good
    %   as cooler and finer. A second-order model explains only about half of the
    %   variation in Taste. The best setting that keeps the limit is near 92
    %   degC, 4 min and 914 um, with a true Taste of 4.60.
    %
    %   Example:
    %       coffee = demoSupport.tastingProcess;
    %       runs = table([85;92;96], [3;4;6], [500;900;800], ...
    %           VariableNames=coffee.Factors.Names);
    %       scores = coffee.Taste(runs, 1)
    %
    %   See also patworks.doe.suggestRuns, patworks.doe.addRuns
    factors = patworks.doe.FactorSchema(["Temperature", "Time", "Grind"], ...
        Bounds=[82 98; 2 8; 300 1100], Units=["degC", "min", "um"]);
    process = struct('Factors', factors, 'ResponseNames', ["Taste", "Bitterness"], ...
        'Goals', ["maximize", "limit"], 'Limits', [-Inf Inf; -Inf 2], ...
        'Truth', @trueScores, 'Taste', @panelScores);
end

function scores = trueScores(runs)
    rate = 0.55*exp(0.045*(runs.Temperature - 90)).*(600./runs.Grind).^1.3;
    extracted = 27*(1 - exp(-rate.*runs.Time));      % % of the dry coffee
    taste = 0.8 + 3.8*exp(-((extracted - 20.5)/4.5).^2 - ...
        ((runs.Temperature - 92)/12).^2 - ((runs.Time - 4)/5).^2);
    bitterness = 0.5 + 4./(1 + exp(-(extracted - 21.2)/1.6));
    scores = [taste, bitterness];
end

function scores = panelScores(runs, number)
    stream = RandStream('mrg32k3a', 'Seed', 1400);
    stream.Substream = number;
    mood = 0.15*randn(stream, 1, 2);
    scores = trueScores(runs) + mood + 0.2*randn(stream, height(runs), 2);
    scores = min(max(floor(10*scores + 0.5)/10, 0), 5);
end

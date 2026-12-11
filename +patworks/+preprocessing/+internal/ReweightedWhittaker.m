classdef (Abstract) ReweightedWhittaker < patworks.Transformer
    %ReweightedWhittaker - Shared reweighted Whittaker baseline engine
    %   Every spectrum is corrected on its own, starting from unit weights
    %   and reweighting up to MaxIterations times (Eilers and Boelens 2005;
    %   Zhang et al. 2010; Baek et al. 2015), so a transformed spectrum
    %   depends only on itself. Up to 0.20 transform started every spectrum
    %   from the weights fitted on the first calibration spectrum and
    %   stopped after MaxIterationsAfterWarmStart iterations (as chemotools),
    %   so results depended on which spectrum came first in the fit.

    properties (SetAccess = protected)
        Lambda = 1e4
        MaxIterations = 100
        MaxIterationsAfterWarmStart = 20   % no effect since 0.21 (no warm start)
        Solver = "banded"
        NJobs = "auto"
        InitialWeights_ = []               % empty since 0.21 (no warm start)
    end

    properties (Access = private)
        ScaledPenalty_ = []
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            obj.ScaledPenalty_ = obj.Lambda * ...
                patworks.preprocessing.internal.whittakerPenalty(nFeatures, obj.Solver);
            obj.InitialWeights_ = [];
        end

        function Y = transformCore(obj, X)
            if isempty(obj.NJobs) || (isnumeric(obj.NJobs) && obj.NJobs == 1)
                Y = obj.correctRows(X);
            else
                Y = patworks.internal.parallelRows(size(X, 1), obj.NJobs, ...
                    @(first, last) obj.correctRows(X(first:last, :)));
            end
        end

        function Y = correctRows(obj, X)
            lambda = obj.Lambda;
            scaledPenalty = obj.ScaledPenalty_;
            solverType = obj.Solver;
            maxIterations = obj.MaxIterations;
            updater = obj.weightUpdater();
            startWeights = ones(1, size(X, 2));
            Y = zeros(size(X));
            for rowIndex = 1:size(X, 1)
                baseline = runReweightedWhittaker(X(rowIndex, :), startWeights, ...
                    maxIterations, lambda, scaledPenalty, solverType, updater);
                Y(rowIndex, :) = X(rowIndex, :) - baseline;
            end
        end
    end

    methods (Abstract, Access = protected)
        updater = weightUpdater(obj)
    end
end

function baseline = runReweightedWhittaker( ...
        spectrum, weights, maxIterations, lambda, scaledPenalty, solverType, updater)
    for iteration = 0:maxIterations-1
        baseline = patworks.preprocessing.internal.solveWhittaker( ...
            spectrum, weights, lambda, scaledPenalty, solverType, true);
        [weights, converged] = updater(spectrum, baseline, weights, iteration);
        if converged
            break
        end
    end
end

classdef (Abstract) Augmenter < patworks.Transformer
    %Augmenter - Base class for steps that add random variation to spectra
    %   Every class in patworks.augmentation (AddNoise, BaselineShift,
    %   SpectrumScale, ScatterShift, GaussianBroadening, IndexShift,
    %   FractionalShift) is an Augmenter: FITTED = fit(STEP,X) sets up its
    %   random stream and every transform(FITTED,X) draws new random values and
    %   returns a perturbed copy of X. Use augmenters to create extra, realistic
    %   training spectra (noise, baseline, scatter, small shifts) so a model
    %   learns to ignore those effects; derive from Augmenter only to write a
    %   new augmentation (implement transformCore and draw from obj.Stream).
    %
    %   Options (of every subclass):
    %       Seed        - integer seed 0..2^32-1 for a private, reproducible stream;
    %                     [] (default) uses the shared stream reset by
    %                     seedGlobalRandomState
    %
    %   Methods:
    %       fit(STEP,X)          - set up the stream (an integer seed restarts it)
    %       transform(FITTED,X)  - draw new values and perturb X
    %       fitTransform(STEP,X) - both in one call
    %       getRandomState(FITTED) - the stream's current state (Generator, State)
    %
    %   Notes:
    %       Every transform draws new values, also inside a Pipeline at
    %       prediction time, so predictions would be perturbed too. To enlarge a
    %       calibration set, augment copies of the calibration spectra and stack
    %       them with the originals, keeping each copy with its own response.
    %       Copies of a fitted augmenter share one stream. Parallel CV and
    %       searches require an integer Seed. MATLAB's global random
    %       stream (rng) is not changed.
    %       RandomState (option and property) is a deprecated alias of Seed.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       noisy = fitTransform(patworks.augmentation.AddNoise(Scale=0.005, Seed=1), cal);
    %       X = [cal.X; noisy.X];
    %       y = [cal.Y; cal.Y];
    %       model = fit(patworks.regression.PLS(NumComponents=4), X, y);
    %
    %   See also AddNoise, ScatterShift, seedGlobalRandomState, patworks.Transformer

    properties (SetAccess = protected)
        Seed = [] % Integer seed, shared native stream, or empty
    end

    properties (Access = protected)
        Stream = []
    end

    methods
        function state = getRandomState(obj)
            %getRandomState - Export the advancing stream's numeric state
            %   STATE = getRandomState(OBJ) returns the generator state
            %   (see RandomState.getState) after fitting or transformation.
            arguments
                obj (1,1) patworks.augmentation.Augmenter
            end
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted','Fit the augmenter before reading its stream state.');
            end
            state = obj.Stream.getState();
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj,~)
            obj.Stream = patworks.augmentation.internal.resolveRandomState(obj.Seed);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        RandomState % deprecated: use Seed
    end

    methods
        function value = get.RandomState(obj)
            value = obj.Seed;
        end

        function obj = set.RandomState(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Seed = value;
        end
    end
end

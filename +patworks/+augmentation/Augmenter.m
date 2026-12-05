classdef (Abstract) Augmenter < patworks.Transformer
    %Augmenter - Share advancing random-stream behavior across augmentations
    %   Subclasses retain immutable parameters and a fitted random-stream
    %   handle. Each transform advances that stream. Copies
    %   of a fitted augmenter intentionally share the stream handle.
    %
    %   Augmenter functions:
    %       fit            - Initialize or reuse the configured stream
    %       transform      - Draw and apply new augmentation values
    %       fitTransform   - Fit and augment calibration spectra
    %       getRandomState - Export the current numeric random-stream state
    %
    %   Augmenter properties:
    %       RandomState   - Integer seed, shared native stream, or empty
    %       IsFitted      - Whether fit has completed
    %       NumFeaturesIn - Number of spectral variables during fitting
    %
    %   See also AddNoise, seedGlobalRandomState

    properties (SetAccess = protected)
        RandomState = [] % Integer seed, shared native stream, or empty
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
                error('patworks:NotFitted','Fit the augmenter before reading its stream state.');
            end
            state = obj.Stream.getState();
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj,~)
            obj.Stream = patworks.augmentation.internal.resolveRandomState(obj.RandomState);
        end
    end
end

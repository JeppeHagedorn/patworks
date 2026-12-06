function componentPair(c, numComponents)
    %componentPair - Check two distinct components of a model with A of them
    %   componentPair(C,A) raises patworks:plot:Components when the model
    %   has fewer than two components, when C names a component above A,
    %   or when both entries of C are the same component.
    if numComponents < 2
        error('patworks:plot:Components', ...
            'This view needs a model with at least two components; the model has %d.', numComponents);
    end
    if any(c > numComponents)
        error('patworks:plot:Components', 'The model has %d components.', numComponents);
    end
    if c(1) == c(2)
        error('patworks:plot:Components', 'Components must name two different components.');
    end
end

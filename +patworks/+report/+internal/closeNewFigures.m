function closeNewFigures(before)
    %closeNewFigures - Close every figure that is not in BEFORE
    %   Used by the report functions so that no figure they opened stays
    %   open, also when a plot fails half way.
    current = findall(groot, 'Type', 'figure');
    delete(setdiff(current, before));
end

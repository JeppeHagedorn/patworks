function names = componentNames(prefix, count)
    %componentNames - Build zero-based component feature labels
    names = prefix + string(0:count - 1);
end

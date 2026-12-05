function seed = embeddingSeed(X, seed)
    %embeddingSeed - Derive a query-stable local seed from double bit patterns
    words = typecast(double(X(:)), 'uint32');
    state = uint32(seed);
    for index = 1:numel(words)
        state = bitor(bitshift(state, 5), bitshift(state, -27));
        state = bitxor(state, words(index));
    end
    seed = double(state);
end

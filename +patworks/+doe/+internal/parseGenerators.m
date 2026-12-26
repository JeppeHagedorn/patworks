function generators = parseGenerators(text)
    %parseGenerators - Read the generator words of a two-level fraction
    %   G = parseGenerators(TEXT) reads one generator word per factor, in
    %   factor order, separated by white space ("a b c abc"). Every letter
    %   names a base factor of a two-level full factorial: a-z are the base
    %   factors 1-26 and A-Z the base factors 27-52. A word is the product
    %   of its letters; a leading "-" changes the sign of that product and a
    %   leading "+" changes nothing. The letters in use must be the first
    %   ones of a-z, A-Z, with none skipped. A word may repeat, and no factor
    %   needs a word of one letter: aliasStructure reports what follows.
    %
    %   G is a struct with
    %       Words          - p-by-1 string, the words as given
    %       Signs          - p-by-1, +1 or -1
    %       Incidence      - p-by-K logical, true where word j has letter k
    %       NumBaseFactors - K, the number of distinct letters
    %       NumRuns        - 2^K; nothing of that size is allocated here
    %   Anything else raises patworks:doe:Generators.
    %
    %   References:
    %       Box, G.E.P., Hunter, J.S. (1961). The 2^(k-p) fractional
    %       factorial designs. Technometrics 3, 311-351 and 449-458.
    %
    %   See also patworks.doe.internal.fractionalFactorial,
    %   patworks.doe.internal.aliasStructure
    text = string(text);
    if ismissing(text) || strlength(strtrim(text)) == 0
        error('patworks:doe:Generators', ...
            'Fractional factorial planning requires explicit generators.');
    end
    words = reshape(string(regexp(char(text), '\S+', 'match')), [], 1);
    alphabet = ['a':'z', 'A':'Z'];
    numFactors = numel(words);
    incidence = false(numFactors, numel(alphabet));
    signs = ones(numFactors, 1);
    for j = 1:numFactors
        word = char(words(j));
        if isempty(regexp(word, '^[+-]?[A-Za-z]+$', 'once'))
            error('patworks:doe:Generators', ...
                'Generator word "%s" must be letters with an optional leading + or -.', word);
        end
        letters = word(word ~= '+' & word ~= '-');
        if numel(unique(letters)) ~= numel(letters)
            error('patworks:doe:Generators', 'Generator word "%s" repeats a letter.', word);
        end
        incidence(j, ismember(alphabet, letters)) = true;
        if word(1) == '-'
            signs(j) = -1;
        end
    end
    used = any(incidence, 1);
    numBase = nnz(used);
    if ~all(used(1:numBase))
        error('patworks:doe:Generators', ...
            ['The %d distinct generator letters must be the first %d of a-z, A-Z, ' ...
             'with none skipped.'], numBase, numBase);
    end
    generators = struct('Words', words, 'Signs', signs, ...
        'Incidence', incidence(:, 1:numBase), ...
        'NumBaseFactors', numBase, 'NumRuns', 2^numBase);
end

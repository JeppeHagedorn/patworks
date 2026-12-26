function [root, commit] = useCheckout(folder)
    %useCheckout - Put one PATworks checkout on the path and refuse any other
    %   ROOT = useCheckout(FOLDER) adds the repository root FOLDER to the
    %   MATLAB path and returns its absolute name. It raises
    %   patworks:benchmark:SeveralCheckouts when the current folder or
    %   another folder on the path holds +patworks too: MATLAB would then mix
    %   the files of two versions, and a comparison of versions would measure
    %   neither. Start a new MATLAB for each version; classes that are
    %   already loaded stay loaded.
    %
    %   [ROOT, COMMIT] = useCheckout(FOLDER) also returns the full ID of the
    %   commit checked out in FOLDER ("unknown" without git).
    %
    %   The caller restores the path.
    %
    %   Example:
    %       addpath("tools");
    %       [root, commit] = useCheckout(pwd)
    %
    %   See also benchmarkAuditSpeedups, makeSpeedupFixture
    arguments
        folder (1,1) string
    end
    if ~isfile(fullfile(folder, '+patworks', 'setup.m'))
        error('patworks:benchmark:NoCheckout', '"%s" is not a PATworks repository root.', folder);
    end
    root = absoluteFolder(folder);
    addpath(root);
    places = [string(pwd); reshape(split(string(path), pathsep), [], 1)];
    places = places(isfolder(fullfile(places, '+patworks')));
    for index = 1:numel(places)
        place = absoluteFolder(places(index));
        if ~(place == root || (ispc && strcmpi(place, root)))
            error('patworks:benchmark:SeveralCheckouts', ...
                ['"%s" holds +patworks as well as "%s". Start MATLAB outside both and keep one ' ...
                'of them on the path.'], place, root);
        end
    end
    commit = "unknown";
    [status, output] = system(sprintf('git -C "%s" rev-parse HEAD', root));
    output = strtrim(string(output));
    if status == 0 && ~isempty(regexp(output, '^[0-9a-f]{40}$', 'once'))
        commit = output;
    end
end

function name = absoluteFolder(folder)
    listing = dir(folder);
    name = string(listing(1).folder);
end

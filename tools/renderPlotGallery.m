function report = renderPlotGallery(options)
    %renderPlotGallery - Render the help example of every patworks.plot function to a PNG
    %   REPORT = renderPlotGallery runs the "Example:" block of the help text
    %   of each function in +patworks/+plot, serially and with invisible
    %   figures, and exports the last figure it creates to
    %   artifacts/plot-gallery/<name>.png. REPORT is a table with one row per
    %   function (Name, Status, Seconds, Message), also saved as
    %   artifacts/plot-gallery/report.json.
    %
    %   An invisible figure lays out asynchronously: its first export can
    %   show legend boxes and margins measured before the fonts were known.
    %   A figure is therefore exported again every 0.2 s until three exports
    %   in a row are identical and 1.5 s have passed; the last one is kept.
    %   After 6 s the row gets a message instead (Status stays "rendered").
    %
    %   The images are for docs/methods/plot-gallery.md, which
    %   tools/methodCatalogue.py writes from the help text; it shows an
    %   image for every docs/figures/gallery/<name>.png that exists. Copy
    %   (and shrink) the PNGs there and rebuild the docs. CI runs this for a
    %   push whose commit message contains [gallery] and uploads the folder.
    %
    %   Options:
    %       Names      - functions to render (default: all with an example)
    %       Folder     - output folder (default artifacts/plot-gallery)
    %       Resolution - export resolution in dpi (default 72)
    %
    %   See also exportgraphics, renderVerificationGallery
    arguments
        options.Names (1,:) string = strings(1, 0)
        options.Folder {mustBeTextScalar} = ""
        options.Resolution (1,1) {mustBeNumeric, mustBePositive} = 72
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    restorePath = onCleanup(@() path(oldPath));
    addpath(root);
    folder = string(options.Folder);
    if strlength(folder) == 0
        folder = fullfile(root, "artifacts", "plot-gallery");
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    oldVisible = get(groot, 'DefaultFigureVisible');
    restoreVisible = onCleanup(@() set(groot, 'DefaultFigureVisible', oldVisible));
    set(groot, 'DefaultFigureVisible', 'off');
    serial = patworks.internal.serialExecutionScope(1); %#ok<NASGU>

    files = dir(fullfile(root, "+patworks", "+plot", "*.m"));
    names = string(erase({files.name}, ".m"));
    names = names(names ~= "Plot");
    if ~isempty(options.Names)
        names = intersect(names, options.Names, 'stable');
    end
    rows = cell(numel(names), 4);
    for k = 1:numel(names)
        file = fullfile(root, "+patworks", "+plot", names(k) + ".m");
        code = helpExample(file);
        started = tic;
        status = "rendered";
        message = "";
        before = findall(groot, 'Type', 'figure');
        try
            if strlength(code) == 0
                status = "no example";
            else
                runExample(code);
                created = setdiff(findall(groot, 'Type', 'figure'), before);
                if isempty(created)
                    status = "no figure";
                else
                    [~, newest] = max(arrayfun(@(f) f.Number, created));
                    settled = exportSettled(created(newest), ...
                        fullfile(folder, names(k) + ".png"), options.Resolution);
                    if ~settled
                        message = "Layout still changing at the last export";
                    end
                end
            end
        catch err
            status = "failed";
            message = string(err.identifier) + ": " + string(err.message);
        end
        leftover = setdiff(findall(groot, 'Type', 'figure'), before);
        if ~isempty(leftover)
            delete(leftover);
        end
        rows(k, :) = {names(k), status, toc(started), message};
        fprintf("%-22s %-10s %6.1f s %s\n", names(k), status, rows{k, 3}, message);
    end
    report = cell2table(rows, VariableNames=["Name", "Status", "Seconds", "Message"]);
    fid = fopen(fullfile(folder, "report.json"), 'w', 'n', 'UTF-8');
    closeFile = onCleanup(@() fclose(fid));
    fprintf(fid, "%s", jsonencode(report, PrettyPrint=true));
end

function settled = exportSettled(fig, file, resolution)
    % Export FIG to FILE until three exports in a row show the same pixels.
    settled = false;
    matches = 0;
    previous = [];
    drawnow;
    pause(0.3);
    started = tic;
    while toc(started) < 6
        drawnow;
        exportgraphics(fig, file, Resolution=resolution);
        image = imread(file);
        if isequal(image, previous)
            matches = matches + 1;
        else
            matches = 0;
        end
        if matches >= 2 && toc(started) >= 1.5
            settled = true;
            return
        end
        previous = image;
        pause(0.2);
    end
end

function code = helpExample(file)
    % The indented lines after "Example:" in the leading help block.
    lines = splitlines(string(fileread(file)));
    trimmed = strtrim(lines);
    first = find(startsWith(trimmed, "%"), 1);
    last = first - 1 + find(~startsWith(trimmed(first:end), "%"), 1) - 1;
    if isempty(last)
        last = numel(lines);
    end
    block = extractAfter(trimmed(first:last), 1);    % without the %
    start = find(strtrim(block) == "Example:", 1);
    code = "";
    if isempty(start)
        return
    end
    body = strings(0, 1);
    for k = start + 1:numel(block)
        line = block(k);
        if strlength(strtrim(line)) == 0
            if ~isempty(body)
                break
            end
            continue
        end
        if ~startsWith(line, "       ")       % less indented: the next section
            break
        end
        body(end+1, 1) = extractAfter(line, 7); %#ok<AGROW>
    end
    code = strjoin(body, newline);
end

function runExample(zzCode)
    % A function workspace of its own, so examples cannot see each other.
    evalc(char(zzCode));
end

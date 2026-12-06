classdef Report < handle
    %Report - Build a report from text, tables, figures and metrics, then save it
    %   R = patworks.report.Report(TITLE) starts an empty report. Add content
    %   section by section with addSection, addText, addTable, addFigure,
    %   addMetrics and addKeyValue, then write it with save: one
    %   self-contained HTML file, a folder with HTML, CSV evidence and PNG
    %   figures, JSON, Markdown or PDF. Use it to build your own report;
    %   patworks.report.calibration and patworks.report.classification build
    %   a complete one for a fitted model in one call.
    %
    %   Report is a handle class, unlike the PATworks estimators: it is a
    %   document under construction, and every add method appends to it in
    %   place (r.addText("...") needs no reassignment). It holds captured
    %   PNG images, so copies would also waste memory.
    %
    %   Options (constructor):
    %       Subtitle   - muted line under the title (default "")
    %       Author     - author shown in the header (default "", not shown)
    %       Resolution - dpi at which addFigure captures figures (default
    %                    150). In the HTML a figure is shown at the width
    %                    it has at 150 dpi whatever this value (never wider
    %                    than the page or its Width): a lower value gives a
    %                    smaller file and a softer image of the same size
    %
    %   Properties:
    %       Title, Subtitle, Author - header texts (settable)
    %       Created    - creation time (UTC datetime)
    %       Sections   - struct array: Title, Level and Blocks (cell of the
    %                    added content, in order)
    %       Provenance - struct written to the JSON summary (settable)
    %       NotShown   - table of the items addNotShown replaced by a note:
    %                    Section, Item, Identifier, Reason, Expected
    %
    %   Methods:
    %       addSection(R,TITLE,LEVEL) - start a section (LEVEL 1, or 2 for a
    %                                   subsection)
    %       addText(R,TEXT)           - paragraphs, **bold**, `code` and
    %                                   "- " bullet lists; Style="note"
    %                                   renders it as a muted reading hint
    %       addTable(R,T)             - a table; Caption, MaxRows (rows shown
    %                                   in HTML/PDF, default 50; the CSV
    %                                   evidence always holds all rows)
    %       addFigure(R,H)            - a patworks.plot.Plot (its Data table
    %                                   is kept as CSV evidence) or a figure
    %                                   handle; Caption, Width (the most
    %                                   the figure may take, in percent of
    %                                   the page, default 100), Close (close
    %                                   the figure once captured, default
    %                                   false). The PNG is captured once, at
    %                                   add time: later changes to the
    %                                   figure never reach the report
    %       addMetrics(R,M)           - a compact card of metrics from a
    %                                   struct (one tile per field) or a
    %                                   table (one row per set); Caption,
    %                                   Labels (display names of the fields)
    %       addKeyValue(R,NAMES,VALUES) - a two-column list; Caption
    %       addNotShown(R,ITEM,REASON) - one muted line "Not shown (ITEM):
    %                                   REASON" for content that is missing,
    %                                   recorded in NotShown; Identifier,
    %                                   Expected (false marks a defect)
    %       FILES = save(R,TARGET)    - write the report (see below)
    %       S = toStruct(R)           - the JSON summary as a struct
    %
    %   save(R,TARGET) writes:
    %       "report.html"  - one self-contained HTML file: images embedded as
    %                        base64 PNG, CSS inline, table of contents, CSV
    %                        evidence as embedded download links
    %       "out/folder"   - (no extension) index.html, report.json,
    %                        figures/*.png and evidence/*.csv
    %       ".json", ".md", ".pdf" - that format (Markdown with PNGs next to it)
    %   Options of save:
    %       Format     - subset of ["html","pdf","json","md"] (default: the
    %                    extension of TARGET, or ["html","json"] for a folder);
    %                    extra formats go next to TARGET with the same name
    %       Resolution - not used for figures any more: they are captured at
    %                    addFigure, at the Resolution given to the
    %                    constructor (default 150); kept for compatibility
    %       Overwrite  - replace existing files (default false: error
    %                    patworks:report:Exists; a folder must be new or
    %                    empty). A folder is replaced as a whole: the new
    %                    report is written to a temporary folder next to it
    %                    and swapped in, so no file of an older report
    %                    (figures, evidence) is left behind. Files are
    %                    written to a temporary name and then moved, so an
    %                    error never leaves a truncated file.
    %       PDFMode    - "auto" (default): full PDF with MATLAB Report
    %                    Generator when it is installed and licensed, else a
    %                    figures-and-tables PDF that says so on its first
    %                    page; "full" or "figures" force one
    %   FILES is a struct with HTMLFile, JSONFile, MarkdownFile, PDFFile,
    %   PDFMode, Folder, FigureFiles and EvidenceFiles ("" when not written).
    %
    %   Notes:
    %       Numbers that are not finite (NaN) are written as an en dash "–"
    %       with the line "– = not available" under the table or card; the
    %       CSV evidence and the JSON summary keep the values.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       r = patworks.report.Report("Beer extract", Author="QC lab");
    %       r.addSection("Prediction");
    %       r.addText("Test-set predictions of **original extract**.");
    %       h = patworks.plot.predicted(model, cal, d.role("test"), Visible="off");
    %       r.addFigure(h, Caption="Predicted against reference", Width=60, Close=true);
    %       r.addMetrics(h.Info.Metrics, Caption="Errors per set");
    %       files = r.save(fullfile(tempname, "beer.html"));
    %       disp(files.HTMLFile)
    %
    %   See also patworks.report.calibration, patworks.report.classification,
    %       patworks.plot.Plot, patworks.validation.writeValidationReport

    properties
        Title (1,1) string = "PATworks report"
        Subtitle (1,1) string = ""
        Author (1,1) string = ""
        Provenance (1,1) struct = struct()
    end

    properties (SetAccess = private)
        Created (1,1) datetime = datetime(2000, 1, 1, TimeZone="UTC")
        Sections struct = struct('Title', {}, 'Level', {}, 'Blocks', {})
        NotShown table = table(strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...
            false(0, 1), 'VariableNames', {'Section', 'Item', 'Identifier', 'Reason', 'Expected'})
    end

    properties (SetAccess = private, Hidden)
        Resolution (1,1) double = 150
    end

    methods
        function obj = Report(titleText, options)
            arguments
                titleText (1,1) string = "PATworks report"
                options.Subtitle (1,1) string = ""
                options.Author (1,1) string = ""
                options.Resolution (1,1) double {mustBePositive} = 150
            end
            if ismissing(titleText)
                titleText = "PATworks report";
            end
            obj.Title = titleText;
            if ~ismissing(options.Subtitle)
                obj.Subtitle = options.Subtitle;
            end
            if ~ismissing(options.Author)
                obj.Author = options.Author;
            end
            obj.Resolution = options.Resolution;
            obj.Created = datetime('now', TimeZone="UTC");
        end

        function addSection(obj, titleText, level)
            %addSection - Start a new section (LEVEL 1) or subsection (LEVEL 2)
            arguments
                obj (1,1) patworks.report.Report
                titleText (1,1) string
                level (1,1) double {mustBeMember(level, [1 2])} = 1
            end
            obj.Sections(end+1) = struct('Title', titleText, 'Level', level, 'Blocks', {{}});
        end

        function addText(obj, content, options)
            %addText - Add paragraphs, **bold**, `code` and "- " bullet lists
            %   addText(R,TEXT,Style="note") renders a muted reading hint.
            arguments
                obj (1,1) patworks.report.Report
                content string
                options.Style (1,1) string {mustBeMember(options.Style, ["normal","note"])} = "normal"
            end
            block = emptyBlock("text");
            content(ismissing(content)) = "";   % a missing string would blank the whole text
            block.Text = strjoin(reshape(content, 1, []), newline);
            block.Style = options.Style;
            obj.appendBlock(block);
        end

        function addTable(obj, tbl, options)
            %addTable - Add a table (Caption; MaxRows shown, all rows in the CSV)
            arguments
                obj (1,1) patworks.report.Report
                tbl table
                options.Caption (1,1) string = ""
                options.MaxRows (1,1) double {mustBeInteger, mustBePositive} = 50
            end
            block = emptyBlock("table");
            block.Table = tbl;
            block.Caption = options.Caption;
            block.MaxRows = options.MaxRows;
            obj.appendBlock(block);
        end

        function addFigure(obj, source, options)
            %addFigure - Add a patworks.plot.Plot or a figure handle as a PNG image
            %   The image is captured now at the report's Resolution and is
            %   what save writes: editing or reusing the figure afterwards
            %   does not change the report. A Plot's Data table is kept as
            %   CSV evidence. Close=true closes the figure after capture (a
            %   Plot only closes a figure it created).
            arguments
                obj (1,1) patworks.report.Report
                source
                options.Caption (1,1) string = ""
                options.Width (1,1) double {mustBeInRange(options.Width, 1, 100)} = 100
                options.Close (1,1) logical = false
            end
            block = emptyBlock("figure");
            block.Caption = options.Caption;
            block.Width = options.Width;
            if isa(source, 'patworks.plot.Plot') && isscalar(source)
                block.Data = source.Data;
                block.Target = source;
            elseif isscalar(source) && (isgraphics(source, 'figure') || isgraphics(source, 'axes'))
                block.Target = source;
            else
                error('patworks:report:Figure', ...
                    'addFigure takes one patworks.plot.Plot or one figure or axes handle.');
            end
            block.PNG = capturePNG(block.Target, obj.Resolution);
            block.CaptureResolution = obj.Resolution;
            if options.Close
                closeTarget(block.Target);
            end
            block.Target = [];   % never re-exported: save uses the PNG above
            obj.appendBlock(block);
        end

        function addMetrics(obj, values, options)
            %addMetrics - Add a compact metrics card from a struct or a table
            %   Labels gives display names for the struct fields (default:
            %   the field names, with R2 shown as R²).
            arguments
                obj (1,1) patworks.report.Report
                values {mustBeA(values, ["struct", "table"])}
                options.Caption (1,1) string = ""
                options.Labels string = strings(0, 1)
            end
            block = emptyBlock("metrics");
            if isstruct(values)
                if ~isscalar(values)
                    error('patworks:report:Metrics', 'Supply one struct (one field per metric) or a table.');
                end
                names = string(fieldnames(values));
                labels = displayLabels(names);
                if ~isempty(options.Labels)
                    if numel(options.Labels) ~= numel(names)
                        error('patworks:report:Metrics', 'Labels needs one entry per field (%d).', numel(names));
                    end
                    labels = reshape(options.Labels, [], 1);
                end
                block.Values = values;
                block.Names = labels;
            else
                block.Table = values;
            end
            block.Caption = options.Caption;
            obj.appendBlock(block);
        end

        function addKeyValue(obj, names, values, options)
            %addKeyValue - Add a two-column list of names and values (Caption)
            arguments
                obj (1,1) patworks.report.Report
                names string
                values
                options.Caption (1,1) string = ""
            end
            if ischar(values)
                values = string(values);   % one text value, not one per character
            end
            if ~isstring(values)
                if iscell(values)
                    values = string(cellfun(@valueText, values, 'UniformOutput', false));
                else
                    values = string(arrayfun(@valueText, values, 'UniformOutput', false));
                end
            end
            if numel(names) ~= numel(values)
                error('patworks:report:KeyValue', 'Supply one value per name (%d).', numel(names));
            end
            names(ismissing(names)) = "";
            values(ismissing(values)) = "–";   % no value: an en dash, never "<missing>"
            block = emptyBlock("keyvalue");
            block.Names = reshape(names, [], 1);
            block.ValueText = reshape(values, [], 1);
            block.Caption = options.Caption;
            obj.appendBlock(block);
        end

        function addNotShown(obj, item, reason, options)
            %addNotShown - Say in one muted line why content is missing, and record it
            %   addNotShown(R,ITEM,REASON) adds "Not shown (ITEM): REASON"
            %   as a note and appends a row to R.NotShown (Section, Item,
            %   Identifier, Reason, Expected). Several items (string
            %   arrays of equal size) become one note with a bullet each.
            %   Identifier is the identifier of the error that caused it
            %   (default ""); Expected=false marks an item that failed for
            %   a reason other than "does not apply to this model or data".
            arguments
                obj (1,1) patworks.report.Report
                item string
                reason string
                options.Identifier string = ""
                options.Expected logical = true
            end
            item = reshape(item, [], 1);
            reason = reshape(reason, [], 1);
            numItems = numel(item);
            identifier = reshape(options.Identifier, [], 1);
            expected = reshape(options.Expected, [], 1);
            if isscalar(identifier)
                identifier = repmat(identifier, numItems, 1);
            end
            if isscalar(expected)
                expected = repmat(expected, numItems, 1);
            end
            if numel(reason) ~= numItems || numel(identifier) ~= numItems || numel(expected) ~= numItems
                error('patworks:report:NotShown', ...
                    'Supply one reason (and one Identifier and Expected, or a scalar) per item (%d).', numItems);
            end
            if numItems == 0
                return
            end
            item(ismissing(item)) = "";
            reason(ismissing(reason)) = "";
            identifier(ismissing(identifier)) = "";
            if numItems == 1
                obj.addText("Not shown (" + item + "): " + reason, Style="note");
            else
                obj.addText(["Not shown:"; ""; "- " + item + ": " + reason], Style="note");
            end
            sectionTitle = repmat(obj.Sections(end).Title, numItems, 1);
            obj.NotShown = [obj.NotShown; table(sectionTitle, item, identifier, reason, expected, ...
                'VariableNames', {'Section', 'Item', 'Identifier', 'Reason', 'Expected'})];
        end

        function files = save(obj, target, options)
            %save - Write the report as HTML, a folder, JSON, Markdown or PDF
            %   FILES = save(R,TARGET,Format=F,Resolution=DPI,Overwrite=TF,
            %   PDFMode=M); see the class help for the layout of each target.
            arguments
                obj (1,1) patworks.report.Report
                target (1,1) string
                options.Format string {mustBeMember(options.Format, ["html","pdf","json","md"])} = strings(1, 0)
                options.Resolution (1,1) double {mustBePositive} = 150
                options.Overwrite (1,1) logical = false
                options.PDFMode (1,1) string {mustBeMember(options.PDFMode, ["auto","full","figures"])} = "auto"
            end
            if strlength(target) == 0
                error('patworks:report:Target', 'Supply an output file or folder.');
            end
            [folder, baseName, extension] = fileparts(target);
            extension = lower(extension);
            isFolderTarget = extension == "";
            formats = reshape(options.Format, 1, []);
            if isempty(formats)
                if isFolderTarget
                    formats = ["html", "json"];
                else
                    formats = formatOf(extension);
                end
            end
            formats = unique(formats, 'stable');
            if ~isFolderTarget
                formatOf(extension);   % validates the extension
            end
            if any(formats == "pdf") && options.PDFMode == "full" && ~hasReportGenerator()
                error('patworks:report:NoReportGenerator', ...
                    'PDFMode="full" needs MATLAB Report Generator; use "auto" or "figures".');
            end
            assets = prepareAssets(obj, options.Resolution);
            settings = struct('Formats', formats, 'PDFMode', options.PDFMode);

            if isFolderTarget
                if isfile(target)
                    error('patworks:report:Exists', 'A file named %s exists; choose a folder name.', target);
                end
                isNew = ~isfolder(target);
                if ~isNew
                    listing = dir(target);
                    isNew = isempty(setdiff({listing.name}, {'.', '..'}));
                end
                if ~isNew && ~options.Overwrite
                    error('patworks:report:Exists', ...
                        'Folder %s is not empty; choose a new folder or set Overwrite=true.', target);
                end
                if isNew
                    % Stage and publish atomically, like the validation writers.
                    files = patworks.validation.internal.writeReportFolder(target, ...
                        @(stage, published) writeFolder(obj, stage, published, assets, settings));
                else
                    files = replaceFolder(obj, target, assets, settings);
                end
            else
                files = writeFiles(obj, folder, baseName, extension, assets, settings, options.Overwrite);
            end
        end

        function s = toStruct(obj)
            %toStruct - The JSON summary (title, sections' metrics and key values, NotShown, provenance)
            s = summaryStruct(obj, {});
        end
    end

    methods (Access = private)
        function appendBlock(obj, block)
            if isempty(obj.Sections)
                error('patworks:report:NoSection', 'Call addSection before adding content.');
            end
            obj.Sections(end).Blocks{end+1} = block;
        end
    end
end

% ---------------------------------------------------------------------------
% Blocks and capture

function block = emptyBlock(kind)
    % One uniform struct per piece of content; unused fields stay empty.
    block = struct('Kind', kind, 'Text', "", 'Style', "normal", 'Caption', "", ...
        'Table', table(), 'MaxRows', 50, 'Data', table(), 'Target', [], 'PNG', uint8([]), ...
        'CaptureResolution', 150, 'Width', 100, 'Values', struct(), 'Names', strings(0, 1), ...
        'ValueText', strings(0, 1));
end

function bytes = capturePNG(target, resolution)
    % Export a Plot, figure or axes to PNG bytes through a temporary file.
    file = string(tempname) + ".png";
    cleanup = onCleanup(@() deleteFile(file));
    if isa(target, 'patworks.plot.Plot')
        target.save(file, Resolution=resolution);
    else
        exportgraphics(target, file, Resolution=resolution);
    end
    bytes = readBytes(file);
    clear cleanup
end

function closeTarget(target)
    if isa(target, 'patworks.plot.Plot')
        target.close();
    elseif isgraphics(target, 'figure')
        close(target);
    elseif isgraphics(target, 'axes')
        close(ancestor(target, 'figure'));
    end
end

function assets = prepareAssets(obj, resolution)
    % Number every figure and table and produce its PNG and CSV bytes once,
    % shared by all output formats. assets{s}{b} matches Sections(s).Blocks{b}.
    assets = cell(1, numel(obj.Sections));
    figureCount = 0;
    tableCount = 0;
    for s = 1:numel(obj.Sections)
        blocks = obj.Sections(s).Blocks;
        assets{s} = cell(1, numel(blocks));
        for b = 1:numel(blocks)
            block = blocks{b};
            asset = struct('Image', "", 'PNG', uint8([]), 'Resolution', resolution, ...
                'DataFile', "", 'CSV', uint8([]));
            switch block.Kind
                case "figure"
                    figureCount = figureCount + 1;
                    asset.Image = sprintf("figure-%02d.png", figureCount);
                    asset.PNG = block.PNG;   % captured at addFigure, never re-exported
                    asset.Resolution = block.CaptureResolution;
                    if ~isempty(block.Data) && width(block.Data) > 0
                        asset.CSV = csvBytes(block.Data);
                        if ~isempty(asset.CSV)
                            asset.DataFile = sprintf("figure-%02d-data.csv", figureCount);
                        end
                    end
                case {"table", "metrics"}
                    if block.Kind == "metrics" && width(block.Table) == 0
                        assets{s}{b} = asset;
                        continue
                    end
                    tableCount = tableCount + 1;
                    asset.CSV = csvBytes(block.Table);
                    if ~isempty(asset.CSV)
                        asset.DataFile = sprintf("table-%02d.csv", tableCount);
                    end
            end
            assets{s}{b} = asset;
        end
    end
end

% ---------------------------------------------------------------------------
% Writers

function files = emptyFiles()
    files = struct('Folder', "", 'HTMLFile', "", 'JSONFile', "", 'MarkdownFile', "", ...
        'PDFFile', "", 'PDFMode', "", 'FigureFiles', strings(0, 1), 'EvidenceFiles', strings(0, 1));
end

function files = writeFolder(obj, stage, published, assets, settings)
    % Folder layout: index.html, report.json, index.md, report.pdf,
    % figures/figure-NN.png and evidence/*.csv. Writes into STAGE and
    % returns the paths under PUBLISHED (the final folder).
    files = emptyFiles();
    files.Folder = published;
    makeFolder(fullfile(stage, "figures"));
    makeFolder(fullfile(stage, "evidence"));
    links = cell(size(assets));
    for s = 1:numel(assets)
        links{s} = cell(size(assets{s}));
        for b = 1:numel(assets{s})
            asset = assets{s}{b};
            link = struct('Image', "", 'DataFile', "");
            if strlength(asset.Image) > 0
                writeBytes(fullfile(stage, "figures", asset.Image), asset.PNG);
                link.Image = "figures/" + asset.Image;
                files.FigureFiles(end+1, 1) = fullfile(published, "figures", asset.Image);
            end
            if strlength(asset.DataFile) > 0
                writeBytes(fullfile(stage, "evidence", asset.DataFile), asset.CSV);
                link.DataFile = "evidence/" + asset.DataFile;
                files.EvidenceFiles(end+1, 1) = fullfile(published, "evidence", asset.DataFile);
            end
            links{s}{b} = link;
        end
    end
    if any(settings.Formats == "html")
        writeText(fullfile(stage, "index.html"), renderHTML(obj, assets, links));
        files.HTMLFile = fullfile(published, "index.html");
    end
    if any(settings.Formats == "json")
        writeText(fullfile(stage, "report.json"), summaryJSON(obj, links));
        files.JSONFile = fullfile(published, "report.json");
    end
    if any(settings.Formats == "md")
        writeText(fullfile(stage, "index.md"), renderMarkdown(obj, links));
        files.MarkdownFile = fullfile(published, "index.md");
    end
    if any(settings.Formats == "pdf")
        files.PDFMode = writePDF(obj, fullfile(stage, "report.pdf"), assets, settings.PDFMode);
        files.PDFFile = fullfile(published, "report.pdf");
    end
end

function files = replaceFolder(obj, target, assets, settings)
    % Overwrite a non-empty folder: write the whole report into a stage
    % folder next to it, move the old folder aside, move the stage in and
    % delete the old folder. On failure the old folder is put back.
    listing = dir(target);
    absolute = string(listing(1).folder);
    parent = fileparts(absolute);
    stage = string(tempname(parent));
    makeFolder(stage);
    discard = onCleanup(@() removeFolderIfPresent(stage));
    files = writeFolder(obj, stage, absolute, assets, settings);
    backup = string(tempname(parent));
    moveOrFail(absolute, backup);
    try
        moveOrFail(stage, absolute);
    catch problem
        moveOrFail(backup, absolute);
        rethrow(problem);
    end
    removeFolderIfPresent(backup);
    clear discard
end

function moveOrFail(source, destination)
    [ok, message] = movefile(source, destination);
    if ~ok
        error('patworks:report:Write', 'Cannot move %s to %s: %s', source, destination, message);
    end
end

function removeFolderIfPresent(folder)
    if isfolder(folder)
        rmdir(folder, 's');
    end
end

function files = writeFiles(obj, folder, baseName, extension, assets, settings, overwrite)
    % File target: every format next to TARGET with the same name; the HTML
    % is self-contained and Markdown gets its PNGs next to it.
    if strlength(folder) == 0
        folder = string(pwd);
    end
    files = emptyFiles();
    files.Folder = folder;
    targets = struct('html', fullfile(folder, baseName + ".html"), 'json', fullfile(folder, baseName + ".json"), ...
        'md', fullfile(folder, baseName + ".md"), 'pdf', fullfile(folder, baseName + ".pdf"));
    if extension == ".htm"
        targets.html = fullfile(folder, baseName + extension);
    end
    planned = strings(0, 1);
    for fmt = settings.Formats
        planned(end+1, 1) = targets.(fmt); %#ok<AGROW>
    end
    markdownLinks = cell(size(assets));
    for s = 1:numel(assets)
        markdownLinks{s} = cell(size(assets{s}));
        for b = 1:numel(assets{s})
            link = struct('Image', "", 'DataFile', "");
            if strlength(assets{s}{b}.Image) > 0
                link.Image = baseName + "-" + assets{s}{b}.Image;
                if any(settings.Formats == "md")
                    planned(end+1, 1) = fullfile(folder, link.Image); %#ok<AGROW>
                end
            end
            markdownLinks{s}{b} = link;
        end
    end
    existing = planned(isfile(planned) | isfolder(planned));
    if ~isempty(existing) && ~overwrite
        error('patworks:report:Exists', '%s exists; choose another name or set Overwrite=true.', existing(1));
    end
    makeFolder(folder);
    if any(settings.Formats == "html")
        writeText(targets.html, renderHTML(obj, assets, {}));
        files.HTMLFile = targets.html;
    end
    if any(settings.Formats == "json")
        writeText(targets.json, summaryJSON(obj, {}));
        files.JSONFile = targets.json;
    end
    if any(settings.Formats == "md")
        for s = 1:numel(assets)
            for b = 1:numel(assets{s})
                if strlength(markdownLinks{s}{b}.Image) > 0
                    file = fullfile(folder, markdownLinks{s}{b}.Image);
                    writeBytes(file, assets{s}{b}.PNG);
                    files.FigureFiles(end+1, 1) = file;
                end
            end
        end
        writeText(targets.md, renderMarkdown(obj, markdownLinks));
        files.MarkdownFile = targets.md;
    end
    if any(settings.Formats == "pdf")
        if isfile(targets.pdf)
            delete(targets.pdf);   % exportgraphics appends to an existing PDF
        end
        files.PDFMode = writePDF(obj, targets.pdf, assets, settings.PDFMode);
        files.PDFFile = targets.pdf;
    end
end

% ---------------------------------------------------------------------------
% HTML

function html = renderHTML(obj, assets, links)
    % LINKS empty: self-contained (base64 images, CSV as data: links);
    % otherwise relative links to figures/ and evidence/.
    embedded = isempty(links);
    esc = @patworks.validation.internal.escapeHTML;
    html = ["<!doctype html>"; "<html lang=""en""><head><meta charset=""utf-8"">"; ...
        "<meta name=""viewport"" content=""width=device-width, initial-scale=1"">"; ...
        "<title>" + esc(obj.Title) + "</title>"; ...
        patworks.validation.internal.reportStyle(); extraStyle(); "</head><body>"; ...
        "<header><h1>" + esc(obj.Title) + "</h1>"];
    if strlength(obj.Subtitle) > 0
        html(end+1) = "<p class=""pw-subtitle"">" + esc(obj.Subtitle) + "</p>";
    end
    meta = "Created " + createdText(obj);
    if strlength(obj.Author) > 0
        meta = esc(obj.Author) + "  ·  " + meta;
    end
    html(end+1) = "<p class=""pw-meta"">" + meta + "</p></header>";

    html(end+1) = "<nav class=""pw-toc""><h2>Contents</h2><ol>";
    for s = 1:numel(obj.Sections)
        html(end+1) = "<li class=""pw-level-" + obj.Sections(s).Level + """><a href=""#section-" + s + ...
            """>" + esc(obj.Sections(s).Title) + "</a></li>"; %#ok<AGROW>
    end
    html(end+1) = "</ol></nav>";

    for s = 1:numel(obj.Sections)
        section = obj.Sections(s);
        tag = "h" + (section.Level + 1);
        html(end+1) = "<section id=""section-" + s + """><" + tag + ">" + esc(section.Title) + ...
            "</" + tag + ">"; %#ok<AGROW>
        for b = 1:numel(section.Blocks)
            block = section.Blocks{b};
            asset = assets{s}{b};
            if embedded
                imageSource = "";
                if block.Kind == "figure"
                    imageSource = "data:image/png;base64," + base64(asset.PNG);
                end
                dataLink = "";
                if strlength(asset.DataFile) > 0
                    dataLink = "data:text/csv;base64," + base64(asset.CSV);
                end
            else
                imageSource = links{s}{b}.Image;
                dataLink = links{s}{b}.DataFile;
            end
            html = [html; blockHTML(block, imageSource, dataLink, asset.DataFile)]; %#ok<AGROW>
        end
        html(end+1) = "</section>"; %#ok<AGROW>
    end
    html(end+1) = "<footer class=""pw-meta"">Generated by PATworks " + ...
        esc(patworks.report.internal.toolboxVersion()) + " in MATLAB " + esc(string(version)) + ...
        ".</footer></body></html>";
end

function html = blockHTML(block, imageSource, dataLink, dataName)
    esc = @patworks.validation.internal.escapeHTML;
    html = strings(0, 1);
    switch block.Kind
        case "text"
            html = textHTML(block.Text, block.Style);
        case "table"
            html = tableHTML(block.Table, block.MaxRows, "");
            html = [captionHTML(block.Caption); html; gapNoteHTML(hasGap(block.Table, block.MaxRows)); ...
                evidenceHTML(dataLink, dataName, height(block.Table), block.MaxRows)];
        case "figure"
            alt = block.Caption;
            if strlength(alt) == 0
                alt = "Figure";
            end
            html = "<figure style=""max-width:" + block.Width + "%""><img src=""" + imageSource + ...
                """ alt=""" + esc(alt) + """" + displayWidth(block) + ">";
            caption = esc(block.Caption);
            if strlength(dataLink) > 0
                caption = caption + " <a class=""pw-data"" href=""" + dataLink + """ download=""" + ...
                    dataName + """>Plotted data (CSV)</a>";
            end
            html = html + "<figcaption>" + caption + "</figcaption></figure>";
        case "metrics"
            html = captionHTML(block.Caption);
            if width(block.Table) > 0
                html = [html; tableHTML(block.Table, height(block.Table), "pw-metrics"); ...
                    gapNoteHTML(hasGap(block.Table, height(block.Table))); ...
                    evidenceHTML(dataLink, dataName, 0, 1)];
            else
                names = string(fieldnames(block.Values));
                cards = "<div class=""pw-cards"">";
                for k = 1:numel(names)
                    cards = cards + "<div class=""pw-card""><div class=""pw-name"">" + esc(block.Names(k)) + ...
                        "</div><div class=""pw-value"">" + esc(valueText(block.Values.(names(k)))) + "</div></div>";
                end
                html = [html; cards + "</div>"; gapNoteHTML(hasGap(block.Values, 1))];
            end
        case "keyvalue"
            rows = "<tr><th>" + esc(block.Names) + "</th><td>" + esc(block.ValueText) + "</td></tr>";
            html = [captionHTML(block.Caption); "<table class=""pw-kv""><tbody>"; rows; "</tbody></table>"];
    end
end

function attribute = displayWidth(block)
    % The width attribute of a figure's image: the width it has at 150 dpi
    % (the default capture resolution), in CSS pixels. A figure then takes
    % the same place on the page whatever resolution it was captured at: a
    % low-resolution capture is not shown as a small image in a wide frame,
    % and a high-resolution one stays sharp instead of growing. The style
    % sheet keeps the image within its frame (max-width:100%; height:auto).
    attribute = "";
    png = reshape(block.PNG, 1, []);
    resolution = block.CaptureResolution;
    if numel(png) < 24 || ~isequal(png(13:16), uint8('IHDR')) || isempty(resolution) || ...
            ~isfinite(resolution) || resolution <= 0
        return
    end
    % The PNG header holds the width in pixels as a big-endian integer.
    pixels = double(png(17:20)) * [16777216; 65536; 256; 1];
    attribute = " width=""" + max(1, round(pixels * 150 / resolution)) + """";
end

function html = captionHTML(caption)
    html = strings(0, 1);
    if strlength(caption) > 0
        html = "<p class=""pw-caption"">" + patworks.validation.internal.escapeHTML(caption) + "</p>";
    end
end

function tf = hasGap(source, maxRows)
    % True when a shown number of the table (first MAXROWS rows) or of the
    % metrics struct is NaN, or a shown categorical, datetime or duration
    % is missing: it is written as "–" and explained once.
    tf = false;
    if istable(source)
        shown = min(height(source), maxRows);
        for c = 1:width(source)
            column = source.(c);
            if isnumeric(column) && ~isempty(column) && ismatrix(column)
                part = double(column(1:shown, :));
                if any(isnan(part), 'all')
                    tf = true;
                    return
                end
            elseif (iscategorical(column) || isdatetime(column) || isduration(column)) && ismatrix(column)
                if any(ismissing(column(1:shown, :)), 'all')
                    tf = true;
                    return
                end
            end
        end
    elseif isstruct(source) && isscalar(source)
        names = fieldnames(source);
        for k = 1:numel(names)
            current = source.(names{k});
            if isnumeric(current) && any(isnan(double(current)), 'all')
                tf = true;
                return
            end
        end
    end
end

function content = gapText()
    content = "– = not available (too few values, or not defined here).";
end

function html = gapNoteHTML(show)
    html = strings(0, 1);
    if show
        html = "<p class=""pw-meta"">" + patworks.validation.internal.escapeHTML(gapText()) + "</p>";
    end
end

function html = evidenceHTML(link, name, numRows, maxRows)
    html = strings(0, 1);
    note = "";
    if numRows > maxRows
        note = "Showing " + maxRows + " of " + numRows + " rows. ";
    end
    if strlength(link) > 0
        html = "<p class=""pw-meta"">" + note + "<a class=""pw-data"" href=""" + link + ...
            """ download=""" + name + """>All rows (CSV)</a></p>";
    elseif strlength(note) > 0
        html = "<p class=""pw-meta"">" + note + "</p>";
    end
end

function html = textHTML(content, style)
    % Markdown-light: blank lines separate paragraphs; "- " or "* " lines
    % form bullet lists; **bold** and `code` inline.
    rawLines = splitlines(string(content));
    html = strings(0, 1);
    paragraph = strings(0, 1);
    items = strings(0, 1);
    className = "";
    if style == "note"
        className = " class=""pw-note""";
    end
    for k = 1:numel(rawLines) + 1
        if k <= numel(rawLines)
            current = rawLines(k);
        else
            current = "";
        end
        bullet = regexp(current, '^\s*[-*]\s+(.*)$', 'tokens', 'once');
        if ~isempty(bullet)
            html = flushParagraph(html, paragraph, className);
            paragraph = strings(0, 1);
            items(end+1, 1) = string(bullet{1}); %#ok<AGROW>
            continue
        end
        if ~isempty(items)
            html(end+1, 1) = "<ul" + className + ">" + strjoin(reshape("<li>" + inlineHTML(items) + "</li>", 1, []), "") + "</ul>"; %#ok<AGROW>
            items = strings(0, 1);
        end
        if strlength(strtrim(current)) == 0
            html = flushParagraph(html, paragraph, className);
            paragraph = strings(0, 1);
        else
            paragraph(end+1, 1) = strtrim(current); %#ok<AGROW>
        end
    end
end

function html = flushParagraph(html, paragraph, className)
    if ~isempty(paragraph)
        html(end+1, 1) = "<p" + className + ">" + inlineHTML(strjoin(reshape(paragraph, 1, []), " ")) + "</p>";
    end
end

function content = inlineHTML(content)
    content = patworks.validation.internal.escapeHTML(content);
    content = regexprep(content, '`([^`]+)`', '<code>$1</code>');
    content = regexprep(content, '\*\*(.+?)\*\*', '<strong>$1</strong>');
end

function html = tableHTML(tbl, maxRows, className)
    esc = @patworks.validation.internal.escapeHTML;
    names = string(tbl.Properties.VariableNames);
    attribute = "";
    if strlength(className) > 0
        attribute = " class=""" + className + """";
    end
    html = ["<div class=""scroll""><table" + attribute + "><thead><tr>" + ...
        strjoin("<th>" + esc(names) + "</th>", "") + "</tr></thead><tbody>"];
    cells = tableCells(tbl, maxRows);
    for r = 1:size(cells, 1)
        html(end+1, 1) = "<tr>" + strjoin("<td>" + esc(cells(r, :)) + "</td>", "") + "</tr>"; %#ok<AGROW>
    end
    html(end+1, 1) = "</tbody></table></div>";
end

function cells = tableCells(tbl, maxRows)
    % Text of the first MAXROWS rows, one column per table variable.
    n = min(height(tbl), maxRows);
    cells = strings(n, width(tbl));
    for c = 1:width(tbl)
        column = tbl.(c);
        for r = 1:n
            cells(r, c) = valueText(column(r, :));
        end
    end
end

function css = extraStyle()
    % Additions to the shared report stylesheet: system font, header,
    % contents, metric cards, key-value lists and muted notes.
    css = strjoin([ ...
        "<style>", ...
        "body{font-family:system-ui,-apple-system,'Segoe UI',Helvetica,Arial,sans-serif;overflow-wrap:anywhere}", ...
        "td,th{overflow-wrap:normal}table.pw-kv td,table.pw-kv th{overflow-wrap:anywhere}", ...
        "table.pw-kv{max-width:100%}.pw-card{max-width:100%}", ...
        "h1,h2,h3{text-align:left}", ...
        "h3{font-size:1.05rem;margin:1.3rem 0 .5rem;color:var(--pw-ink)}", ...
        ".pw-subtitle{color:var(--pw-muted);font-size:1.08rem;margin:.2rem 0 .3rem}", ...
        ".pw-meta,.pw-caption{color:var(--pw-muted);font-size:.9rem}", ...
        ".pw-note{color:var(--pw-muted);font-style:italic}", ...
        "nav.pw-toc{background:var(--pw-card);border:1px solid var(--pw-border);border-radius:6px;padding:.4rem 1.2rem;margin:1rem 0 1.5rem}", ...
        "nav.pw-toc h2{font-size:1rem;margin:.5rem 0;color:var(--pw-ink)}", ...
        "nav.pw-toc ol{margin:.2rem 0 .6rem;padding-left:1.4rem}nav.pw-toc li.pw-level-2{margin-left:1.2rem;list-style:circle}", ...
        ".pw-cards{display:flex;flex-wrap:wrap;gap:.6rem;margin:.6rem 0 1rem}", ...
        ".pw-card{background:var(--pw-card);border:1px solid var(--pw-border);border-radius:6px;padding:.45rem .8rem;min-width:7rem}", ...
        ".pw-name{font-size:.8rem;color:var(--pw-muted)}.pw-value{font-size:1.2rem;font-weight:600;font-variant-numeric:tabular-nums}", ...
        "table.pw-kv{width:auto}table.pw-kv th{text-align:left;font-weight:600;padding:.35rem .8rem;border-bottom:1px solid #e6edf3;background:none}", ...
        "table.pw-kv td{text-align:left}", ...
        "table.pw-metrics{width:auto}", ...
        "figure{margin-left:0;width:fit-content}figcaption{width:0;min-width:100%}", ...
        "footer{margin-top:2.5rem;border-top:1px solid var(--pw-border);padding-top:.6rem}", ...
        "</style>"], newline);
end

% ---------------------------------------------------------------------------
% JSON

function json = summaryJSON(obj, links)
    json = string(jsonencode(summaryStruct(obj, links), PrettyPrint=true));
end

function s = summaryStruct(obj, links)
    % Title, header, every section's text, metrics, key values, table and
    % figure captions (with their files when LINKS are given) and provenance.
    s = struct();
    s.Title = obj.Title;
    s.Subtitle = obj.Subtitle;
    s.Author = obj.Author;
    s.Created = createdText(obj);
    s.Generator = "PATworks " + patworks.report.internal.toolboxVersion();
    s.MATLABVersion = string(version);
    sections = cell(1, numel(obj.Sections));
    for k = 1:numel(obj.Sections)
        section = obj.Sections(k);
        entry = struct('Title', section.Title, 'Level', section.Level, 'Text', {{}}, ...
            'Metrics', {{}}, 'KeyValues', {{}}, 'Tables', {{}}, 'Figures', {{}});
        for b = 1:numel(section.Blocks)
            block = section.Blocks{b};
            link = struct('Image', "", 'DataFile', "");
            if ~isempty(links)
                link = links{k}{b};
            end
            switch block.Kind
                case "text"
                    entry.Text{end+1} = block.Text;
                case "metrics"
                    if width(block.Table) > 0
                        values = jsonSafe(block.Table);
                    else
                        values = jsonSafe(block.Values);
                    end
                    entry.Metrics{end+1} = struct('Caption', block.Caption, 'Values', {values}, ...
                        'File', link.DataFile);
                case "keyvalue"
                    items = cell(1, numel(block.Names));
                    for r = 1:numel(block.Names)
                        items{r} = struct('Name', block.Names(r), 'Value', block.ValueText(r));
                    end
                    entry.KeyValues{end+1} = struct('Caption', block.Caption, 'Items', {items});
                case "table"
                    entry.Tables{end+1} = struct('Caption', block.Caption, 'NumRows', height(block.Table), ...
                        'Columns', {cellstr(block.Table.Properties.VariableNames)}, 'File', link.DataFile);
                case "figure"
                    entry.Figures{end+1} = struct('Caption', block.Caption, 'File', link.Image, ...
                        'DataFile', link.DataFile);
            end
        end
        sections{k} = entry;
    end
    s.Sections = sections;
    notShown = cell(1, height(obj.NotShown));
    for k = 1:height(obj.NotShown)
        notShown{k} = struct('Section', obj.NotShown.Section(k), 'Item', obj.NotShown.Item(k), ...
            'Identifier', obj.NotShown.Identifier(k), 'Reason', obj.NotShown.Reason(k), ...
            'Expected', obj.NotShown.Expected(k));
    end
    s.NotShown = notShown;
    s.Provenance = jsonSafe(obj.Provenance);
end

function value = jsonSafe(value)
    % Reduce VALUE to what jsonencode can write: numbers, logicals, text,
    % structs and cells of those. Large arrays and objects become a short
    % description.
    if istable(value)
        for name = string(value.Properties.VariableNames)
            column = value.(name);
            if iscategorical(column) || iscellstr(column) || isdatetime(column) || isduration(column)
                value.(name) = string(column);
            elseif ~(isnumeric(column) || islogical(column) || isstring(column))
                value.(name) = repmat("(" + class(column) + ")", height(value), 1);
            end
        end
        % Field names must be valid identifiers; table variable names need not be.
        value.Properties.VariableNames = cellstr(matlab.lang.makeUniqueStrings( ...
            matlab.lang.makeValidName(string(value.Properties.VariableNames))));
        value = table2struct(value);
    elseif isstruct(value)
        names = fieldnames(value);
        for r = 1:numel(value)
            for k = 1:numel(names)
                value(r).(names{k}) = jsonSafe(value(r).(names{k}));
            end
        end
    elseif iscell(value)
        value = cellfun(@jsonSafe, value, 'UniformOutput', false);
    elseif isnumeric(value) || islogical(value)
        if numel(value) > 100
            value = sprintf("%s array of size %s", class(value), strjoin(string(size(value)), "x"));
        elseif isnumeric(value)
            value = double(value);
        end
    elseif ischar(value) || isstring(value)
        value = string(value);
    elseif isdatetime(value) || isduration(value) || iscategorical(value)
        value = string(value);
    elseif isa(value, 'function_handle')
        value = string(func2str(value));
    else
        value = "(" + string(class(value)) + ")";
    end
end

% ---------------------------------------------------------------------------
% Markdown

function md = renderMarkdown(obj, links)
    % Text blocks are Markdown-light already; every other string (titles,
    % captions, names, values, table cells) is escaped with mdEscape.
    md = "# " + mdEscape(obj.Title);
    if strlength(obj.Subtitle) > 0
        md(end+1, 1) = "";
        md(end+1, 1) = "*" + mdEscape(obj.Subtitle) + "*";
    end
    meta = "Created " + createdText(obj);
    if strlength(obj.Author) > 0
        meta = mdEscape(obj.Author) + " · " + meta;
    end
    md = [md; ""; meta; ""; "## Contents"; ""];
    for s = 1:numel(obj.Sections)
        indent = "";
        if obj.Sections(s).Level == 2
            indent = "   ";
        end
        md(end+1, 1) = indent + s + ". " + mdEscape(obj.Sections(s).Title); %#ok<AGROW>
    end
    for s = 1:numel(obj.Sections)
        section = obj.Sections(s);
        md = [md; ""; string(repmat('#', 1, section.Level + 1)) + " " + mdEscape(section.Title)]; %#ok<AGROW>
        for b = 1:numel(section.Blocks)
            block = section.Blocks{b};
            md(end+1, 1) = ""; %#ok<AGROW>
            switch block.Kind
                case "text"
                    body = block.Text;
                    if block.Style == "note"
                        body = "*" + strtrim(body) + "*";
                    end
                    md = [md; splitlines(body)]; %#ok<AGROW>
                case "table"
                    md = [md; markdownCaption(block.Caption); markdownTable(block.Table, block.MaxRows); ...
                        gapNoteMarkdown(hasGap(block.Table, block.MaxRows))]; %#ok<AGROW>
                case "metrics"
                    if width(block.Table) > 0
                        md = [md; markdownCaption(block.Caption); ...
                            markdownTable(block.Table, height(block.Table)); ...
                            gapNoteMarkdown(hasGap(block.Table, height(block.Table)))]; %#ok<AGROW>
                    else
                        names = string(fieldnames(block.Values));
                        values = strings(1, numel(names));
                        for k = 1:numel(names)
                            values(k) = valueText(block.Values.(names(k)));
                        end
                        md = [md; markdownCaption(block.Caption); "| " + strjoin(mdEscape(block.Names.'), " | ") + " |"; ...
                            "|" + strjoin(repmat("---", 1, numel(names)), "|") + "|"; ...
                            "| " + strjoin(mdEscape(values), " | ") + " |"; ...
                            gapNoteMarkdown(hasGap(block.Values, 1))]; %#ok<AGROW>
                    end
                case "keyvalue"
                    md = [md; markdownCaption(block.Caption); ...
                        "- **" + mdEscape(block.Names) + "**: " + mdEscape(block.ValueText)]; %#ok<AGROW>
                case "figure"
                    md(end+1, 1) = "![" + mdEscape(block.Caption) + "](" + mdDestination(links{s}{b}.Image) + ")"; %#ok<AGROW>
                    if strlength(block.Caption) > 0
                        md = [md; ""; "*" + mdEscape(block.Caption) + "*"]; %#ok<AGROW>
                    end
            end
        end
    end
end

function md = gapNoteMarkdown(show)
    md = strings(0, 1);
    if show
        md = [""; "*" + mdEscape(gapText()) + "*"];
    end
end

function md = markdownCaption(caption)
    md = strings(0, 1);
    if strlength(caption) > 0
        md = ["**" + mdEscape(caption) + "**"; ""];
    end
end

function md = markdownTable(tbl, maxRows)
    names = mdEscape(string(tbl.Properties.VariableNames));
    md = ["| " + strjoin(names, " | ") + " |"; "|" + strjoin(repmat("---", 1, numel(names)), "|") + "|"];
    cells = tableCells(tbl, maxRows);
    for r = 1:size(cells, 1)
        md(end+1, 1) = "| " + strjoin(mdEscape(cells(r, :)), " | ") + " |"; %#ok<AGROW>
    end
    if height(tbl) > maxRows
        md = [md; ""; "*Showing " + maxRows + " of " + height(tbl) + " rows.*"];
    end
end

function target = mdDestination(target)
    % CommonMark: a link destination with spaces or parentheses goes in <...>.
    target = string(target);
    if contains(target, [" ", "(", ")"])
        target = "<" + replace(target, ["<", ">"], ["%3C", "%3E"]) + ">";
    end
end

function content = mdEscape(content)
    % Escape Markdown syntax and keep each value on one line (tables break
    % on a newline): backslash first, then the characters Markdown reads.
    content = string(content);
    content = replace(content, [sprintf("\r\n"), sprintf("\r"), newline], " ");
    content = replace(content, "\", "\\");
    for symbol = ["`", "*", "_", "[", "]", "<", ">", "#", "|"]
        content = replace(content, symbol, "\" + symbol);
    end
end

% ---------------------------------------------------------------------------
% PDF

function tf = hasReportGenerator()
    % MATLAB Report Generator is optional: installed and licensed.
    tf = license('test', 'MATLAB_Report_Gen') == 1 && exist('mlreportgen.dom.Document', 'class') == 8;
end

function pdfMode = writePDF(obj, file, assets, requested)
    % Full PDF through Report Generator when available; otherwise a PDF of
    % the figures and tables (exportgraphics) that says so on page one.
    pdfMode = "figures";
    if requested ~= "figures" && hasReportGenerator()
        try
            writeFullPDF(obj, file, assets);
            pdfMode = "full";
            return
        catch problem
            if requested == "full"
                rethrow(problem);
            end
            warning('patworks:report:PDFFallback', ...
                'Report Generator could not write the PDF (%s); writing figures and tables only.', ...
                problem.message);
            if isfile(file)
                delete(file);
            end
        end
    end
    writeFigurePDF(obj, file, assets);
end

function writeFigurePDF(obj, file, assets)
    titles = strings(numel(obj.Sections), 1);
    for s = 1:numel(obj.Sections)
        titles(s) = s + ". " + obj.Sections(s).Title;
    end
    cover = [obj.Title; obj.Subtitle; "Created " + createdText(obj); ""; ...
        "This PDF holds the figures and tables only: MATLAB Report Generator,"; ...
        "which renders the text, is not available. Read the full report in HTML."; ""; ...
        "Sections:"; titles];
    textPage(file, cover, false, "Helvetica", 12);
    for s = 1:numel(obj.Sections)
        section = obj.Sections(s);
        for b = 1:numel(section.Blocks)
            block = section.Blocks{b};
            heading = section.Title;
            if strlength(block.Caption) > 0
                heading = heading + ": " + block.Caption;
            end
            switch block.Kind
                case "figure"
                    imagePage(file, assets{s}{b}.PNG, assets{s}{b}.Resolution, heading);
                case "table"
                    textPage(file, [heading; ""; markdownTable(block.Table, min(block.MaxRows, 40))], ...
                        true, "FixedWidth", 8);
                case "metrics"
                    if width(block.Table) > 0
                        pageLines = markdownTable(block.Table, 40);
                    else
                        names = string(fieldnames(block.Values));
                        pageLines = strings(numel(names), 1);
                        for k = 1:numel(names)
                            pageLines(k) = block.Names(k) + ": " + valueText(block.Values.(names(k)));
                        end
                    end
                    textPage(file, [heading; ""; pageLines], true, "FixedWidth", 9);
                case "keyvalue"
                    textPage(file, [heading; ""; block.Names + ": " + block.ValueText], true, "FixedWidth", 9);
            end
        end
    end
end

function textPage(file, pageLines, appendPage, font, fontSize)
    % One PDF page of plain text (a figure with a single text object).
    fig = figure(Visible="off", Color="w", Units="inches", Position=[1 1 8.27 11.69]);
    cleanup = onCleanup(@() close(fig));
    ax = axes(fig, Position=[0 0 1 1], Visible="off", XLim=[0 1], YLim=[0 1]);
    text(ax, 0.06, 0.96, cellstr(pageLines), VerticalAlignment="top", Interpreter="none", ...
        FontName=font, FontSize=fontSize, Color=[0.09 0.13 0.18]);
    exportgraphics(fig, file, ContentType="vector", Append=appendPage);
    clear cleanup
end

function imagePage(file, png, resolution, heading)
    % Show a captured PNG at its own size with a heading and append it.
    rgb = decodePNG(png);
    [rows, columns, ~] = size(rgb);
    headingInches = 0.5;
    fig = figure(Visible="off", Color="w", Units="inches", ...
        Position=[1 1 columns / resolution, rows / resolution + headingInches]);
    cleanup = onCleanup(@() close(fig));
    ax = axes(fig, Units="normalized", Position=[0 0 1 (rows / resolution) / (rows / resolution + headingInches)]);
    image(ax, rgb);
    axis(ax, 'image');
    axis(ax, 'off');
    title(ax, heading, Interpreter="none", FontWeight="normal", FontSize=11);
    exportgraphics(fig, file, ContentType="image", Resolution=resolution, Append=true);
    clear cleanup
end

function writeFullPDF(obj, file, assets)
    % Full text, tables and figures with MATLAB Report Generator (DOM API).
    scratch = string(tempname);
    makeFolder(scratch);
    removeScratch = onCleanup(@() rmdir(scratch, 's'));
    document = mlreportgen.dom.Document(char(file), 'pdf');
    append(document, mlreportgen.dom.Heading1(char(obj.Title)));
    if strlength(obj.Subtitle) > 0
        append(document, mutedParagraph(obj.Subtitle));
    end
    meta = "Created " + createdText(obj);
    if strlength(obj.Author) > 0
        meta = obj.Author + " · " + meta;
    end
    append(document, mutedParagraph(meta));
    for s = 1:numel(obj.Sections)
        section = obj.Sections(s);
        if section.Level == 1
            append(document, mlreportgen.dom.Heading2(char(section.Title)));
        else
            append(document, mlreportgen.dom.Heading3(char(section.Title)));
        end
        for b = 1:numel(section.Blocks)
            block = section.Blocks{b};
            switch block.Kind
                case "text"
                    appendDOMText(document, block.Text);
                case "table"
                    if strlength(block.Caption) > 0
                        append(document, mutedParagraph(block.Caption));
                    end
                    append(document, domTable(string(block.Table.Properties.VariableNames), ...
                        tableCells(block.Table, block.MaxRows)));
                case "metrics"
                    if strlength(block.Caption) > 0
                        append(document, mutedParagraph(block.Caption));
                    end
                    if width(block.Table) > 0
                        append(document, domTable(string(block.Table.Properties.VariableNames), ...
                            tableCells(block.Table, height(block.Table))));
                    else
                        names = string(fieldnames(block.Values));
                        values = strings(numel(names), 1);
                        for k = 1:numel(names)
                            values(k) = valueText(block.Values.(names(k)));
                        end
                        append(document, domTable(["Metric", "Value"], [block.Names, values]));
                    end
                case "keyvalue"
                    if strlength(block.Caption) > 0
                        append(document, mutedParagraph(block.Caption));
                    end
                    append(document, domTable(["Item", "Value"], [block.Names, block.ValueText]));
                case "figure"
                    pngFile = fullfile(scratch, assets{s}{b}.Image);
                    writeBytes(pngFile, assets{s}{b}.PNG);
                    rgb = decodePNG(assets{s}{b}.PNG);
                    widthInches = 6.5 * block.Width / 100;
                    picture = mlreportgen.dom.Image(char(pngFile));
                    picture.Width = sprintf('%.2fin', widthInches);
                    picture.Height = sprintf('%.2fin', widthInches * size(rgb, 1) / size(rgb, 2));
                    append(document, picture);
                    if strlength(block.Caption) > 0
                        append(document, mutedParagraph(block.Caption));
                    end
            end
        end
    end
    close(document);
    clear removeScratch
end

function paragraph = mutedParagraph(content)
    paragraph = mlreportgen.dom.Paragraph(char(content));
    paragraph.Style = {mlreportgen.dom.Color('#546575')};
end

function appendDOMText(document, content)
    % Paragraphs and bullet lists; inline markup is dropped.
    rawLines = splitlines(string(content));
    plain = erase(erase(rawLines, "**"), "`");
    isBullet = ~cellfun(@isempty, regexp(cellstr(plain), '^\s*[-*]\s+', 'once'));
    k = 1;
    while k <= numel(plain)
        if isBullet(k)
            last = k;
            while last < numel(plain) && isBullet(last + 1)
                last = last + 1;
            end
            items = regexprep(plain(k:last), '^\s*[-*]\s+', '');
            append(document, mlreportgen.dom.UnorderedList(cellstr(items)));
            k = last + 1;
        else
            if strlength(strtrim(plain(k))) > 0
                append(document, mlreportgen.dom.Paragraph(char(plain(k))));
            end
            k = k + 1;
        end
    end
end

function domTableOut = domTable(header, cells)
    domTableOut = mlreportgen.dom.FormalTable(cellstr(header), cellstr(cells));
    domTableOut.Style = {mlreportgen.dom.RowSep('solid', '#d5dee7'), mlreportgen.dom.FontSize('8pt')};
end

% ---------------------------------------------------------------------------
% Small helpers

function labels = displayLabels(names)
    labels = names;
    labels(names == "R2") = "R²";
end

function str = valueText(value)
    % Compact text for one table cell, metric or key value.
    if iscell(value)
        if isscalar(value)
            str = valueText(value{1});
        else
            str = strjoin(reshape(string(cellfun(@valueText, value, 'UniformOutput', false)), 1, []), ", ");
        end
    elseif isstring(value) || ischar(value)
        value = string(value);
        value(ismissing(value)) = "";
        str = strjoin(reshape(value, 1, []), " ");
    elseif iscategorical(value) || isdatetime(value) || isduration(value)
        shown = reshape(string(value), 1, []);
        shown(reshape(ismissing(value), 1, [])) = "–";   % <undefined>, NaT, NaN duration
        str = strjoin(shown, " ");
    elseif islogical(value)
        words = ["false", "true"];
        str = strjoin(words(double(reshape(value, 1, [])) + 1), " ");
    elseif isnumeric(value)
        if isempty(value)
            str = "";
        elseif isscalar(value)
            str = numberText(value);
        else
            shown = reshape(value(1:min(6, numel(value))), 1, []);
            str = "[" + strjoin(string(arrayfun(@numberText, shown, 'UniformOutput', false)), " ");
            if numel(value) > 6
                str = str + " …";
            end
            str = str + "]";
        end
    else
        str = "(" + string(class(value)) + ")";
    end
end

function str = numberText(value)
    % Numbers that are not finite are never shown as "NaN": "–" (explained
    % once under the table or card), "∞" and "−∞".
    value = double(value);
    if isnan(value)
        str = "–";
    elseif value == Inf
        str = "∞";
    elseif value == -Inf
        str = "−∞";
    elseif value == round(value) && abs(value) < 1e15
        str = string(sprintf('%d', value));
    else
        str = string(sprintf('%.4g', value));
    end
end

function str = createdText(obj)
    created = obj.Created;
    created.Format = "yyyy-MM-dd'T'HH:mm:ss'Z'";
    str = string(created);
end

function fmt = formatOf(extension)
    switch extension
        case {".html", ".htm"}
            fmt = "html";
        case ".json"
            fmt = "json";
        case ".md"
            fmt = "md";
        case ".pdf"
            fmt = "pdf";
        otherwise
            error('patworks:report:Format', ...
                'Save to a .html, .json, .md or .pdf file, or to a folder (no extension); got "%s".', extension);
    end
end

function encoded = base64(bytes)
    encoded = string(matlab.net.base64encode(reshape(uint8(bytes), 1, [])));
end

function bytes = csvBytes(tbl)
    % CSV text of TBL as bytes; empty when the table holds values that
    % writetable cannot write (nested tables, objects).
    file = string(tempname) + ".csv";
    cleanup = onCleanup(@() deleteFile(file));
    try
        writetable(tbl, file);
        bytes = readBytes(file);
    catch
        bytes = uint8([]);
    end
    clear cleanup
end

function rgb = decodePNG(png)
    file = string(tempname) + ".png";
    cleanup = onCleanup(@() deleteFile(file));
    writeBytes(file, png);
    rgb = imread(file);
    clear cleanup
end

function bytes = readBytes(file)
    fid = fopen(file, 'r');
    if fid < 0
        error('patworks:report:Write', 'Cannot read %s.', file);
    end
    closer = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8').';
end

function writeBytes(file, bytes)
    % Write to a temporary name next to FILE, then move it in place.
    partial = string(file) + ".partial";
    fid = fopen(partial, 'w');
    if fid < 0
        error('patworks:report:Write', 'Cannot write %s.', file);
    end
    closer = onCleanup(@() fclose(fid));
    fwrite(fid, bytes, 'uint8');
    clear closer
    publishFile(partial, file);
end

function writeText(file, content)
    partial = string(file) + ".partial";
    writelines(content, partial, Encoding="UTF-8");
    publishFile(partial, file);
end

function publishFile(partial, file)
    [ok, message] = movefile(partial, file, 'f');
    if ~ok
        deleteFile(partial);
        error('patworks:report:Write', 'Cannot write %s: %s', file, message);
    end
end

function makeFolder(folder)
    if strlength(folder) > 0 && ~isfolder(folder)
        [ok, message] = mkdir(folder);
        if ~ok
            error('patworks:report:Write', 'Cannot create %s: %s', folder, message);
        end
    end
end

function deleteFile(file)
    if isfile(file)
        delete(file);
    end
end

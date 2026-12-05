function destination = writeGallery(report,folder)
    %writeGallery - Write a searchable local HTML gallery from demo results
    %   FILE = writeGallery(REPORT,FOLDER) writes index.html in FOLDER using
    %   REPORT.Results from runDemos. Metrics, notes, statuses, and exported
    %   PNG figures remain readable without Python or external web assets.
    %
    %   Only figure basenames are linked, relative to the gallery folder.
    %   Text is HTML escaped. Search matches names, statuses, notes, and
    %   metric text. This helper does not execute demos or open a browser.
    %
    %   See also runDemos, demoSupport.result
    arguments
        report (1,1) {mustBeA(report,'struct')}
        folder {mustBeTextScalar}
    end
    required = {'Name','Status','Note','Metrics','FigureFiles'};
    if ~isfield(report,'Results') || ~isstruct(report.Results) || ...
            ~all(isfield(report.Results,required))
        error('patworks:demos:GalleryReport','Supply the Results structure from runDemos.');
    end
    if strlength(string(folder))==0
        error('patworks:demos:GalleryFolder','Supply a nonempty output folder.');
    end
    if ~isfolder(folder)
        mkdir(folder);
    end
    entries = report.Results;
    statuses = string({entries.Status});
    summary = sprintf('%d demos | %d passed | %d skipped | %d failed', ...
        numel(entries),sum(statuses=="passed"),sum(statuses=="skipped"),sum(statuses=="failed"));
    html = ["<!doctype html><html lang='en'><head><meta charset='utf-8'>"; ...
        "<meta name='viewport' content='width=device-width, initial-scale=1'>"; ...
        "<title>PATworks method demos</title><style>"; ...
        "*{box-sizing:border-box}body{margin:0;background:#f5f7fa;color:#182737;font:16px/1.5 system-ui,sans-serif}"; ...
        "header,main{max-width:1240px;margin:auto;padding:24px}header{padding-bottom:8px}h1{margin:0;font-size:30px}"; ...
        "h2{margin:0;font-size:21px}.summary,.note{color:#4a5c6f}label{display:block;font-weight:600;margin-top:18px}"; ...
        "input{width:100%;padding:11px 14px;border:1px solid #bcc9d5;border-radius:8px;font:inherit;background:white}"; ...
        "article{background:white;border:1px solid #dbe3eb;border-radius:12px;padding:20px;margin-bottom:22px;overflow:hidden}"; ...
        "article[hidden]{display:none}.heading{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}"; ...
        ".status{border-radius:20px;padding:3px 11px;background:#e8edf2;font-size:14px}.passed{background:#dff3e8;color:#155936}"; ...
        ".skipped{background:#fff1cc;color:#765800}.failed{background:#ffe3e3;color:#982c2c}.figures{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:16px}"; ...
        "figure{margin:12px 0 0;min-width:0}figure:only-child{grid-column:1/-1}img{display:block;width:100%;height:auto;border:1px solid #e5eaf0;border-radius:6px}"; ...
        "figcaption{font-size:12px;color:#5c6c7b;overflow-wrap:anywhere}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#f6f8fb;padding:12px;border-radius:6px;font-size:13px}"; ...
        ".step{margin-top:14px;border-top:1px solid #dbe3eb;padding-top:10px}summary{cursor:pointer;font-weight:600}@media(max-width:800px){.figures{grid-template-columns:1fr}header,main{padding:16px}}"; ...
        "</style></head><body><header><h1>PATworks method demos</h1>"; ...
        "<p class='summary'>"+escapeHTML(summary)+"</p>"; ...
        "<label for='search'>Search demos, notes, or metrics</label><input id='search' type='search' placeholder='Try EMSC, baseline, passed, or RMSE' autocomplete='off'>"; ...
        "</header><main>"];
    for index = 1:numel(entries)
        entry = entries(index);
        status = lower(string(entry.Status));
        tone = "neutral";
        if any(status==["passed","skipped","failed"])
            tone = status;
        end
        html(end+1) = "<article><div class='heading'><h2>"+escapeHTML(entry.Name)+ ...
            "</h2><span class='status "+escapeHTML(tone)+"'>"+escapeHTML(entry.Status)+"</span></div>";
        if isfield(entry,'ErrorReport') && strlength(string(entry.ErrorReport))>0
            html(end+1) = "<details open><summary>Error details</summary><pre>"+ ...
                escapeHTML(entry.ErrorReport)+"</pre></details>";
        end
        hasSteps = isfield(entry,'Steps') && ~isempty(entry.Steps);
        if hasSteps
            for k = 1:numel(entry.Steps)
                step = entry.Steps(k);
                state = "";
                if k==1
                    state = " open";
                end
                html(end+1) = "<details class='step' name='walkthrough-"+index+"'"+state+"><summary>"+step.Number+". "+ ...
                    escapeHTML(step.Heading)+"</summary><p>"+escapeHTML(step.Question)+"</p>";
                html(end+1) = "<pre><code>"+escapeHTML(step.Code)+"</code></pre>";
                for observation = reshape(string(step.Observations),1,[])
                    html(end+1) = "<pre>"+escapeHTML(observation)+"</pre>";
                end
                html(end+1) = figureMarkup(step.FigureFiles,step.Heading)+"</details>";
            end
        else
            html(end+1) = figureMarkup(entry.FigureFiles,entry.Name);
        end
        state = "";
        if ~hasSteps || status~="passed"
            state = " open";
        end
        html(end+1) = "<details"+state+"><summary>Result and numerical observations</summary>"+ ...
            "<p class='note'>"+escapeHTML(entry.Note)+"</p><pre>"+ ...
            escapeHTML(jsonencode(entry.Metrics,PrettyPrint=true))+"</pre></details></article>";
    end
    html(end+1) = "</main><script>document.getElementById('search').addEventListener('input',function(){const q=this.value.trim().toLowerCase();document.querySelectorAll('article').forEach(card=>{card.hidden=!card.textContent.toLowerCase().includes(q);});});</script></body></html>";
    destination = fullfile(string(folder),'index.html');
    [fileID,message] = fopen(destination,'w','n','UTF-8');
    if fileID<0
        error('patworks:demos:GalleryWrite','Could not write the gallery: %s',message);
    end
    cleanup = onCleanup(@() fclose(fileID)); %#ok<NASGU>
    fprintf(fileID,'%s\n',char(join(html,newline)));
end

function html = figureMarkup(files,heading)
    html = "<div class='figures'>";
    files = string(files);
    for k = 1:numel(files)
        [~,name,extension] = fileparts(files(k));
        if ~strcmpi(extension,'.png')
            continue
        end
        basename = string(name)+string(extension);
        uri = "./"+replace(replace(replace(basename,"%","%25"),"#","%23"),"?","%3F");
        alt = string(heading)+" figure "+k;
        html = html+"<figure><a href='"+escapeHTML(uri)+"'><img loading='lazy' src='"+ ...
            escapeHTML(uri)+"' alt='"+escapeHTML(alt)+"'></a><figcaption>"+ ...
            escapeHTML(basename)+"</figcaption></figure>";
    end
    html = html+"</div>";
end

function escaped = escapeHTML(value)
    escaped = replace(string(value),"&","&amp;");
    escaped = replace(escaped,"<","&lt;");
    escaped = replace(escaped,">","&gt;");
    escaped = replace(escaped,char(34),"&quot;");
    escaped = replace(escaped,"'","&#39;");
end

function data = load(name)
    %load - Load a bundled study as SpectralData
    %   D = patworks.datasets.load(NAME) returns a bundled public study as one
    %   patworks.SpectralData with its axis, responses and sample table. The
    %   study's own split is in D.Samples.Role; select it with
    %   D.role("calibration"), D.role("test") and so on. Use it for examples,
    %   teaching and method comparisons; use loadStudy for the original
    %   numeric struct and for the three-way "dorrit" study.
    %
    %   Studies (NAME):
    %       beer     Vis-NIR 400-2250 nm; Role calibration (40) and test (20);
    %                response original extract (% Plato)
    %       tablets  NIR 600-1898 nm; Role calibration (195, instrument 1),
    %                test (460 per instrument), transfer (40 per instrument);
    %                Instrument, Weight and Hardness columns; response API (mg);
    %                Info.ReferenceUncertainty; the 40 instrument-1 transfer
    %                rows repeat calibration rows 156-195 (see Notes)
    %       corn     NIR; 80 samples on instruments m5, mp5 and mp6 (Instrument
    %                column); 4 responses
    %       barley   Role calibration (308, assayed) and unassayed (80, Y NaN);
    %                GrowthLocation column
    %       straw    Role calibration (909) and unassayed (203, Y NaN)
    %       glucose  728 bioreactor spectra of 37 batches (Batch column, e.g.
    %                "bio8018"), stored in five sets (Set column, 1-5);
    %                group by Batch, not by Set (see Notes)
    %       iris     150 samples, 4 measured features (axis 1:4), Class column
    %
    %   Notes:
    %       tablets: the instrument-1 transfer spectra are the same
    %       measurements as calibration rows 156-195 (same SampleID). Do not
    %       pool the two roles on instrument 1 in random K-fold CV; drop the
    %       copies with d.rows(~(d.Samples.Role == "transfer" &
    %       d.Samples.Instrument == 1)) or split by SampleID with group folds.
    %       glucose: Batch is the code that starts each SampleID, in lower
    %       case. Every batch of set 2 is also in set 1, so leaving out
    %       either set still trains on spectra of batches in that set. The
    %       file stores 58 of its 786 spectra twice, 54 of them with two
    %       different references; load returns each spectrum once with the
    %       mean of its references. Samples.NumReferences is 2 for those
    %       rows, and Info.AveragedReferences lists both references, their
    %       rows in the file (loadStudy) and their sets. A spectrum stored
    %       in two sets keeps the lower set number.
    %       The iris axis is the 1-based feature number (1-4).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       disp(d)
    %       cal = d.role("calibration");
    %       patworks.plot.spectra(cal, ColorBy="API");
    %
    %   See also patworks.datasets.loadStudy, patworks.SpectralData, patworks.plot.spectra
    arguments
        name {mustBeTextScalar}
    end
    name = lower(string(name));
    if name == "dorrit"
        error('patworks:datasets:Multiway', ...
            'The dorrit study is a three-way tensor; use patworks.datasets.loadStudy("dorrit").');
    end
    s = patworks.datasets.loadStudy(name);
    units = textOr(s, 'XAxisUnits', "nm");
    axisName = "Wavelength";
    if contains(units, "cm", IgnoreCase=true) && contains(units, ["-1", "⁻¹"])
        axisName = "Wavenumber";   % Raman / mid-IR studies are on a cm^-1 axis
    end
    common = {'AxisName', axisName, 'AxisUnits', units, ...
        'Name', name, 'Provenance', provenance(s)};
    switch name
        case "beer"
            data = stack({s.X, s.XTest}, {s.y, s.yTest}, ["calibration","test"], ...
                {ids(s,'SampleIDs',size(s.X,1),"C"), ids(s,'TestSampleIDs',size(s.XTest,1),"T")}, ...
                s.XAxis, responseArgs(s, 1), common);
        case "tablets"
            nCal = size(s.X,1); nTest = size(s.XTest,1);
            calIDs = ids(s,'SampleIDs',nCal,"C");
            testIDs = ids(s,'TestSampleIDs',nTest,"T");
            transfer = s.TransferStandards;
            transferIDs = calIDs(transfer.CalibrationRowsInX);
            blocks = {s.X, s.XTest, s.XTest2, transfer.Primary, transfer.Secondary};
            responses = {s.y, s.yTest, s.yTest, transfer.y(:), transfer.y(:)};
            roles = ["calibration","test","test","transfer","transfer"];
            sampleIDs = {calIDs, testIDs, testIDs, transferIDs, transferIDs};
            instruments = [1 1 2 1 2];
            data = stack(blocks, responses, roles, sampleIDs, s.XAxis, ...
                {'ResponseNames', "API", 'ResponseUnits', "mg"}, common);
            counts = cellfun(@(b) size(b,1), blocks);
            data = addColumn(data, 'Instrument', repelem(instruments, counts).');
            weight = [s.Responses(:,1); s.TestResponses(:,1); s.TestResponses(:,1); ...
                s.Responses(transfer.CalibrationRowsInX,1); s.Responses(transfer.CalibrationRowsInX,1)];
            hardness = [s.Responses(:,2); s.TestResponses(:,2); s.TestResponses(:,2); ...
                s.Responses(transfer.CalibrationRowsInX,2); s.Responses(transfer.CalibrationRowsInX,2)];
            data = addColumn(data, 'Weight', weight);
            data = addColumn(data, 'Hardness', hardness);
            data = setInfo(data, struct('ReferenceUncertainty', s.ReferenceUncertainty, ...
                'ReferenceUncertaintyUnits', "mg", 'NominalAssay', double(s.NominalAssay), ...
                'WeightUnits', "mg", 'HardnessUnits', "kp"));
        case "corn"
            blocks = {s.Blocks.m5, s.Blocks.mp5, s.Blocks.mp6};
            n = size(s.X,1);
            sample = ids(s,'SampleIDs',n,"");
            units = string(s.ResponseUnits);
            units(units == "dataset units") = "";
            data = stack(blocks, repmat({s.Responses},1,3), strings(1,0), ...
                {sample, sample, sample}, s.XAxis, ...
                {'ResponseNames', string(s.ResponseNames), 'ResponseUnits', units}, common);
            data = addColumn(data, 'Instrument', repelem(["m5";"mp5";"mp6"], n));
        case {"barley","straw"}
            nCal = size(s.X,1); nUn = size(s.XUnassayed,1);
            data = stack({s.X, s.XUnassayed}, {s.y, NaN(nUn, size(s.y,2))}, ...
                ["calibration","unassayed"], ...
                {ids(s,'SampleIDs',nCal,"C"), "U" + string(1:nUn).'}, s.XAxis, ...
                responseArgs(s, 1), common);
            if isfield(s, 'GrowthLocation') && numel(s.GrowthLocation) == nCal
                data = addColumn(data, 'GrowthLocation', ...
                    [string(s.GrowthLocation(:)); repmat(missing, nUn, 1)]);
            end
        case "glucose"
            n = size(s.X,1);
            data = stack({s.X}, {s.y}, strings(1,0), {ids(s,'SampleIDs',n,"")}, ...
                s.XAxis, responseArgs(s, 1), common);
            % A batch is the code that starts the SampleID ("bio8125 ny_..."
            % is batch bio8125). The file's BatchID numbers five sets.
            batch = lower(regexprep(data.Samples.SampleID, '^([A-Za-z]+\d+).*$', '$1'));
            data = addColumn(data, 'Batch', batch);
            data = addColumn(data, 'Set', double(s.BatchID(:)));
            data = averageReferences(data);
        case "iris"
            n = size(s.X,1);
            classNames = string(s.ClassNames);
            [~, position] = ismember(s.y, s.ClassValues);
            features = {'AxisName', "Feature", 'AxisUnits', "cm", 'Name', name, ...
                'Provenance', provenance(s)};
            data = stack({s.X}, {s.y}, strings(1,0), {ids(s,'SampleIDs',n,"")}, ...
                s.XAxis, {'ResponseNames', "Class", 'ResponseUnits', ""}, features);
            data = addColumn(data, 'Class', categorical(classNames(position(:)), classNames));
            data = setInfo(data, struct('FeatureNames', string(s.FeatureNames), ...
                'ClassNames', classNames));
        otherwise
            error('patworks:datasets:UnknownStudy', ...
                'Choose beer, corn, tablets, barley, straw, glucose or iris.');
    end
    % What the spectra measure, so plots label the signal axis correctly.
    signal = struct('beer', "Absorbance", 'corn', "Absorbance", 'tablets', "Absorbance", ...
        'barley', "Absorbance", 'straw', "Absorbance", 'glucose', "Raman intensity");
    if isfield(signal, name)
        info = data.Info;
        info.SignalLabel = signal.(name);
        data = setInfo(data, info);
    end
end

function data = averageReferences(stored)
    % One row per SampleID with the mean of its references. The copies of a
    % spectrum are identical, so average leaves the spectra unchanged. The
    % other columns come from the first stored row, which is the one in the
    % lower set. Info lists both references of every averaged row.
    data = average(stored);
    samples = renamevars(data.Samples, "NumReplicates", "NumReferences");
    [~, ~, spectrum] = unique(stored.Samples.SampleID, 'stable');
    [sorted, order] = sort(spectrum);
    twice = samples.NumReferences(sorted) == 2;
    sourceRows = reshape(order(twice), 2, []).';
    averaged = table(samples.SampleID(samples.NumReferences == 2), sourceRows, ...
        reshape(stored.Y(sourceRows), [], 2), reshape(stored.Samples.Set(sourceRows), [], 2), ...
        'VariableNames', {'SampleID', 'SourceRows', 'References', 'Sets'});
    data = rebuild(data, samples, struct('AveragedReferences', averaged));
end

function data = stack(blocks, responses, roles, sampleIDs, axis, responseOptions, common)
    for k = 1:numel(responses)
        if isvector(responses{k}) && numel(responses{k}) == size(blocks{k},1)
            responses{k} = reshape(double(responses{k}), [], 1);
        end
    end
    X = vertcat(blocks{:});
    Y = vertcat(responses{:});
    id = vertcat(sampleIDs{:});
    samples = table(id, 'VariableNames', {'SampleID'});
    if ~isempty(roles)
        counts = cellfun(@(b) size(b,1), blocks);
        samples.Role = repelem(reshape(roles, [], 1), counts(:));
    end
    args = [{'Axis', axis, 'Y', Y, 'Samples', samples}, responseOptions, common];
    data = patworks.SpectralData(X, args{:});
end

function value = ids(s, field, n, prefix)
    if isfield(s, field) && numel(s.(field)) == n
        value = reshape(string(s.(field)), [], 1);
    else
        value = prefix + string(1:n).';
    end
end

function args = responseArgs(s, q)
    names = textOr(s, 'ResponseNames', "y");
    units = textOr(s, 'ResponseUnits', "");
    names = names(1:min(q, numel(names)));
    units = units(1:min(q, numel(units)));
    args = {'ResponseNames', names, 'ResponseUnits', units};
end

function value = textOr(s, field, default)
    value = default;
    if isfield(s, field) && ~isempty(s.(field))
        value = reshape(string(s.(field)), 1, []);
    end
end

function p = provenance(s)
    p = struct('Citation', string(s.Citation), 'SourceURL', string(s.SourceURL), ...
        'Authors', string(s.Authors), 'Description', string(s.Description), ...
        'SplitDescription', string(s.SplitDescription), 'SHA256', string(s.ResourceSHA256));
end

function data = addColumn(data, name, values)
    samples = data.Samples;
    samples.(name) = values;
    data = rebuild(data, samples, data.Info);
end

function data = setInfo(data, info)
    data = rebuild(data, data.Samples, info);
end

function data = rebuild(data, samples, info)
    data = patworks.SpectralData(data.X, Axis=data.Axis, AxisName=data.AxisName, ...
        AxisUnits=data.AxisUnits, Y=data.Y, ResponseNames=data.ResponseNames, ...
        ResponseUnits=data.ResponseUnits, Samples=samples, Name=data.Name, ...
        Info=info, Provenance=data.Provenance);
end

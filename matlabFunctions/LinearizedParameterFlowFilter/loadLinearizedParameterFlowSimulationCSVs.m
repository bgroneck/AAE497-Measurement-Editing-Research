function data = loadLinearizedParameterFlowSimulationCSVs(folder, prefix, loadPseudo)
% Load range/angle logs. Matrices have dimensions [sample,row,column].
% loadPseudo=false also supports the identical standard EKF CSV schema.
arguments
    folder (1,1) string
    prefix (1,1) string = ""
    loadPseudo (1,1) logical = true
end
if strlength(prefix) == 0
    prefixes = "cartesianOrbitalExtendedKalmanFilterSystem";
    for variant = ["LPF","measUnderweightedLPF"]
        run = linearizedParameterFlowRun(variant);
        prefixes(end+1) = run.Prefix; %#ok<AGROW>
    end
    found = prefixes(isfile(fullfile(folder, prefixes + "_truth.csv")));
    if isempty(found)
        % Archived LPF exports can still be identified by their pseudo-time log.
        logs = dir(fullfile(folder, "*_pseudo_time.csv"));
        candidates = erase(string({logs.name}), "_pseudo_time.csv");
        found = candidates(isfile(fullfile(folder, candidates + "_truth.csv")));
    end
    assert(isscalar(found), 'LPF:PrefixRequired', ...
        'Expected one known result prefix in %s. Specify the prefix explicitly.', folder);
    prefix = found;
end
states = ["X_m","Y_m","Z_m","VX_mps","VY_mps","VZ_mps"];
measurements = ["Range_m","Azimuth_rad","Elevation_rad"];
data = struct('folder',folder,'prefix',prefix);
for name = ["truth","filtered"]
    data.(name) = readGroup(name, states);
end
for name = ["measurements","ideal_measurements","innovation","post_fit_residual"]
    data.(name) = readGroup(name, measurements);
end
data.outlier_flags = readGroup("outlier_flags", ...
    ["RangeOutlier","AzimuthOutlier","ElevationOutlier"]);
data.meas_update_bool = readGroup("meas_update_bool", "MeasUpdateBool");
data.has_initial_measurement = readGroup("has_initial_measurement", "HasInitialMeasurement");
data.P = readMatrix("state_covariance", "P",6,6,false);
data.S = readMatrix("innovation_covariance", "S",3,3,false);
data.K = readMatrix("gain", "K",6,3,false);
t = data.filtered.time;
for name = ["innovation","post_fit_residual","meas_update_bool", ...
        "has_initial_measurement","P","S","K"]
    assert(isequal(t,data.(name).time), 'LPF:Timeline', ...
        'Filtered and %s timestamps must match.',name);
end
data.initialized = data.has_initial_measurement.values(:,1) > 0.5;
initialRow = find(data.initialized,1);
data.initialization = false(size(t));
data.initialization(initialRow) = true;
data.attempted = data.initialized & data.meas_update_bool.values(:,1)>0.5;
data.attempted(data.initialization) = false;
% Current implementation emits zero gain on rejection and non-update.
data.accepted = data.attempted & any(reshape(abs(data.K.values),numel(t),[])>0,2);
data.rejected = data.attempted & ~data.accepted;
data.pseudo = struct;
if ~loadPseudo, return; end
keys = ["Time_s","PseudoIndex","PseudoTime"];
keyTable = readNumeric(fullfile(folder,prefix+"_pseudo_time.csv"));
assert(all(ismember(keys,string(keyTable.Properties.VariableNames))), ...
    'LPF:PseudoKeys','Missing pseudotime key columns.');
key = keyTable{:,keys};
assert(all(isfinite(key),'all') && isequal(key,sortrows(key,[1 2])) && ...
    size(unique(key(:,1:2),'rows'),1)==size(key,1), ...
    'LPF:PseudoOrder','Pseudotime keys must be finite, unique and sorted.');
data.pseudo.keys = key;
data.pseudo.state = readGroup("pseudo_state", ...
    ["State_X","State_Y","State_Z","State_VX","State_VY","State_VZ"],true);
data.pseudo.P = readMatrix("pseudo_state_covariance","P",6,6,true);
data.pseudo.S = readMatrix("pseudo_innovation_covariance","S",3,3,true);
data.pseudo.K = readMatrix("pseudo_gain","K",6,3,true);
data.pseudo.updateTimes = unique(key(:,1),'stable');
for updateTime = data.pseudo.updateTimes'
    k = key(key(:,1)==updateTime,:);
    assert(isequal(k(:,2),(0:size(k,1)-1)') && k(1,3)==0 && ...
        abs(k(end,3)-1)<1e-10 && all(diff(k(:,3))>0), ...
        'LPF:PseudoOrder','Incomplete or unordered pseudotime update at %g.',updateTime);
    assert(any(t(data.accepted)==updateTime),'LPF:PseudoAttempt', ...
        'Pseudotime history does not correspond to an accepted update.');
end
% Keep index-zero state/P, but mark index-zero S/K as placeholders.
data.pseudo.diagnosticValid = key(:,2)>0;

    function entry = readGroup(name, columns, pseudo)
        if nargin<3, pseudo=false; end
        tableData = readNumeric(fullfile(folder,prefix+"_"+name+".csv"));
        assert(all(ismember(["Time_s",columns],string(tableData.Properties.VariableNames))), ...
            'LPF:Columns','Missing columns in %s.',name);
        time = tableData.Time_s;
        if pseudo
            assert(isequal(tableData{:,keys},key),'LPF:PseudoKeys', ...
                'Pseudotime keys differ in %s.',name);
        else
            assert(~isempty(time) && all(isfinite(time)) && all(diff(time)>0), ...
                'LPF:Time','%s timestamps must be finite and strictly increasing.',name);
        end
        entry = struct('time',time,'values',tableData{:,columns},'table',tableData);
    end
    function entry = readMatrix(name, symbol, rows, columns, pseudo)
        names = strings(1,rows*columns);
        for c=1:columns
            for r=1:rows
                names((c-1)*rows+r)=sprintf('%s_%d_%d',symbol,r,c);
            end
        end
        entry=readGroup(name,names,pseudo);
        entry.values=reshape(entry.values,numel(entry.time),rows,columns);
    end
    function tableData = readNumeric(file)
        opts=detectImportOptions(file);
        opts=setvartype(opts,opts.VariableNames,'double');
        tableData=readtable(file,opts);
    end
end


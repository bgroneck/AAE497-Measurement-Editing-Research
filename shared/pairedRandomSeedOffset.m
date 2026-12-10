function offset = pairedRandomSeedOffset(family, blockName, blockType)
% Stable seed roles across saved models and SimulationInput trial overrides.
% Equal offset intentionally shares a stream only for the same physical
% channel or for the common all-channel outlier event flag.
if strcmp(blockType,'UniformRandomNumber')
    offset = 3001;
    return
end

token = regexp(char(blockName),'Random\s+Number(\d*)$','tokens','once');
assert(~isempty(token),'AllFilters:UnknownRandomBlock', ...
    'Unknown random block: %s',blockName);
index = str2double(token{1});
if isempty(token{1})
    index = 0;
end

if ismember(string(family),["EKF","LPF"])
    switch index
        case 21
            offset = 1201; % range outlier
        case 22
            offset = 1101; % range nominal
        case 23
            offset = 1102; % azimuth nominal
        case 24
            offset = 1202; % azimuth outlier
        case 25
            offset = 1103; % elevation nominal
        case 26
            offset = 1203; % elevation outlier
        otherwise
            error('AllFilters:UnknownRandomBlock','Unknown range/angle random block %s',blockName);
    end
else
    if strcmp(family,'KF') && index==9
        offset = 2201; % KF's active first velocity nominal channel
    elseif ismember(index,[0:2,9:11,20]) || (strcmp(family,'KF') && ismember(index,6:8))
        channel = mod(index,3)+1;
        if index>=9 && index<=11
            channel = mod(index-9,3)+1;
        end
        if index==20
            channel = 1;
        end
        if index>=6 && index<=8
            channel = index-5;
        end
        offset = 2100+channel; % Cartesian position nominal
    elseif ismember(index,[3:5,15:16])
        channel = mod(index-3,3)+1;
        if index>=15
            channel = index-13;
        end
        offset = 2200+channel; % Cartesian velocity nominal
    elseif (strcmp(family,'PF') && ismember(index,6:8)) || ismember(index,17:19)
        channel = mod(index-6,3)+1;
        if index>=17
            channel = index-16;
        end
        offset = 2300+channel; % Cartesian position outlier
    elseif ismember(index,12:14)
        offset = 2400+index-11; % Cartesian velocity outlier
    else
        error('AllFilters:UnknownRandomBlock','Unknown Cartesian random block %s',blockName);
    end
end
end
